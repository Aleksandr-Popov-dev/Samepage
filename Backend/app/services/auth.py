import asyncio
import logging
import secrets
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from app.core.config import Settings
from app.core.security import (
    access_user_id,
    create_access_token,
    hash_password,
    hash_refresh_token,
    verify_password,
)
from app.domain.avatar import avatar_extension
from app.domain.errors import DomainError, ErrorCode
from app.models import RefreshToken, User
from app.repositories.auth import AuthRepository
from app.schemas.auth import AuthResponse, UserMe, UserPublic
from app.services.avatar import AvatarFile

logger = logging.getLogger(__name__)
RETRY_WINDOW = timedelta(seconds=30)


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
            return await self._issue_pair(user, datetime.now(UTC))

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
            return await self._issue_pair(user, datetime.now(UTC))

    async def current_user(self, access_token: str) -> User:
        user_id = access_user_id(
            access_token, self.settings.jwt_secret.get_secret_value()
        )
        async with self.repository.session.begin():
            user = await self.repository.by_id(user_id)
            if user is None:
                raise DomainError(ErrorCode.INVALID_TOKEN)
            return user

    async def refresh(self, refresh_token: str) -> AuthResponse:
        async with self.repository.session.begin():
            session = await self.repository.lock_session(
                hash_refresh_token(refresh_token)
            )
            if session is None:
                raise DomainError(ErrorCode.INVALID_REFRESH_TOKEN)
            user, token = session
            now = datetime.now(UTC)
            target = await self._rotation_target(token, now)
            if target is not None:
                target.revoked_at = now
                return await self._issue_pair(user, now, token)

            await self.repository.revoke_family(token.family_id, now)

        # Отзыв семейства должен зафиксироваться до ответа 401.
        raise DomainError(ErrorCode.INVALID_REFRESH_TOKEN)

    async def logout(self, refresh_token: str) -> None:
        async with self.repository.session.begin():
            session = await self.repository.lock_session(
                hash_refresh_token(refresh_token)
            )
            if session is not None:
                _, token = session
                await self.repository.revoke_family(
                    token.family_id, datetime.now(UTC)
                )

    async def _rotation_target(
        self, token: RefreshToken, now: datetime
    ) -> RefreshToken | None:
        if token.revoked_at is None:
            if token.expires_at <= now:
                raise DomainError(ErrorCode.INVALID_REFRESH_TOKEN)
            return token
        if token.replaced_by_id is None:
            raise DomainError(ErrorCode.INVALID_REFRESH_TOKEN)

        # При повторе отзываем замену, сохраняя исходное время отзыва.
        if now - token.revoked_at > RETRY_WINDOW or token.expires_at <= now:
            return None
        replacement = await self.repository.refresh_by_id(token.replaced_by_id)
        if (
            replacement is None
            or replacement.family_id != token.family_id
            or replacement.revoked_at is not None
            or replacement.expires_at <= now
        ):
            return None
        return replacement

    async def _issue_pair(
        self,
        user: User,
        now: datetime,
        previous: RefreshToken | None = None,
    ) -> AuthResponse:
        expires_in = self.settings.access_token_ttl_minutes * 60
        access = create_access_token(
            user.id,
            now,
            expires_in,
            self.settings.jwt_secret.get_secret_value(),
        )
        refresh = secrets.token_urlsafe(32)
        refresh_ttl = timedelta(days=self.settings.refresh_token_ttl_days)
        token_id = await self.repository.add_refresh_token(
            user_id=user.id,
            family_id=previous.family_id if previous else uuid4(),
            token_hash=hash_refresh_token(refresh),
            expires_at=now + refresh_ttl,
        )
        if previous is not None:
            previous.replaced_by_id = token_id
        return AuthResponse(
            access_token=access,
            refresh_token=refresh,
            expires_in=expires_in,
            user=self.profile(user),
        )

    def profile(self, user: User) -> UserMe:
        return UserMe(email=user.email, **self.public_profile(user).model_dump())

    async def others(self, user: User) -> list[UserPublic]:
        async with self.repository.session.begin():
            users = await self.repository.others(user.id)
            return [self.public_profile(other) for other in users]

    def public_profile(self, user: User) -> UserPublic:
        avatar_url = None
        if user.avatar_path:
            base = str(self.settings.media_base_url).rstrip("/")
            version = user.updated_at.timestamp()
            avatar_url = f"{base}/{user.avatar_path}?v={version}"
        return UserPublic(
            id=user.id,
            username=user.username,
            full_name=user.full_name,
            avatar_url=avatar_url,
        )

    async def update_name(self, user: User, name: str) -> UserMe:
        async with self.repository.session.begin():
            user = await self.repository.lock_user(user.id)
            user.full_name = name
            user.updated_at = datetime.now(UTC)
            return self.profile(user)

    async def replace_avatar(self, user: User, data: bytes) -> UserMe:
        extension = avatar_extension(data)
        root = self.settings.media_root
        path = f"avatars/{user.id}.{extension}"
        file = AvatarFile(root, path)
        installed = False
        try:
            async with self.repository.session.begin():
                user = await self.repository.lock_user(user.id)
                previous = user.avatar_path
                user.avatar_path = path
                user.updated_at = datetime.now(UTC)
                await asyncio.to_thread(file.install, data)
                installed = True
                result = self.profile(user)
        except BaseException:
            if installed:
                await asyncio.to_thread(file.rollback)
            raise

        try:
            await asyncio.to_thread(file.backup.unlink, missing_ok=True)
            if previous and previous != path:
                # Параллельная загрузка могла вернуть прежнее расширение.
                async with self.repository.session.begin():
                    current = await self.repository.lock_user(user.id)
                    if current.avatar_path != previous:
                        old = root / previous
                        await asyncio.to_thread(old.unlink, missing_ok=True)
        except OSError:
            logger.warning("Не удалось удалить прежний файл аватара")
        return result
