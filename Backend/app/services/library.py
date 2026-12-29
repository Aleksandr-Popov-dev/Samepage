from uuid import UUID

from app.domain.book_status import BookStatus
from app.domain.dedup import make_dedup_key
from app.domain.errors import DomainError, ErrorCode
from app.models import Book, BookContent, UserBook
from app.repositories.library import LibraryRepository
from app.schemas.library import LibraryUpload, UploadResult


class LibraryService:
    def __init__(self, repository: LibraryRepository) -> None:
        self.repository = repository

    async def upload(self, user_id: UUID, body: LibraryUpload) -> UploadResult:
        key = make_dedup_key(body.title, body.author)
        async with self.repository.session.begin():
            # Сериализуем проверку и добавление в пределах одной библиотеки.
            await self.repository.lock_owner(user_id)
            existing = await self.repository.find_entry(user_id, body.id, key)
            if existing:
                return self._result(*existing, duplicate=True)

            book = await self.repository.insert_book(
                body.id,
                body.title,
                body.author,
                body.language,
                len(body.chapters),
                user_id,
            )
            content = None
            if book is None:
                book = await self.repository.recommended_book(user_id, body.id)
                if book is None:
                    raise DomainError(ErrorCode.BOOK_ID_CONFLICT)
                server_key = make_dedup_key(book.title, book.author)
                if server_key != key:
                    key = server_key
                    existing = await self.repository.find_entry(user_id, book.id, key)
                    if existing:
                        return self._result(*existing, duplicate=True)
            else:
                content = BookContent(
                    book_id=book.id,
                    format_version=body.format_version,
                    chapters=[chapter.model_dump() for chapter in body.chapters],
                )

            entry = UserBook(
                user_id=user_id,
                book_id=book.id,
                dedup_key=key,
                status=body.status.value,
                progress=1.0 if body.status == BookStatus.FINISHED else body.progress,
                updated_at=body.updated_at,
            )
            await self.repository.save(entry, content)
            return self._result(book, entry, duplicate=False)

    @staticmethod
    def _result(book: Book, entry: UserBook, duplicate: bool) -> UploadResult:
        return UploadResult(
            book_id=book.id,
            title=book.title,
            author=book.author,
            language=book.language,
            status=entry.status,
            progress=entry.progress,
            updated_at=entry.updated_at,
            duplicate=duplicate,
        )
