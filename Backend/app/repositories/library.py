from uuid import UUID

from sqlalchemy import delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Book, BookContent, Recommendation, User, UserBook


class LibraryRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def lock_owner(self, user_id: UUID) -> None:
        await self.session.scalar(
            select(User.id).where(User.id == user_id).with_for_update(key_share=True)
        )

    async def find_entry(
        self, user_id: UUID, book_id: UUID, dedup_key: str
    ) -> tuple[Book, UserBook] | None:
        query = (
            select(Book, UserBook)
            .join(UserBook, UserBook.book_id == Book.id)
            .where(
                UserBook.user_id == user_id,
                or_(UserBook.book_id == book_id, UserBook.dedup_key == dedup_key),
            )
            .order_by((UserBook.book_id == book_id).desc())
            .with_for_update(of=UserBook)
            .limit(1)
        )
        row = (await self.session.execute(query)).first()
        return (row.Book, row.UserBook) if row else None

    async def has_user(self, uid: UUID) -> bool:
        return await self.session.get(User, uid) is not None

    async def list_entries(
        self, user_id: UUID, status: str, limit: int, offset: int
    ) -> tuple[list[tuple[Book, UserBook]], int]:
        filters = UserBook.user_id == user_id, UserBook.status == status
        total = await self.session.scalar(
            select(func.count()).select_from(UserBook).where(*filters)
        )
        query = (
            select(Book, UserBook)
            .join(UserBook, UserBook.book_id == Book.id)
            .where(*filters)
            .order_by(UserBook.updated_at.desc(), UserBook.id.desc())
            .limit(limit).offset(offset)
        )
        rows = await self.session.execute(query)
        return [(row.Book, row.UserBook) for row in rows], total or 0

    async def latest_by_status(
        self, user_id: UUID, status: str
    ) -> tuple[Book, UserBook] | None:
        query = (
            select(Book, UserBook)
            .join(UserBook, UserBook.book_id == Book.id)
            .where(UserBook.user_id == user_id, UserBook.status == status)
            .order_by(UserBook.updated_at.desc(), UserBook.id.desc())
            .limit(1)
        )
        row = (await self.session.execute(query)).one_or_none()
        return (row.Book, row.UserBook) if row else None

    async def accessible_content(
        self, user_id: UUID, book_id: UUID
    ) -> BookContent | None:
        in_library = (
            select(UserBook.id)
            .where(UserBook.user_id == user_id, UserBook.book_id == book_id)
            .exists()
        )
        recommended = (
            select(Recommendation.id)
            .where(
                Recommendation.receiver_id == user_id,
                Recommendation.book_id == book_id,
                Recommendation.status != "rejected",
            )
            .exists()
        )
        query = select(BookContent).where(
            BookContent.book_id == book_id, or_(in_library, recommended)
        )
        return await self.session.scalar(query)

    async def insert_book(
        self,
        book_id: UUID,
        title: str,
        author: str,
        language: str,
        chapter_count: int,
        uploaded_by: UUID,
    ) -> Book | None:
        statement = (
            insert(Book)
            .values(
                id=book_id,
                title=title,
                author=author,
                language=language,
                chapter_count=chapter_count,
                uploaded_by=uploaded_by,
            )
            .on_conflict_do_nothing(index_elements=[Book.id])
            .returning(Book)
        )
        return await self.session.scalar(statement)

    async def recommended_book(self, user_id: UUID, book_id: UUID) -> Book | None:
        query = (
            select(Book)
            .join(Recommendation, Recommendation.book_id == Book.id)
            .where(
                Book.id == book_id,
                Recommendation.receiver_id == user_id,
                Recommendation.status != "rejected",
            )
            .limit(1)
            .with_for_update(read=True)
        )
        return await self.session.scalar(query)

    async def save(self, entry: UserBook, content: BookContent | None) -> None:
        if content is not None:
            self.session.add(content)
        self.session.add(entry)
        await self.session.flush()

    async def entry_for_update(
        self, user_id: UUID, book_id: UUID
    ) -> tuple[Book, UserBook] | None:
        query = (
            select(Book, UserBook)
            .join(UserBook, UserBook.book_id == Book.id)
            .where(UserBook.user_id == user_id, UserBook.book_id == book_id)
            .with_for_update(of=UserBook)
        )
        row = (await self.session.execute(query)).one_or_none()
        return (row.Book, row.UserBook) if row else None

    async def remove_entry(self, user_id: UUID, book_id: UUID) -> bool:
        statement = (
            delete(UserBook)
            .where(UserBook.user_id == user_id, UserBook.book_id == book_id)
            .returning(UserBook.id)
        )
        return await self.session.scalar(statement) is not None

    async def delete_unreferenced(self, book_id: UUID) -> None:
        # FOR UPDATE ждёт KEY SHARE внешних ключей. Следующий запрос
        # увидит ссылки, зафиксированные за время ожидания.
        await self.session.scalar(
            select(Book.id).where(Book.id == book_id).with_for_update()
        )
        await self.session.execute(
            delete(Book).where(
                Book.id == book_id,
                ~select(UserBook.id).where(UserBook.book_id == book_id).exists(),
                ~select(Recommendation.id).where(Recommendation.book_id == book_id).exists(),
            )
        )
