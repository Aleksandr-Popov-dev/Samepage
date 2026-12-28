import secrets
from unittest.mock import AsyncMock

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import func, select

from app.core.config import Settings, database_url
from app.main import create_app
from app.repositories.database import DatabaseRepository


def test_alembic(settings: Settings, monkeypatch: pytest.MonkeyPatch) -> None:
    url = settings.database_url.get_secret_value()
    monkeypatch.setenv("DATABASE_URL", url)
    config = Config("alembic.ini")
    command.upgrade(config, "head")
    command.check(config)


async def test_database_and_pool(settings: Settings) -> None:
    app = create_app(settings)
    async with app.router.lifespan_context(app):
        async with app.state.session_factory() as session:
            query = select(
                func.current_database(), func.current_setting("TimeZone")
            )
            name, timezone = (await session.execute(query)).one()
            assert name == database_url(settings.database_url).database
            assert timezone == "UTC"
            assert session.in_transaction()
            assert session.bind.sync_engine.hide_parameters
            pool = session.bind.pool
        assert not session.in_transaction()
        assert pool.checkedout() == 0
    assert pool.checkedin() == 0


async def test_startup_failure(
    settings: Settings, monkeypatch: pytest.MonkeyPatch
) -> None:
    secret = secrets.token_hex()
    monkeypatch.setattr(
        DatabaseRepository,
        "server_version",
        AsyncMock(side_effect=OSError(secret)),
    )
    app = create_app(settings)
    with pytest.raises(RuntimeError, match="PostgreSQL") as error:
        async with app.router.lifespan_context(app):
            pytest.fail("Запуск без БД")
    assert secret not in str(error.value)
    assert error.value.__suppress_context__
