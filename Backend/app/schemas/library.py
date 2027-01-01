from typing import Annotated, Literal
from uuid import UUID

from pydantic import Field, StrictInt, field_validator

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
    translator: BookString | None = None
    publication_year: StrictInt | None = Field(default=None, ge=-2147483648, le=2147483647)
    format_version: StrictInt = Field(ge=1, le=2_147_483_647)
    chapters: list[Chapter] = Field(repr=False)
    description: BookString | None = None

    @field_validator("description")
    @classmethod
    def normalize_description(cls, value: str | None) -> str | None:
        return (value or "").strip() or None


class ImportState(ApiModel):
    status: BookStatus = BookStatus.READING
    progress: float = Field(default=0, strict=True, ge=0, le=1)
    updated_at: UTCDateTime | None = None


class LibraryUpload(BookModel, ImportState):
    pass


class MatchRequest(ApiModel):
    title: BookString = Field(min_length=1, max_length=500)
    author: BookString = Field(max_length=300)
    content_hash: str = Field(pattern=r"^[a-f0-9]{64}$")


class MatchResult(ApiModel):
    book_id: UUID | None


class MatchedUpload(MatchRequest, ImportState):
    matched_book_id: UUID


class Cover(ApiModel):
    thumbnail_url: str
    full_url: str

    @classmethod
    def links(cls, bid: UUID) -> "Cover":
        url = f"/api/v1/books/{bid}/cover?size="
        return cls(thumbnail_url=url + "thumbnail", full_url=url + "full")


class BookSummary(ApiModel):
    book_id: UUID
    title: str
    author: str
    language: str
    description: str | None = None
    translator: str | None
    publication_year: int | None
    is_published: bool
    cover: Cover | None = None
    source_url: str | None
    attribution: str | None


class LibraryItem(BookSummary):
    created_at: UTCDateTime
    status: BookStatus
    progress: float
    updated_at: UTCDateTime


class OtherLibraryItem(LibraryItem):
    own_book_id: UUID | None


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
