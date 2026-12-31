import asyncio
from collections.abc import AsyncIterator
from dataclasses import dataclass
from uuid import UUID, uuid4

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.core.config import Settings
from app.db.base import Base
from app.db.session import create_engine
from app.models import Book, BookContent, FriendRequest, Recommendation, User, UserBook


@pytest.fixture(scope="module", autouse=True)
def migrate(settings: Settings) -> None:
    with pytest.MonkeyPatch.context() as env:
        env.setenv("DATABASE_URL", settings.database_url.get_secret_value())
        command.upgrade(Config("alembic.ini"), "head")


@dataclass
class Library:
    sessions: async_sessionmaker[AsyncSession]
    sender: UUID
    receiver: UUID
    book: UUID
    other: UUID


@pytest.fixture
async def library(settings: Settings) -> AsyncIterator[Library]:
    engine = create_engine(settings)
    sessions = async_sessionmaker(engine)
    data = Library(sessions, uuid4(), uuid4(), uuid4(), uuid4())
    users = [data.sender, data.receiver]
    books = [data.book, data.other]
    try:
        async with sessions.begin() as session:
            for uid in users:
                session.add(
                    User(
                        id=uid,
                        username=uid.hex,
                        email=f"{uid}@example.org",
                        password_hash="unused",
                    )
                )
            await session.flush()
            for bid in books:
                session.add(BookContent(id=bid, content_hash=bid.hex * 2,
                                        format_version=1, chapters=[]))
            await session.flush()
            for bid in books:
                session.add(
                    Book(
                        id=bid, content_id=bid,
                        title="Книга",
                        author="",
                        language="ru",
                        chapter_count=1,
                        uploaded_by=data.sender,
                    )
                )
        yield data
    finally:
        async with sessions.begin() as session:
            await session.execute(delete(User).where(User.id.in_(users)))
            await session.execute(delete(Book).where(Book.id.in_(books)))
            await session.execute(delete(BookContent).where(BookContent.id.in_(books)))
        await engine.dispose()


async def rejected(session: AsyncSession, row: Base, code: str) -> None:
    with pytest.raises(IntegrityError) as error:
        async with session.begin_nested():
            session.add(row)
            await session.flush()
    assert error.value.orig.sqlstate == code


async def test_checks_and_foreign_keys(library: Library) -> None:
    async with library.sessions.begin() as session:
        await rejected(
            session,
            Book(id=uuid4(), content_id=library.book, title="А", author="", language="", chapter_count=-1),
            "23514",
        )
        await rejected(
            session,
            Book(id=uuid4(), content_id=uuid4(), title="А", author="", language="", chapter_count=1),
            "23503",
        )
        for status, progress in [
            ("pending", 0),
            ("reading", -0.1),
            ("postponed", 1.1),
            ("finished", 0.99),
        ]:
            await rejected(
                session,
                UserBook(
                    user_id=library.receiver,
                    book_id=library.book,
                    dedup_key="книга\x1f",
                    status=status,
                    progress=progress,
                ),
                "23514",
            )
        await rejected(
            session,
            UserBook(
                user_id=library.receiver,
                book_id=library.book,
                dedup_key="книга\x1f",
                status="reading",
                source_recommendation_id=uuid4(),
            ),
            "23503",
        )
        for receiver, status in [
            (library.sender, "pending"),
            (library.receiver, "invalid"),
        ]:
            await rejected(
                session,
                FriendRequest(
                    sender_id=library.sender, receiver_id=receiver, status=status
                ),
                "23514",
            )
            await rejected(
                session,
                Recommendation(
                    dedup_key=library.book.hex * 2,
                    sender_id=library.sender,
                    receiver_id=receiver,
                    book_id=library.book,
                    status=status,
                ),
                "23514",
            )


