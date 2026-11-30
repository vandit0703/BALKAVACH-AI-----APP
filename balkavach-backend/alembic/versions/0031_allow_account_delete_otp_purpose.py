"""Allow account_delete purpose in auth_otp_challenges."""

import os
import sqlalchemy as sa
from alembic import op

revision = "0031_allow_account_delete_otp_purpose"
down_revision = "0030_account_deletion_jobs"
branch_labels = None
depends_on = None

CONSTRAINT = "auth_otp_challenges_purpose_check"


def _drop_purpose_constraints() -> None:
	"""Drop only CHECK constraints on public.auth_otp_challenges that constrain the purpose column."""
	op.execute(
		sa.text(
			"""
			DO $$
			DECLARE
				r RECORD;
				purpose_attnum SMALLINT;
			BEGIN
				SELECT attnum INTO purpose_attnum
				FROM pg_attribute
				WHERE attrelid = 'public.auth_otp_challenges'::regclass
				  AND attname = 'purpose'
				  AND NOT attisdropped;

				IF purpose_attnum IS NULL THEN
					RETURN;
				END IF;

				FOR r IN (
					SELECT conname
					FROM pg_constraint
					WHERE conrelid = 'public.auth_otp_challenges'::regclass
					  AND contype = 'c'
					  AND conkey = ARRAY[purpose_attnum]
				) LOOP
					EXECUTE format('ALTER TABLE public.auth_otp_challenges DROP CONSTRAINT IF EXISTS %I', r.conname);
				END LOOP;
			END $$;
			"""
		)
	)


def upgrade() -> None:
	if os.getenv("ALLOW_SCHEMA_MIGRATIONS", "true").lower() in ("false", "0"):
		raise RuntimeError("Schema migrations are disabled")

	_drop_purpose_constraints()
	op.execute(
		sa.text(
			f"ALTER TABLE public.auth_otp_challenges "
			f"ADD CONSTRAINT {CONSTRAINT} CHECK (purpose IN ('login', 'account_delete'))"
		)
	)


def downgrade() -> None:
	if os.getenv("ALLOW_SCHEMA_MIGRATIONS", "true").lower() in ("false", "0"):
		raise RuntimeError("Schema migrations are disabled")

	bind = op.get_bind()
	bind.execute(sa.text("DELETE FROM public.auth_otp_challenges WHERE purpose = 'account_delete'"))
	_drop_purpose_constraints()
	op.execute(
		sa.text(
			f"ALTER TABLE public.auth_otp_challenges "
			f"ADD CONSTRAINT {CONSTRAINT} CHECK (purpose IN ('login'))"
		)
	)
