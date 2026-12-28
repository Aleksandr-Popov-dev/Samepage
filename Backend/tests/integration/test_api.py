import logging
import secrets
from collections.abc import AsyncIterator
from copy import deepcopy
from uuid import UUID, uuid4

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import Integer, Uuid, column, func, select, values

from app import main
from app.api.dependencies.pagination import PageParams
from app.api.dependencies.session import Session
from app.core.config import Settings
from app.domain.errors import DomainError, ErrorCode
from app.repositories.pagination import page_query
from app.schemas.common import ApiModel, Page, UTCDateTime


class Payload(ApiModel):
    book_id: UUID
    updated_at: UTCDateTime


@pytest.fixture
async def client(
    settings: Settings, monkeypatch: pytest.MonkeyPatch
) -> AsyncIterator[AsyncClient]:
    router = deepcopy(main.router)
    monkeypatch.setattr(main, "router", router)

    @router.post("/probe")
    async def echo(body: Payload) -> Payload:
        return body

    @router.get("/probe/{code}")
    async def error(code: ErrorCode) -> None:
        raise DomainError(code)

    @router.post("/failure")
    async def failure(body: dict[str, str]) -> None:
        raise RuntimeError(body)

    @router.get("/probe")
    async def page(params: PageParams, session: Session) -> Page[UUID]:
        rows = values(column("id", Uuid), column("rank", Integer)).data(
            [(UUID(int=3), 2), (UUID(int=1), 1), (UUID(int=2), 2)]
        ).cte("records")
        total = await session.scalar(select(func.count()).select_from(rows))
        query = page_query(
            select(rows.c.id),
            rows.c.rank.desc(),
            rows.c.id,
            limit=params.limit,
            offset=params.offset,
        )
        items = (await session.scalars(query)).all()
        return Page(items=list(items), total=total, **params.model_dump())

    app = main.create_app(settings)
    async with app.router.lifespan_context(app):
        transport = ASGITransport(app=app, raise_app_exceptions=False)
        async with AsyncClient(
            transport=transport, base_url="http://test"
        ) as api:
            yield api


async def test_prefix_and_dates(client: AsyncClient) -> None:
    body = {"book_id": str(uuid4()), "updated_at": "2026-01-01T01:00:00+03:00"}
    assert (await client.post("/probe", json=body)).status_code == 404
    response = await client.post("/api/v1/probe", json=body)
    assert response.status_code == 200
    assert response.json() == {**body, "updated_at": "2025-12-31T22:00:00Z"}


@pytest.mark.parametrize(
    "change",
    [
        {"unexpected": True},
        {"book_id": "bad"},
        {"updated_at": "2026-01-01T00:00:00"},
        {"updated_at": 1767225600},
    ],
)
async def test_validation(
    client: AsyncClient, change: dict[str, object]
) -> None:
    body = {"book_id": str(uuid4()), "updated_at": "2026-01-01T01:00:00Z"}
    response = await client.post("/api/v1/probe", json={**body, **change})
    assert response.status_code == 422
    assert response.json() == {
        "error": {
            "code": "validation_error",
            "message": "Некорректные данные запроса",
        }
    }


@pytest.mark.parametrize(
    ("code", "message"),
    [
        ("not_authenticated", "Требуется вход"),
        ("token_expired", "Срок действия токена истёк"),
        ("invalid_token", "Недействительный токен"),
    ],
)
async def test_unauthorized(
    client: AsyncClient, code: str, message: str
) -> None:
    response = await client.get(f"/api/v1/probe/{code}")
    assert response.status_code == 401
    assert response.headers["WWW-Authenticate"] == "Bearer"
    assert response.json() == {"error": {"code": code, "message": message}}


async def test_malformed_json_and_http_errors(client: AsyncClient) -> None:
    response = await client.post(
        "/api/v1/probe",
        content=b"{",
        headers={"Content-Type": "application/json"},
    )
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"
    response = await client.delete("/api/v1/probe")
    assert response.status_code == 405
    assert "allow" in response.headers
    assert response.json()["error"]["code"] == "method_not_allowed"


async def test_safe_errors(
    client: AsyncClient, caplog: pytest.LogCaptureFixture
) -> None:
    caplog.set_level(logging.INFO, logger="uvicorn.access")
    token = secrets.token_hex()
    body = {"password": secrets.token_hex(), "text": "Полный текст главы"}
    headers = {"Authorization": f"Bearer {token}"}
    invalid = await client.post("/api/v1/probe", headers=headers, json=body)
    failure = await client.post("/api/v1/failure", headers=headers, json=body)
    assert invalid.status_code == 422
    assert failure.status_code == 500
    assert failure.json() == {
        "error": {
            "code": "internal_error",
            "message": "Внутренняя ошибка сервера",
        }
    }
    logging.getLogger("uvicorn.access").info("GET /?token=%s", token)
    try:
        raise RuntimeError(body)
    except RuntimeError:
        logging.getLogger("uvicorn.error").exception("Ошибка ASGI")
    assert "RuntimeError" in caplog.text
    for secret in (token, *body.values()):
        assert secret not in caplog.text + failure.text + invalid.text


@pytest.mark.parametrize(
    ("query", "limit", "offset", "items"),
    [
        ("", 50, 0, [2, 3, 1]),
        ("?limit=1", 1, 0, [2]),
        ("?limit=1&offset=1", 1, 1, [3]),
        ("?limit=100&offset=2", 100, 2, [1]),
        ("?offset=20", 50, 20, []),
    ],
)
async def test_page(
    client: AsyncClient, query: str, limit: int, offset: int, items: list[int]
) -> None:
    response = await client.get("/api/v1/probe" + query)
    assert response.status_code == 200
    assert response.json() == {
        "items": [str(UUID(int=item)) for item in items],
        "total": 3,
        "limit": limit,
        "offset": offset,
    }


@pytest.mark.parametrize(
    "query", ["limit=0", "limit=101", "offset=-1", "limit=x"]
)
async def test_invalid_page(client: AsyncClient, query: str) -> None:
    response = await client.get("/api/v1/probe?" + query)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"
