import secrets
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from app.core.config import Settings
from app.core.security import (
    create_access_token,
    hash_password,
    hash_refresh_token,
    verify_password,
)
from app.domain.errors import DomainError, ErrorCode
from app.models import User
from app.repositories.auth import AuthRepository
from app.schemas.auth import AuthResponse, UserMe


class AuthService:
    def __init__(self, repository: AuthRepository, settings: Settings) -> None:
        self.repository = repository
        self.settings = settings

    async def register(
        self, email: str, username: str, password: str
    ) -> AuthResponse:
        password_hash = await hash_password(password)
        async with self.repository.session.begin():
            user = await self.repository.insert_user(
                email, username, password_hash
            )
            if user is None:
                # После конфликта проверяем email первым независимо от индекса.
                if await self.repository.by_email(email) is not None:
                    raise DomainError(ErrorCode.EMAIL_TAKEN)
                raise DomainError(ErrorCode.USERNAME_TAKEN)
            return self._start_session(user)

    async def login(self, login: str, password: str) -> AuthResponse:
        async with self.repository.session.begin():
            if "\x00" in login:
                # PostgreSQL не принимает NUL даже в параметре поиска.
                user = None
            elif "@" in login:
                user = await self.repository.by_email(login)
            else:
                user = await self.repository.by_username(login)
            valid = await verify_password(
                password, user.password_hash if user else None
            )
            if user is None or not valid:
                raise DomainError(ErrorCode.INVALID_CREDENTIALS)
            return self._start_session(user)

    def _start_session(self, user: User) -> AuthResponse:
        now = datetime.now(UTC)
        expires_in = self.settings.access_token_ttl_minutes * 60
        access = create_access_token(
            user.id,
            now,
            expires_in,
            self.settings.jwt_secret.get_secret_value(),
        )
        refresh = secrets.token_urlsafe(32)
        refresh_ttl = timedelta(days=self.settings.refresh_token_ttl_days)
        self.repository.add_refresh_token(
            user_id=user.id,
            family_id=uuid4(),
            token_hash=hash_refresh_token(refresh),
            expires_at=now + refresh_ttl,
        )
        avatar_url = None
        if user.avatar_path:
            base = str(self.settings.media_base_url).rstrip("/")
            avatar_url = f"{base}/{user.avatar_path}"
        return AuthResponse(
            access_token=access,
            refresh_token=refresh,
            expires_in=expires_in,
            user=UserMe(
                id=user.id,
                email=user.email,
                username=user.username,
                full_name=user.full_name,
                avatar_url=avatar_url,
            ),
        )
