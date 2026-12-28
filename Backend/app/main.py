from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from asyncpg import PostgresError
from fastapi import FastAPI
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import async_sessionmaker

from app.api.errors import register_error_handlers
from app.api.v1.router import router
from app.core.config import Settings
from app.core.logging import configure_logging
from app.db.session import create_engine
from app.repositories.database import DatabaseRepository
from app.services.database import check_database


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    engine = create_engine(app.state.settings)
    try:
        sessions = async_sessionmaker(engine, expire_on_commit=False)
        try:
            async with sessions() as session:
                await check_database(DatabaseRepository(session))
        except (OSError, PostgresError, SQLAlchemyError) as exc:
            raise RuntimeError(
                f"Ошибка подключения к PostgreSQL ({type(exc).__name__})"
            ) from None
        app.state.session_factory = sessions
        yield
    finally:
        await engine.dispose()


def create_app(settings: Settings | None = None) -> FastAPI:
    configure_logging()
    app = FastAPI(title="SamePage", lifespan=lifespan)
    app.state.settings = settings or Settings()
    register_error_handlers(app)
    app.include_router(router)
    return app
