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
from app.models import RefreshToken, User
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
    repository.add_refresh_token.assert_not_awaited()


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
        updated_at=datetime.now(UTC),
    )
    repository.by_email.return_value = user
    start = datetime.now(UTC)
    result = await service.login(user.email, password)
    end = datetime.now(UTC)
    repository.by_username.assert_not_awaited()
    assert result.user.full_name == user.full_name
    assert result.user.avatar_url == (
        f"{str(service.settings.media_base_url).rstrip('/')}/{user.avatar_path}"
        f"?v={user.updated_at.timestamp()}"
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
    repository.add_refresh_token.assert_not_awaited()


@pytest.mark.parametrize(
    ("elapsed", "allowed"),
    [
        (timedelta(seconds=29, microseconds=999999), True),
        (timedelta(seconds=30), True),
        (timedelta(seconds=30, microseconds=1), False),
    ],
)
async def test_refresh_retry_boundary(
    service: AuthService,
    repository: MagicMock,
    elapsed: timedelta,
    allowed: bool,
) -> None:
    now = datetime.now(UTC)
    user = User(
        id=uuid4(), email="a@example.com", username="abc", full_name=""
    )
    family_id = uuid4()
    replacement = RefreshToken(
        id=uuid4(), family_id=family_id, expires_at=now + timedelta(days=1)
    )
    old = RefreshToken(
        family_id=family_id,
        revoked_at=now - elapsed,
        replaced_by_id=replacement.id,
        expires_at=now + timedelta(days=1),
    )
    repository.lock_session.return_value = (user, old)
    repository.refresh_by_id.return_value = replacement
    repository.add_refresh_token.return_value = uuid4()
    with patch("app.services.auth.datetime") as clock:
        clock.now.return_value = now
        if allowed:
            pair = await service.refresh(secrets.token_urlsafe())
            assert pair.user.id == user.id
            assert old.revoked_at == now - elapsed
            assert replacement.revoked_at == now
            assert (
                old.replaced_by_id == repository.add_refresh_token.return_value
            )
            values = repository.add_refresh_token.call_args.kwargs
            assert values["family_id"] == family_id
            assert values["expires_at"] == now + timedelta(days=2)
            repository.revoke_family.assert_not_awaited()
        else:
            with pytest.raises(DomainError) as error:
                await service.refresh(secrets.token_urlsafe())
            assert error.value.code == ErrorCode.INVALID_REFRESH_TOKEN
            repository.revoke_family.assert_awaited_once_with(family_id, now)
            repository.add_refresh_token.assert_not_awaited()


async def test_expiry_is_exclusive(
    service: AuthService, repository: MagicMock
) -> None:
    now = datetime.now(UTC)
    repository.lock_session.return_value = (
        User(),
        RefreshToken(expires_at=now),
    )
    with patch("app.services.auth.datetime") as clock:
        clock.now.return_value = now
        with pytest.raises(DomainError) as error:
            await service.refresh(secrets.token_urlsafe())
    assert error.value.code == ErrorCode.INVALID_REFRESH_TOKEN
    repository.add_refresh_token.assert_not_awaited()


@pytest.mark.parametrize("missing", ["sub", "type", "iat", "exp"])
async def test_access_requires_all_claims(
    service: AuthService, repository: MagicMock, missing: str
) -> None:
    issued = int(datetime.now(UTC).timestamp())
    claims = {
        "sub": str(uuid4()),
        "type": "access",
        "iat": issued,
        "exp": issued + 60,
    }
    del claims[missing]
    token = jwt.encode(
        claims,
        service.settings.jwt_secret.get_secret_value(),
        algorithm="HS256",
    )
    with pytest.raises(DomainError) as error:
        await service.current_user(token)
    assert error.value.code == ErrorCode.INVALID_TOKEN
    repository.by_id.assert_not_awaited()


def test_profile_without_optional_details(service: AuthService) -> None:
    user = User(id=uuid4(), email="a@example.org", username="reader", full_name="")
    assert service.profile(user).model_dump() == {
        "id": user.id, "email": user.email, "username": "reader",
        "full_name": "", "avatar_url": None,
    }


async def test_avatar_commit_failure(
    service: AuthService, repository: MagicMock, tmp_path: Path
) -> None:
    user = User(id=uuid4(), email="a@b.co", username="abc", full_name="")
    user.avatar_path = f"avatars/{user.id}.jpg"
    path = tmp_path / user.avatar_path
    path.parent.mkdir()
    path.write_bytes(b"previous")
    repository.lock_user.return_value = user
    repository.session.begin.return_value.__aexit__.side_effect = RuntimeError("commit")
    jpeg = b"\xff\xd8\xff\xda" + bytes(5242880 - 6) + b"\xff\xd9"
    with pytest.raises(RuntimeError, match="commit"):
        await service.replace_avatar(user, jpeg)
    assert path.read_bytes() == b"previous"
    assert list(tmp_path.iterdir()) == [path.parent]
