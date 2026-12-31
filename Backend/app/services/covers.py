import asyncio
import logging
from pathlib import Path
from uuid import UUID, uuid4

from app.domain import covers
from app.domain.errors import DomainError, ErrorCode
from app.models import BookCover
from app.repositories.covers import CoverRepository
from app.schemas.library import Cover


async def cleanup(root: Path, removed: list[BookCover]) -> None:
    for cover in removed:
        for path in (cover.full_path, cover.thumbnail_path):
            try:
                await asyncio.to_thread((root / path).unlink, missing_ok=True)
            except OSError:
                logging.warning("Не удалось удалить файл обложки %s", cover.book_id)


class CoverService:
    def __init__(self, repo: CoverRepository, root: Path) -> None:
        self.repo = repo
        self.root = root

    async def get(self, user: UUID, bid: UUID, size: str) -> tuple[bytes, str]:
        async with self.repo.session.begin():
            cover = await self.repo.accessible(user, bid)
            if cover is None:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND)
            path = cover.thumbnail_path if size == "thumbnail" else cover.full_path
            try:
                data = await asyncio.to_thread((self.root / path).read_bytes)
            except OSError:
                raise DomainError(ErrorCode.BOOK_NOT_FOUND) from None
            return data, cover.mime_type

    async def put(self, user: UUID, bid: UUID, data: bytes) -> Cover:
        await self._install(user, bid, data)
        return Cover.links(bid)

    async def import_catalog(self, bid: UUID, data: bytes) -> None:
        await self._install(None, bid, data)

    async def _install(self, user: UUID | None, bid: UUID, data: bytes) -> None:
        created: list[BookCover] = []
        try:
            async with self.repo.session.begin():
                book = await self.repo.lock_book(bid)
                if book is None:
                    raise DomainError(ErrorCode.BOOK_NOT_FOUND)
                if user is None:
                    if book.catalog is None:
                        raise DomainError(ErrorCode.BOOK_NOT_FOUND)
                elif (
                    book.catalog is not None
                    or book.uploaded_by != user
                    or not (
                        await self.repo.owns(user, bid)
                        or await self.repo.sent(user, bid)
                    )
                ):
                    raise DomainError(ErrorCode.BOOK_NOT_FOUND)
                if len(data) > covers.MAX_BYTES:
                    raise DomainError(ErrorCode.COVER_TOO_LARGE)
                mime, small = await asyncio.to_thread(covers.thumbnail, data)
                if book.cover:
                    if user is None:
                        return
                    original = self.root / book.cover.full_path
                    if await asyncio.to_thread(original.read_bytes) == data:
                        return
                    raise DomainError(ErrorCode.COVER_EXISTS)
                prefix = "covers/" + uuid4().hex
                cover = BookCover(
                    book_id=bid,
                    full_path=prefix + ".full",
                    thumbnail_path=prefix + ".thumbnail",
                    mime_type=mime,
                )
                created.append(cover)
                await asyncio.to_thread(
                    (self.root / "covers").mkdir, parents=True, exist_ok=True
                )
                await asyncio.to_thread((self.root / cover.full_path).write_bytes, data)
                await asyncio.to_thread(
                    (self.root / cover.thumbnail_path).write_bytes, small
                )
                await self.repo.add(cover)
        except BaseException:
            await cleanup(self.root, created)
            raise
