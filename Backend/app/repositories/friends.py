from uuid import UUID

from sqlalchemy import and_, case, delete, func, or_, select, true
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Book, FriendRequest, Recommendation, User, UserBook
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

    async def profiles(
        self, uid: UUID, limit: int, offset: int, term: str | None = None,
        target: UUID | None = None,
    ) -> tuple[int, list[tuple[User, str, UserBook | None, Book | None]]]:
        sender, receiver = FriendRequest.sender_id, FriendRequest.receiver_id
        status = FriendRequest.status
        relationship = case(
            (status == "accepted", "friend"),
            (and_(status == "pending", sender == uid), "outgoing"),
            (status == "pending", "incoming"),
            else_="none",
        )
        pair = or_(
            and_(sender == uid, receiver == User.id),
            and_(receiver == uid, sender == User.id),
        )
        matches = select(User.id, relationship.label("relation")).outerjoin(
            FriendRequest, pair
        ).where(User.id != uid)
        if target is not None:
            matches = matches.where(User.id == target)
        elif term is None:
            matches = matches.where(status == "accepted")
        else:
            matches = matches.where(or_(
                User.username.istartswith(term, autoescape=True),
                User.full_name.icontains(term, autoescape=True),
            ))
        peers = matches.cte("peers")
        page = page_query(
            select(User.id, peers.c.relation).join(peers, peers.c.id == User.id),
            User.username, User.id, limit=limit, offset=offset,
        ).subquery()
        # Отдельная строка счётчика сохраняет total даже за концом списка.
        count = select(func.count().label("total")).select_from(peers).subquery()
        current = (
            select(UserBook.id)
            .where(UserBook.user_id == User.id, UserBook.status == "reading")
            .order_by(UserBook.updated_at.desc(), UserBook.id.desc())
            .limit(1).correlate(User).scalar_subquery()
        )
        query = (
            select(count.c.total, User, page.c.relation, UserBook, Book)
            .select_from(count).outerjoin(page, true())
            .outerjoin(User, User.id == page.c.id)
            .outerjoin(UserBook, and_(page.c.relation == "friend", UserBook.id == current))
            .outerjoin(Book, Book.id == UserBook.book_id)
            .order_by(User.username, User.id)
        )
        rows = (await self.session.execute(query)).all()
        return rows[0][0], [
            (u, relation, e, b) for _, u, relation, e, b in rows if u is not None
        ]

    async def remove(self, row: FriendRequest) -> set[UUID]:
        ids = (row.sender_id, row.receiver_id)
        deleted = await self.session.scalars(
            delete(Recommendation)
            .where(
                Recommendation.sender_id.in_(ids),
                Recommendation.receiver_id.in_(ids),
                Recommendation.status == "pending",
            )
            .returning(Recommendation.book_id)
        )
        await self.session.delete(row)
        await self.session.flush()
        return set(deleted)
