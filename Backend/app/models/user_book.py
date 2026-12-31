from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CHAR,
    CheckConstraint,
    DateTime,
    Double,
    ForeignKey,
    Index,
    String,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class UserBook(Base):
    __tablename__ = "user_books"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    book_id: Mapped[UUID] = mapped_column(ForeignKey("books.id", ondelete="RESTRICT"))
    status: Mapped[str] = mapped_column(String(16))
    progress: Mapped[float] = mapped_column(Double, server_default="0")
    dedup_key: Mapped[str] = mapped_column(CHAR(64))
    source_recommendation_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("recommendations.id", ondelete="SET NULL")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    __table_args__ = (
        UniqueConstraint("user_id", "book_id", name="uq_user_books_user_id_book_id"),
        UniqueConstraint(
            "user_id", "dedup_key", name="uq_user_books_user_id_dedup_key"
        ),
        CheckConstraint(
            "status IN ('reading','finished','postponed')", name="ck_user_books_status"
        ),
        CheckConstraint(
            "progress >= 0 AND progress <= 1", name="ck_user_books_progress"
        ),
        CheckConstraint(
            "status <> 'finished' OR progress = 1", name="ck_user_books_finished"
        ),
        Index("ix_user_books_book_id", "book_id"),
        Index(
            "ix_user_books_user_id_status_updated_at",
            "user_id",
            "status",
            updated_at.desc(),
        ),
    )
