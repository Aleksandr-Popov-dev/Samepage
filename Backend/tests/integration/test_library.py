import asyncio
import json
from collections.abc import AsyncIterator
from datetime import UTC, datetime
from unittest.mock import patch
from uuid import UUID, uuid4

import pytest
from alembic import command
from alembic.config import Config
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, select

from app.core.config import Settings
from app.core.security import create_access_token
from app.main import create_app
from app.models import Book, BookContent, Recommendation, User, UserBook
from app.repositories.library import LibraryRepository

URL = "/api/v1/me/library"


def payload() -> dict[str, object]:
    return {
        "id": str(uuid4()),
        "title": "Война и мир",
        "author": "Толстой",
        "language": "ru",
        "format_version": 1,
        "chapters": [{"id": 1, "title": "Начало", "text": "Текст главы"}],
    }


@pytest.fixture(scope="module", autouse=True)
def migrate(settings: Settings) -> None:
    with pytest.MonkeyPatch.context() as env:
        env.setenv("DATABASE_URL", settings.database_url.get_secret_value())
        command.upgrade(Config("alembic.ini"), "head")


@pytest.fixture
async def app(settings: Settings) -> AsyncIterator[FastAPI]:
    application = create_app(settings)
    async with application.router.lifespan_context(application):
        yield application


@pytest.fixture
async def users(app: FastAPI) -> AsyncIterator[tuple[UUID, UUID]]:
    ids = uuid4(), uuid4()
    async with app.state.session_factory.begin() as session:
        for uid in ids:
            session.add(
                User(
                    id=uid,
                    username=uid.hex,
                    email=f"{uid}@example.org",
                    password_hash="unused",
                )
            )
    yield ids
    async with app.state.session_factory.begin() as session:
        await session.execute(delete(UserBook).where(UserBook.user_id.in_(ids)))
        await session.execute(
            delete(Recommendation).where(Recommendation.sender_id.in_(ids))
        )
        await session.execute(delete(Book).where(Book.uploaded_by.in_(ids)))
        await session.execute(delete(User).where(User.id.in_(ids)))


def headers(app: FastAPI, uid: UUID) -> dict[str, str]:
    token = create_access_token(
        uid, datetime.now(UTC), 120, app.state.settings.jwt_secret.get_secret_value()
    )
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
async def client(app: FastAPI, users: tuple[UUID, UUID]) -> AsyncIterator[AsyncClient]:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
        headers=headers(app, users[0]),
    ) as api:
        yield api


async def test_add_and_repeat(
    app: FastAPI, client: AsyncClient, users: tuple[UUID, UUID]
) -> None:
    body = payload()
    response = await client.post(
        URL,
        json={
            **body,
            "status": "postponed",
            "progress": 0.4,
            "updated_at": "2026-01-02T03:00:00+03:00",
        },
    )
    assert response.status_code == 201
    result = response.json()
    assert result == {
        "book_id": body["id"],
        "title": body["title"],
        "author": body["author"],
        "language": "ru",
        "duplicate": False,
        "status": "postponed",
        "progress": 0.4,
        "updated_at": "2026-01-02T00:00:00Z",
    }
    for changed in [
        {"title": "Подмена"},
        {"id": str(uuid4()), "title": " ВОЙНА И МИР ", "author": " толстой "},
    ]:
        repeat = await client.post(
            URL, json={**body, **changed, "chapters": [], "status": "finished"}
        )
        assert repeat.status_code == 200 and repeat.json() == {
            **result,
            "duplicate": True,
        }
    async with app.state.session_factory() as session:
        book = (
            await session.scalars(select(Book).where(Book.uploaded_by == users[0]))
        ).one()
        assert book.chapter_count == 1
        content = await session.get(BookContent, book.id)
        assert content.format_version == 1 and content.chapters == body["chapters"]


