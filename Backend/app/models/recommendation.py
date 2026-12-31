from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CHAR, CheckConstraint, DateTime, ForeignKey, Index, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Recommendation(Base):
    __tablename__ = "recommendations"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    sender_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    receiver_id: Mapped[UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE")
    )
    book_id: Mapped[UUID] = mapped_column(ForeignKey("books.id", ondelete="RESTRICT"))
    dedup_key: Mapped[str] = mapped_column(CHAR(64))
    status: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    responded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        CheckConstraint(
            "status IN ('pending','reading','postponed','rejected')",
            name="ck_recommendations_status",
        ),
        CheckConstraint(
            "sender_id <> receiver_id", name="ck_recommendations_distinct_users"
        ),
        Index(
            "uq_recommendations_pending",
            "sender_id",
            "receiver_id",
            "dedup_key",
            unique=True,
            postgresql_where=status == "pending",
        ),
        Index("ix_recommendations_inbox", "receiver_id", "status", created_at.desc()),
        Index("ix_recommendations_book_id", "book_id"),
    )
