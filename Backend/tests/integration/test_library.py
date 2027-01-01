import asyncio
import json
from collections.abc import AsyncIterator
from datetime import UTC, datetime
from io import BytesIO
from pathlib import Path
from unittest.mock import patch
from uuid import UUID, uuid4
from zipfile import ZipFile

import pytest
from alembic import command
from alembic.config import Config
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from PIL import Image
from sqlalchemy import delete, select

from app.catalog import run
from app.core.config import Settings
from app.core.security import create_access_token
from app.domain.dedup import content_hash
from app.main import create_app
from app.models import (
    Book,
    BookContent,
    BookCover,
    CatalogBook,
    FriendRequest,
    Recommendation,
    User,
    UserBook,
)
from app.repositories.catalog import CatalogRepository
from app.repositories.library import LibraryRepository
from app.services.catalog import CatalogService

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
        await session.execute(delete(CatalogBook).where(CatalogBook.book_id.in_(
            select(Book.id).where(Book.uploaded_by.in_(ids))
        )))
        await session.execute(delete(Book).where(Book.uploaded_by.in_(ids)))
        await session.execute(delete(BookContent).where(
            ~select(Book.id).where(Book.content_id == BookContent.id).exists()
        ))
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
    assert result["created_at"]
    assert result == {
        "created_at": result["created_at"], "translator": None, "publication_year": None, "description": None,
        "is_published": False, "cover": None, "source_url": None, "attribution": None,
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
        {},
        {"id": str(uuid4()), "title": " ВОЙНА И МИР ", "author": " толстой "},
    ]:
        repeat = await client.post(
            URL, json={**body, **changed, "status": "finished"}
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
        content = await session.get(BookContent, book.content_id)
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
                    dedup_key="a" * 64,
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
    assert result.status_code == 409
    assert result.json()["error"]["code"] == "book_id_conflict"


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
        repo: LibraryRepository, entry: UserBook
    ) -> None:
        await save(repo, entry)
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


