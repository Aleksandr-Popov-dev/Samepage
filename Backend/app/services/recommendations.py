from datetime import UTC, datetime
from uuid import UUID

from app.domain.book_status import BookStatus
from app.domain.dedup import make_dedup_key
from app.domain.errors import (
    DomainError, ErrorCode, LibraryBookNotFound, RecommendationForbidden,
)
from app.models import Book, BookContent, Recommendation, User, UserBook
from app.repositories.friends import FriendsRepository
from app.repositories.library import LibraryRepository
from app.repositories.recommendations import RecommendationRepository
from app.schemas.common import Page
from app.schemas.library import BookSummary
from app.schemas.recommendations import (
    FileSource, LibrarySource, RecommendationInfo, RecommendationResult,
)
from app.services.auth import AuthService
from app.services.library import LibraryService


class RecommendationService:
    def __init__(self, repo: RecommendationRepository, auth: AuthService) -> None:
        self.repo = repo
        self.auth = auth
        self.library = LibraryRepository(repo.session)
        self.friends = FriendsRepository(repo.session)

    def info(
        self, row: Recommendation, sender: User, receiver: User, book: Book
    ) -> RecommendationInfo:
        return RecommendationInfo(
            id=row.id, sender=self.auth.public_profile(sender),
            receiver=self.auth.public_profile(receiver),
            book=BookSummary(
                book_id=book.id, title=book.title, author=book.author, language=book.language
            ),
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
                book = source[0]
            else:
                model = body.book
                book = await self.library.insert_book(
                    model.id, model.title, model.author, model.language,
                    len(model.chapters), sender.id,
                )
                if book is None:
                    raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
                await self.repo.add_content(BookContent(
                    book_id=book.id, format_version=model.format_version,
                    chapters=[chapter.model_dump() for chapter in model.chapters],
                ))
            row = await self.repo.insert_pending(sender.id, receiver.id, book.id)
            if row is None:
                raise DomainError(ErrorCode.RECOMMENDATION_ALREADY_PENDING)
            return self.info(row, sender, receiver, book)

    async def incoming(
        self, receiver: User, limit: int, offset: int
    ) -> Page[RecommendationInfo]:
        async with self.repo.session.begin():
            total, rows = await self.repo.incoming(receiver.id, limit, offset)
            return Page[RecommendationInfo](
                items=[self.info(row, sender, receiver, book) for row, sender, book in rows],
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
            return self.info(row, sender, receiver, book)

    async def accept(
        self, receiver: User, recommendation: UUID, status: BookStatus
    ) -> RecommendationResult:
        async with self.repo.session.begin():
            row, sender, book = await self._pending(receiver, recommendation)
            key = make_dedup_key(book.title, book.author)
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
                await self.library.save(entry, None)
            else:
                own, entry = existing
                if status == BookStatus.READING:
                    LibraryService.transition(entry, status.value)
            return RecommendationResult(
                recommendation=self.info(row, sender, receiver, book),
                library_item=LibraryService.item(own, entry),
            )
