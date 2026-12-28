from sqlalchemy.ext.asyncio import AsyncEngine, create_async_engine

from app.core.config import Settings, database_url


def create_engine(settings: Settings) -> AsyncEngine:
    return create_async_engine(
        database_url(settings.database_url),
        connect_args={"server_settings": {"timezone": "UTC"}},
        hide_parameters=True,
    )
