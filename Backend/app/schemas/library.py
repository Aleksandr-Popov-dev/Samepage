from typing import Annotated, Literal
from uuid import UUID

from pydantic import Field, StrictInt

from app.domain.book_status import BookStatus
from app.schemas.common import ApiModel, Pagination, UTCDateTime

BookString = Annotated[str, Field(pattern=r"^[^\x00]*$")]


class LibraryQuery(Pagination):
    status: BookStatus


class Chapter(ApiModel):
    id: StrictInt
    title: BookString
    text: BookString = Field(repr=False)


class BookModel(ApiModel):
    id: UUID
    title: BookString = Field(min_length=1, max_length=500)
    author: BookString = Field(max_length=300)
    language: BookString = Field(max_length=16)
    format_version: StrictInt = Field(ge=1, le=2_147_483_647)
    chapters: list[Chapter] = Field(repr=False)


class LibraryUpload(BookModel):
    status: BookStatus = BookStatus.READING
    progress: float = Field(default=0, strict=True, ge=0, le=1)
    updated_at: UTCDateTime | None = None


class BookSummary(ApiModel):
    book_id: UUID
    title: str
    author: str
    language: str


class LibraryItem(BookSummary):
    status: BookStatus
    progress: float
    updated_at: UTCDateTime


class UploadResult(LibraryItem):
    duplicate: bool


class BookContentResponse(ApiModel):
    book_id: UUID
    format_version: int
    chapters: list[Chapter] = Field(repr=False)


class ProgressUpdate(ApiModel):
    progress: float = Field(strict=True, ge=0, le=1)
    status: Literal["reading", "finished"]
    updated_at: UTCDateTime


class StatusUpdate(ApiModel):
    status: Literal["finished", "postponed"]


class AddFromLibrary(ApiModel):
    status: Literal["reading", "postponed"]
