"""Add child_feed_permissions: one-time parent permission for the video and Shorts feeds.

One row per child (the primary key), so a permission can never be shared between
siblings or families. The family is not copied here: it is always derived from
``child_profiles.family_id``, the single source of truth that every parent check
already uses. A child with no row has neither feed enabled (fail closed).

``child_video_requests`` (0032) is left untouched as read-only history.
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0033_child_feed_permissions"
down_revision = "0032_child_video_request"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "child_feed_permissions",
        sa.Column("child_id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("videos_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("shorts_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("request_status", sa.Text(), nullable=False, server_default="none"),
        sa.Column("requested_at", sa.DateTime(), nullable=True),
        sa.Column("decided_at", sa.DateTime(), nullable=True),
        sa.Column("decided_by", postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(), nullable=True),
        sa.Column("updated_at", sa.DateTime(), nullable=False, server_default=sa.text("now()")),
        sa.Column("updated_by", postgresql.UUID(as_uuid=True), nullable=True),
        sa.CheckConstraint(
            "request_status IN ('none', 'pending', 'approved', 'rejected')",
            name="child_feed_permissions_request_status",
        ),
        sa.CheckConstraint(
            "request_status <> 'pending' OR requested_at IS NOT NULL",
            name="child_feed_permissions_pending_has_requested_at",
        ),
        sa.CheckConstraint(
            "request_status NOT IN ('approved', 'rejected') OR decided_at IS NOT NULL",
            name="child_feed_permissions_decision_has_decided_at",
        ),
        sa.ForeignKeyConstraint(["child_id"], ["child_profiles.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["decided_by"], ["users.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["updated_by"], ["users.id"], ondelete="SET NULL"),
    )


def downgrade() -> None:
    op.drop_table("child_feed_permissions")
