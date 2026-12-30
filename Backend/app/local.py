"""Explicit entry points for the local Compose stack only."""

import asyncio
import logging
import os

from fastapi import FastAPI
from sqlalchemy.ext.asyncio import async_sessionmaker

from app.api.dependencies.auth import Auth, CurrentUser
from app.core.config import Settings, database_url
from app.core.security import hash_password, verify_password
from app.db.session import create_engine
from app.main import create_app
from app.repositories.auth import AuthRepository
from app.schemas.auth import UserPublic
from app.services.auth import AuthService

NAMES = ("bot01", "bot02")


def local_settings() -> Settings:
    settings = Settings()
    url = database_url(settings.database_url)
    if (
        os.getenv("SAMEPAGE_LOCAL") != "1"
        or url.host != "db"
        or url.database != "samepage"
        or url.query
        or (settings.test_database_url and
            database_url(settings.test_database_url).database == url.database)
    ):
        raise RuntimeError("Нужна локальная база разработки Compose")
    return settings


def create_local_app() -> FastAPI:
    app = create_app(local_settings())

    @app.get("/local/users", include_in_schema=False)
    async def users(user: CurrentUser, auth: Auth) -> list[UserPublic]:
        return await auth.others(user)

    return app


async def prepare(repo: AuthRepository, password: str) -> None:
    if len(password) < 8:
        raise ValueError("Укажите BOT_PASSWORD")
    async with repo.session.begin():
        for name in NAMES:
            email, username = f"{name}@mail.ru", f"{name}username"
            user = await repo.by_email(email)
            if user is None:
                user = await repo.insert_user(
                    email, username, await hash_password(password)
                )
                if user is not None:
                    user.full_name = name
                    continue
            elif user.username == username and await verify_password(
                password, user.password_hash
            ):
                continue
            raise RuntimeError(f"Конфликт аккаунта {name}")


async def main() -> None:
    settings = local_settings()
    password = os.environ.pop("BOT_PASSWORD", "")
    engine = create_engine(settings)
    try:
        async with async_sessionmaker(engine, expire_on_commit=False)() as session:
            repo = AuthRepository(session)
            await prepare(repo, password)
            auth = AuthService(repo, settings)
            for name in NAMES:
                result = await auth.login(f"{name}@mail.ru", password)
                await auth.logout(result.refresh_token)
                logging.warning("Вход проверен для %s", name)
    finally:
        await engine.dispose()


if __name__ == "__main__":
    asyncio.run(main())
