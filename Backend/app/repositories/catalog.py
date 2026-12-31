from uuid import UUID

from sqlalchemy import case, func, select

from app.models import Book, CatalogBook, FriendRequest, UserBook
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

    async def author_index(self, user: UUID) -> list[tuple[UUID, str, list, bool]]:
        reading = select(UserBook.dedup_key).where(
            UserBook.user_id == user, UserBook.status == "reading"
        )
        query = (
            select(
                Book.id,
                Book.author,
                CatalogBook.authors,
                CatalogBook.dedup_key.in_(reading),
            )
            .join(CatalogBook)
            .where(CatalogBook.is_published)
        )
        return list((await self.session.execute(query)).tuples())

    async def reading_authors(self, user: UUID) -> list[tuple[str, list]]:
        query = (
            select(Book.author, CatalogBook.authors)
            .join(UserBook, UserBook.book_id == Book.id)
            .outerjoin(CatalogBook, CatalogBook.dedup_key == UserBook.dedup_key)
            .where(UserBook.user_id == user, UserBook.status == "reading")
        )
        return list((await self.session.execute(query)).tuples())

    async def favorites(self, ids: list[UUID], current: list[UUID]) -> list[Book]:
        query = (
            select(Book)
            .join(CatalogBook)
            .where(CatalogBook.is_published, Book.id.in_(ids))
            .order_by(Book.id.in_(current), func.lower(Book.title), Book.id)
            .limit(20)
        )
        return list(await self.session.scalars(query))

    async def friends_reading(self, user: UUID) -> list[Book]:
        sender, receiver = FriendRequest.sender_id, FriendRequest.receiver_id
        friends = select(case((sender == user, receiver), else_=sender)).where(
            FriendRequest.status == "accepted", (sender == user) | (receiver == user)
        )
        # Выбираем последнюю запись до проверки доступности публикации.
        latest = (
            select(UserBook.dedup_key, UserBook.updated_at)
            .where(UserBook.user_id.in_(friends), UserBook.status == "reading")
            .distinct(UserBook.user_id)
            .order_by(UserBook.user_id, UserBook.updated_at.desc(), UserBook.id.desc())
            .subquery()
        )
        activity = (
            select(latest.c.dedup_key, func.max(latest.c.updated_at).label("last_read"))
            .group_by(latest.c.dedup_key)
            .subquery()
        )
        query = (
            select(Book)
            .join(CatalogBook)
            .join(activity, activity.c.dedup_key == CatalogBook.dedup_key)
            .where(CatalogBook.is_published)
            .order_by(activity.c.last_read.desc(), Book.id)
            .limit(20)
        )
        return list(await self.session.scalars(query))

    async def publication(self, bid: UUID) -> Book | None:
        return await self.session.scalar(
            select(Book)
            .join(CatalogBook)
            .where(Book.id == bid, CatalogBook.is_published)
            .with_for_update(read=True, of=CatalogBook)
        )
