"""Public /privacy-policy and /terms pages (app/api/legal_pages.py)."""

import pytest
from fastapi.testclient import TestClient

from app.api import legal_pages
from app.main import app

APPROVED_PRIVACY = """# BALKAVACH Privacy Policy

Effective date: 1 January 2027

## 1. Who we are

BALKAVACH is run by **an individual operator** in India.

- Parent account details
- Child profiles

1. First item
2. Second item

> Contact us any time.

Write to [privacy](mailto:privacy@example.com) or see [the deletion page](https://api.balkavach.tech/delete-account).

---

Unsafe [click](javascript:alert(1)) and <script>alert(1)</script> and `code`.
"""


@pytest.fixture
def legal_dir(tmp_path, monkeypatch):
	monkeypatch.setattr(legal_pages, "LEGAL_DIR", tmp_path)
	return tmp_path


@pytest.fixture
def client():
	return TestClient(app)


def approve(legal_dir, filename, **overrides):
	"""Write a complete approval record for ``filename`` as it is now (test helper)."""
	import json

	text = (legal_dir / filename).read_text(encoding="utf-8")
	approvals_path = legal_dir / legal_pages.APPROVALS_FILE
	approvals = json.loads(approvals_path.read_text(encoding="utf-8")) if approvals_path.exists() else {}
	approvals[filename] = {
		"sha256": legal_pages.text_sha256(text),
		"approved_by": "Test Reviewer, counsel",
		"approved_on": "2026-12-01",
		"version": "2026-12-01",
		"effective_date": "2026-12-01",
		**overrides,
	}
	approvals_path.write_text(json.dumps(approvals), encoding="utf-8")


@pytest.mark.parametrize("path", ["/privacy-policy", "/privacy-policy/", "/terms", "/terms/"])
def test_missing_text_answers_being_prepared_not_a_draft(client, legal_dir, path):
	response = client.get(path)
	assert response.status_code == 503
	assert "being prepared" in response.text
	assert response.headers["cache-control"] == "no-store"


@pytest.mark.parametrize(
	"marker",
	["OWNER ACTION", "LEGAL REVIEW REQUIRED", "DRAFT — NOT FOR PUBLICATION", "(DRAFT)"],
)
def test_text_with_any_draft_marker_is_never_published(client, legal_dir, marker):
	(legal_dir / "privacy_policy.md").write_text(f"# Policy\n\nSome text. {marker}\n", encoding="utf-8")
	response = client.get("/privacy-policy")
	assert response.status_code == 503
	assert marker not in response.text
	assert "Some text" not in response.text


def test_the_real_drafts_in_the_repo_would_not_be_published(legal_dir):
	from pathlib import Path

	docs = Path(__file__).resolve().parents[2] / "docs" / "release"
	for draft, target in (
		("PRIVACY_POLICY_DRAFT.md", "privacy_policy.md"),
		("TERMS_AND_CONDITIONS_DRAFT.md", "terms.md"),
	):
		source = docs / draft
		if not source.exists():
			pytest.skip("release drafts not present in this checkout")
		(legal_dir / target).write_text(source.read_text(encoding="utf-8"), encoding="utf-8")
	assert legal_pages.load_published_text("privacy") is None
	assert legal_pages.load_published_text("terms") is None


def test_approved_text_is_served_safely(client, legal_dir):
	(legal_dir / "privacy_policy.md").write_text(APPROVED_PRIVACY, encoding="utf-8")
	approve(legal_dir, "privacy_policy.md")
	response = client.get("/privacy-policy")
	assert response.status_code == 200
	body = response.text
	assert "<h1>BALKAVACH Privacy Policy</h1>" in body
	assert "<h2>1. Who we are</h2>" in body
	assert "<strong>an individual operator</strong>" in body
	assert "<ul>\n<li>Parent account details</li>\n<li>Child profiles</li>\n</ul>" in body
	assert "<ol>\n<li>First item</li>\n<li>Second item</li>\n</ol>" in body
	assert "<blockquote>Contact us any time.</blockquote>" in body
	assert '<a href="mailto:privacy@example.com" rel="noopener noreferrer">privacy</a>' in body
	assert 'href="https://api.balkavach.tech/delete-account"' in body
	assert "<hr>" in body
	assert "<code>code</code>" in body
	# Nothing executable gets through.
	assert "<script>" not in body
	assert "&lt;script&gt;" in body
	assert "javascript:" not in body


