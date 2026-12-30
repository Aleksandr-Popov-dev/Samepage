from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import RefreshToken, User


class AuthRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def insert_user(
        self, email: str, username: str, password_hash: str
    ) -> User | None:
        statement = (
            insert(User)
            .values(
                email=email, username=username, password_hash=password_hash
            )
            .on_conflict_do_nothing()
            .returning(User)
        )
        return await self.session.scalar(statement)

    async def by_email(self, email: str) -> User | None:
        query = select(User).where(func.lower(User.email) == func.lower(email))
        return await self.session.scalar(query)

    async def by_username(self, username: str) -> User | None:
        query = select(User).where(
            func.lower(User.username) == func.lower(username)
        )
        return await self.session.scalar(query)

    async def by_id(self, user_id: UUID) -> User | None:
        return await self.session.get(User, user_id)

    async def add_refresh_token(
        self,
        user_id: UUID,
        family_id: UUID,
        token_hash: str,
        expires_at: datetime,
    ) -> UUID:
        token = RefreshToken(
            user_id=user_id,
            family_id=family_id,
            token_hash=token_hash,
            expires_at=expires_at,
        )
        self.session.add(token)
        # Новая запись должна существовать до обновления внешнего ключа.
        await self.session.flush()
        return token.id

    async def lock_session(
        self, token_hash: str
    ) -> tuple[User, RefreshToken] | None:
        # Старый и новый токены блокируют одну строку. Читаем состояние
        # отдельным запросом после ожидания конкурентной транзакции.
        owner = await self.session.scalar(
            select(User)
            .join(RefreshToken)
            .where(RefreshToken.token_hash == token_hash)
            .with_for_update(of=User)
        )
        if owner is None:
            return None
        token = await self.session.scalar(
            select(RefreshToken).where(RefreshToken.token_hash == token_hash)
        )
        return (owner, token) if token is not None else None

    async def refresh_by_id(self, token_id: UUID) -> RefreshToken | None:
        return await self.session.get(RefreshToken, token_id)

    async def revoke_family(self, family_id: UUID, now: datetime) -> None:
        await self.session.execute(
            update(RefreshToken)
            .where(
                RefreshToken.family_id == family_id,
                RefreshToken.revoked_at.is_(None),
            )
            .values(revoked_at=now)
        )

    async def lock_user(self, user_id: UUID) -> User:
        query = (
            select(User).where(User.id == user_id).with_for_update()
            .execution_options(populate_existing=True)
        )
        return (await self.session.scalars(query)).one()

    async def others(self, user_id: UUID) -> list[User]:
        query = select(User).where(User.id != user_id).order_by(User.username)
        return list(await self.session.scalars(query))
