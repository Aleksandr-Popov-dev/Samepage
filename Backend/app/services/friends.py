from datetime import UTC, datetime
from uuid import UUID

from app.domain.errors import DomainError, ErrorCode
from app.models import FriendRequest, User
from app.repositories.friends import FriendsRepository
from app.repositories.library import LibraryRepository
from app.schemas.common import Page
from app.schemas.friends import (
    FriendBook,
    FriendInfo,
    RequestInfo,
    RequestQuery,
    UserProfile,
)
from app.services.auth import AuthService
from app.services.covers import cleanup


class FriendsService:
    def __init__(self, repository: FriendsRepository, auth: AuthService) -> None:
        self.repository = repository
        self.auth = auth

    def info(self, row: FriendRequest, user: User, peer: User) -> RequestInfo:
        sender, receiver = (user, peer) if user.id == row.sender_id else (peer, user)
        return RequestInfo(
            id=row.id, sender=self.auth.public_profile(sender),
            receiver=self.auth.public_profile(receiver), status=row.status,
            created_at=row.created_at, responded_at=row.responded_at,
        )

    async def send(self, user: User, username: str) -> RequestInfo:
        async with self.repository.session.begin():
            peer = await self.auth.repository.by_username(username)
            if peer is None:
                raise DomainError(ErrorCode.USER_NOT_FOUND)
            if peer.id == user.id:
                raise DomainError(ErrorCode.SELF_FRIEND_REQUEST)
            row = await self.repository.lock_pair(user.id, peer.id)
            if row is None:
                row = FriendRequest(
                    sender_id=user.id, receiver_id=peer.id, status="pending"
                )
                await self.repository.add(row)
            elif row.status == "accepted":
                raise DomainError(ErrorCode.ALREADY_FRIENDS)
            elif row.status == "rejected":
                row.sender_id, row.receiver_id = user.id, peer.id
                row.status = "pending"
                row.created_at = datetime.now(UTC)
                row.responded_at = None
            elif row.sender_id == user.id:
                raise DomainError(ErrorCode.REQUEST_ALREADY_SENT)
            else:
                row.status = "accepted"
                row.responded_at = datetime.now(UTC)
            return self.info(row, user, peer)

    async def respond(
        self, user: User, request_id: UUID, accept: bool
    ) -> RequestInfo:
        async with self.repository.session.begin():
            row = await self.repository.received(user.id, request_id)
            if row is None:
                raise DomainError(ErrorCode.FRIEND_REQUEST_NOT_FOUND)
            if row.status != "pending":
                raise DomainError(ErrorCode.FRIEND_REQUEST_ALREADY_HANDLED)
            peer = await self.auth.repository.by_id(row.sender_id)
            if peer is None:
                raise DomainError(ErrorCode.USER_NOT_FOUND)
            row.status = "accepted" if accept else "rejected"
            row.responded_at = datetime.now(UTC)
            return self.info(row, user, peer)

    async def requests(self, user: User, query: RequestQuery) -> Page[RequestInfo]:
        async with self.repository.session.begin():
            total, rows = await self.repository.pending(
                user.id, query.direction == "incoming", query.limit, query.offset
            )
            return Page[RequestInfo](
                items=[self.info(row, user, peer) for row, peer in rows],
                total=total, limit=query.limit, offset=query.offset,
            )

    async def friends(self, user: User, limit: int, offset: int) -> Page[FriendInfo]:
        page = await self.profiles(user, limit, offset)
        return Page[FriendInfo](
            items=[FriendInfo(user=p.user, current_book=p.current_book) for p in page.items],
            total=page.total, limit=limit, offset=offset,
        )

    async def profile(self, user: User, target: UUID) -> UserProfile:
        page = await self.profiles(user, 1, 0, target=target)
        if not page.items:
            raise DomainError(ErrorCode.USER_NOT_FOUND)
        return page.items[0]

    async def profiles(
        self, user: User, limit: int, offset: int, term: str | None = None,
        target: UUID | None = None,
    ) -> Page[UserProfile]:
        async with self.repository.session.begin():
            total, rows = await self.repository.profiles(user.id, limit, offset, term, target)
            items = []
            for peer, relation, entry, book in rows:
                current = None
                if relation == "friend" and entry is not None and book is not None:
                    current = FriendBook(
                        book_id=book.id, title=book.title, author=book.author,
                        progress=entry.progress, updated_at=entry.updated_at,
                    )
                items.append(UserProfile(
                    user=self.auth.public_profile(peer), current_book=current,
                    relationship=relation,
                ))
            return Page[UserProfile](
                items=items, total=total, limit=limit, offset=offset
            )

    async def remove(self, user: User, target: UUID) -> None:
        async with self.repository.session.begin():
            row = await self.repository.lock_pair(user.id, target)
            if row is None or row.status != "accepted":
                raise DomainError(ErrorCode.NOT_FRIENDS)
            affected = await self.repository.remove(row)
            library = LibraryRepository(self.repository.session)
            for book_id in sorted(affected):
                await library.delete_unreferenced(book_id)
        await cleanup(self.auth.settings.media_root, library.removed_covers)
