"""Persist recent Panda entertainment selections per child and conversation."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0036_panda_entertainment_history"
down_revision = "0035_daily_quiz_assignments"
branch_labels = None
depends_on = None

_UUID = postgresql.UUID(as_uuid=True)


def upgrade() -> None:
    op.create_table(
        "panda_entertainment_history",
        sa.Column("id", _UUID, server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("child_id", _UUID, nullable=False),
        sa.Column("conversation_id", sa.String(length=80), nullable=False),
        sa.Column("category", sa.String(length=32), nullable=False),
        sa.Column("content_id", sa.String(length=80), nullable=False),
        sa.Column("delivered_at", sa.DateTime(), server_default=sa.text("now()"), nullable=False),
        sa.PrimaryKeyConstraint("id", name="panda_entertainment_history_pkey"),
        sa.ForeignKeyConstraint(["child_id"], ["child_profiles.id"], ondelete="CASCADE"),
        sa.UniqueConstraint("child_id", "conversation_id", "category", "content_id", name="uq_panda_entertainment_history_delivery"),
    )
    op.create_index(
        "ix_panda_entertainment_history_rotation",
        "panda_entertainment_history",
        ["child_id", "conversation_id", "category", "delivered_at"],
    )


def downgrade() -> None:
    op.drop_index("ix_panda_entertainment_history_rotation", table_name="panda_entertainment_history")
    op.drop_table("panda_entertainment_history")
