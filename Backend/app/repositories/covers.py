from uuid import UUID

from sqlalchemy import Exists, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Book, BookCover, CatalogBook, Recommendation, UserBook


class CoverRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def lock_book(self, bid: UUID) -> Book | None:
        # A fresh query after waiting also sees a concurrently installed cover.
        await self.session.scalar(
            select(Book.id).where(Book.id == bid).with_for_update()
        )
        return await self.session.get(Book, bid, populate_existing=True)

    async def owns(self, uid: UUID, bid: UUID) -> bool:
        return bool(await self.session.scalar(select(self.owned(uid, bid))))

    @staticmethod
    def owned(uid: UUID, bid: UUID) -> Exists:
        return (
            select(UserBook.id)
            .where(UserBook.user_id == uid, UserBook.book_id == bid)
            .exists()
        )

    async def sent(self, uid: UUID, bid: UUID) -> bool:
        return bool(
            await self.session.scalar(
                select(
                    select(Recommendation.id)
                    .where(
                        Recommendation.sender_id == uid, Recommendation.book_id == bid
                    )
                    .exists()
                )
            )
        )

    async def accessible(self, uid: UUID, bid: UUID) -> BookCover | None:
        published = (
            select(CatalogBook.book_id)
            .where(CatalogBook.book_id == bid, CatalogBook.is_published)
            .exists()
        )
        return await self.session.scalar(
            select(BookCover).where(
                BookCover.book_id == bid, published | self.owned(uid, bid)
            )
        )

    async def add(self, cover: BookCover) -> None:
        self.session.add(cover)
        await self.session.flush()
