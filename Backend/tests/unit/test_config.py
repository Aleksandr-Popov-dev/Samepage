import secrets
from pathlib import Path

import pytest
from pydantic import ValidationError

from app.core.config import Settings, database_url


@pytest.fixture(autouse=True)
def environment(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    monkeypatch.chdir(tmp_path)
    for name in Settings.model_fields:
        monkeypatch.delenv(name.upper(), raising=False)
    monkeypatch.setenv("DATABASE_URL", "postgresql://localhost/samepage")
    monkeypatch.setenv("JWT_SECRET", secrets.token_hex(16))
    monkeypatch.setenv("MEDIA_ROOT", str(tmp_path))


def test_defaults_and_overrides(monkeypatch: pytest.MonkeyPatch) -> None:
    settings = Settings()
    url = database_url(settings.database_url)
    assert url.drivername == "postgresql+asyncpg"
    assert settings.test_database_url is None
    assert settings.access_token_ttl_minutes == 15
    assert settings.refresh_token_ttl_days == 30
    assert settings.max_book_size_bytes == 20_971_520
    assert str(settings.media_base_url) == "http://localhost:8000/media"
    monkeypatch.setenv("MAX_BOOK_SIZE_BYTES", "128")
    assert Settings().max_book_size_bytes == 128


@pytest.mark.parametrize("name", ["DATABASE_URL", "JWT_SECRET", "MEDIA_ROOT"])
def test_required(name: str, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv(name)
    with pytest.raises(ValidationError):
        Settings()


@pytest.mark.parametrize(
    ("name", "value"),
    [
        ("JWT_SECRET", secrets.token_hex(15)),
        ("DATABASE_URL", "sqlite:///samepage"),
        ("DATABASE_URL", "postgresql://localhost/"),
        ("MEDIA_ROOT", ""),
        ("MEDIA_BASE_URL", "invalid"),
        ("ACCESS_TOKEN_TTL_MINUTES", "0"),
        ("REFRESH_TOKEN_TTL_DAYS", "-1"),
        ("MAX_BOOK_SIZE_BYTES", "0"),
    ],
)
def test_invalid_setting(
    name: str, value: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv(name, value)
    with pytest.raises(ValidationError) as error:
        Settings()
    if name == "JWT_SECRET":
        assert value not in str(error.value)


def test_secrets_hidden(monkeypatch: pytest.MonkeyPatch) -> None:
    password = secrets.token_hex()
    monkeypatch.setenv("DATABASE_URL", f"postgresql://app:{password}@db/books")
    settings = Settings()
    assert password not in repr(settings)
    assert settings.jwt_secret.get_secret_value() not in repr(settings)


def test_separate_test_database(monkeypatch: pytest.MonkeyPatch) -> None:
    with pytest.raises(ValueError, match="TEST_DATABASE_URL"):
        Settings().for_tests()
    monkeypatch.setenv(
        "TEST_DATABASE_URL", "postgresql+asyncpg://tester@127.0.0.1/samepage"
    )
    with pytest.raises(ValueError, match="отдельная"):
        Settings().for_tests()
    monkeypatch.setenv(
        "TEST_DATABASE_URL", "postgresql://localhost/samepage_test"
    )
    settings = Settings()
    assert settings.for_tests().database_url == settings.test_database_url
    assert settings.database_url != settings.test_database_url
