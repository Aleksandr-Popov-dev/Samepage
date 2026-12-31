from typing import Any
from uuid import UUID

from sqlalchemy import CHAR, ForeignKey, Text, false
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CatalogBook(Base):
    __tablename__ = "catalog_books"

    book_id: Mapped[UUID] = mapped_column(
        ForeignKey("books.id", ondelete="RESTRICT"), primary_key=True
    )
    source_url: Mapped[str] = mapped_column(Text)
    rights: Mapped[dict[str, Any]] = mapped_column(JSONB)
    authors: Mapped[list[dict[str, Any]]] = mapped_column(JSONB)
    is_published: Mapped[bool] = mapped_column(server_default=false())
    dedup_key: Mapped[str] = mapped_column(CHAR(64), unique=True)
