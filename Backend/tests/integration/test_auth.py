import asyncio
import hashlib
import logging
import secrets
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import jwt
import pytest
from alembic import command
from alembic.config import Config
from argon2 import PasswordHasher, Type, extract_parameters
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, select

from app.core.config import Settings
from app.main import create_app
from app.models import RefreshToken, User
from app.repositories.auth import AuthRepository

REGISTER = "/api/v1/auth/register"
LOGIN = "/api/v1/auth/login"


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

        def fail(self: AuthRepository, **kwargs: object) -> None:
            raise RuntimeError("Ошибка сохранения сессии")

        context.setattr(AuthRepository, "add_refresh_token", fail)
        response = await client.post(REGISTER, json=account)
        assert response.status_code == 500
        assert response.json()["error"]["code"] == "internal_error"

    assert (await client.post(REGISTER, json=account)).status_code == 201
