from typing import Literal
from uuid import UUID

from pydantic import Field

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
