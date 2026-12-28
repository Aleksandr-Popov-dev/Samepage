from pathlib import Path
from typing import Self

from pydantic import Field, HttpUrl, PositiveInt, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import URL, make_url
from sqlalchemy.exc import ArgumentError


def database_url(value: SecretStr) -> URL:
    try:
        url = make_url(value.get_secret_value())
    except (ArgumentError, ValueError):
        raise ValueError("Некорректный адрес PostgreSQL") from None
    if (
        url.drivername not in {"postgresql", "postgresql+asyncpg"}
        or not url.database
        or {"database", "dbname", "dsn"}.intersection(url.query)
    ):
        raise ValueError("Укажите адрес PostgreSQL с именем базы в пути")
    return url.set(drivername="postgresql+asyncpg")


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env", env_file_encoding="utf-8", hide_input_in_errors=True
    )

    database_url: SecretStr
    test_database_url: SecretStr | None = None
    jwt_secret: SecretStr = Field(min_length=32)
    access_token_ttl_minutes: PositiveInt = 15
    refresh_token_ttl_days: PositiveInt = 30
    max_book_size_bytes: PositiveInt = 20_971_520
    media_root: Path
    media_base_url: HttpUrl = HttpUrl("http://localhost:8000/media")

    @field_validator("database_url", "test_database_url")
    @classmethod
    def validate_url(cls, value: SecretStr | None) -> SecretStr | None:
        if value is not None:
            database_url(value)
        return value

    @field_validator("media_root", mode="before")
    @classmethod
    def check_media_root(cls, value: str | Path) -> str | Path:
        if not str(value).strip():
            raise ValueError("Укажите папку для аватаров")
        return value

    def for_tests(self) -> Self:
        if self.test_database_url is None:
            raise ValueError("Для тестов нужен TEST_DATABASE_URL")
        test_url = database_url(self.test_database_url)
        if test_url.database == database_url(self.database_url).database:
            raise ValueError("Для тестов нужна отдельная база данных")
        return self.model_copy(update={"database_url": self.test_database_url})
