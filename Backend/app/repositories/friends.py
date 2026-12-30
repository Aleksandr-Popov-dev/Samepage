from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import FriendRequest, User
from app.repositories.pagination import page_query


class FriendsRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def lock_pair(self, first: UUID, second: UUID) -> FriendRequest | None:
        low, high = sorted((first, second))
        # Пока строки запроса нет, синхронизируем отправителей по пользователям.
        await self.session.execute(
            select(User.id).where(User.id.in_((low, high)))
            .order_by(User.id).with_for_update()
        )
        return await self.session.scalar(
            select(FriendRequest).where(
                func.least(FriendRequest.sender_id, FriendRequest.receiver_id) == low,
                func.greatest(FriendRequest.sender_id, FriendRequest.receiver_id) == high,
            ).with_for_update()
        )

    async def received(self, uid: UUID, request_id: UUID) -> FriendRequest | None:
        return await self.session.scalar(
            select(FriendRequest).where(
                FriendRequest.id == request_id, FriendRequest.receiver_id == uid
            ).with_for_update()
        )

    async def add(self, row: FriendRequest) -> None:
        self.session.add(row)
        await self.session.flush()

    async def pending(
        self, uid: UUID, incoming: bool, limit: int, offset: int
    ) -> tuple[int, list[tuple[FriendRequest, User]]]:
        owner, peer = FriendRequest.receiver_id, FriendRequest.sender_id
        if not incoming:
            owner, peer = peer, owner
        filters = (owner == uid, FriendRequest.status == "pending")
        total = await self.session.scalar(
            select(func.count()).select_from(FriendRequest).where(*filters)
        )
        query = page_query(
            select(FriendRequest, User).join(User, peer == User.id).where(*filters),
            FriendRequest.created_at.desc(), FriendRequest.id,
            limit=limit, offset=offset,
        )
        return total or 0, [(r, u) for r, u in await self.session.execute(query)]
