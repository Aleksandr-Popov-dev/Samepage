from datetime import UTC, datetime
from typing import Annotated

from pydantic import (
    AfterValidator,
    AwareDatetime,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
)


def _require_iso_date(value: object) -> object:
    if isinstance(value, datetime) or (
        isinstance(value, str) and "T" in value
    ):
        return value
    raise ValueError("Ожидается дата ISO 8601")


UTCDateTime = Annotated[
    AwareDatetime,
    BeforeValidator(_require_iso_date),
    AfterValidator(lambda value: value.astimezone(UTC)),
]


class ApiModel(BaseModel):
    model_config = ConfigDict(extra="forbid", hide_input_in_errors=True)


class Pagination(ApiModel):
    limit: int = Field(default=50, ge=1, le=100)
    offset: int = Field(default=0, ge=0)


class Page[T](Pagination):
    items: list[T]
    total: int = Field(ge=0)


class ErrorDetail(ApiModel):
    code: str
    message: str


class ErrorResponse(ApiModel):
    error: ErrorDetail
