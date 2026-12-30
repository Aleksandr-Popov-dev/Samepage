from datetime import UTC, datetime
from uuid import UUID

from app.domain.book_status import BookStatus
from app.domain.dedup import make_dedup_key
from app.domain.errors import DomainError, ErrorCode, LibraryBookNotFound
from app.models import Book, BookContent, UserBook
from app.repositories.library import LibraryRepository
from app.schemas.common import Page
from app.schemas.library import (
    AddFromLibrary,
    LibraryQuery,
    BookContentResponse,
    LibraryItem,
    LibraryUpload,
    ProgressUpdate,
    StatusUpdate,
    UploadResult,
)


class LibraryService:
    def __init__(self, repository: LibraryRepository) -> None:
        self.repository = repository

    async def list_entries(
        self, user_id: UUID, query: LibraryQuery, *, viewer: UUID | None = None
    ) -> Page[LibraryItem]:
        async with self.repository.session.begin():
            if viewer is not None and (
                viewer == user_id or not await self.repository.has_user(user_id)
            ):
                raise DomainError(ErrorCode.USER_NOT_FOUND)
            rows, total = await self.repository.list_entries(
                user_id, query.status, query.limit, query.offset
            )
            return Page[LibraryItem](
                items=[self._item(*row) for row in rows], total=total,
                limit=query.limit, offset=query.offset,
            )

    async def current_book(self, user_id: UUID) -> LibraryItem:
        async with self.repository.session.begin():
            current = await self.repository.latest_by_status(
                user_id, BookStatus.READING
            )
            if current is None:
                raise DomainError(ErrorCode.NO_CURRENT_BOOK)
            return self._item(*current)

    async def book_content(self, user_id: UUID, book_id: UUID) -> BookContentResponse:
        async with self.repository.session.begin():
            content = await self.repository.accessible_content(user_id, book_id)
            if content is None:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            return BookContentResponse.model_validate(content, from_attributes=True)

    async def upload(self, user_id: UUID, body: LibraryUpload) -> UploadResult:
        key = make_dedup_key(body.title, body.author)
        async with self.repository.session.begin():
            # Сериализуем проверку и добавление в пределах одной библиотеки.
            await self.repository.lock_owner(user_id)
            existing = await self.repository.find_entry(user_id, body.id, key)
            if existing:
                return self._result(*existing, duplicate=True)

            book = await self.repository.insert_book(
                body.id,
                body.title,
                body.author,
                body.language,
                len(body.chapters),
                user_id,
            )
            content = None
            if book is None:
                book = await self.repository.recommended_book(user_id, body.id)
                if book is None:
                    raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
                server_key = make_dedup_key(book.title, book.author)
                if server_key != key:
                    key = server_key
                    existing = await self.repository.find_entry(user_id, book.id, key)
                    if existing:
                        return self._result(*existing, duplicate=True)
            else:
                content = BookContent(
                    book_id=book.id,
                    format_version=body.format_version,
                    chapters=[chapter.model_dump() for chapter in body.chapters],
                )

            entry = UserBook(
                user_id=user_id,
                book_id=book.id,
                dedup_key=key,
                status=body.status.value,
                progress=1.0 if body.status == BookStatus.FINISHED else body.progress,
                updated_at=body.updated_at,
            )
            await self.repository.save(entry, content)
            return self._result(book, entry, duplicate=False)

    @classmethod
    def _result(cls, book: Book, entry: UserBook, duplicate: bool) -> UploadResult:
        return UploadResult(**cls._item(book, entry).model_dump(), duplicate=duplicate)

    @staticmethod
    def _item(book: Book, entry: UserBook) -> LibraryItem:
        return LibraryItem(
            book_id=book.id,
            title=book.title,
            author=book.author,
            language=book.language,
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
            return self._item(book, entry)

    async def update_status(
        self, user_id: UUID, book_id: UUID, body: StatusUpdate
    ) -> LibraryItem:
        async with self.repository.session.begin():
            result = await self.repository.entry_for_update(user_id, book_id)
            if result is None:
                raise LibraryBookNotFound()
            book, entry = result
            self._transition(entry, body.status)
            return self._item(book, entry)

    @staticmethod
    def _transition(entry: UserBook, status: str) -> None:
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
                self._transition(entry, body.status)
                return self._item(own_book, entry), False
            entry = UserBook(
                user_id=viewer, book_id=book.id, dedup_key=original.dedup_key,
                status=body.status, progress=0.0, updated_at=datetime.now(UTC),
            )
            await self.repository.save(entry, None)
            return self._item(book, entry), True

    async def delete_book(self, user_id: UUID, book_id: UUID) -> None:
        async with self.repository.session.begin():
            await self.repository.lock_owner(user_id)
            if not await self.repository.remove_entry(user_id, book_id):
                raise LibraryBookNotFound()
            await self.repository.delete_unreferenced(book_id)