async def test_links_and_deletions(library: Library) -> None:
    chapters = [{"id": 1, "title": "Начало", "text": "Первая строка"}]
    async with library.sessions.begin() as session:
        (await session.get(BookContent, library.book)).chapters = chapters
        await session.flush()
        session.add(
            FriendRequest(
                sender_id=library.sender,
                receiver_id=library.receiver,
                status="accepted",
            )
        )
        for status in ("reading", "postponed", "rejected", "pending"):
            recommendation = Recommendation(
                dedup_key=library.book.hex * 2,
                sender_id=library.sender,
                receiver_id=library.receiver,
                book_id=library.book,
                status=status,
            )
            session.add(recommendation)
            await session.flush()
            if status == "reading":
                source_id = recommendation.id
        assert (
            await session.scalar(
                select(BookContent.chapters).where(BookContent.id == library.book)
            )
            == chapters
        )
        with pytest.raises(IntegrityError) as error:
            async with session.begin_nested():
                await session.execute(delete(Book).where(Book.id == library.book))
        assert error.value.orig.sqlstate == "23503"
        entry = UserBook(
            user_id=library.receiver,
            book_id=library.book,
            dedup_key="книга\x1f",
            status="reading",
            source_recommendation_id=source_id,
        )
        session.add(entry)
        await session.flush()
        assert entry.progress == 0
        assert entry.source_recommendation_id == source_id
        entry.status, entry.progress = "finished", 1
        await session.flush()
        await session.execute(delete(User).where(User.id == library.sender))
        await session.refresh(entry)
        assert entry.source_recommendation_id is None
        assert (
            await session.scalar(
                select(FriendRequest.id).where(
                    FriendRequest.sender_id == library.sender
                )
            )
            is None
        )
        assert (
            await session.scalar(
                select(Recommendation.id).where(Recommendation.book_id == library.book)
            )
            is None
        )
        book = await session.get(Book, library.book)
        assert book is not None and book.uploaded_by is None
        with pytest.raises(IntegrityError) as error:
            async with session.begin_nested():
                await session.execute(delete(Book).where(Book.id == library.book))
        assert error.value.orig.sqlstate == "23503"
        await session.execute(delete(User).where(User.id == library.receiver))
        await session.execute(delete(Book).where(Book.id == library.book))
        assert await session.get(BookContent, library.book) is not None


async def test_concurrent_unique_indexes(library: Library) -> None:
    async def race(first: Base, second: Base) -> None:
        barrier = asyncio.Barrier(2)

        async def insert(row: Base) -> str:
            try:
                async with library.sessions.begin() as session:
                    await session.connection()
                    session.add(row)
                    await barrier.wait()
                return "ok"
            except IntegrityError as error:
                return error.orig.sqlstate

        async with asyncio.timeout(10):
            results = await asyncio.gather(insert(first), insert(second))
        assert sorted(results) == ["23505", "ok"]

    await race(
        FriendRequest(
            sender_id=library.sender, receiver_id=library.receiver, status="pending"
        ),
        FriendRequest(
            sender_id=library.receiver, receiver_id=library.sender, status="pending"
        ),
    )
    await race(
        Recommendation(
            dedup_key=library.book.hex * 2,
            sender_id=library.sender,
            receiver_id=library.receiver,
            book_id=library.book,
            status="pending",
        ),
        Recommendation(
            dedup_key=library.book.hex * 2,
            sender_id=library.sender,
            receiver_id=library.receiver,
            book_id=library.book,
            status="pending",
        ),
    )
    await race(
        UserBook(
            user_id=library.sender,
            book_id=library.book,
            dedup_key="а",
            status="reading",
        ),
        UserBook(
            user_id=library.sender,
            book_id=library.book,
            dedup_key="б",
            status="postponed",
        ),
    )
    await race(
        UserBook(
            user_id=library.receiver,
            book_id=library.book,
            dedup_key="книга\x1f",
            status="reading",
        ),
        UserBook(
            user_id=library.receiver,
            book_id=library.other,
            dedup_key="книга\x1f",
            status="reading",
        ),
    )
