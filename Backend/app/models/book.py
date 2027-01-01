from datetime import datetime
from uuid import UUID

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.book_cover import BookCover
from app.models.catalog_book import CatalogBook


class Book(Base):
    __tablename__ = "books"

    content_id: Mapped[UUID] = mapped_column(
        ForeignKey("book_contents.id", ondelete="RESTRICT"), index=True
    )
    translator: Mapped[str | None] = mapped_column(Text)
    description: Mapped[str | None] = mapped_column(Text)
    publication_year: Mapped[int | None]
    cover: Mapped[BookCover | None] = relationship(lazy="joined", viewonly=True)
    catalog: Mapped[CatalogBook | None] = relationship(lazy="joined", viewonly=True)
    id: Mapped[UUID] = mapped_column(primary_key=True)
    title: Mapped[str] = mapped_column(String(500))
    author: Mapped[str] = mapped_column(String(300))
    language: Mapped[str] = mapped_column(String(16))
    chapter_count: Mapped[int]
    uploaded_by: Mapped[UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    __table_args__ = (
        CheckConstraint("chapter_count >= 0", name="chapter_count_non_negative"),
    )
