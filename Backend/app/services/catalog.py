import asyncio
import logging
from datetime import UTC, datetime
from pathlib import Path
from uuid import UUID, uuid4

from app.domain.covers import MAX_BYTES, embedded_cover
from app.domain.dedup import content_hash, make_dedup_key
from app.domain.epub import read_epub
from app.domain.errors import DomainError, ErrorCode
from app.models import Book, BookContent, CatalogBook, UserBook
from app.repositories.catalog import CatalogRepository
from app.repositories.covers import CoverRepository
from app.schemas.catalog import CatalogFeeds, CatalogItem, CatalogQuery, Publication
from app.schemas.common import Page
from app.schemas.library import AddFromLibrary, BookModel, LibraryItem
from app.services.covers import CoverService, cleanup
from app.services.library import LibraryService


class CatalogService:
    def __init__(self, repo: CatalogRepository, media_root: Path) -> None:
        self.media_root = media_root
        self.repo = repo

    async def import_one(self, root: Path, source: Publication) -> str:
        if not source.rights.confirmed:
            return "rights_missing"
        path = (root / source.file).resolve()
        if not path.is_relative_to(root.resolve()) or path.suffix.lower() != ".epub":
            raise ValueError("Invalid file")
        chapters, description = await asyncio.to_thread(read_epub, path)
        model = BookModel.model_validate(
            dict(
                id=uuid4(),
                title=source.title,
                author=", ".join(a.name for a in source.authors),
                language="ru",
                translator=source.translator,
                publication_year=source.publication_year,
                format_version=1,
                description=source.description if source.description is not None else description,
                chapters=chapters,
            )
        )
        digest = content_hash((c.title, c.text) for c in model.chapters)
        key = make_dedup_key(model.title, model.author, digest)
        result, bid = await self._publish(source, model, digest, key)
        if result != "unpublished":
            await self._cover(root, source, path, bid)
        return result

    async def _publish(
        self, source: Publication, model: BookModel, digest: str, key: str
    ) -> tuple[str, UUID]:
        async with self.repo.session.begin():
            existing = await self.repo.lock_edition(key)
            if existing is not None:
                return (
                    "duplicate" if existing.is_published else "unpublished"
                ), existing.book_id
            cid = await self.repo.shared_content(
                BookContent(
                    content_hash=digest,
                    format_version=1,
                    chapters=[c.model_dump() for c in model.chapters],
                )
            )
            book = await self.repo.insert_book(
                Book(
                    id=model.id,
                    title=model.title,
                    author=model.author,
                    language=model.language,
                    description=model.description,
                    translator=model.translator,
                    publication_year=model.publication_year,
                    chapter_count=len(model.chapters),
                    content_id=cid,
                )
            )
            if book is None:
                raise RuntimeError("ID conflict")
            await self.repo.publish(
                CatalogBook(
                    book_id=model.id,
                    source_url=str(source.source_url),
                    rights={**source.rights.model_dump(), "edition": source.edition},
                    authors=[a.model_dump() for a in source.authors],
                    is_published=True,
                    dedup_key=key,
                )
            )
            return "published", model.id

    async def remove(self, bid: UUID) -> None:
        async with self.repo.session.begin():
            await self.repo.remove_publication(bid)
        await cleanup(self.media_root, self.repo.removed_covers)

    async def _cover(
        self, root: Path, source: Publication, path: Path, bid: UUID
    ) -> None:
        service = CoverService(CoverRepository(self.repo.session), self.media_root)

        def provider() -> bytes:
            file = (root / (source.cover_file or "")).resolve()
            if not file.is_relative_to(root.resolve()):
                raise ValueError("Invalid path")
            with file.open("rb") as stream:
                return stream.read(MAX_BYTES + 1)

        for allowed, load in (
            (source.rights.provider_cover and source.cover_file, provider),
            (source.rights.embedded_cover, lambda: embedded_cover(path)),
        ):
            if allowed:
                try:
                    data = await asyncio.to_thread(load)
                    if data:
                        await service.import_catalog(bid, data)
                        return
                except Exception as error:
                    logging.warning(
                        "Обложка %s пропущена (%s)", bid, type(error).__name__
                    )

    async def items(self, user: UUID, books: list[Book]) -> list[CatalogItem]:
        if not books:
            return []
        own = await self.repo.personal(user, [b.catalog.dedup_key for b in books])
        library = LibraryService(self.repo, self.media_root)
        result = []
        for book in books:
            pair = own.get(book.catalog.dedup_key)
            result.append(
                CatalogItem(
                    **(await library.summary(book)).model_dump(),
                    library_item=await library.item(*pair) if pair else None,
                )
            )
        return result

    async def search(self, user: UUID, query: CatalogQuery) -> Page[CatalogItem]:
        text = query.q.lower().replace("ё", "е")
        async with self.repo.session.begin():
            books, total = await self.repo.search(text, query.limit, query.offset)
            return Page[CatalogItem](
                items=await self.items(user, books),
                total=total,
                limit=query.limit,
                offset=query.offset,
            )

    @staticmethod
    def author_groups(author: str, credits: list | None) -> list[set[str]]:
        if not credits:
            return [{author.strip().lower()}] if author.strip() else []
        return [
            {
                name.strip().lower()
                for name in [a["name"], *a.get("aliases", [])]
                if name.strip()
            }
            for a in credits
        ]

    async def feeds(self, user: UUID) -> CatalogFeeds:
        async with self.repo.session.begin():
            names: set[str] = set()
            for author, credits in await self.repo.reading_authors(user):
                names.update(*self.author_groups(author, credits))
            favorites = []
            if names:
                index = await self.repo.author_index(user)
                books = {}
                aliases: dict[str, set[str]] = {}
                current = []
                for bid, author, credits, reading in index:
                    groups = self.author_groups(author, credits)
                    books[bid] = set().union(*groups)
                    for group in groups:
                        for name in group:
                            aliases.setdefault(name, set()).update(group)
                    if reading:
                        current.append(bid)
                pending = names.copy()
                while pending:
                    linked = aliases.get(pending.pop(), set()) - names
                    pending.update(linked)
                    names.update(linked)
                ids = [bid for bid, authors in books.items() if names & authors]
                favorites = await self.repo.favorites(ids, current)
            friends = await self.repo.friends_reading(user)
            return CatalogFeeds(
                favorite_authors=await self.items(user, favorites),
                friends_reading=await self.items(user, friends),
            )

    async def add(
        self, user: UUID, bid: UUID, body: AddFromLibrary
    ) -> tuple[LibraryItem, bool]:
        library = LibraryService(self.repo, self.media_root)
        async with self.repo.session.begin():
            await self.repo.lock_owner(user)
            book = await self.repo.publication(bid)
            if book is None:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            key = book.catalog.dedup_key
            existing = await self.repo.find_entry(user, bid, key)
            if existing:
                own, entry = existing
                if body.status == "reading":
                    library.transition(entry, body.status)
                return await library.item(own, entry), False
            entry = UserBook(
                user_id=user,
                book_id=bid,
                dedup_key=key,
                status=body.status,
                progress=0.0,
                updated_at=datetime.now(UTC),
            )
            await self.repo.save(entry)
            return await library.item(book, entry), True
