"""Books, content, invitations, recommendations and personal libraries."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0002"
down_revision: str | None = "0001"
branch_labels: str | None = None
depends_on: str | None = None


def upgrade() -> None:
    op.create_table(
        "books",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("title", sa.String(length=500), nullable=False),
        sa.Column("author", sa.String(length=300), nullable=False),
        sa.Column("language", sa.String(length=16), nullable=False),
        sa.Column("chapter_count", sa.Integer(), nullable=False),
        sa.Column("uploaded_by", sa.Uuid(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("chapter_count >= 0", name="chapter_count_non_negative"),
        sa.ForeignKeyConstraint(["uploaded_by"], ["users.id"], ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_table(
        "book_contents",
        sa.Column("book_id", sa.Uuid(), nullable=False),
        sa.Column("format_version", sa.Integer(), nullable=False),
        sa.Column("chapters", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.ForeignKeyConstraint(["book_id"], ["books.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("book_id"),
    )
    op.create_table(
        "friend_requests",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("sender_id", sa.Uuid(), nullable=False),
        sa.Column("receiver_id", sa.Uuid(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("responded_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "status IN ('pending','accepted','rejected')",
            name="ck_friend_requests_status",
        ),
        sa.CheckConstraint(
            "sender_id <> receiver_id", name="ck_friend_requests_distinct_users"
        ),
        sa.ForeignKeyConstraint(["receiver_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["sender_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_friend_requests_receiver_status",
        "friend_requests",
        ["receiver_id", "status"],
        unique=False,
    )
    op.create_index(
        "ix_friend_requests_sender_status",
        "friend_requests",
        ["sender_id", "status"],
        unique=False,
    )
    op.create_index(
        "uq_friend_requests_pair",
        "friend_requests",
        [
            sa.literal_column("least(sender_id, receiver_id)"),
            sa.literal_column("greatest(sender_id, receiver_id)"),
        ],
        unique=True,
    )
    op.create_table(
        "recommendations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("sender_id", sa.Uuid(), nullable=False),
        sa.Column("receiver_id", sa.Uuid(), nullable=False),
        sa.Column("book_id", sa.Uuid(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("responded_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "status IN ('pending','reading','postponed','rejected')",
            name="ck_recommendations_status",
        ),
        sa.CheckConstraint(
            "sender_id <> receiver_id", name="ck_recommendations_distinct_users"
        ),
        sa.ForeignKeyConstraint(["book_id"], ["books.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["receiver_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["sender_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_recommendations_book_id", "recommendations", ["book_id"], unique=False
    )
    op.create_index(
        "ix_recommendations_inbox",
        "recommendations",
        ["receiver_id", "status", sa.literal_column("created_at DESC")],
        unique=False,
    )
    op.create_index(
        "uq_recommendations_pending",
        "recommendations",
        ["sender_id", "receiver_id", "book_id"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
    )
    op.create_table(
        "user_books",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.Column("book_id", sa.Uuid(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column("progress", sa.Double(), server_default="0", nullable=False),
        sa.Column("dedup_key", sa.String(length=801), nullable=False),
        sa.Column("source_recommendation_id", sa.Uuid(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "status <> 'finished' OR progress = 1", name="ck_user_books_finished"
        ),
        sa.CheckConstraint(
            "status IN ('reading','finished','postponed')", name="ck_user_books_status"
        ),
        sa.CheckConstraint(
            "progress >= 0 AND progress <= 1", name="ck_user_books_progress"
        ),
        sa.ForeignKeyConstraint(["book_id"], ["books.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(
            ["source_recommendation_id"], ["recommendations.id"], ondelete="SET NULL"
        ),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "book_id", name="uq_user_books_user_id_book_id"),
        sa.UniqueConstraint(
            "user_id", "dedup_key", name="uq_user_books_user_id_dedup_key"
        ),
    )
    op.create_index("ix_user_books_book_id", "user_books", ["book_id"], unique=False)
    op.create_index(
        "ix_user_books_user_id_status_updated_at",
        "user_books",
        ["user_id", "status", sa.literal_column("updated_at DESC")],
        unique=False,
    )


def downgrade() -> None:
    op.drop_table("user_books")
    op.drop_table("recommendations")
    op.drop_table("friend_requests")
    op.drop_table("book_contents")
    op.drop_table("books")
