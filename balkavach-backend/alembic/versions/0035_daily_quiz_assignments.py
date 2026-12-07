"""Daily quiz: one quiz assigned per child per family-local day.

Additive only: one new table and one index; no existing table, row or constraint changes. ``UNIQUE (child_id,
local_date)`` is the idempotency guarantee -- the request path and the hourly ``daily-quizzes-refresh`` job both insert
with ``ON CONFLICT DO NOTHING``, so a child can never get two quizzes for one day, however often either runs.

Rewards are not stored here: a daily quiz is taken through the existing attempt flow, and its reward stays the
existing one-time ``quiz_reward_grants (child_id, quiz_id)`` grant, so the daily quiz can never pay twice.

Downgrade drops only this table (assignment history is lost; quizzes, attempts, answers and rewards are untouched).
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0035_daily_quiz_assignments"
down_revision = "0034_notification_attribution"
branch_labels = None
depends_on = None

_UUID = postgresql.UUID(as_uuid=True)


def upgrade() -> None:
	op.create_table(
		"daily_quiz_assignments",
		sa.Column("id", _UUID, server_default=sa.text("gen_random_uuid()"), nullable=False),
		sa.Column("child_id", _UUID, nullable=False),
		sa.Column("family_id", _UUID, nullable=False),
		# The family-local calendar day (timezone_service.local_today), not a UTC date.
		sa.Column("local_date", sa.Date(), nullable=False),
		sa.Column("quiz_id", _UUID, nullable=False),
		sa.Column("created_at", sa.DateTime(), server_default=sa.text("now()"), nullable=False),
		sa.PrimaryKeyConstraint("id", name="daily_quiz_assignments_pkey"),
		sa.ForeignKeyConstraint(["child_id"], ["child_profiles.id"], ondelete="CASCADE"),
		sa.ForeignKeyConstraint(["family_id"], ["families.id"], ondelete="CASCADE"),
		# Only never-attempted, unpublished drafts can be deleted (admin API); their assignment rows go with them.
		sa.ForeignKeyConstraint(["quiz_id"], ["quizzes.id"], ondelete="CASCADE"),
		sa.UniqueConstraint("child_id", "local_date", name="uq_daily_quiz_assignments_child_date"),
	)
	# Rotation reads a child's recent assignments ("when was this quiz last served to this child?").
	op.create_index(
		"ix_daily_quiz_assignments_child_quiz",
		"daily_quiz_assignments",
		["child_id", "quiz_id", "local_date"],
	)


def downgrade() -> None:
	op.drop_index("ix_daily_quiz_assignments_child_quiz", table_name="daily_quiz_assignments")
	op.drop_table("daily_quiz_assignments")
