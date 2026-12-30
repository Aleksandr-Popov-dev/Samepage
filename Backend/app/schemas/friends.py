from typing import Literal
from uuid import UUID

from pydantic import Field, field_validator

from app.schemas.auth import UserPublic
from app.schemas.common import ApiModel, Pagination, UTCDateTime


class Invitation(ApiModel):
    username: str = Field(pattern=r"^[a-zA-Z0-9_]{3,32}$")


class RequestQuery(Pagination):
    direction: Literal["incoming", "outgoing"]


class RequestInfo(ApiModel):
    id: UUID
    sender: UserPublic
    receiver: UserPublic
    status: Literal["pending", "accepted", "rejected"]
    created_at: UTCDateTime
    responded_at: UTCDateTime | None


class FriendBook(ApiModel):
    book_id: UUID
    title: str
    author: str
    progress: float
    updated_at: UTCDateTime


class FriendInfo(ApiModel):
    user: UserPublic
    current_book: FriendBook | None


class SearchQuery(Pagination):
    q: str = Field(min_length=1, max_length=100, pattern=r"^[^\x00]*$")

    @field_validator("q", mode="before")
    @classmethod
    def normalize(cls, value: str) -> str:
        return value.strip().removeprefix("@").strip()


class UserProfile(FriendInfo):
    relationship: Literal["friend", "incoming", "outgoing", "none"]
