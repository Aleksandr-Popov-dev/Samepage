import base64
import asyncio
import hashlib
import logging
import secrets
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from pathlib import Path
from uuid import UUID, uuid4

import jwt
import pytest
from alembic import command
from alembic.config import Config
from argon2 import PasswordHasher, Type, extract_parameters
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient, Response
from sqlalchemy import delete, select

from app.api.dependencies.auth import CurrentUser
from app.core.config import Settings
from app.main import create_app
from app.models import RefreshToken, User
from app.repositories.auth import AuthRepository

REGISTER = "/api/v1/auth/register"
LOGIN = "/api/v1/auth/login"
REFRESH = "/api/v1/auth/refresh"
LOGOUT = "/api/v1/auth/logout"
PROTECTED = "/api/v1/probe/current-user"


@pytest.fixture(scope="module", autouse=True)
def migrate(settings: Settings) -> None:
    with pytest.MonkeyPatch.context() as env:
        env.setenv("DATABASE_URL", settings.database_url.get_secret_value())
        command.upgrade(Config("alembic.ini"), "head")


@pytest.fixture
async def app(settings: Settings, tmp_path: Path) -> AsyncIterator[FastAPI]:
    application = create_app(settings.model_copy(update={"media_root": tmp_path}))

    @application.get(PROTECTED)
    async def current_user(user: CurrentUser) -> UUID:
        return user.id

    async with application.router.lifespan_context(application):
        yield application


@pytest.fixture
async def client(app: FastAPI) -> AsyncIterator[AsyncClient]:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
        headers={"Authorization": f"Bearer {secrets.token_hex()}"},
    ) as api:
        yield api


@pytest.fixture
async def account(app: FastAPI) -> AsyncIterator[dict[str, str]]:
    suffix = uuid4().hex[:12]
    body = {
        "email": f"Reader{suffix}@Example.COM",
        "username": f"Reader_{suffix}",
        "password": f" {secrets.token_hex(3)} ",
    }
    yield body
    async with app.state.session_factory.begin() as session:
        await session.execute(delete(User).where(User.email == body["email"]))


async def test_register_and_login(
    app: FastAPI,
    client: AsyncClient,
    account: dict[str, str],
    settings: Settings,
    caplog: pytest.LogCaptureFixture,
) -> None:
    caplog.set_level(logging.INFO)
    email, username = account["email"], account["username"]
    start = datetime.now(UTC)
    response = await client.post(
        REGISTER,
        json={**account, "email": f" {email} ", "username": f" {username} "},
    )
    assert response.status_code == 201
    user_id = UUID(response.json()["user"]["id"])
    results = [response.json()]
    for login in (email, username):
        response = await client.post(
            LOGIN,
            json={
                "login": f" {login.swapcase()} ",
                "password": account["password"],
            },
        )
        assert response.status_code == 200
        results.append(response.json())
    end = datetime.now(UTC)

    async with app.state.session_factory() as session:
        user = await session.get(User, user_id)
        assert extract_parameters(user.password_hash).type == Type.ID
        assert PasswordHasher().verify(user.password_hash, account["password"])
        rows = (
            await session.scalars(
                select(RefreshToken).where(RefreshToken.user_id == user_id)
            )
        ).all()
    assert len(rows) == len({row.family_id for row in rows}) == 3
    assert len({result["refresh_token"] for result in results}) == 3
    for result in results:
        assert set(result) == {
            "access_token",
            "refresh_token",
            "expires_in",
            "token_type",
            "user",
        }
        assert result["user"] == {
            "id": str(user_id),
            "username": username,
            "email": email,
            "full_name": "",
            "avatar_url": None,
        }
        assert result["token_type"] == "bearer"
        assert result["expires_in"] == settings.access_token_ttl_minutes * 60
        claims = jwt.decode(
            result["access_token"],
            settings.jwt_secret.get_secret_value(),
            algorithms=["HS256"],
        )
        assert claims == {
            "sub": str(user_id),
            "type": "access",
            "iat": claims["iat"],
            "exp": claims["iat"] + result["expires_in"],
        }
        assert int(start.timestamp()) <= claims["iat"] <= end.timestamp()
        digest = hashlib.sha256(result["refresh_token"].encode()).hexdigest()
        token = next(row for row in rows if row.token_hash == digest)
        assert token.revoked_at is None and token.replaced_by_id is None
        issued = token.expires_at - timedelta(
            days=settings.refresh_token_ttl_days
        )
        assert start <= issued <= end
        for secret in (
            account["password"],
            result["access_token"],
            result["refresh_token"],
        ):
            assert secret not in caplog.text


