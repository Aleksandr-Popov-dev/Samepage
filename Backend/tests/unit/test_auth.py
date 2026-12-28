import secrets
from datetime import UTC, datetime, timedelta
from pathlib import Path
from unittest.mock import MagicMock, patch
from uuid import uuid4

import jwt
import pytest
from argon2 import PasswordHasher, Type, extract_parameters
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.domain.errors import DomainError, ErrorCode
from app.models import User
from app.repositories.auth import AuthRepository
from app.services.auth import AuthService


@pytest.fixture
def repository() -> MagicMock:
    repo = MagicMock(spec=AuthRepository)
    repo.session = MagicMock(spec=AsyncSession)
    return repo


@pytest.fixture
def service(repository: MagicMock, tmp_path: Path) -> AuthService:
    config = Settings(
        database_url="postgresql://localhost/samepage",
        jwt_secret=secrets.token_hex(32),
        media_root=tmp_path,
        access_token_ttl_minutes=7,
        refresh_token_ttl_days=2,
    )
    return AuthService(repository, config)


async def test_unknown_login_checks_dummy_hash(
    service: AuthService, repository: MagicMock
) -> None:
    repository.by_username.return_value = None
    password = secrets.token_hex()
    with (
        patch.object(PasswordHasher, "verify", return_value=True) as verify,
        pytest.raises(DomainError) as error,
    ):
        await service.login("absent", password)
    assert error.value.code == ErrorCode.INVALID_CREDENTIALS
    verify.assert_called_once()
    dummy, candidate = verify.call_args.args
    assert extract_parameters(dummy).type == Type.ID
    assert candidate == password
    repository.by_email.assert_not_awaited()
    repository.add_refresh_token.assert_not_called()


async def test_login_uses_settings_and_profile(
    service: AuthService, repository: MagicMock
) -> None:
    password = secrets.token_hex()
    user = User(
        id=uuid4(),
        email="Reader@example.com",
        username="Reader",
        password_hash=PasswordHasher().hash(password),
        full_name="Иван",
        avatar_path="avatars/photo.jpg",
    )
    repository.by_email.return_value = user
    start = datetime.now(UTC)
    result = await service.login(user.email, password)
    end = datetime.now(UTC)
    repository.by_username.assert_not_awaited()
    assert result.user.full_name == user.full_name
    assert result.user.avatar_url == (
        f"{str(service.settings.media_base_url).rstrip('/')}/{user.avatar_path}"
    )
    assert result.expires_in == 420
    claims = jwt.decode(
        result.access_token,
        service.settings.jwt_secret.get_secret_value(),
        algorithms=["HS256"],
    )
    assert claims["exp"] - claims["iat"] == 420
    expiry = repository.add_refresh_token.call_args.kwargs["expires_at"]
    assert start <= expiry - timedelta(days=2) <= end


@pytest.mark.parametrize(
    ("email_taken", "code"),
    [(True, ErrorCode.EMAIL_TAKEN), (False, ErrorCode.USERNAME_TAKEN)],
)
async def test_registration_conflict(
    service: AuthService,
    repository: MagicMock,
    email_taken: bool,
    code: ErrorCode,
) -> None:
    repository.insert_user.return_value = None
    repository.by_email.return_value = User() if email_taken else None
    with pytest.raises(DomainError) as error:
        await service.register("a@example.com", "reader", secrets.token_hex())
    assert error.value.code == code
    repository.add_refresh_token.assert_not_called()
