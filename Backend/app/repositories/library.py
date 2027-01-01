from uuid import UUID

from sqlalchemy import delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import (
    Book,
    BookContent,
    BookCover,
    CatalogBook,
    Recommendation,
    User,
    UserBook,
)


class LibraryRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session
        self.removed_covers: list[BookCover] = []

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
        return await self.session.scalar(
            select(BookContent)
            .join(Book, Book.content_id == BookContent.id)
            .join(UserBook, UserBook.book_id == Book.id)
            .where(UserBook.user_id == user_id, Book.id == book_id)
        )

    async def own_ids(self, user_id: UUID, keys: list[str]) -> dict[str, UUID]:
        rows = await self.session.execute(
            select(UserBook.dedup_key, UserBook.book_id)
            .where(UserBook.user_id == user_id, UserBook.dedup_key.in_(keys))
        )
        return dict(rows.tuples().all())

    async def published(self, key: str) -> Book | None:
        return await self.session.scalar(
            select(Book).join(CatalogBook)
            .where(CatalogBook.dedup_key == key, CatalogBook.is_published)
            .with_for_update(read=True, of=CatalogBook)
        )

    async def occupied(self, book_id: UUID) -> bool:
        return await self.session.get(Book, book_id) is not None

    async def shared_content(self, content: BookContent) -> UUID:
        # A concurrent cleanup can delete the winner before the locking read.
        while True:
            cid = await self.session.scalar(
                insert(BookContent).values(
                    content_hash=content.content_hash, chapters=content.chapters,
                    format_version=content.format_version,
                ).on_conflict_do_nothing().returning(BookContent.id)
            )
            if cid is not None:
                return cid
            cid = await self.session.scalar(
                select(BookContent.id)
                .where(BookContent.content_hash == content.content_hash)
                .with_for_update(read=True, key_share=True)
            )
            if cid is not None:
                return cid

    async def insert_book(self, book: Book) -> Book | None:
        bid = await self.session.scalar(
            insert(Book).values(
                id=book.id, content_id=book.content_id, title=book.title,
                author=book.author, language=book.language, translator=book.translator,
                publication_year=book.publication_year, chapter_count=book.chapter_count,
                description=book.description, uploaded_by=book.uploaded_by,
            ).on_conflict_do_nothing().returning(Book.id)
        )

        return book if bid else None

    async def save(self, entry: UserBook) -> None:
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
        cover = await self.session.get(BookCover, book_id)
        cid = await self.session.scalar(
            delete(Book).where(
                ~select(CatalogBook.book_id).where(CatalogBook.book_id == book_id).exists(),
                Book.id == book_id,
                ~select(UserBook.id).where(UserBook.book_id == book_id).exists(),
                ~select(Recommendation.id).where(Recommendation.book_id == book_id).exists(),
            ).returning(Book.content_id)
        )
        if cid is not None:
            if cover is not None:
                self.removed_covers.append(cover)
            await self.session.scalar(
                select(BookContent.id).where(BookContent.id == cid).with_for_update()
            )
            await self.session.execute(
                delete(BookContent).where(
                    BookContent.id == cid,
                    ~select(Book.id).where(Book.content_id == cid).exists(),
                )
            )

    async def remove_publication(self, book_id: UUID) -> None:
        await self.session.execute(delete(CatalogBook).where(CatalogBook.book_id == book_id))
        await self.delete_unreferenced(book_id)