def test_published_page_headers(client, legal_dir):
	(legal_dir / "terms.md").write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	approve(legal_dir, "terms.md")
	response = client.get("/terms")
	assert response.status_code == 200
	assert response.headers["content-type"].startswith("text/html")
	csp = response.headers["content-security-policy"]
	assert csp.startswith("default-src 'none'; style-src 'nonce-")
	assert "script-src" not in csp
	assert "frame-ancestors 'none'" in csp
	nonce = csp.split("'nonce-")[1].split("'")[0]
	assert f'<style nonce="{nonce}">' in response.text
	assert response.headers["x-frame-options"] == "DENY"
	assert response.headers["cache-control"] == "public, max-age=300"


def test_each_page_reads_only_its_own_file(client, legal_dir):
	(legal_dir / "terms.md").write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	approve(legal_dir, "terms.md")
	assert client.get("/terms").status_code == 200
	assert client.get("/privacy-policy").status_code == 503


def test_pages_stay_out_of_the_api_schema():
	paths = app.openapi()["paths"]
	assert "/privacy-policy" not in paths
	assert "/terms" not in paths


def test_delete_page_links_to_the_served_privacy_policy(client):
	body = client.get("/delete-account").text
	assert 'href="/privacy-policy"' in body
	assert "balkavach.tech/privacy-policy" not in body


# ---------------------------------------------------------------- approval gate


def test_marker_free_text_without_an_approval_record_is_not_published(client, legal_dir):
	(legal_dir / "terms.md").write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	assert client.get("/terms").status_code == 503


def test_editing_approved_text_unpublishes_it_until_reapproved(client, legal_dir):
	path = legal_dir / "terms.md"
	path.write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	approve(legal_dir, "terms.md")
	assert client.get("/terms").status_code == 200
	path.write_text("# Terms\n\nBe kind. New clause.\n", encoding="utf-8")
	response = client.get("/terms")
	assert response.status_code == 503
	assert "New clause" not in response.text


@pytest.mark.parametrize("missing", ["approved_by", "approved_on", "version", "effective_date"])
def test_incomplete_approval_record_is_not_enough(client, legal_dir, missing):
	(legal_dir / "terms.md").write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	approve(legal_dir, "terms.md", **{missing: "  "})
	assert client.get("/terms").status_code == 503


def test_approval_cannot_override_a_draft_marker(client, legal_dir):
	(legal_dir / "terms.md").write_text("# Terms\n\nOWNER ACTION: fill in.\n", encoding="utf-8")
	approve(legal_dir, "terms.md")
	assert client.get("/terms").status_code == 503


def test_corrupt_approvals_file_publishes_nothing(client, legal_dir):
	(legal_dir / "terms.md").write_text("# Terms\n\nBe kind.\n", encoding="utf-8")
	(legal_dir / legal_pages.APPROVALS_FILE).write_text("{not json", encoding="utf-8")
	assert client.get("/terms").status_code == 503


def test_hash_ignores_line_endings_so_windows_and_linux_checkouts_agree():
	assert legal_pages.text_sha256("a\r\nb\n") == legal_pages.text_sha256("a\nb\n")


