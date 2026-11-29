"""Export and validate the offline Panda entertainment library."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
	sys.path.insert(0, str(ROOT))

from app.content.panda_entertainment import validate_library, export_entries


def main() -> int:
	parser = argparse.ArgumentParser()
	parser.add_argument("--output", type=Path, default=Path("app/content/panda_entertainment.json"))
	args = parser.parse_args()
	validation = validate_library()
	payload = {
		"pack": "panda-entertainment-v1",
		"synthetic_library": False,
		"validation": validation,
		"items": export_entries(),
	}
	args.output.parent.mkdir(parents=True, exist_ok=True)
	args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
	print(validation)
	print(args.output)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
