from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Book, BookContent, Recommendation, User
from app.repositories.pagination import page_query


class RecommendationRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def add_content(self, content: BookContent) -> None:
        self.session.add(content)
        await self.session.flush()

    async def insert_pending(
        self, sender: UUID, receiver: UUID, book: UUID
    ) -> Recommendation | None:
        return await self.session.scalar(
            insert(Recommendation)
            .values(sender_id=sender, receiver_id=receiver, book_id=book, status="pending")
            .on_conflict_do_nothing()
            .returning(Recommendation)
        )

    async def incoming(
        self, receiver: UUID, limit: int, offset: int
    ) -> tuple[int, list[tuple[Recommendation, User, Book]]]:
        filters = Recommendation.receiver_id == receiver, Recommendation.status == "pending"
        total = await self.session.scalar(
            select(func.count()).select_from(Recommendation).where(*filters)
        )
        query = page_query(
            select(Recommendation, User, Book)
            .join(User, User.id == Recommendation.sender_id)
            .join(Book, Book.id == Recommendation.book_id)
            .where(*filters),
            Recommendation.created_at.desc(), Recommendation.id,
            limit=limit, offset=offset,
        )
        rows = await self.session.execute(query)
        return total or 0, [(r, u, b) for r, u, b in rows]

    async def received(
        self, receiver: UUID, recommendation: UUID
    ) -> tuple[Recommendation, User, Book] | None:
        query = (
            select(Recommendation, User, Book)
            .join(User, User.id == Recommendation.sender_id)
            .join(Book, Book.id == Recommendation.book_id)
            .where(Recommendation.id == recommendation, Recommendation.receiver_id == receiver)
            .with_for_update(of=Recommendation)
        )
        row = (await self.session.execute(query)).one_or_none()
        return (row.Recommendation, row.User, row.Book) if row else None
