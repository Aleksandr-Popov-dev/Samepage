from typing import Any
from uuid import UUID

from sqlalchemy import ForeignKey
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class BookContent(Base):
    __tablename__ = "book_contents"

    book_id: Mapped[UUID] = mapped_column(
        ForeignKey("books.id", ondelete="CASCADE"), primary_key=True
    )
    format_version: Mapped[int]
    chapters: Mapped[list[dict[str, Any]]] = mapped_column(JSONB)