def test_published_page_shows_version_canonical_and_navigation(client, legal_dir):
	(legal_dir / "privacy_policy.md").write_text(APPROVED_PRIVACY, encoding="utf-8")
	approve(legal_dir, "privacy_policy.md", version="2026-12-01", effective_date="1 December 2026")
	body = client.get("/privacy-policy").text
	assert "<h1>BALKAVACH Privacy Policy</h1><p class=\"version\">Version 2026-12-01 · Effective 1 December 2026</p>" in body
	assert '<link rel="canonical" href="https://api.balkavach.tech/privacy-policy">' in body
	assert '<meta name="description"' in body
	for href in ("/privacy-policy", "/terms", "/contact", "/delete-account"):
		assert f'href="{href}"' in body
	assert 'aria-current="page"' in body


# ---------------------------------------------------------------- the real texts in the repo


REAL_DIR = legal_pages.LEGAL_DIR


@pytest.mark.parametrize("page", ["privacy", "terms"])
def test_real_texts_are_complete_but_stay_unpublished_without_approval(page):
	status = legal_pages.publication_status(page, REAL_DIR)
	assert status["exists"], "the final text must be in app/content/legal/"
	assert status["markers"] == []
	text = (REAL_DIR / status["file"]).read_text(encoding="utf-8")
	for leftover in ("TODO", "TBD", "XXX", "lorem", "[name]", "{{"):
		assert leftover.lower() not in text.lower()
	for fact in ("Jadeja Ajaysinh", "hello@balkavach.tech", "Jamnagar, Gujarat – 361305", "+91 97377 99412"):
		assert fact in text
	# No approval has been recorded in the repository: publication must stay blocked.
	approvals = REAL_DIR / legal_pages.APPROVALS_FILE
	if not approvals.exists():
		assert status["approved"] is False


def test_real_texts_render_when_approved_in_a_staging_copy(client, legal_dir):
	for name in ("privacy_policy.md", "terms.md"):
		(legal_dir / name).write_text((REAL_DIR / name).read_text(encoding="utf-8"), encoding="utf-8")
		approve(legal_dir, name)
	privacy = client.get("/privacy-policy")
	terms = client.get("/terms")
	assert privacy.status_code == terms.status_code == 200
	assert "YouTube may show advertisements" in privacy.text
	assert "We do not currently verify a parent" in privacy.text
	assert "being prepared" not in privacy.text + terms.text
	assert "<script" not in privacy.text + terms.text


def test_privacy_policy_makes_none_of_the_forbidden_claims():
	text = (REAL_DIR / "privacy_policy.md").read_text(encoding="utf-8").lower()
	for claim in (
		"ad-free",
		"100% secure",
		"is completely secure.",
		"balkavach is completely secure",
		"never collect",
		"never shared",
		"no third-party service",
		"deleted immediately",
	):
		assert claim not in text, claim
	assert "no method of transmission or storage is completely secure" in text


# ---------------------------------------------------------------- contact and redirect


def test_contact_page_is_public_and_complete(client):
	response = client.get("/contact")
	assert response.status_code == 200
	body = response.text
	for fact in (
		"Jadeja Ajaysinh",
		"hello@balkavach.tech",
		"Madhavsinh, Bhatel, Jamnagar, Gujarat – 361305, India",
		"+91 97377 99412",
		'href="tel:+919737799412"',
		'href="/delete-account"',
	):
		assert fact in body
	assert '<link rel="canonical" href="https://api.balkavach.tech/contact">' in body
	assert response.headers["x-frame-options"] == "DENY"
	assert "aadhaar" not in body.lower()
	assert client.get("/contact/").status_code == 200


@pytest.mark.parametrize("path", ["/account-deletion", "/account-deletion/"])
def test_account_deletion_alias_redirects_to_the_deletion_page(client, path):
	response = client.get(path, follow_redirects=False)
	assert response.status_code == 308
	assert response.headers["location"] == "/delete-account"
	assert client.get(path).status_code == 200


def test_new_pages_stay_out_of_the_api_schema():
	paths = app.openapi()["paths"]
	assert "/contact" not in paths
	assert "/account-deletion" not in paths