@pytest.mark.parametrize(
    "status", [None, "rejected", "pending", "reading", "postponed"]
)
async def test_uuid_access(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, status: str | None
) -> None:
    body = payload()
    first = await client.post(URL, json=body)
    assert first.status_code == 201
    assert first.json()["progress"] == 0 and first.json()["status"] == "reading"
    book_id = UUID(str(body["id"]))
    if status:
        async with app.state.session_factory.begin() as session:
            session.add(
                Recommendation(
                    sender_id=users[0],
                    receiver_id=users[1],
                    book_id=book_id,
                    status=status,
                )
            )
    result = await client.post(
        URL,
        headers=headers(app, users[1]),
        json={**body, "title": "Другая", "chapters": [], "status": "finished"},
    )
    if status in (None, "rejected"):
        assert result.status_code == 409
        assert result.json()["error"] == {
            "code": "book_id_conflict",
            "message": "Книга с таким идентификатором уже существует",
        }
        return
    assert result.status_code == 201
    assert result.json()["title"] == body["title"] and result.json()["progress"] == 1
    async with app.state.session_factory() as session:
        assert (await session.get(BookContent, book_id)).chapters == body["chapters"]
        entry = (
            await session.scalars(select(UserBook).where(UserBook.user_id == users[1]))
        ).one()
        assert entry.book_id == book_id and entry.dedup_key == "война и мир\x1fтолстой"


@pytest.mark.parametrize("same_id", [True, False])
async def test_parallel_duplicates(
    app: FastAPI, client: AsyncClient, users: tuple[UUID, UUID], same_id: bool
) -> None:
    first = payload()
    second = first if same_id else payload()
    results = await asyncio.gather(
        client.post(URL, json=first), client.post(URL, json=second)
    )
    assert sorted(r.status_code for r in results) == [200, 201]
    assert len({r.json()["book_id"] for r in results}) == 1
    assert {r.json()["duplicate"] for r in results} == {True, False}
    async with app.state.session_factory() as session:
        assert (
            len(
                (
                    await session.scalars(
                        select(Book.id).where(Book.uploaded_by == users[0])
                    )
                ).all()
            )
            == 1
        )


async def test_rollback(
    app: FastAPI, client: AsyncClient, caplog: pytest.LogCaptureFixture
) -> None:
    body = payload()
    save = LibraryRepository.save

    async def fail(
        repo: LibraryRepository, entry: UserBook, content: BookContent | None
    ) -> None:
        await save(repo, entry, content)
        raise RuntimeError("Текст главы")

    with patch.object(LibraryRepository, "save", fail):
        result = await client.post(URL, json=body)
    assert result.status_code == 500
    assert "Текст главы" not in caplog.text
    async with app.state.session_factory() as session:
        book_id = UUID(str(body["id"]))
        assert await session.get(Book, book_id) is None
        assert await session.get(BookContent, book_id) is None
        assert (
            await session.scalar(select(UserBook.id).where(UserBook.book_id == book_id))
            is None
        )
    assert (await client.post(URL, json=body)).status_code == 201


async def test_validation(client: AsyncClient) -> None:
    body = payload()
    for changes in [
        {"title": ""},
        {"author": "a" * 301},
        {"language": "a" * 17},
        {"format_version": 0},
        {"progress": 1.1},
        {"progress": -1},
        {"status": "pending"},
        {"updated_at": "2026-01-01T10:00:00"},
        {"extra": 1},
        {"chapters": [{"id": 1, "title": "", "text": "", "extra": 0}]},
    ]:
        response = await client.post(URL, json={**body, **changes})
        assert (
            response.status_code == 422
            and response.json()["error"]["code"] == "validation_error"
        )
    client.headers.pop("authorization")
    assert (await client.post(URL, json=body)).status_code == 401


async def test_size_before_json(app: FastAPI, client: AsyncClient) -> None:
    limit = app.state.settings.max_book_size_bytes
    data = json.dumps(payload()).encode().ljust(limit)
    json_headers = {"Content-Type": "application/json"}
    response = await client.post(URL, content=data, headers=json_headers)
    assert response.status_code == 201

    async def chunks() -> AsyncIterator[bytes]:
        yield b"?"
        yield data
        pytest.fail("Чтение продолжилось после превышения лимита")

    for content in [b"?" + data, chunks()]:
        response = await client.post(URL, content=content, headers=json_headers)
        assert response.status_code == 413
        assert response.json()["error"] == {
            "code": "book_too_large",
            "message": "Книга слишком большая",
        }


async def test_parallel_uuid_across_users(
    app: FastAPI, client: AsyncClient, users: tuple[UUID, UUID]
) -> None:
    body = payload()
    responses = await asyncio.gather(
        *(client.post(URL, json=body, headers=headers(app, uid)) for uid in users)
    )
    assert sorted(response.status_code for response in responses) == [201, 409]
    winner = next(
        i for i, response in enumerate(responses) if response.status_code == 201
    )
    loser = users[1 - winner]
    separate = await client.post(URL, json=payload(), headers=headers(app, loser))
    assert separate.status_code == 201 and separate.json()["book_id"] != body["id"]
