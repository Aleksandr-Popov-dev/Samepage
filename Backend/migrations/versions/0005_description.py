"""Store optional descriptions on editions."""

import sqlalchemy as sa
from alembic import op

revision = "0005"
down_revision = "0004"


def upgrade() -> None:
    op.add_column("books", sa.Column("description", sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column("books", "description")
