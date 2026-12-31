from uuid import UUID

from sqlalchemy import case, func, select

from app.models import Book, CatalogBook, UserBook
from app.repositories.library import LibraryRepository


class CatalogRepository(LibraryRepository):
    async def lock_edition(self, key: str) -> CatalogBook | None:
        await self.session.execute(
            select(func.pg_advisory_xact_lock(int(key[:15], 16)))
        )
        return await self.session.scalar(
            select(CatalogBook).where(CatalogBook.dedup_key == key).with_for_update()
        )

    async def publish(self, publication: CatalogBook) -> None:
        self.session.add(publication)
        await self.session.flush()

    async def search(
        self, text: str, limit: int, offset: int
    ) -> tuple[list[Book], int]:
        title = func.replace(func.lower(func.btrim(Book.title)), "ё", "е")
        author = func.replace(func.lower(func.btrim(Book.author)), "ё", "е")
        rank = case(
            ((title == text) | (author == text), 0),
            ((func.strpos(title, text) == 1) | (func.strpos(author, text) == 1), 1),
            else_=2,
        )
        query = (
            select(Book)
            .join(CatalogBook)
            .where(
                CatalogBook.is_published,
                (func.strpos(title, text) > 0) | (func.strpos(author, text) > 0),
            )
        )
        total = await self.session.scalar(
            select(func.count()).select_from(query.subquery())
        )
        page = query.order_by(rank, title, author, Book.id).limit(limit).offset(offset)
        return list(await self.session.scalars(page)), total or 0

    async def personal(
        self, user: UUID, keys: list[str]
    ) -> dict[str, tuple[Book, UserBook]]:
        rows = await self.session.execute(
            select(Book, UserBook)
            .join(UserBook)
            .where(UserBook.user_id == user, UserBook.dedup_key.in_(keys))
        )
        return {entry.dedup_key: (book, entry) for book, entry in rows}
