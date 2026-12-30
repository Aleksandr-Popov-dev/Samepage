from typing import Literal
from uuid import UUID

from app.schemas.auth import UserPublic
from app.schemas.common import ApiModel, UTCDateTime
from app.schemas.library import BookModel, BookSummary, LibraryItem


class LibrarySource(ApiModel):
    receiver_id: UUID
    book_id: UUID


class FileSource(ApiModel):
    receiver_id: UUID
    book: BookModel


class RecommendationInfo(ApiModel):
    id: UUID
    sender: UserPublic
    receiver: UserPublic
    book: BookSummary
    status: Literal["pending", "reading", "postponed", "rejected"]
    created_at: UTCDateTime
    responded_at: UTCDateTime | None


class RecommendationResult(ApiModel):
    recommendation: RecommendationInfo
    library_item: LibraryItem
