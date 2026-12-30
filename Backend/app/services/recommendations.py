from app.domain.errors import (
    DomainError, ErrorCode, LibraryBookNotFound, RecommendationForbidden,
)
from app.models import Book, BookContent, Recommendation, User
from app.repositories.friends import FriendsRepository
from app.repositories.library import LibraryRepository
from app.repositories.recommendations import RecommendationRepository
from app.schemas.common import Page
from app.schemas.library import BookSummary
from app.schemas.recommendations import FileSource, LibrarySource, RecommendationInfo
from app.services.auth import AuthService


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