@pytest.mark.parametrize(
    "change",
    [
        {"email": "not-an-email"},
        {"email": "a" * 64 + "@" + ("b" * 61 + ".") * 3 + "info"},
        {"username": " ab "},
        {"username": "a" * 33},
        {"username": "имя"},
        {"username": "a-b"},
        {"password": "x" * 7},
        {"password": "x" * 129},
        {"password": 42},
        {"full_name": "Иван"},
    ],
)
async def test_invalid_registration(
    client: AsyncClient, account: dict[str, str], change: dict[str, object]
) -> None:
    response = await client.post(REGISTER, json={**account, **change})
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"
    assert account["password"] not in response.text


@pytest.mark.parametrize(
    ("path", "body"),
    [
        (REGISTER, {"username": "abc", "email": "a@example.com"}),
        (LOGIN, {"login": "  ", "password": ""}),
        (LOGIN, {"login": "user"}),
        (LOGIN, {"login": "user", "password": "", "extra": True}),
    ],
)
async def test_invalid_request(
    client: AsyncClient, path: str, body: dict[str, object]
) -> None:
    response = await client.post(path, json=body)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"


@pytest.mark.parametrize("size", [3, 32])
async def test_valid_boundaries(
    client: AsyncClient, account: dict[str, str], size: int
) -> None:
    domain = ("a" * 61 + ".") * 3 + "com"
    account.update(
        email=f"{secrets.token_hex(32)}@{domain}",
        username=secrets.token_hex(16)[:size],
        password=secrets.token_hex(64),
    )
    assert len(account["email"]) == 254
    assert (await client.post(REGISTER, json=account)).status_code == 201


async def test_invalid_credentials(
    client: AsyncClient, account: dict[str, str], app: FastAPI
) -> None:
    response = await client.post(REGISTER, json=account)
    user_id = UUID(response.json()["user"]["id"])
    password = account["password"]
    for login, candidate in (
        (account["email"], password.strip()),
        (account["username"], secrets.token_hex()),
        (account["username"], ""),
        (account["email"], "x" * 129),
        ("unknown", password),
        ("invalid@", password),
        ("bad\x00login", password),
    ):
        result = await client.post(
            LOGIN, json={"login": login, "password": candidate}
        )
        assert result.status_code == 401
        assert result.headers["WWW-Authenticate"] == "Bearer"
        assert result.json() == {
            "error": {
                "code": "invalid_credentials",
                "message": "Неверный логин или пароль",
            }
        }
    async with app.state.session_factory() as session:
        tokens = await session.scalars(
            select(RefreshToken).where(RefreshToken.user_id == user_id)
        )
        assert len(tokens.all()) == 1


async def test_concurrent_registration_and_conflict_priority(
    client: AsyncClient, account: dict[str, str]
) -> None:
    duplicate = {
        **account,
        "email": account["email"].swapcase(),
        "username": account["username"].swapcase(),
    }
    responses = await asyncio.gather(
        client.post(REGISTER, json=account),
        client.post(REGISTER, json=account),
    )
    created, conflict = sorted(
        responses, key=lambda response: response.status_code
    )
    assert created.status_code == 201
    email_error = {
        "error": {
            "code": "email_taken",
            "message": "Этот email уже зарегистрирован",
        }
    }
    assert conflict.status_code == 409
    assert conflict.json() == email_error
    for username in [duplicate["username"], uuid4().hex]:
        response = await client.post(
            REGISTER, json={**duplicate, "username": username}
        )
        assert response.status_code == 409
        assert response.json() == email_error
    response = await client.post(
        REGISTER, json={**duplicate, "email": f"{uuid4().hex}@example.com"}
    )
    assert response.status_code == 409
    assert response.json() == {
        "error": {
            "code": "username_taken",
            "message": "Этот username уже занят",
        }
    }


