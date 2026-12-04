"""Read-only audit: child profiles missing information that the Add/Edit Child forms now require.

Profiles created before every field became mandatory may have no birth date (it used to be optional),
a blank name, or no preferred language on the child's user. They keep working and are listed as before;
the next time a parent edits the child, the app and the API require the missing fields to be completed.
Nothing here writes to the database or guesses values.

Usage (from ``balkavach-backend``, with ``DATABASE_URL`` set as for the app)::

    python scripts/audit_child_required_fields.py            # counts per problem
    python scripts/audit_child_required_fields.py --list     # also list the child ids (no names)
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.core.config import get_database_url

CHECKS = {
	"missing date_of_birth": "cp.date_of_birth IS NULL",
	"date_of_birth in the future": "cp.date_of_birth > CURRENT_DATE",
	"blank display_name": "btrim(coalesce(cp.display_name, '')) = ''",
	"missing preferred_language": "btrim(coalesce(u.preferred_language, '')) = ''",
}


def find_incomplete(connection) -> dict[str, list]:
	"""Rows ``(id, is_active)`` per problem in :data:`CHECKS`. Only reads."""
	return {
		label: connection.execute(
			text(
				"SELECT cp.id, cp.is_active FROM child_profiles cp JOIN users u ON u.id = cp.user_id "
				f"WHERE {condition} ORDER BY cp.created_at"
			)
		).all()
		for label, condition in CHECKS.items()
	}


def main() -> int:
	parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
	parser.add_argument("--list", action="store_true", help="list affected child profile ids")
	args = parser.parse_args()

	url = get_database_url()
	if not url:
		print("DATABASE_URL is not configured", file=sys.stderr)
		return 1
	engine = create_engine(url, pool_pre_ping=True, connect_args={"connect_timeout": 10})
	try:
		connection = engine.connect()
	except OperationalError as error:
		target = engine.url
		print(f"Cannot reach {target.host}:{target.port}/{target.database}: {type(error.orig).__name__}", file=sys.stderr)
		return 2
	with connection:
		connection.exec_driver_sql("SET TRANSACTION READ ONLY")
		found = find_incomplete(connection)
		connection.rollback()
	for label, rows in found.items():
		active = sum(1 for row in rows if row.is_active)
		print(f"{label}: {len(rows)} ({active} active)")
		if args.list:
			for row in rows:
				print(f"  {row.id}{'' if row.is_active else ' (paused)'}")
	total = sum(len(rows) for rows in found.values())
	print("OK: every child profile is complete" if total == 0 else "Incomplete profiles are completed on their next edit.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
