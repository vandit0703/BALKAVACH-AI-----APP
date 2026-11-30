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
