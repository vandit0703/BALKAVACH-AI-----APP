"""Add child_video_requests table for per-child YouTube video requests."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0032_child_video_request"
down_revision = "0031_allow_account_delete_otp_purpose"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "child_video_requests",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), primary_key=True, nullable=False),
        sa.Column("child_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("video_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("youtube_video_id", sa.Text(), nullable=False),
        sa.Column("title", sa.Text(), nullable=False),
        sa.Column("thumbnail_url", sa.Text(), nullable=False),
        sa.Column("status", sa.Text(), nullable=False, server_default="pending"),
        sa.Column("requested_at", sa.DateTime(), nullable=False, server_default=sa.text("now()")),
        sa.Column("decided_at", sa.DateTime(), nullable=True),
        sa.Column("decided_by", postgresql.UUID(as_uuid=True), nullable=True),
        sa.CheckConstraint("status IN ('pending', 'approved', 'rejected')", name="child_video_requests_status"),
        sa.ForeignKeyConstraint(["child_id"], ["child_profiles.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["video_id"], ["videos.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["decided_by"], ["users.id"], ondelete="SET NULL"),
        sa.Index("ix_child_video_requests_child_id", "child_id"),
        sa.Index("ix_child_video_requests_video_id", "video_id"),
    )
    op.create_index(
        "uq_child_video_requests_pending",
        "child_video_requests",
        ["child_id", "youtube_video_id"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
    )
    op.create_table(
        "child_panda_access_settings",
        sa.Column("child_id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("chat_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("voice_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("text_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("speech_recognition_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("updated_at", sa.DateTime(), nullable=False, server_default=sa.text("now()")),
        sa.Column("updated_by", postgresql.UUID(as_uuid=True), nullable=True),
        sa.ForeignKeyConstraint(["child_id"], ["child_profiles.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["updated_by"], ["users.id"], ondelete="SET NULL"),
    )


def downgrade() -> None:
    op.drop_table("child_panda_access_settings")
    op.drop_index("uq_child_video_requests_pending", table_name="child_video_requests")
    op.drop_table("child_video_requests")
