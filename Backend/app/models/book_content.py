from typing import Any
from uuid import UUID, uuid4

from sqlalchemy import CHAR
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class BookContent(Base):
    __tablename__ = "book_contents"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    content_hash: Mapped[str] = mapped_column(CHAR(64), unique=True)
    format_version: Mapped[int]
    chapters: Mapped[list[dict[str, Any]]] = mapped_column(JSONB)
