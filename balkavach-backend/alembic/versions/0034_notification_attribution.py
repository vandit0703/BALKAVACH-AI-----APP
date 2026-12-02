"""Add child/family attribution and idempotency key to notifications.

Allows every parent notification to be attributed to a specific child profile
and family, prevents duplicate notifications on retries or repeated events, and
indexes unread counts and family/child activity queries.
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0034_notification_attribution"
down_revision = "0033_child_feed_permissions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("notifications", sa.Column("family_id", postgresql.UUID(as_uuid=True), nullable=True))
    op.add_column("notifications", sa.Column("child_id", postgresql.UUID(as_uuid=True), nullable=True))
    op.add_column("notifications", sa.Column("idempotency_key", sa.Text(), nullable=True))

    op.create_foreign_key(
        "notifications_family_id_fkey",
        "notifications",
        "families",
        ["family_id"],
        ["id"],
        ondelete="CASCADE",
    )
    op.create_foreign_key(
        "notifications_child_id_fkey",
        "notifications",
        "child_profiles",
        ["child_id"],
        ["id"],
        ondelete="CASCADE",
    )
    op.create_index(
        "ix_notifications_recipient_unread",
        "notifications",
        ["recipient_user_id", "is_read", "created_at"],
    )
    op.create_index(
        "ix_notifications_family_child",
        "notifications",
        ["family_id", "child_id", "created_at"],
    )
    op.create_index(
        "uq_notifications_recipient_idempotency",
        "notifications",
        ["recipient_user_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
    )


def downgrade() -> None:
    op.drop_index("uq_notifications_recipient_idempotency", table_name="notifications")
    op.drop_index("ix_notifications_family_child", table_name="notifications")
    op.drop_index("ix_notifications_recipient_unread", table_name="notifications")
    op.drop_constraint("notifications_child_id_fkey", "notifications", type_="foreignkey")
    op.drop_constraint("notifications_family_id_fkey", "notifications", type_="foreignkey")
    op.drop_column("notifications", "idempotency_key")
    op.drop_column("notifications", "child_id")
    op.drop_column("notifications", "family_id")
