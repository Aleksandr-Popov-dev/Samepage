"""Separate editions, content and publication. V1 data stays private."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

from app.domain.dedup import content_hash, make_dedup_key

revision = "0003"
down_revision = "0002"


def upgrade() -> None:
    db = op.get_bind()
    op.rename_table("book_contents", "legacy_contents")
    texts = op.create_table(
        "book_contents",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("content_hash", sa.CHAR(64), nullable=False, unique=True),
        sa.Column("format_version", sa.Integer(), nullable=False),
        sa.Column("chapters", JSONB(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_shared_contents"),
    )
    op.add_column("books", sa.Column("content_id", sa.Uuid()))
    op.add_column("books", sa.Column("translator", sa.Text()))
    op.add_column("books", sa.Column("publication_year", sa.Integer()))
    op.add_column("user_books", sa.Column("edition_key", sa.CHAR(64)))
    op.add_column("recommendations", sa.Column("dedup_key", sa.CHAR(64)))

    # Read a single JSONB value at a time even for a large library.
    books = db.execute(sa.text("SELECT id, title, author FROM books ORDER BY id")).all()
    for bid, title, author in books:
        row = db.execute(
            sa.text(
                "SELECT chapters, format_version FROM legacy_contents WHERE book_id=:bid"
            ),
            {"bid": bid},
        ).first()
        if row is None:
            raise RuntimeError(f"Missing content for edition {bid}")
        digest = content_hash((c["title"], c["text"]) for c in row.chapters)
        cid = db.scalar(sa.select(texts.c.id).where(texts.c.content_hash == digest))
        if cid is None:
            cid = bid
            db.execute(
                texts.insert().values(
                    id=cid,
                    content_hash=digest,
                    format_version=row.format_version,
                    chapters=row.chapters,
                )
            )
        values = {"bid": bid, "cid": cid, "key": make_dedup_key(title, author, digest)}
        for sql in (
            "UPDATE books SET content_id=:cid WHERE id=:bid",
            "UPDATE user_books SET edition_key=:key WHERE book_id=:bid",
            "UPDATE recommendations SET dedup_key=:key WHERE book_id=:bid",
        ):
            db.execute(sa.text(sql), values)

    for query in (
        "SELECT array_agg(id) FROM user_books GROUP BY user_id, edition_key",
        "SELECT array_agg(id) FROM recommendations WHERE status='pending' "
        "GROUP BY sender_id, receiver_id, dedup_key",
    ):
        conflicts = db.scalars(sa.text(query + " HAVING count(*) > 1")).all()
        if conflicts:
            raise RuntimeError(f"Conflicting edition keys for rows {conflicts}")

    op.alter_column("books", "content_id", nullable=False)
    op.create_foreign_key(
        "fk_books_content",
        "books",
        "book_contents",
        ["content_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_index("ix_books_content_id", "books", ["content_id"])
    op.drop_column("user_books", "dedup_key")
    op.alter_column(
        "user_books", "edition_key", new_column_name="dedup_key", nullable=False
    )
    op.create_unique_constraint(
        "uq_user_books_user_id_dedup_key", "user_books", ["user_id", "dedup_key"]
    )
    op.alter_column("recommendations", "dedup_key", nullable=False)
    op.drop_index("uq_recommendations_pending", table_name="recommendations")
    op.create_index(
        "uq_recommendations_pending",
        "recommendations",
        ["sender_id", "receiver_id", "dedup_key"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
    )
    op.create_table(
        "catalog_books",
        sa.Column(
            "book_id",
            sa.Uuid(),
            sa.ForeignKey("books.id", ondelete="RESTRICT"),
            primary_key=True,
        ),
        sa.Column("source_url", sa.Text(), nullable=False),
        sa.Column("rights", JSONB(), nullable=False),
        sa.Column("authors", JSONB(), nullable=False),
        sa.Column(
            "is_published", sa.Boolean(), server_default=sa.false(), nullable=False
        ),
        sa.Column("dedup_key", sa.CHAR(64), nullable=False, unique=True),
    )
    op.drop_table("legacy_contents")


def downgrade() -> None:
    raise RuntimeError("V1 cannot represent multiple editions. Restore a V1 backup.")
