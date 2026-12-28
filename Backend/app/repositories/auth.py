from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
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

    def add_refresh_token(
        self,
        user_id: UUID,
        family_id: UUID,
        token_hash: str,
        expires_at: datetime,
    ) -> None:
        self.session.add(
            RefreshToken(
                user_id=user_id,
                family_id=family_id,
                token_hash=token_hash,
                expires_at=expires_at,
            )
        )