async def test_current_only_own_latest_reading(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    current = f"{URL}/current"
    for status in ("postponed", "finished"):
        response = await client.post(
            URL,
            json={
                **payload(),
                "title": status,
                "status": status,
                "updated_at": "2026-03-01T00:00:00Z",
            },
        )
        assert response.status_code == 201
    other = await client.post(
        URL,
        headers=headers(app, users[1]),
        json={**payload(), "updated_at": "2026-04-01T00:00:00Z"},
    )
    assert other.status_code == 201
    empty = await client.get(current)
    assert empty.status_code == 404
    assert empty.json() == {
        "error": {
            "code": "no_current_book",
            "message": "Нет книги, которую вы сейчас читаете",
        }
    }

    latest = await client.post(
        URL,
        json={**payload(), "progress": 0.37, "updated_at": "2026-02-01T03:00:00+03:00"},
    )
    assert latest.status_code == 201
    older = await client.post(
        URL, json={**payload(), "title": "Старая", "updated_at": "2026-01-01T00:00:00Z"}
    )
    assert older.status_code == 201
    result = await client.get(current)
    assert result.status_code == 200
    expected = latest.json()
    del expected["duplicate"]
    assert result.json() == expected
    assert result.json()["updated_at"] == "2026-02-01T00:00:00Z"


async def test_current_tie_uses_library_id(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    for title in ("А", "Б"):
        response = await client.post(
            URL,
            json={**payload(), "title": title, "updated_at": "2026-01-01T00:00:00Z"},
        )
        assert response.status_code == 201
    async with app.state.session_factory() as session:
        entries = (
            await session.scalars(select(UserBook).where(UserBook.user_id == users[0]))
        ).all()
        expected = max(entries, key=lambda entry: entry.id).book_id
    result = await client.get(f"{URL}/current")
    assert result.json()["book_id"] == str(expected)


@pytest.mark.parametrize("status", ["reading", "finished", "postponed"])
async def test_content_for_personal_entry(
    client: AsyncClient, status: str, caplog: pytest.LogCaptureFixture
) -> None:
    chapters = [
        {"id": 8, "title": "Первая", "text": "Текст первой главы"},
        {"id": 3, "title": "Следующая", "text": "Строка\nВторая строка"},
    ]
    body = {**payload(), "status": status, "format_version": 2, "chapters": chapters}
    assert (await client.post(URL, json=body)).status_code == 201
    result = await client.get(f"/api/v1/books/{body['id']}/content")
    assert result.status_code == 200
    assert result.json() == {
        "book_id": body["id"],
        "format_version": 2,
        "chapters": [dict(c, id=i) for i, c in enumerate(chapters, 1)],
    }
    assert "Текст первой главы" not in caplog.text


@pytest.mark.parametrize("status", ["pending", "reading", "postponed", "rejected"])
async def test_content_recommendation_access(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, status: str
) -> None:
    body = payload()
    assert (await client.post(URL, json=body)).status_code == 201
    path = f"/api/v1/books/{body['id']}/content"
    recipient = headers(app, users[1])
    missing = await client.get(f"/api/v1/books/{uuid4()}/content", headers=recipient)
    foreign = await client.get(path, headers=recipient)
    assert missing.status_code == foreign.status_code == 404
    assert (
        missing.json()
        == foreign.json()
        == {"error": {"code": "book_not_found", "message": "Книга не найдена"}}
    )
    async with app.state.session_factory.begin() as session:
        session.add(
            Recommendation(
                dedup_key="a" * 64,
                sender_id=users[0],
                receiver_id=users[1],
                book_id=UUID(str(body["id"])),
                status=status,
            )
        )
    result = await client.get(path, headers=recipient)
    assert result.status_code == 404 and result.json() == missing.json()
    assert (await client.get(path)).status_code == 200
    assert (await client.get(f"{URL}/current", headers=recipient)).status_code == 404


async def test_sender_without_library_entry_has_no_access(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    body = payload()
    assert (await client.post(URL, json=body)).status_code == 201
    book_id = UUID(str(body["id"]))
    async with app.state.session_factory.begin() as session:
        session.add(
            Recommendation(
                dedup_key="a" * 64,
                sender_id=users[0],
                receiver_id=users[1],
                book_id=book_id,
                status="pending",
            )
        )
        await session.execute(delete(UserBook).where(UserBook.book_id == book_id))
    response = await client.get(f"/api/v1/books/{book_id}/content")
    assert (
        response.status_code == 404
        and response.json()["error"]["code"] == "book_not_found"
    )


async def test_read_requires_session_and_uuid(client: AsyncClient) -> None:
    invalid = await client.get("/api/v1/books/invalid/content")
    assert invalid.status_code == 422
    client.headers.pop("authorization")
    for path in (f"{URL}/current", f"/api/v1/books/{uuid4()}/content"):
        response = await client.get(path)
        assert response.status_code == 401
        assert response.headers["WWW-Authenticate"] == "Bearer"


async def test_progress_last_write_and_access(
    app: FastAPI, client: AsyncClient, users: tuple[UUID, UUID]
) -> None:
    item = (await client.post(URL, json=payload())).json()
    book_id = item["book_id"]
    path = f"{URL}/{book_id}/progress"
    body = {"status": "reading", "progress": 0, "updated_at": "2026-01-02T10:00:00Z"}
    for fraction in (0, 1, 0.37):
        response = await client.put(path, json={**body, "progress": fraction})
        assert response.status_code == 200
        assert response.json()["progress"] == fraction
    finished = await client.put(path, json={**body, "status": "finished"})
    assert finished.json()["progress"] == 1
    assert (await client.get(f"{URL}/current")).status_code == 404

    body.update(progress=0.21, updated_at="2025-01-01T13:00:00+03:00")
    response = await client.put(path, json=body)
    item.pop("duplicate")
    assert response.json() == {**item, **body, "updated_at": "2025-01-01T10:00:00Z"}
    foreign = await client.put(
        path, json={**body, "progress": 1}, headers=headers(app, users[1])
    )
    assert foreign.status_code == 404
    assert foreign.json()["error"] == {
        "code": "book_not_found",
        "message": "Книга не найдена в вашей библиотеке",
    }
    assert (await client.get(f"{URL}/current")).json() == response.json()
    async with app.state.session_factory.begin() as session:
        await session.execute(delete(UserBook).where(UserBook.book_id == UUID(book_id)))
    removed = await client.put(path, json=body)
    assert removed.status_code == 404 and removed.json() == foreign.json()


async def test_progress_validation(client: AsyncClient) -> None:
    path = f"{URL}/{uuid4()}/progress"
    body = {"status": "reading", "progress": 0, "updated_at": "2026-01-02T10:00:00Z"}
    invalid = [{k: v for k, v in body.items() if k != key} for key in body]
    invalid.extend({**body, "progress": p} for p in (-0.01, 1.01, True, "0.5"))
    invalid.extend([
        {**body, "status": "postponed"},
        {**body, "extra": 0},
        {**body, "updated_at": "2026-01-02T10:00:00"},
    ])
    for request in invalid:
        assert (await client.put(path, json=request)).status_code == 422
    client.headers.clear()
    assert (await client.put(path, json=body)).status_code == 401


async def test_list_by_status(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    for params in [{}, {"status": "other"}, {"status": "reading", "limit": 101}]:
        assert (await client.get(URL, params=params)).status_code == 422
    for i, status in enumerate(["reading", "finished", "postponed", "reading"]):
        body = dict(payload(), title=str(i), status=status,
                    updated_at=f"2026-01-0{i + 1}T00:00:00Z")
        assert (await client.post(URL, json=body)).status_code == 201
    await client.post(URL, json=payload(), headers=headers(app, users[1]))
    for status, titles in [
        ("reading", ["3", "0"]), ("finished", ["1"]), ("postponed", ["2"])
    ]:
        for index in range(len(titles) + 1):
            params = {"status": status, "limit": 1, "offset": index}
            page = (await client.get(URL, params=params)).json()
            assert page["total"] == len(titles)
            assert page["limit"] == 1 and page["offset"] == index
            assert [b["title"] for b in page["items"]] == titles[index:index + 1]
            for item in page["items"]:
                assert set(item) == {
                    "book_id", "title", "author", "language",
                    "status", "progress", "updated_at",
                    "created_at", "translator", "description", "publication_year", "is_published",
                    "cover", "source_url", "attribution",
                }
                assert item["status"] == status


async def test_status_endpoint(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    response = await client.post(URL, json=dict(payload(), progress=0.4))
    path = f"{URL}/{response.json()['book_id']}"
    for bad in [{}, {"status": "reading"}, {"status": "finished", "progress": 0}]:
        assert (await client.patch(path, json=bad)).status_code == 422
    other = await client.patch(
        path, json={"status": "finished"}, headers=headers(app, users[1])
    )
    assert other.status_code == 404 and other.json()["error"]["code"] == "book_not_found"
    previous = response.json()["updated_at"]
    for status, progress in [
        ("postponed", 0.4), ("postponed", 0.4), ("finished", 1),
        ("finished", 1), ("postponed", 0),
    ]:
        result = (await client.patch(path, json={"status": status})).json()
        assert result["status"] == status and result["progress"] == progress
        assert datetime.fromisoformat(result["updated_at"]) > datetime.fromisoformat(previous)
        previous = result["updated_at"]
    reading = await client.put(
        path + "/progress",
        json={"status": "reading", "progress": 0, "updated_at": previous},
    )
    assert reading.json()["status"] == "reading" and reading.json()["progress"] == 0


@pytest.mark.parametrize("status", [None, "pending", "reading", "postponed", "rejected"])
async def test_delete_and_recommendations(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, status: str | None
) -> None:
    book = UUID((await client.post(URL, json=payload())).json()["book_id"])
    async with app.state.session_factory() as session:
        cid = (await session.get(Book, book)).content_id
    path = f"{URL}/{book}"
    assert (await client.delete(path, headers=headers(app, users[1]))).status_code == 404
    if status:
        async with app.state.session_factory.begin() as session:
            session.add(Recommendation(
                dedup_key="a" * 64,
                sender_id=users[0], receiver_id=users[1], book_id=book, status=status,
                responded_at=None if status == "pending" else datetime.now(UTC),
            ))
    response = await client.delete(path)
    assert response.status_code == 204 and response.content == b""
    repeat = await client.delete(path)
    assert repeat.status_code == 404 and repeat.json()["error"]["code"] == "book_not_found"
    async with app.state.session_factory() as session:
        assert (await session.get(Book, book) is not None) == bool(status)
        assert (await session.get(BookContent, cid) is not None) == bool(status)
        assert await session.scalar(select(UserBook).where(UserBook.book_id == book)) is None


async def test_delete_while_another_owner_adds(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    book = UUID((await client.post(URL, json=payload())).json()["book_id"])
    async with app.state.session_factory() as session:
        cid = (await session.get(Book, book)).content_id
    started = asyncio.Event()
    cleanup = LibraryRepository.delete_unreferenced

    async def concurrent(repo: LibraryRepository, book_id: UUID) -> None:
        started.set()
        await cleanup(repo, book_id)

    with patch.object(LibraryRepository, "delete_unreferenced", concurrent):
        async with app.state.session_factory.begin() as session:
            session.add(UserBook(
                user_id=users[1], book_id=book, dedup_key="test", status="postponed"
            ))
            await session.flush()
            deletion = asyncio.create_task(client.delete(f"{URL}/{book}"))
            await asyncio.wait_for(started.wait(), timeout=5)
        assert (await asyncio.wait_for(deletion, timeout=5)).status_code == 204
    async with app.state.session_factory() as session:
        assert await session.get(BookContent, cid) is not None
        assert await session.scalar(
            select(UserBook.user_id).where(UserBook.book_id == book)
        ) == users[1]
    result = await client.delete(f"{URL}/{book}", headers=headers(app, users[1]))
    assert result.status_code == 204
    async with app.state.session_factory() as session:
        assert await session.get(BookContent, cid) is None


async def test_public_profile_and_shelves(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    other = headers(app, b)
    path = f"/api/v1/users/{b}"
    for uid in (a, uuid4()):
        for suffix in ("", "/library?status=reading"):
            response = await client.get(f"/api/v1/users/{uid}{suffix}")
            assert response.status_code == 404
            assert response.json()["error"]["code"] == "user_not_found"
    assert (await client.get(path + "/library")).status_code == 422
    for status in ("finished", "postponed", "reading", "reading"):
        body = {**payload(), "title": uuid4().hex, "description": "Личная", "status": status, "progress": 0.32,
                "updated_at": "2026-01-01T00:00:00Z"}
        assert (await client.post(URL, headers=other, json=body)).status_code == 201
        page = (await client.get(path + "/library", params={"status": status})).json()
        item = page["items"][0]
        assert item["progress"] == (1 if status == "finished" else 0.32)
        assert item["description"] is None
        assert "chapters" not in item and item["status"] == status
    assert page["total"] == 2
    before = (await client.get(path)).json()
    assert before["relationship"] == "none" and before["current_book"] is None
    assert "email" not in before["user"]
    requests = "/api/v1/friends/requests"
    row = (await client.post(requests, json={"username": b.hex})).json()
    assert (await client.get(path)).json()["relationship"] == "outgoing"
    await client.post(f"{requests}/{row['id']}/accept", headers=other)
    after = (await client.get(path)).json()
    assert after["relationship"] == "friend"
    assert after["current_book"]["book_id"] == item["book_id"]
    assert after["current_book"]["progress"] == item["progress"]
    assert (await client.get(f"/api/v1/books/{item['book_id']}/content")).status_code == 404


async def test_take_shared_book(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    other = headers(app, b)
    body = {**payload(), "progress": 0.76}
    original = (await client.post(URL, json=body, headers=other)).json()
    path = f"/api/v1/users/{b}/library/{body['id']}"
    content = f"/api/v1/books/{body['id']}/content"
    read = {"status": "reading"}
    for uid in (a, uuid4()):
        result = await client.post(f"/api/v1/users/{uid}/library/{body['id']}", json=read)
        assert result.status_code == 404
    assert (await client.post(path, json={"status": "finished"})).status_code == 422
    assert (await client.get(content)).status_code == 404
    assert (await client.post(path, json=read)).status_code == 404
    async with app.state.session_factory.begin() as session:
        entry = await session.scalar(select(UserBook).where(UserBook.user_id == b))
        session.add(CatalogBook(
            book_id=entry.book_id, is_published=True, dedup_key=entry.dedup_key,
            source_url="https://example.org", rights={"attribution": "Автор"}, authors=[],
        ))
    results = await asyncio.gather(client.post(path, json=read), client.post(path, json=read))
    assert sorted(r.status_code for r in results) == [200, 201]
    for response in results:
        assert response.json()["progress"] == 0
        assert response.json()["book_id"] == body["id"]
    saved = (await client.get(URL + "/current", headers=other)).json()
    assert saved["progress"] == 0.76 and saved["updated_at"] == original["updated_at"]
    assert (await client.delete(f"{URL}/{body['id']}", headers=other)).status_code == 204
    assert (await client.post(path, json=read)).status_code == 404
    assert (await client.get(content)).json()["chapters"] == body["chapters"]


async def test_take_duplicate_preserves_personal_id(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    own, other = payload(), payload()
    await client.post(URL, json={**own, "progress": 0.45})
    await client.post(URL, headers=headers(app, users[1]), json={**other, "progress": 0.78})
    path = f"/api/v1/users/{users[1]}/library/{other['id']}"
    for status in ("postponed", "reading"):
        result = await client.post(path, json={"status": status})
        assert result.status_code == 200 and result.json()["status"] == status
        assert result.json()["book_id"] == own["id"] and result.json()["progress"] == 0.45
    await client.patch(f"{URL}/{own['id']}", json={"status": "finished"})
    assert (await client.post(path, json={"status": "reading"})).json()["progress"] == 0
    assert (await client.get(f"/api/v1/books/{other['id']}/content")).status_code == 404


RECS = "/api/v1/recommendations"


async def befriend(app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient) -> None:
    path = "/api/v1/friends/requests"
    request = (await client.post(path, json={"username": users[1].hex})).json()
    response = await client.post(f"{path}/{request['id']}/accept", headers=headers(app, users[1]))
    assert response.status_code == 200


async def test_recommendations(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    b = users[1]
    receiver = headers(app, b)
    book = payload()
    body = {"receiver_id": str(b), "book_id": book["id"]}
    for invalid in [{"receiver_id": str(b)}, {**body, "book": book}, {**body, "book_id": "bad"}]:
        assert (await client.post(RECS, json=invalid)).status_code == 422
    assert (await client.post(RECS, content=b"x" * (20971520 + 1))).status_code == 413
    result = await client.post(RECS, json=body)
    assert result.status_code == 403 and result.json()["error"]["code"] == "not_friends"
    await befriend(app, users, client)
    assert (await client.post(RECS, json=body)).status_code == 404
    await client.post(URL, json=book)
    sends = await asyncio.gather(client.post(RECS, json=body), client.post(RECS, json=body))
    assert sorted(r.status_code for r in sends) == [201, 409]
    conflict = next(r for r in sends if r.status_code == 409)
    assert conflict.json()["error"]["code"] == "recommendation_already_pending"
    file = {"receiver_id": str(b), "book": book}
    assert (await client.post(RECS, json=file)).json()["error"]["code"] == "recommendation_already_pending"
    file["book"] = {**payload(), "title": "Из файла"}
    sent = await client.post(RECS, json=file)
    assert sent.status_code == 201
    assert (await client.get(URL + "?status=reading")).json()["total"] == 1
    assert (await client.get(RECS + "/incoming")).json()["total"] == 0
    page = (await client.get(RECS + "/incoming?limit=1", headers=receiver)).json()
    assert page["total"] == 2 and page["items"] == [sent.json()]
    assert "email" not in sent.text and "chapters" not in sent.text
    async with app.state.session_factory.begin() as session:
        row = await session.scalar(select(Recommendation).where(
            Recommendation.book_id == UUID(str(book["id"]))
        ))
        row.status = "rejected"
        row.responded_at = datetime.now(UTC)
    assert (await client.post(RECS, json=body)).status_code == 201


async def test_file_rollback(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    await befriend(app, users, client)
    book = payload()
    with patch("app.repositories.recommendations.RecommendationRepository.insert_pending", return_value=None):
        response = await client.post(RECS, json={"receiver_id": str(users[1]), "book": book})
        assert response.status_code == 409
    async with app.state.session_factory() as session:
        for model in (Book, BookContent):
            assert await session.get(model, UUID(str(book["id"]))) is None


@pytest.mark.parametrize("action", ["start", "postpone"])
@pytest.mark.parametrize("status", [None, "reading", "postponed", "finished"])
async def test_accept_recommendation(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient,
    action: str, status: str | None,
) -> None:
    await befriend(app, users, client)
    b = users[1]
    receiver = headers(app, b)
    book = payload()
    sent = (await client.post(RECS, json={"receiver_id": str(b), "book": book})).json()
    path = f"{RECS}/{sent['id']}/{action}"
    assert (await client.post(path)).status_code == 404
    if status:
        own = (await client.post(
            URL, json={**payload(), "status": status, "progress": 0.43}, headers=receiver
        )).raise_for_status().json()
        own.pop("duplicate")
    result = (await client.post(path, headers=receiver)).raise_for_status().json()
    item = result["library_item"]
    expected = "reading" if action == "start" else "postponed"
    assert result["recommendation"]["status"] == expected
    assert result["recommendation"]["responded_at"]
    async with app.state.session_factory() as session:
        entry = (await session.scalars(select(UserBook).where(UserBook.user_id == b))).one()
        assert entry.source_recommendation_id == (None if status else UUID(sent["id"]))
    if status is None:
        assert item["book_id"] == book["id"] and item["progress"] == 0
        assert item["status"] == expected
    elif action == "postpone":
        assert item == own
    else:
        assert item["book_id"] == own["book_id"] and item["status"] == expected
        assert item["progress"] == (0 if status == "finished" else 0.43)
    assert (await client.post(path, headers=receiver)).status_code == 409


async def test_answer_rollback_and_rejection(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    await befriend(app, users, client)
    receiver = headers(app, users[1])
    book = payload()
    await client.post(URL, json=book)
    body = {"receiver_id": str(users[1]), "book_id": book["id"]}
    sent = (await client.post(RECS, json=body)).json()
    path = f"{RECS}/{sent['id']}"
    content = f"/api/v1/books/{book['id']}/content"
    with patch.object(LibraryRepository, "save", side_effect=RuntimeError()):
        assert (await client.post(path + "/start", headers=receiver)).status_code == 500
    assert (await client.get(content, headers=receiver)).status_code == 404
    replies = await asyncio.gather(*(
        client.post(path + "/reject", headers=receiver) for _ in range(2)
    ))
    assert sorted(r.status_code for r in replies) == [200, 409]
    assert next(r for r in replies if r.is_success).json()["status"] == "rejected"
    assert (await client.get(content, headers=receiver)).status_code == 404
    assert (await client.post(RECS, json=body)).status_code == 201


async def test_personal_chain(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    c = uuid4()
    async with app.state.session_factory.begin() as session:
        session.add(User(id=c, username=c.hex, email=f"{c}@example.org", password_hash="unused"))
    try:
        book = (await client.post(URL, json=payload())).raise_for_status().json()["book_id"]
        content = f"/api/v1/books/{book}/content"
        for sender, receiver in ((a, b), (b, c)):
            target = headers(app, receiver)
            client.headers.update(headers(app, sender))
            shelf = f"/api/v1/users/{sender}/library"
            action = {"status": "reading"}
            assert (await client.post(f"{shelf}/{book}", headers=target, json=action)).status_code == 404
            await befriend(app, (sender, receiver), client)
            body = {"receiver_id": str(receiver), "book_id": book}
            sent = (await client.post(RECS, json=body)).raise_for_status().json()
            assert (await client.get(content, headers=target)).status_code == 404
            assert (await client.post(f"{shelf}/{book}", headers=target, json=action)).status_code == 404
            page = await client.get(shelf + "?status=reading", headers=target)
            assert page.json()["items"][0]["own_book_id"] is None
            (await client.post(f"{RECS}/{sent['id']}/start", headers=target)).raise_for_status()
            (await client.delete(f"/api/v1/friends/{receiver}")).raise_for_status()
            assert (await client.get(content, headers=target)).status_code == 200
            page = await client.get(shelf + "?status=reading", headers=target)
            assert page.json()["items"][0]["own_book_id"] == book
        (await client.delete(f"{URL}/{book}", headers=target)).raise_for_status()
        assert (await client.get(content, headers=target)).status_code == 404
    finally:
        async with app.state.session_factory.begin() as session:
            await session.execute(delete(User).where(User.id == c))


async def test_catalog_lifetime(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    body = payload()
    book = UUID(str(body["id"]))
    other = headers(app, users[1])
    await client.post(URL, json=body)
    async with app.state.session_factory.begin() as session:
        key = await session.scalar(select(UserBook.dedup_key).where(UserBook.book_id == book))
        cid = (await session.get(Book, book)).content_id
        session.add(CatalogBook(
            book_id=book, source_url="https://example.org", rights={}, authors=[],
            is_published=True, dedup_key=key,
        ))
    saved = (await client.post(URL, json=payload(), headers=other)).raise_for_status().json()
    assert saved["book_id"] == str(book) and saved["is_published"]
    (await client.patch(f"{URL}/{book}", json={"status": "finished"})).raise_for_status()
    assert (await client.get(URL + "/current", headers=other)).json()["progress"] == 0
    async with app.state.session_factory.begin() as session:
        (await session.get(CatalogBook, book)).is_published = False
    assert (await client.get(f"/api/v1/books/{book}/content", headers=other)).status_code == 200
    await asyncio.gather(client.delete(f"{URL}/{book}"), client.delete(f"{URL}/{book}", headers=other))
    async with app.state.session_factory.begin() as session:
        assert await session.get(Book, book)
        assert await session.get(BookContent, cid)
        (await session.get(CatalogBook, book)).is_published = True
    personal = (await client.post(URL, json={**payload(), "title": "Другое"})).json()
    async with app.state.session_factory.begin() as session:
        assert (await session.get(Book, UUID(personal["book_id"]))).content_id == cid
        await LibraryRepository(session).remove_publication(book)
    async with app.state.session_factory() as session:
        assert await session.get(Book, book) is None
        assert await session.get(BookContent, cid)
    (await client.delete(f"{URL}/{personal['book_id']}")).raise_for_status()
    async with app.state.session_factory() as session:
        assert await session.get(BookContent, cid) is None


@pytest.mark.parametrize("kind", ["provider", "fallback", "missing", "no_rights"])
async def test_catalog_batch(
    app: FastAPI, client: AsyncClient, settings: Settings, tmp_path: Path,
    users: tuple[UUID, UUID], kind: str, png: bytes
) -> None:
    title = uuid4().hex
    source = dict(
        title=title,
        file="book.epub",
        cover_file="provider.png",
        authors=[{"name": "Толстой"}],
        translator=None,
        publication_year=1900,
        description="  Каталог  " if kind == "provider" else None,
        edition="Первая",
        source_url="https://example.org/test",
        rights=dict(
            confirmed=True,
            text="internal",
            provider_cover=kind != "no_rights",
            embedded_cover=kind in ("fallback", "provider"),
            translation="Нет",
            illustrations="Нет",
            attribution="Автор",
        ),
    )
    if kind == "provider":
        (tmp_path / "provider.png").write_bytes(png)
    with ZipFile(tmp_path / "book.epub", "w") as archive:
        archive.writestr("image.png", png if kind != "provider" else b"invalid")
        archive.writestr("mimetype", "application/epub+zip")
        archive.writestr(
            "META-INF/container.xml",
            '<container><rootfiles><rootfile full-path="p.opf"/></rootfiles></container>',
        )
        archive.writestr(
            "p.opf",
            '<package><metadata><description>Из EPUB</description></metadata><manifest><item id="pic" properties="cover-image" href="image.png"/>'
            '<item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>',
        )
        archive.writestr(
            "a.xhtml", "<html><body><h1>Начало</h1><p>Текст главы</p></body></html>"
        )
    (tmp_path / "broken.epub").write_bytes(b"invalid")
    manifest = tmp_path / "batch.json"
    manifest.write_text(json.dumps([{**source, "file": "broken.epub"}, source]))
    private = (await client.post(URL, json=payload())).raise_for_status().json()
    try:
        reports = await asyncio.gather(run(manifest, settings), run(manifest, settings))
        assert all(r[0]["result"] == "failed_BadZipFile" for r in reports)
        assert sorted(r[1]["result"] for r in reports) == ["duplicate", "published"]
        result = await client.post(URL, json={**payload(), "title": title})
        item = result.raise_for_status().json()
        assert item["book_id"] != private["book_id"] and item["is_published"]
        expected = "Каталог" if kind == "provider" else "Из EPUB"
        assert item["description"] == expected
        page = await client.get("/api/v1/catalog/books", params={"q": title})
        assert page.json()["items"][0]["description"] == expected
        assert private["description"] is None
        assert (
            item["source_url"] == source["source_url"]
            and item["attribution"] == "Автор"
        )
        assert "internal" not in result.text
        assert private["cover"] is None
        if kind in ("missing", "no_rights"):
            assert item["cover"] is None
        else:
            url = item["cover"]["full_url"]
            assert (await client.get(url, headers=headers(app, users[1]))).content == png
            path = url.split("?")[0]
            assert (await client.put(path, files={"file": ("file.png", png)})).status_code == 404
        async with app.state.session_factory() as session:
            own = await session.get(Book, UUID(private["book_id"]))
            public = await session.get(Book, UUID(item["book_id"]))
            assert public.content_id == own.content_id and public.uploaded_by is None
            assert own.catalog is None
    finally:
        async with app.state.session_factory.begin() as session:
            ids = select(Book.id).where(Book.title == title)
            await session.execute(delete(UserBook).where(UserBook.book_id.in_(ids)))
            public_ids = list(await session.scalars(ids))
        async with app.state.session_factory() as session:
            for bid in public_ids:
                await CatalogService(CatalogRepository(session), settings.media_root).remove(bid)


async def test_matching_import(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    query = dict(title=" война И мир ", author="толстой",
                 content_hash=content_hash([("Начало", "Текст главы")]))
    match = URL + "/match"
    other = headers(app, users[1])
    assert (await client.post(match, json={**query, "content_hash": "invalid"})).status_code == 422
    assert (await client.post(match, json=query)).json() == {"book_id": None}
    bid = (await client.post(URL, json=payload())).json()["book_id"]
    assert (await client.post(match, json=query)).json() == {"book_id": bid}
    assert (await client.post(match, json=query, headers=other)).json() == {"book_id": None}
    short = dict(query, matched_book_id=bid, progress=0.36)
    assert (await client.post(URL, json=short, headers=other)).status_code == 404
    async with app.state.session_factory.begin() as session:
        key = await session.scalar(select(UserBook.dedup_key).where(UserBook.book_id == UUID(bid)))
        session.add(CatalogBook(book_id=UUID(bid), source_url="https://example.org",
                                rights={}, authors=[], dedup_key=key, is_published=True))
    assert (await client.post(match, json=query, headers=other)).json() == {"book_id": bid}
    assert (await client.get(URL + "/current", headers=other)).status_code == 404
    bad = {**short, "author": "Подмена"}
    assert (await client.post(URL, json=bad, headers=other)).status_code == 404
    async with app.state.session_factory.begin() as session:
        (await session.get(CatalogBook, UUID(bid))).is_published = False
    assert (await client.post(URL, json=short, headers=other)).status_code == 404
    async with app.state.session_factory.begin() as session:
        (await session.get(CatalogBook, UUID(bid))).is_published = True
    results = await asyncio.gather(*(client.post(URL, json=short, headers=other) for _ in range(2)))
    assert sorted(r.status_code for r in results) == [200, 201]
    repeat = await client.post(URL, json={**short, "status": "finished"}, headers=other)
    assert repeat.json()["progress"] == 0.36 and repeat.json()["duplicate"]
    assert (await client.post(URL, json=bad, headers=other)).status_code == 404


async def test_translations(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    await befriend(app, users, client)
    other = headers(app, users[1])
    first = (await client.post(URL, json={**payload(), "progress": 0.4}, headers=other)).json()
    new = {**payload(), "translator": "Иванов", "publication_year": 1910, "description": " Аннотация ",
           "chapters": [{"id": 8, "title": "Начало", "text": "Иной перевод"}]}
    sent = (await client.post(RECS, json={"receiver_id": str(users[1]), "book": new})).json()
    assert sent["book"]["translator"] == "Иванов" and not sent["book"]["is_published"]
    saved = (await client.post(f"{RECS}/{sent['id']}/start", headers=other)).json()["library_item"]
    assert saved["book_id"] != first["book_id"] and saved["publication_year"] == 1910
    assert sent["book"]["description"] is None
    assert saved["description"] == "Аннотация"
    page = (await client.get(URL + "?status=reading", headers=other)).json()
    assert page["total"] == 2 and page["items"][1]["progress"] == 0.4
    assert (await client.get(URL + "/current")).status_code == 404


async def test_personal_cover(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, png: bytes
) -> None:
    book = (await client.post(URL, json=payload())).raise_for_status().json()
    assert book["cover"] is None
    bid = book["book_id"]
    path = f"/api/v1/books/{bid}/cover"
    other = headers(app, users[1])
    files = {"file": ("file.txt", png, "text/plain")}
    assert (await client.get(path)).status_code == 404
    broken = await client.put(path, files={"file": ("a.png", png[:30])})
    assert broken.status_code == 422
    results = await asyncio.gather(*(client.put(path, files=files) for _ in range(2)))
    links = results[0].raise_for_status().json()
    replacement = BytesIO()
    Image.new("RGB", (12, 12)).save(replacement, format="JPEG")
    conflict = await client.put(path, files={"file": ("other.jpg", replacement.getvalue())})
    assert conflict.status_code == 409 and conflict.json()["error"]["code"] == "cover_exists"
    assert results[1].raise_for_status().json() == links
    assert (await client.get(URL + "/current")).json()["cover"] == links
    assert (await client.get(links["full_url"])).content == png
    assert (await client.get(links["thumbnail_url"])).headers[
        "content-type"
    ] == "image/png"
    assert (await client.get(path + "?size=small")).status_code == 422
    assert (await client.get(path, headers=other)).status_code == 404
    shelf = f"/api/v1/users/{users[0]}/library?status=reading"
    assert (await client.get(shelf, headers=other)).json()["items"][0]["cover"] is None
    async with app.state.session_factory() as session:
        cover = await session.get(BookCover, UUID(bid))
        root = app.state.settings.media_root
        paths = [root / cover.full_path, root / cover.thumbnail_path]
        assert all(f.is_file() for f in paths)
        assert (await client.get("/media/" + cover.full_path)).status_code == 404
        assert (
            await client.get("/media/avatars/%2e%2e/" + cover.full_path)
        ).status_code == 404
    with patch.object(
        LibraryRepository, "delete_unreferenced", side_effect=RuntimeError()
    ):
        assert (await client.delete(f"{URL}/{bid}")).status_code == 500
    assert all(f.is_file() for f in paths)
    (await client.delete(f"{URL}/{bid}")).raise_for_status()
    assert not any(f.exists() for f in paths)


async def test_file_cover_requires_acceptance(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, png: bytes
) -> None:
    await befriend(app, users, client)
    other = headers(app, users[1])
    sent = (
        await client.post(RECS, json={"receiver_id": str(users[1]), "book": payload()})
    ).json()
    bid = sent["book"]["book_id"]
    path = f"/api/v1/books/{bid}/cover"
    files = {"file": ("a.png", png)}
    links = (await client.put(path, files=files)).raise_for_status().json()
    assert (await client.get(path)).status_code == 404
    assert (await client.get(path, headers=other)).status_code == 404
    page = (await client.get(RECS + "/incoming", headers=other)).json()
    assert page["items"][0]["book"]["cover"] is None
    answer = await client.post(f"{RECS}/{sent['id']}/start", headers=other)
    assert answer.json()["library_item"]["cover"] == links
    assert (await client.get(path, headers=other)).status_code == 200
    assert (await client.put(path, headers=other, files=files)).status_code == 404
    await client.delete(f"{URL}/{bid}", headers=other)
    assert (await client.get(path, headers=other)).status_code == 404


async def test_missing_cover_file(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, png: bytes
) -> None:
    bid = UUID((await client.post(URL, json=payload())).json()["book_id"])
    path = f"/api/v1/books/{bid}/cover"
    root = app.state.settings.media_root / "covers"
    root.mkdir(exist_ok=True)
    full = root / uuid4().hex
    thumb = root / uuid4().hex
    try:
        async with app.state.session_factory.begin() as session:
            session.add(
                BookCover(
                    book_id=bid,
                    full_path=f"covers/{full.name}",
                    thumbnail_path=f"covers/{thumb.name}",
                    mime_type="image/png",
                )
            )
        assert (await client.get(path)).status_code == 404
        assert (await client.get(URL + "/current")).json()["cover"] is None
        full.write_bytes(png)
        thumb.write_bytes(png)
        assert (
            await client.get(path, headers=headers(app, users[1]))
        ).status_code == 404
        assert (await client.get(path)).content == png
        assert (await client.get(URL + "/current")).json()["cover"][
            "full_url"
        ] == path + "?size=full"
        assert (await client.get("/media/covers/" + full.name)).status_code == 404
        client.headers.pop("authorization")
        assert (await client.get(path)).status_code == 401
    finally:
        full.unlink(missing_ok=True)
        thumb.unlink(missing_ok=True)


async def test_cover_upload_validation(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient, png: bytes
) -> None:
    bid = (await client.post(URL, json=payload())).json()["book_id"]
    path = f"/api/v1/books/{bid}/cover"
    files = {"file": ("file.png", png)}
    assert (await client.put(path, files=files, headers=headers(app, users[1]))).status_code == 404
    assert (await client.put(path, files=files, data={"extra": "no"})).status_code == 422
    assert (await client.put(path, files={"photo": ("image.png", png)})).status_code == 422
    response = await client.put(path, files={"file": ("x", b"x" * (5 * 1024**2 + 1))})
    assert response.status_code == 413 and response.json()["error"]["code"] == "cover_too_large"
    assert (await client.get(path + "?size=invalid")).status_code == 422
    client.headers.pop("authorization")
    assert (await client.put(path, files=files)).status_code == 401


async def publish_test_book(
    app: FastAPI, client: AsyncClient, title: str, author: str, published: bool = True
) -> UUID:
    body = dict(payload(), title=title, author=author)
    result = (await client.post(URL, json=body)).raise_for_status().json()
    bid = UUID(result["book_id"])
    async with app.state.session_factory.begin() as session:
        key = await session.scalar(select(UserBook.dedup_key).where(UserBook.book_id == bid))
        session.add(CatalogBook(
            book_id=bid, source_url="https://example.org", rights={}, authors=[],
            is_published=published, dedup_key=key,
        ))
    return bid


async def test_catalog_search(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    url = "/api/v1/catalog/books"
    for title, author in [("Ёж", "А"), ("Б", "Ежов"), ("А", "Снежинка")]:
        await publish_test_book(app, client, title, author)
    await publish_test_book(app, client, "Ёж", "Скрыт", False)
    await client.post(URL, json=dict(payload(), title="Ёж личный"))
    for query in [{}, {"q": " "}, {"q": "а", "limit": 101}, {"q": "а", "offset": -1}]:
        assert (await client.get(url, params=query)).status_code == 422
    q = {"q": "  еЖ "}
    page = (await client.get(url, params=q)).raise_for_status().json()
    assert page["limit"] == 20 and page["total"] == 3
    assert [b["title"] for b in page["items"]] == ["Ёж", "Б", "А"]
    assert all(b["library_item"] and "chapters" not in b for b in page["items"])
    other = headers(app, users[1])
    second = (await client.get(url, params=dict(q, limit=1, offset=1), headers=other)).json()
    assert second["items"] == [dict(page["items"][1], library_item=None)]
    for params in [dict(q, offset=3), {"q": "%_"}]:
        assert (await client.get(url, params=params)).json()["items"] == []
    client.headers.pop("authorization")
    assert (await client.get(url, params=q)).status_code == 401


async def test_catalog_feeds(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    url = "/api/v1/catalog/feeds"
    other = headers(app, users[1])

    async def feeds() -> dict:
        return (await client.get(url, headers=other)).raise_for_status().json()

    assert await feeds() == {"favorite_authors": [], "friends_reading": []}
    first = await publish_test_book(app, client, "А", "П")
    second = await publish_test_book(app, client, "Б", "А, Б")
    await publish_test_book(app, client, "В", "Б")
    async with app.state.session_factory.begin() as session:
        book = await session.get(CatalogBook, second)
        book.authors = [{"name": "А", "aliases": ["П"]}, {"name": "Б"}]
        session.add(FriendRequest(sender_id=users[0], receiver_id=users[1], status="accepted"))
    assert [b["title"] for b in (await feeds())["friends_reading"]] == ["В"]
    await client.post(URL, json=dict(payload(), title="А", author="П"), headers=other)
    items = (await feeds())["favorite_authors"]
    assert [b["title"] for b in items] == ["Б", "А"]
    assert items[1]["library_item"]["book_id"] == str(first)
    await publish_test_book(app, client, "Г", "П", False)
    assert (await feeds())["friends_reading"] == []
    await publish_test_book(app, client, "Д", "П")
    assert [b["title"] for b in (await feeds())["friends_reading"]] == ["Д"]
    (await client.delete(f"/api/v1/friends/{users[1]}")).raise_for_status()
    assert (await feeds())["friends_reading"] == []


async def test_catalog_add(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    bid = await publish_test_book(app, client, "Книга", "Автор")
    private = (await client.post(URL, json=payload())).json()["book_id"]
    client.headers.update(headers(app, users[1]))
    url = f"/api/v1/catalog/books/{bid}/library"
    content = f"/api/v1/books/{bid}/content"
    save = {"status": "postponed"}
    read = {"status": "reading"}
    for unknown in [private, uuid4()]:
        result = await client.post(f"/api/v1/catalog/books/{unknown}/library", json=read)
        assert result.status_code == 404
    assert (await client.get(content)).status_code == 404
    assert (await client.post(url, json={"status": "finished"})).status_code == 422
    results = await asyncio.gather(*(client.post(url, json=save) for _ in range(3)))
    assert sorted(r.status_code for r in results) == [200, 200, 201]
    item = results[0].json()
    assert item["progress"] == 0 and item["status"] == "postponed"
    assert all(r.json() == item for r in results)
    assert (await client.get(content)).status_code == 200
    assert (await client.post(url, json=read)).json()["status"] == "reading"
    progress = dict(read, progress=0.4, updated_at=datetime.now(UTC).isoformat())
    item = (await client.put(f"{URL}/{bid}/progress", json=progress)).raise_for_status().json()
    assert (await client.post(url, json=save)).json() == item
    assert (await client.post(url, json=read)).json()["progress"] == 0.4
    item = (await client.patch(f"{URL}/{bid}", json={"status": "finished"})).json()
    assert (await client.post(url, json=save)).json() == item
    restart = (await client.post(url, json=read)).json()
    assert restart["status"] == "reading" and restart["progress"] == 0
    async with app.state.session_factory.begin() as session:
        publication = await session.get(CatalogBook, bid)
        publication.is_published = False
    assert (await client.post(url, json=read)).status_code == 404
    assert (await client.get(content)).status_code == 200
