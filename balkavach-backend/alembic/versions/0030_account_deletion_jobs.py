"""Create durable account_deletion_jobs table for two-phase DB + storage deletion."""

import os
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0030_account_deletion_jobs"
down_revision = "0029_allow_quiz_passed_star_transaction"
branch_labels = None
depends_on = None


def upgrade() -> None:
	if os.getenv("ALLOW_SCHEMA_MIGRATIONS", "true").lower() in ("false", "0"):
		raise RuntimeError("Schema migrations are disabled")

	op.create_table(
		"account_deletion_jobs",
		sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
		sa.Column("target_type", sa.String(length=32), nullable=False),
		sa.Column("target_id", postgresql.UUID(as_uuid=True), nullable=False),
		sa.Column("requested_by_user_id", postgresql.UUID(as_uuid=True), nullable=False),
		sa.Column("status", sa.String(length=32), nullable=False, server_default=sa.text("'pending_storage'")),
		sa.Column(
			"pending_storage_keys",
			postgresql.JSONB(astext_type=sa.Text()),
			nullable=False,
			server_default=sa.text("'[]'::jsonb"),
		),
		sa.Column(
			"deleted_storage_keys",
			postgresql.JSONB(astext_type=sa.Text()),
			nullable=False,
			server_default=sa.text("'[]'::jsonb"),
		),
		sa.Column(
			"summary",
			postgresql.JSONB(astext_type=sa.Text()),
			nullable=False,
			server_default=sa.text("'{}'::jsonb"),
		),
		sa.Column("attempts", sa.Integer(), nullable=False, server_default=sa.text("0")),
		sa.Column("last_error", sa.Text(), nullable=True),
		sa.Column(
			"created_at",
			sa.DateTime(),
			nullable=False,
			server_default=sa.text("(now() AT TIME ZONE 'utc')"),
		),
		sa.Column(
			"updated_at",
			sa.DateTime(),
			nullable=False,
			server_default=sa.text("(now() AT TIME ZONE 'utc')"),
		),
		sa.Column("completed_at", sa.DateTime(), nullable=True),
	)
	op.create_index("ix_account_deletion_jobs_status", "account_deletion_jobs", ["status"])
	op.create_index("ix_account_deletion_jobs_target", "account_deletion_jobs", ["target_type", "target_id"])


def downgrade() -> None:
	if os.getenv("ALLOW_SCHEMA_MIGRATIONS", "true").lower() in ("false", "0"):
		raise RuntimeError("Schema migrations are disabled")

	op.drop_index("ix_account_deletion_jobs_target", table_name="account_deletion_jobs")
	op.drop_index("ix_account_deletion_jobs_status", table_name="account_deletion_jobs")
	op.drop_table("account_deletion_jobs")
