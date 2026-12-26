"""Approved Panda entertainment expansion and validation audit trail."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0037_panda_entertainment_expansion"
down_revision = "0036_panda_entertainment_history"
branch_labels = None
depends_on = None

_UUID = postgresql.UUID(as_uuid=True)


def upgrade() -> None:
    op.create_table(
        "panda_entertainment_entries",
        sa.Column("id", sa.String(length=80), nullable=False),
        sa.Column("category", sa.String(length=32), nullable=False),
        sa.Column("subcategory", sa.String(length=32), nullable=False),
        sa.Column("en", sa.Text(), nullable=False),
        sa.Column("hi", sa.Text(), nullable=False),
        sa.Column("gu", sa.Text(), nullable=False),
        sa.Column("age_min", sa.Integer(), nullable=False),
        sa.Column("age_max", sa.Integer(), nullable=False),
        sa.Column("difficulty", sa.String(length=16), nullable=True),
        sa.Column("answer", sa.Text(), nullable=True),
        sa.Column("follow_up", sa.Text(), nullable=True),
        sa.Column("source", sa.Text(), nullable=False),
        sa.Column("validation_status", sa.String(length=16), nullable=False),
        sa.Column("approval_status", sa.String(length=16), nullable=False),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("now()"), nullable=False),
        sa.Column("approved_at", sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint("id", name="panda_entertainment_entries_pkey"),
        sa.CheckConstraint("age_min >= 4 AND age_max <= 15 AND age_min <= age_max", name="ck_panda_entertainment_entries_age"),
        sa.CheckConstraint("validation_status IN ('pending','validated','rejected')", name="ck_panda_entertainment_entries_validation"),
        sa.CheckConstraint("approval_status IN ('pending','approved','rejected')", name="ck_panda_entertainment_entries_approval"),
        sa.CheckConstraint("approval_status <> 'approved' OR approved_at IS NOT NULL", name="ck_panda_entertainment_entries_approved_at"),
    )
    op.create_index(
        "ix_panda_entertainment_entries_category_age",
        "panda_entertainment_entries",
        ["category", "age_min", "age_max", "approval_status"],
    )

    op.create_table(
        "panda_entertainment_expansion_audit",
        sa.Column("id", _UUID, server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("candidate_id", sa.String(length=80), nullable=False),
        sa.Column("category", sa.String(length=32), nullable=False),
        sa.Column("source", sa.Text(), nullable=False),
        sa.Column("validation_status", sa.String(length=16), nullable=False),
        sa.Column("approval_status", sa.String(length=16), nullable=False),
        sa.Column("rejection_reason", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(), server_default=sa.text("now()"), nullable=False),
        sa.PrimaryKeyConstraint("id", name="panda_entertainment_expansion_audit_pkey"),
        sa.CheckConstraint("validation_status IN ('pending','validated','rejected')", name="ck_panda_entertainment_expansion_audit_validation"),
        sa.CheckConstraint("approval_status IN ('pending','approved','rejected')", name="ck_panda_entertainment_expansion_audit_approval"),
    )


def downgrade() -> None:
    op.drop_table("panda_entertainment_expansion_audit")
    op.drop_index("ix_panda_entertainment_entries_category_age", table_name="panda_entertainment_entries")
    op.drop_table("panda_entertainment_entries")