async def test_registration_is_atomic(
    client: AsyncClient,
    account: dict[str, str],
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    with monkeypatch.context() as context:

        async def fail(self: AuthRepository, **kwargs: object) -> None:
            raise RuntimeError("Ошибка сохранения сессии")

        context.setattr(AuthRepository, "add_refresh_token", fail)
        response = await client.post(REGISTER, json=account)
        assert response.status_code == 500
        assert response.json()["error"]["code"] == "internal_error"

    assert (await client.post(REGISTER, json=account)).status_code == 201


def assert_unauthorized(response: Response, code: str, message: str) -> None:
    assert response.status_code == 401
    assert response.headers["WWW-Authenticate"] == "Bearer"
    assert response.json() == {"error": {"code": code, "message": message}}


def assert_invalid_refresh(response: Response) -> None:
    assert_unauthorized(
        response, "invalid_refresh_token", "Сессия истекла, войдите снова"
    )


@pytest.fixture
async def refresh_token(client: AsyncClient, account: dict[str, str]) -> str:
    response = await client.post(REGISTER, json=account)
    assert response.status_code == 201
    return response.json()["refresh_token"]


async def another_login(client: AsyncClient, account: dict[str, str]) -> str:
    response = await client.post(
        LOGIN,
        json={"login": account["username"], "password": account["password"]},
    )
    assert response.status_code == 200
    return response.json()["refresh_token"]


async def rotate(client: AsyncClient, token: str) -> str:
    response = await client.post(REFRESH, json={"refresh_token": token})
    assert response.status_code == 200
    return response.json()["refresh_token"]


async def stored_token(app: FastAPI, raw: str) -> RefreshToken:
    digest = hashlib.sha256(raw.encode()).hexdigest()
    async with app.state.session_factory() as session:
        row = await session.scalar(
            select(RefreshToken).where(RefreshToken.token_hash == digest)
        )
        assert row is not None
        return row


async def test_protected_route(
    client: AsyncClient, account: dict[str, str], settings: Settings
) -> None:
    result = (await client.post(REGISTER, json=account)).json()
    client.headers.pop("Authorization")
    assert_unauthorized(
        await client.get(PROTECTED), "not_authenticated", "Требуется вход"
    )

    async def probe(header: str) -> Response:
        return await client.get(PROTECTED, headers={"Authorization": header})

    success = await probe(f"Bearer {result['access_token']}")
    assert success.status_code == 200
    assert success.json() == result["user"]["id"]

    secret = settings.jwt_secret.get_secret_value()
    now = int(datetime.now(UTC).timestamp())
    claims = {
        "sub": result["user"]["id"],
        "type": "access",
        "iat": now - 60,
        "exp": now + 60,
    }
    expired = jwt.encode({**claims, "exp": now}, secret, algorithm="HS256")
    assert_unauthorized(
        await probe(f"Bearer {expired}"),
        "token_expired",
        "Срок действия токена истёк",
    )
    for header in ("Basic abc", "Bearer", f"Bearer {result['refresh_token']}"):
        assert_unauthorized(
            await probe(header), "invalid_token", "Недействительный токен"
        )
    for token in (
        jwt.encode(claims, secrets.token_hex(32), algorithm="HS256"),
        jwt.encode(claims, secret, algorithm="HS384"),
        jwt.encode({**claims, "type": "refresh"}, secret, algorithm="HS256"),
        jwt.encode({**claims, "sub": "bad-id"}, secret, algorithm="HS256"),
        jwt.encode({**claims, "sub": str(uuid4())}, secret, algorithm="HS256"),
        jwt.encode({**claims, "iat": now + 30}, secret, algorithm="HS256"),
        jwt.encode({**claims, "exp": []}, secret, algorithm="HS256"),
    ):
        assert_unauthorized(
            await probe(f"Bearer {token}"),
            "invalid_token",
            "Недействительный токен",
        )


async def test_rotation_and_retry(
    app: FastAPI,
    client: AsyncClient,
    settings: Settings,
    account: dict[str, str],
    caplog: pytest.LogCaptureFixture,
) -> None:
    caplog.set_level(logging.INFO)
    original = (await client.post(REGISTER, json=account)).json()
    first = original["refresh_token"]
    start = datetime.now(UTC)
    response = await client.post(REFRESH, json={"refresh_token": first})
    end = datetime.now(UTC)
    assert response.status_code == 200
    result = response.json()
    assert set(result) == set(original)
    assert result["user"] == original["user"]
    assert result["token_type"] == "bearer"
    assert result["expires_in"] == settings.access_token_ttl_minutes * 60
    current = await client.get(
        PROTECTED,
        headers={"Authorization": f"Bearer {result['access_token']}"},
    )
    assert current.json() == result["user"]["id"]
    second = result["refresh_token"]
    old = await stored_token(app, first)
    replacement = await stored_token(app, second)
    assert old.replaced_by_id == replacement.id
    assert start <= old.revoked_at <= end
    assert replacement.revoked_at is None
    assert replacement.expires_at == old.revoked_at + timedelta(
        days=settings.refresh_token_ttl_days
    )
    third = await rotate(client, first)
    assert len({first, second, third}) == 3
    retried = await stored_token(app, third)
    assert old.family_id == replacement.family_id == retried.family_id
    assert (await stored_token(app, second)).revoked_at is not None
    source = await stored_token(app, first)
    assert source.revoked_at == old.revoked_at
    assert source.replaced_by_id == retried.id
    assert_invalid_refresh(
        await client.post(REFRESH, json={"refresh_token": second})
    )
    await rotate(client, third)
    for value in (first, second, third, result["access_token"]):
        assert value not in caplog.text


@pytest.mark.parametrize("used", [False, True])
async def test_replay_revokes_only_its_family(
    app: FastAPI,
    client: AsyncClient,
    account: dict[str, str],
    refresh_token: str,
    used: bool,
) -> None:
    other = await another_login(client, account)
    current = await rotate(client, refresh_token)
    if used:
        current = await rotate(client, current)
    else:
        original = await stored_token(app, refresh_token)
        async with app.state.session_factory.begin() as session:
            row = await session.get(RefreshToken, original.id)
            row.revoked_at = datetime.now(UTC) - timedelta(seconds=31)
    assert_invalid_refresh(
        await client.post(REFRESH, json={"refresh_token": refresh_token})
    )
    assert (await stored_token(app, current)).revoked_at is not None
    assert_invalid_refresh(
        await client.post(REFRESH, json={"refresh_token": current})
    )
    await rotate(client, other)


async def test_expired_and_unknown_refresh(
    app: FastAPI, client: AsyncClient, refresh_token: str
) -> None:
    original = await stored_token(app, refresh_token)
    async with app.state.session_factory.begin() as session:
        row = await session.get(RefreshToken, original.id)
        row.expires_at = datetime.now(UTC) - timedelta(seconds=1)
    for token in (refresh_token, "", secrets.token_urlsafe()):
        assert_invalid_refresh(
            await client.post(REFRESH, json={"refresh_token": token})
        )


async def test_logout_is_idempotent(
    client: AsyncClient, account: dict[str, str], refresh_token: str
) -> None:
    other = await another_login(client, account)
    current = await rotate(client, refresh_token)
    for token in (
        refresh_token,
        current,
        current,
        secrets.token_urlsafe(),
        "",
    ):
        response = await client.post(LOGOUT, json={"refresh_token": token})
        assert response.status_code == 204
        assert response.content == b""
        assert_invalid_refresh(
            await client.post(REFRESH, json={"refresh_token": current})
        )
    await rotate(client, other)


@pytest.mark.parametrize("path", [REFRESH, LOGOUT])
async def test_refresh_body(client: AsyncClient, path: str) -> None:
    for body in (
        {},
        {"refresh_token": 123},
        {"refresh_token": "", "extra": True},
    ):
        response = await client.post(path, json=body)
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "validation_error"


async def test_concurrent_refresh_keeps_one_replacement(
    app: FastAPI, client: AsyncClient, refresh_token: str
) -> None:
    tokens = await asyncio.gather(
        rotate(client, refresh_token), rotate(client, refresh_token)
    )
    assert tokens[0] != tokens[1]
    source = await stored_token(app, refresh_token)
    rows = [await stored_token(app, token) for token in tokens]
    active = [row for row in rows if row.revoked_at is None]
    assert len(active) == 1
    assert source.replaced_by_id == active[0].id
    assert all(row.family_id == source.family_id for row in rows)


async def test_concurrent_logout_and_refresh(
    app: FastAPI, client: AsyncClient, refresh_token: str
) -> None:
    body = {"refresh_token": refresh_token}
    refresh, logout = await asyncio.gather(
        client.post(REFRESH, json=body), client.post(LOGOUT, json=body)
    )
    assert logout.status_code == 204
    if refresh.status_code == 200:
        new_token = refresh.json()["refresh_token"]
        assert (await stored_token(app, new_token)).revoked_at is not None
    else:
        assert_invalid_refresh(refresh)
    assert_invalid_refresh(await client.post(REFRESH, json=body))


async def test_failed_rotation_rolls_back(
    app: FastAPI,
    client: AsyncClient,
    refresh_token: str,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    original_add = AuthRepository.add_refresh_token

    async def fail_after_insert(
        self: AuthRepository, **kwargs: object
    ) -> UUID:
        await original_add(self, **kwargs)
        raise RuntimeError("Ошибка после записи замены")

    with monkeypatch.context() as context:
        context.setattr(AuthRepository, "add_refresh_token", fail_after_insert)
        response = await client.post(
            REFRESH, json={"refresh_token": refresh_token}
        )
        assert response.status_code == 500
        assert refresh_token not in response.text

    original = await stored_token(app, refresh_token)
    assert original.revoked_at is None
    assert original.replaced_by_id is None
    async with app.state.session_factory() as session:
        family = await session.scalars(
            select(RefreshToken.id).where(
                RefreshToken.family_id == original.family_id
            )
        )
        assert family.all() == [original.id]
    await rotate(client, refresh_token)


async def test_profile_reads_current_values(
    app: FastAPI, client: AsyncClient, account: dict[str, str]
) -> None:
    url = "/api/v1/users/me"
    assert (await client.get(url)).status_code == 401
    client.headers.clear()
    missing = await client.get(url)
    assert missing.status_code == 401
    assert missing.headers["www-authenticate"] == "Bearer"
    auth = (await client.post(REGISTER, json=account)).json()
    client.headers["Authorization"] = "Bearer " + auth["access_token"]
    profile = (await client.get(url)).json()
    assert profile == auth["user"]
    assert profile["full_name"] == "" and profile["avatar_url"] is None
    changed = datetime(2026, 12, 1, tzinfo=UTC)
    async with app.state.session_factory.begin() as session:
        user = await session.get(User, UUID(profile["id"]))
        user.full_name = "Анна"
        user.avatar_path = "avatars/photo.jpg"
        user.updated_at = changed
    base = str(app.state.settings.media_base_url).rstrip("/")
    response = await client.get(url)
    assert response.status_code == 200
    assert response.json() == {
        **profile,
        "full_name": "Анна",
        "avatar_url": f"{base}/avatars/photo.jpg?v={changed.timestamp()}",
    }


async def test_edit_profile(
    client: AsyncClient, account: dict[str, str], tmp_path: Path
) -> None:
    url = "/api/v1/users/me"
    avatar = url + "/avatar"
    assert (await client.patch(url, json={"full_name": ""})).status_code == 401
    auth = (await client.post(REGISTER, json=account)).json()
    client.headers["Authorization"] = "Bearer " + auth["access_token"]
    for bad in [
        {}, {"full_name": None}, {"full_name": "я" * 101},
        {"full_name": "", "username": "abc"}, {"full_name": "", "email": "a@b.co"},
    ]:
        response = await client.patch(url, json=bad)
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "validation_error"
    for name in ["я" * 100, ""]:
        response = await client.patch(url, json={"full_name": f" {name}  "})
        assert response.json() == {**auth["user"], "full_name": name}

    async def upload(data: bytes) -> Response:
        return await client.put(avatar, files={"file": ("photo.jpg", data, "image/jpeg")})


    png = base64.b64decode(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk"
        "+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    first = (await upload(png)).json()["avatar_url"]
    assert f"/avatars/{auth['user']['id']}.png?v=" in first
    second = (await upload(png)).json()["avatar_url"]
    assert first != second
    for data, code in [
        (b"wrong", "unsupported_avatar_format"),
        (bytes(5242881), "avatar_too_large"),
    ]:
        response = await upload(data)
        assert response.status_code == 422
        assert response.json()["error"]["code"] == code
        assert (await client.get(url)).json()["avatar_url"] == second
        assert (await client.get(second)).content == png
    heic = b"\x00\x00\x00\x14ftypmif1\x00\x00\x00\x00heic"
    new = (await upload(heic)).json()["avatar_url"]
    client.headers.clear()
    assert ".heic?v=" in new
    assert (await client.get(new)).content == heic
    assert (await client.get(first)).status_code == 404
    assert len(list((tmp_path / "avatars").iterdir())) == 1


async def test_local_directory(
    app: FastAPI, account: dict[str, str], monkeypatch: pytest.MonkeyPatch
) -> None:
    from app import local

    monkeypatch.setattr(local, "local_settings", lambda: app.state.settings)
    directory = local.create_local_app()
    directory.state.session_factory = app.state.session_factory
    assert "/local/users" not in directory.openapi()["paths"]
    async with AsyncClient(
        transport=ASGITransport(app=directory), base_url="http://test"
    ) as api:
        assert (await api.get("/local/users")).status_code == 401
        result = (await api.post(REGISTER, json=account)).json()
        headers = {"Authorization": "Bearer " + result["access_token"]}
        rows = (await api.get("/local/users", headers=headers)).json()
        for row in rows:
            assert set(row) == {"id", "username", "full_name", "avatar_url"}
            assert row["id"] != result["user"]["id"]
