from datetime import UTC, datetime
from uuid import UUID

from app.domain.book_status import BookStatus
from app.domain.errors import (
    DomainError,
    ErrorCode,
    LibraryBookNotFound,
    RecommendationForbidden,
)
from app.models import Book, Recommendation, User, UserBook
from app.repositories.friends import FriendsRepository
from app.repositories.library import LibraryRepository
from app.repositories.recommendations import RecommendationRepository
from app.schemas.common import Page
from app.schemas.recommendations import (
    FileSource,
    LibrarySource,
    RecommendationInfo,
    RecommendationResult,
)
from app.services.auth import AuthService
from app.services.library import LibraryService


class RecommendationService:
    def __init__(self, repo: RecommendationRepository, auth: AuthService) -> None:
        self.repo = repo
        self.auth = auth
        self.library = LibraryRepository(repo.session)
        self.friends = FriendsRepository(repo.session)
        self.books = LibraryService(self.library, auth.settings.media_root)

    async def info(
        self, row: Recommendation, sender: User, receiver: User, book: Book, owns: bool
    ) -> RecommendationInfo:
        return RecommendationInfo(
            id=row.id, sender=self.auth.public_profile(sender),
            receiver=self.auth.public_profile(receiver),
            book=await self.books.summary(book, owns),
            status=row.status, created_at=row.created_at, responded_at=row.responded_at,
        )

    async def send(
        self, sender: User, body: FileSource | LibrarySource
    ) -> RecommendationInfo:
        async with self.repo.session.begin():
            pair = await self.friends.lock_pair(sender.id, body.receiver_id)
            if pair is None or pair.status != "accepted":
                raise RecommendationForbidden()
            receiver = await self.auth.repository.by_id(body.receiver_id)
            if receiver is None:
                raise RecommendationForbidden()
            if isinstance(body, LibrarySource):
                source = await self.library.entry_for_update(sender.id, body.book_id)
                if source is None:
                    raise LibraryBookNotFound()
                book, entry = source
                key = entry.dedup_key
            else:
                book, key, entry = await self.books.resolve(sender.id, body.book)
            row = await self.repo.insert_pending(sender.id, receiver.id, book.id, key)
            if row is None:
                raise DomainError(ErrorCode.RECOMMENDATION_ALREADY_PENDING)
            return await self.info(row, sender, receiver, book, entry is not None)

    async def incoming(
        self, receiver: User, limit: int, offset: int
    ) -> Page[RecommendationInfo]:
        async with self.repo.session.begin():
            total, rows = await self.repo.incoming(receiver.id, limit, offset)
            own = await self.library.own_ids(receiver.id, [row.dedup_key for row, _, _ in rows])
            return Page[RecommendationInfo](
                items=[await self.info(row, sender, receiver, book, own.get(row.dedup_key) == book.id)
                       for row, sender, book in rows],
                total=total, limit=limit, offset=offset,
            )

    async def _pending(
        self, receiver: User, recommendation: UUID
    ) -> tuple[Recommendation, User, Book]:
        await self.library.lock_owner(receiver.id)
        result = await self.repo.received(receiver.id, recommendation)
        if result is None:
            raise DomainError(ErrorCode.RECOMMENDATION_NOT_FOUND)
        if result[0].status != "pending":
            raise DomainError(ErrorCode.RECOMMENDATION_ALREADY_HANDLED)
        return result

    async def reject(self, receiver: User, recommendation: UUID) -> RecommendationInfo:
        async with self.repo.session.begin():
            row, sender, book = await self._pending(receiver, recommendation)
            row.status = "rejected"
            row.responded_at = datetime.now(UTC)
            own = await self.library.own_ids(receiver.id, [row.dedup_key])
            return await self.info(row, sender, receiver, book, own.get(row.dedup_key) == book.id)

    async def accept(
        self, receiver: User, recommendation: UUID, status: BookStatus
    ) -> RecommendationResult:
        async with self.repo.session.begin():
            row, sender, book = await self._pending(receiver, recommendation)
            key = row.dedup_key
            existing = await self.library.find_entry(receiver.id, book.id, key)
            row.status = status.value
            row.responded_at = datetime.now(UTC)
            if existing is None:
                own = book
                entry = UserBook(
                    user_id=receiver.id, book_id=book.id, status=status.value,
                    progress=0.0, dedup_key=key, source_recommendation_id=row.id,
                    updated_at=row.responded_at,
                )
                await self.library.save(entry)
            else:
                own, entry = existing
                if status == BookStatus.READING:
                    LibraryService.transition(entry, status.value)
            return RecommendationResult(
                recommendation=await self.info(row, sender, receiver, book, own.id == book.id),
                library_item=await self.books.item(own, entry),
            )
