import asyncio
from collections.abc import AsyncIterator
from datetime import UTC, datetime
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

URL = "/api/v1/friends/requests"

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
        await session.execute(delete(User).where(User.id.in_(ids)))
        await session.execute(delete(Book).where(Book.id == ids[1]))
        await session.execute(delete(BookContent).where(BookContent.id == ids[1]))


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


async def test_requests(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    other = headers(app, b)
    body = {"username": b.hex.upper()}
    assert (await client.get(URL)).status_code == 422
    assert (await client.get(URL + "?direction=invalid")).status_code == 422
    assert (await client.post(URL, json={"username": a.hex})).status_code == 400
    assert (await client.post(URL, json={"username": uuid4().hex})).status_code == 404
    sent = await client.post(URL, json=body)
    assert sent.status_code == 201
    row = sent.json()
    assert row["status"] == "pending" and row["responded_at"] is None
    assert "email" not in row["sender"] and "email" not in row["receiver"]
    duplicate = await client.post(URL, json=body)
    assert duplicate.status_code == 409
    assert duplicate.json()["error"]["code"] == "request_already_sent"
    incoming, outgoing = URL + "?direction=incoming", URL + "?direction=outgoing"
    assert (await client.get(incoming)).json()["items"] == []
    assert (await client.get(outgoing)).json()["items"] == [row]
    assert (await client.get(incoming, headers=other)).json()["items"] == [row]
    path = f"{URL}/{row['id']}"
    assert (await client.post(path + "/accept")).status_code == 404
    rejected = await client.post(path + "/reject", headers=other)
    assert rejected.json()["status"] == "rejected"
    assert rejected.json()["responded_at"]
    assert (await client.get(outgoing)).json()["total"] == 0
    repeat = await client.post(URL, headers=other, json={"username": a.hex})
    assert repeat.status_code == 201
    new = repeat.json()
    assert new["created_at"] > row["created_at"] and new["responded_at"] is None
    assert new["sender"]["id"] == str(b)
    crossed = await client.post(URL, json=body)
    assert crossed.status_code == 200 and crossed.json()["status"] == "accepted"
    assert crossed.json()["id"] == new["id"]
    assert (await client.post(URL, json=body)).json()["error"]["code"] == "already_friends"
    assert (await client.get(incoming)).json()["total"] == 0
    client.headers.clear()
    assert (await client.get(incoming)).status_code == 401


async def test_racing_answers(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    other = headers(app, users[1])
    row = (await client.post(URL, json={"username": users[1].hex})).json()
    answers = await asyncio.gather(*(
        client.post(f"{URL}/{row['id']}/{action}", headers=other)
        for action in ("accept", "reject")
    ))
    assert sorted(r.status_code for r in answers) == [200, 409]
    conflict = next(r for r in answers if r.status_code == 409)
    assert conflict.json()["error"]["code"] == "friend_request_already_handled"


async def test_racing_senders(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    results = await asyncio.gather(
        client.post(URL, json={"username": b.hex}),
        client.post(URL, headers=headers(app, b), json={"username": a.hex}),
    )
    assert sorted(r.status_code for r in results) == [200, 201]
    assert results[0].json()["id"] == results[1].json()["id"]
    assert {r.json()["status"] for r in results} == {"pending", "accepted"}


async def test_friend_list_after_response(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    other = headers(app, b)
    path = "/api/v1/friends"
    for action in ("reject", "accept"):
        row = (await client.post(URL, json={"username": b.hex})).json()
        assert (await client.get(path)).json()["total"] == 0
        answer = await client.post(f"{URL}/{row['id']}/{action}", headers=other)
        assert answer.status_code == 200
        if action == "reject":
            assert (await client.get(path)).json()["total"] == 0
    for owner, peer in [(a, b), (b, a)]:
        result = (await client.get(path, headers=headers(app, owner))).json()
        assert result["total"] == 1
        item = result["items"][0]
        assert item["user"]["id"] == str(peer)
        assert "email" not in item["user"] and item["current_book"] is None
    empty = (await client.get(path + "?offset=1")).json()
    assert empty["total"] == 1 and empty["items"] == []
    async with app.state.session_factory.begin() as session:
        session.add(BookContent(id=b, content_hash=b.hex * 2, format_version=1, chapters=[]))
        await session.flush()
        session.add(Book(content_id=b, id=b, title="Test", author="", language="ru", chapter_count=1))
        await session.flush()
        session.add(UserBook(
            user_id=b, book_id=b, status="reading", progress=0.25, dedup_key="test"
        ))
    current = (await client.get(path)).json()["items"][0]["current_book"]
    assert current["book_id"] == str(b) and current["progress"] == 0.25


SEARCH = "/api/v1/users/search"


async def test_search(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    suffix = a.hex[:10]
    async with app.state.session_factory.begin() as session:
        me, peer = await session.get(User, a), await session.get(User, b)
        me.full_name = peer.full_name = f"Тест АнНа%{suffix}"
        peer.username = f"User_{suffix}"
    for params in [{}, {"q": ""}, {"q": " @ "}, {"q": "a" * 101}, {"q": " " }]:
        assert (await client.get(SEARCH, params=params)).status_code == 422
    for term in [f" @uSER_{suffix} ", f"нА%{suffix}", f"%{suffix}", "@" + "User_" + suffix]:
        result = (await client.get(SEARCH, params={"q": term})).json()
        assert result["total"] == 1
        item = result["items"][0]
        assert item["user"]["id"] == str(b) and item["relationship"] == "none"
        assert "email" not in item["user"] and item["current_book"] is None
    for term in [f"ser_{suffix}", f"User%{suffix}", f"Анн_{suffix}", "@@User_" + suffix]:
        result = (await client.get(SEARCH, params={"q": term})).json()
        assert result["total"] == 0
    body = {"username": "User_" + suffix}
    for action in ("reject", "accept"):
        row = (await client.post(URL, json=body)).json()
        result = await client.get(SEARCH, params={"q": body["username"]})
        assert result.json()["items"][0]["relationship"] == "outgoing"
        result = await client.get(SEARCH, params={"q": a.hex}, headers=headers(app, b))
        assert result.json()["items"][0]["relationship"] == "incoming"
        await client.post(f"{URL}/{row['id']}/{action}", headers=headers(app, b))
        result = await client.get(SEARCH, params={"q": body["username"]})
        expected = "friend" if action == "accept" else "none"
        assert result.json()["items"][0]["relationship"] == expected
    page = await client.get(SEARCH, params={"q": body["username"], "offset": 1})
    assert page.json()["items"] == [] and page.json()["total"] == 1


async def test_remove_friend(
    app: FastAPI, users: tuple[UUID, UUID], client: AsyncClient
) -> None:
    a, b = users
    other = headers(app, b)
    path = f"/api/v1/friends/{b}"
    request = (await client.post(URL, json={"username": b.hex})).json()
    assert (await client.delete(path)).status_code == 404
    await client.post(f"{URL}/{request['id']}/accept", headers=other)
    orphan, answered, shared = uuid4(), uuid4(), uuid4()
    ids = [orphan, answered, shared]
    async with app.state.session_factory.begin() as session:
        for uid in ids:
            session.add(BookContent(id=uid, content_hash=uid.hex * 2, format_version=1, chapters=[]))
            await session.flush()
            session.add(Book(content_id=uid, id=uid, title="Test", author="", language="ru", chapter_count=1))
        await session.flush()
        for uid in users:
            session.add(UserBook(
                user_id=uid, book_id=shared, status="reading", progress=0.5, dedup_key="test"
            ))
        for sender, receiver, book, status in [
            (a, b, orphan, "pending"), (b, a, orphan, "pending"),
            (b, a, shared, "pending"), (a, b, answered, "pending"),
            (b, a, answered, "rejected"),
        ]:
            session.add(Recommendation(
                sender_id=sender, receiver_id=receiver, book_id=book, dedup_key=book.hex, status=status
            ))
    try:
        result = await client.delete(path)
        assert result.status_code == 204 and not result.content
        repeat = await client.delete(path)
        assert repeat.status_code == 404 and repeat.json()["error"]["code"] == "not_friends"
        for user in users:
            page = await client.get("/api/v1/friends", headers=headers(app, user))
            assert page.json()["total"] == 0
            current = await client.get("/api/v1/me/library/current", headers=headers(app, user))
            assert current.json()["progress"] == 0.5
        async with app.state.session_factory() as session:
            assert await session.get(Book, orphan) is None
            assert await session.get(Book, answered) is not None
            statuses = await session.scalars(
                select(Recommendation.status).where(Recommendation.book_id.in_(ids))
            )
            assert list(statuses) == ["rejected"]
        new = await client.post(URL, headers=other, json={"username": a.hex})
        assert new.status_code == 201 and new.json()["status"] == "pending"
    finally:
        async with app.state.session_factory.begin() as session:
            await session.execute(delete(Recommendation).where(Recommendation.book_id.in_(ids)))
            await session.execute(delete(UserBook).where(UserBook.book_id.in_(ids)))
            await session.execute(delete(Book).where(Book.id.in_(ids)))
            await session.execute(delete(BookContent).where(BookContent.id.in_(ids)))
