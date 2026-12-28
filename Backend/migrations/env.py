import asyncio

from alembic import context
from sqlalchemy.engine import Connection

import app.models  # noqa: F401 — регистрация таблиц в Base.metadata
from app.core.config import Settings, database_url
from app.db.base import Base
from app.db.session import create_engine


def migrate(connection: Connection) -> None:
    context.configure(connection=connection, target_metadata=Base.metadata)
    with context.begin_transaction():
        context.run_migrations()


async def run_online(settings: Settings) -> None:
    engine = create_engine(settings)
    try:
        async with engine.connect() as connection:
            await connection.run_sync(migrate)
    finally:
        await engine.dispose()


settings = Settings()
if context.is_offline_mode():
    context.configure(
        url=database_url(settings.database_url),
        target_metadata=Base.metadata,
        literal_binds=True,
    )
    with context.begin_transaction():
        context.run_migrations()
else:
    asyncio.run(run_online(settings))
