import asyncio
from datetime import UTC, datetime
from pathlib import Path
from uuid import UUID

from app.domain.book_status import BookStatus
from app.domain.dedup import content_hash, make_dedup_key
from app.domain.errors import DomainError, ErrorCode, LibraryBookNotFound
from app.models import Book, BookContent, UserBook
from app.repositories.library import LibraryRepository
from app.schemas.common import Page
from app.schemas.library import (
    AddFromLibrary,
    BookContentResponse,
    BookModel,
    BookSummary,
    Cover,
    LibraryItem,
    LibraryQuery,
    LibraryUpload,
    MatchedUpload,
    MatchRequest,
    MatchResult,
    OtherLibraryItem,
    ProgressUpdate,
    StatusUpdate,
    UploadResult,
)
from app.services.covers import cleanup


class LibraryService:
    def __init__(self, repository: LibraryRepository, root: Path | None = None) -> None:
        self.root = root
        self.repository = repository

    async def list_entries(
        self, user_id: UUID, query: LibraryQuery, *, viewer: UUID | None = None
    ) -> Page[LibraryItem] | Page[OtherLibraryItem]:
        async with self.repository.session.begin():
            if viewer is not None and (
                viewer == user_id or not await self.repository.has_user(user_id)
            ):
                raise DomainError(ErrorCode.USER_NOT_FOUND)
            rows, total = await self.repository.list_entries(
                user_id, query.status, query.limit, query.offset
            )
            if viewer is not None:
                own = await self.repository.own_ids(viewer, [e.dedup_key for _, e in rows])
                return Page[OtherLibraryItem](
                    items=[OtherLibraryItem(
                        **(await self.item(book, entry, own.get(entry.dedup_key) == book.id)).model_dump(),
                        own_book_id=own.get(entry.dedup_key),
                    ) for book, entry in rows],
                    total=total, limit=query.limit, offset=query.offset,
                )
            return Page[LibraryItem](
                items=[await self.item(*row) for row in rows], total=total,
                limit=query.limit, offset=query.offset,
            )

    async def current_book(self, user_id: UUID) -> LibraryItem:
        async with self.repository.session.begin():
            current = await self.repository.latest_by_status(
                user_id, BookStatus.READING
            )
            if current is None:
                raise DomainError(ErrorCode.NO_CURRENT_BOOK)
            return await self.item(*current)

    async def book_content(self, user_id: UUID, book_id: UUID) -> BookContentResponse:
        async with self.repository.session.begin():
            content = await self.repository.accessible_content(user_id, book_id)
            if content is None:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            return BookContentResponse(
                book_id=book_id, format_version=content.format_version,
                chapters=[{**c, "id": i} for i, c in enumerate(content.chapters, 1)],
            )

    async def resolve(
        self, user_id: UUID, body: BookModel
    ) -> tuple[Book, str, UserBook | None]:
        digest = content_hash((c.title, c.text) for c in body.chapters)
        key = make_dedup_key(body.title, body.author, digest)
        existing = await self.repository.find_entry(user_id, body.id, key)
        if existing and existing[0].id == body.id:
            if existing[1].dedup_key != key:
                raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
            return existing[0], key, existing[1]
        published = await self.repository.published(key)
        if (published is None or published.id != body.id) and await self.repository.occupied(body.id):
            raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
        if existing:
            return existing[0], key, existing[1]
        if published:
            return published, key, None
        cid = await self.repository.shared_content(BookContent(
            content_hash=digest, format_version=body.format_version,
            chapters=[c.model_dump() for c in body.chapters],
        ))
        book = await self.repository.insert_book(Book(
            id=body.id, content_id=cid, title=body.title, author=body.author,
            language=body.language, translator=body.translator,
            publication_year=body.publication_year, description=body.description,
            chapter_count=len(body.chapters), uploaded_by=user_id,
        ))
        if book is None:
            raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
        return book, key, None

    async def match(self, user_id: UUID, body: MatchRequest) -> MatchResult:
        key = make_dedup_key(body.title, body.author, body.content_hash)
        async with self.repository.session.begin():
            own = await self.repository.own_ids(user_id, [key])
            if key in own:
                return MatchResult(book_id=own[key])
            book = await self.repository.published(key)
            return MatchResult(book_id=book.id if book else None)

    async def resolve_match(
        self, user_id: UUID, body: MatchedUpload
    ) -> tuple[Book, str, UserBook | None]:
        key = make_dedup_key(body.title, body.author, body.content_hash)
        bid = body.matched_book_id
        existing = await self.repository.find_entry(user_id, bid, key)
        if existing and existing[0].id == bid and existing[1].dedup_key == key:
            return existing[0], key, existing[1]
        published = await self.repository.published(key)
        if published is None or published.id != bid:
            raise DomainError(ErrorCode.BOOK_NOT_FOUND)
        if existing:
            return existing[0], key, existing[1]
        return published, key, None

    async def upload(
        self, user_id: UUID, body: LibraryUpload | MatchedUpload
    ) -> UploadResult:
        async with self.repository.session.begin():
            await self.repository.lock_owner(user_id)
            if isinstance(body, MatchedUpload):
                book, key, existing = await self.resolve_match(user_id, body)
            else:
                book, key, existing = await self.resolve(user_id, body)
            if existing:
                return await self._result(book, existing, duplicate=True)

            entry = UserBook(
                user_id=user_id,
                book_id=book.id,
                dedup_key=key,
                status=body.status.value,
                progress=1.0 if body.status == BookStatus.FINISHED else body.progress,
                updated_at=body.updated_at,
            )
            await self.repository.save(entry)
            return await self._result(book, entry, duplicate=False)

    async def _result(self, book: Book, entry: UserBook, duplicate: bool) -> UploadResult:
        return UploadResult(**(await self.item(book, entry)).model_dump(), duplicate=duplicate)

    async def summary(self, book: Book, owns: bool = False) -> BookSummary:
        catalog = book.catalog
        visible = owns or (catalog and catalog.is_published)
        links = None
        if visible and book.cover and self.root:
            paths = [self.root / book.cover.full_path, self.root / book.cover.thumbnail_path]
            if await asyncio.to_thread(lambda: all(path.is_file() for path in paths)):
                links = Cover.links(book.id)
        return BookSummary(
            cover=links, description=book.description if visible else None,
            book_id=book.id, title=book.title, author=book.author, language=book.language,
            translator=book.translator, publication_year=book.publication_year,
            is_published=bool(catalog and catalog.is_published),
            source_url=catalog.source_url if catalog else None,
            attribution=catalog.rights.get("attribution") if catalog else None,
        )

    async def item(self, book: Book, entry: UserBook, owns: bool = True) -> LibraryItem:
        return LibraryItem(
            **(await self.summary(book, owns)).model_dump(),
            created_at=entry.created_at,
            status=entry.status,
            progress=entry.progress,
            updated_at=entry.updated_at,
        )

    async def update_progress(
        self, user_id: UUID, book_id: UUID, body: ProgressUpdate
    ) -> LibraryItem:
        async with self.repository.session.begin():
            result = await self.repository.entry_for_update(user_id, book_id)
            if result is None:
                raise LibraryBookNotFound()
            book, entry = result
            entry.status = body.status
            entry.progress = 1.0 if body.status == BookStatus.FINISHED else body.progress
            entry.updated_at = body.updated_at
            return await self.item(book, entry)

    async def update_status(
        self, user_id: UUID, book_id: UUID, body: StatusUpdate
    ) -> LibraryItem:
        async with self.repository.session.begin():
            result = await self.repository.entry_for_update(user_id, book_id)
            if result is None:
                raise LibraryBookNotFound()
            book, entry = result
            self.transition(entry, body.status)
            return await self.item(book, entry)

    @staticmethod
    def transition(entry: UserBook, status: str) -> None:
        if status == BookStatus.FINISHED:
            entry.progress = 1.0
        elif entry.status == BookStatus.FINISHED:
            entry.progress = 0.0
        entry.status = status
        entry.updated_at = datetime.now(UTC)

    async def add_from_library(
        self, viewer: UUID, owner: UUID, book_id: UUID, body: AddFromLibrary
    ) -> tuple[LibraryItem, bool]:
        if viewer == owner:
            raise DomainError(ErrorCode.USER_NOT_FOUND)
        async with self.repository.session.begin():
            # Одинаковый порядок блокировок для встречных добавлений.
            for uid in sorted((viewer, owner)):
                await self.repository.lock_owner(uid)
            source = await self.repository.entry_for_update(owner, book_id)
            if source is None:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            book, original = source
            existing = await self.repository.find_entry(viewer, book.id, original.dedup_key)
            if existing is not None:
                own_book, entry = existing
                self.transition(entry, body.status)
                return await self.item(own_book, entry), False
            published = await self.repository.published(original.dedup_key)
            if published is None or published.id != book.id:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            entry = UserBook(
                user_id=viewer, book_id=book.id, dedup_key=original.dedup_key,
                status=body.status, progress=0.0, updated_at=datetime.now(UTC),
            )
            await self.repository.save(entry)
            return await self.item(book, entry), True

    async def delete_book(self, user_id: UUID, book_id: UUID) -> None:
        async with self.repository.session.begin():
            await self.repository.lock_owner(user_id)
            if not await self.repository.remove_entry(user_id, book_id):
                raise LibraryBookNotFound()
            await self.repository.delete_unreferenced(book_id)
        if self.root is not None:
            await cleanup(self.root, self.repository.removed_covers)
