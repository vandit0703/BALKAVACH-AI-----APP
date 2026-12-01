"""Public legal pages: ``/privacy-policy``, ``/terms``, ``/contact`` and ``/account-deletion``.

The policy text lives in Markdown files under ``app/content/legal/`` (``privacy_policy.md`` and
``terms.md``) so the owner can publish approved wording without a code change. A page is served
only when **all** of these hold:

1. its file exists and is not empty;
2. it contains none of the draft markers below;
3. ``approvals.json`` in the same folder has an entry for that file whose ``sha256`` equals the
   SHA-256 of the file's text (line endings normalised to ``\\n``) and whose ``approved_by``,
   ``approved_on``, ``version`` and ``effective_date`` are filled in.

Otherwise the route answers 503 with a short "being prepared" notice, so unapproved text can never
go public by accident, and any edit after approval (even a correct one) takes the page down until it
is approved again. ``python -m app.cli legal-status`` reports each condition (read-only).

``/contact`` shows the operator's privacy and grievance contact details, which are facts supplied
by the operator rather than legal wording, so it is always served. ``/account-deletion`` redirects
to the existing ``/delete-account`` page.

Rendering supports a deliberately small Markdown subset (headings, paragraphs, lists, block
quotes, horizontal rules, ``**bold**``, ``code`` and ``[text](https://…)`` / ``mailto:`` links).
Everything is HTML-escaped first; any other link scheme is rendered as plain text. The pages run
no script, and a per-request nonce CSP allows only their own stylesheet.
"""

from __future__ import annotations

import hashlib
import html
import json
import re
import secrets
from pathlib import Path
from typing import Any

from fastapi import APIRouter
from fastapi.responses import HTMLResponse, RedirectResponse

router = APIRouter(include_in_schema=False)

LEGAL_DIR = Path(__file__).resolve().parent.parent / "content" / "legal"
APPROVALS_FILE = "approvals.json"
CANONICAL_BASE = "https://api.balkavach.tech"

SUPPORT_EMAIL = "hello@balkavach.tech"

# Operator details supplied by the operator for publication (2026-11-30).
OPERATOR = {
	"name": "Jadeja Ajaysinh",
	"product": "BALKAVACH",
	"business": "Individually operated digital application and related services",
	"email": SUPPORT_EMAIL,
	"address": "Madhavsinh, Bhatel, Jamnagar, Gujarat – 361305, India",
	"phone": "+91 97377 99412",
	"phone_href": "+919737799412",
	"designation": "App owner / operator",
}

DRAFT_MARKERS = ("OWNER ACTION", "LEGAL REVIEW", "NOT FOR PUBLICATION", "DRAFT")
APPROVAL_FIELDS = ("approved_by", "approved_on", "version", "effective_date")

_PAGES = {
	"privacy": (
		"privacy_policy.md",
		"BALKAVACH Privacy Policy",
		"/privacy-policy",
		"How BALKAVACH collects, uses, shares, keeps and deletes personal data of parents and children.",
	),
	"terms": (
		"terms.md",
		"BALKAVACH Terms of Service",
		"/terms",
		"The terms that apply to parents and guardians using BALKAVACH and to supervised child use.",
	),
}

_NAV = (
	("/privacy-policy", "Privacy Policy"),
	("/terms", "Terms of Service"),
	("/contact", "Contact & grievances"),
	("/delete-account", "Delete account"),
)

_STYLE = (
	"body{font-family:system-ui,-apple-system,'Segoe UI',Roboto,sans-serif;line-height:1.6;"
	"color:#1f2937;background:#fff;margin:0;padding:24px 16px}"
	"main{max-width:760px;margin:0 auto}"
	"h1{font-size:1.75rem;line-height:1.25}h2{font-size:1.3rem;margin-top:2rem}"
	"h3{font-size:1.1rem}a{color:#1d4ed8}code{background:#f3f4f6;padding:0 4px;border-radius:4px}"
	"blockquote{margin:1rem 0;padding:.5rem 1rem;border-left:4px solid #d1d5db;background:#f9fafb}"
	"hr{border:0;border-top:1px solid #e5e7eb;margin:2rem 0}"
	".notice{padding:16px;border-radius:8px;background:#fef3c7}"
	"nav,footer{max-width:760px;margin:0 auto;font-size:.95rem}"
	"nav ul,footer ul{list-style:none;padding:0;margin:0;display:flex;flex-wrap:wrap;gap:8px 18px}"
	"nav{padding-bottom:12px;margin-bottom:8px;border-bottom:1px solid #e5e7eb}"
	"footer{padding-top:16px;margin-top:40px;border-top:1px solid #e5e7eb;color:#4b5563}"
	"a{word-break:break-word}dl{margin:0}dt{font-weight:600;margin-top:12px}dd{margin:2px 0 0}"
	"@media (prefers-color-scheme:dark){body{color:#e5e7eb;background:#111827}"
	"a{color:#93c5fd}code,blockquote{background:#1f2937}.notice{background:#422006}"
	"nav,footer{border-color:#374151}footer{color:#9ca3af}}"
)

_LINK = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")
_BOLD = re.compile(r"\*\*(.+?)\*\*")
_CODE = re.compile(r"`([^`]+)`")
_ORDERED = re.compile(r"^\d+\.\s+")


def _inline(text: str) -> str:
	"""Escape ``text`` and apply the supported inline formatting."""
	out = html.escape(text, quote=True)
	out = _CODE.sub(lambda m: f"<code>{m.group(1)}</code>", out)
	out = _BOLD.sub(lambda m: f"<strong>{m.group(1)}</strong>", out)

	def link(match: re.Match[str]) -> str:
		label, url = match.group(1), html.unescape(match.group(2))
		if not url.startswith(("https://", "mailto:")):
			return label
		return f'<a href="{html.escape(url, quote=True)}" rel="noopener noreferrer">{label}</a>'

	return _LINK.sub(link, out)


def render_markdown(source: str) -> str:
	"""Render the supported Markdown subset to HTML."""
	lines = source.replace("\r\n", "\n").split("\n")
	parts: list[str] = []
	paragraph: list[str] = []
	list_tag: str | None = None

	def flush_paragraph() -> None:
		if paragraph:
			parts.append(f"<p>{_inline(' '.join(paragraph))}</p>")
			paragraph.clear()

	def close_list() -> None:
		nonlocal list_tag
		if list_tag:
			parts.append(f"</{list_tag}>")
			list_tag = None

	for raw in lines:
		line = raw.strip()
		if not line:
			flush_paragraph()
			close_list()
			continue
		heading = re.match(r"^(#{1,4})\s+(.*)$", line)
		bullet = re.match(r"^[-*]\s+(.*)$", line)
		ordered = _ORDERED.match(line)
		if heading:
			flush_paragraph()
			close_list()
			level = len(heading.group(1))
			parts.append(f"<h{level}>{_inline(heading.group(2))}</h{level}>")
		elif line in {"---", "***"}:
			flush_paragraph()
			close_list()
			parts.append("<hr>")
		elif line.startswith(">"):
			flush_paragraph()
			close_list()
			parts.append(f"<blockquote>{_inline(line.lstrip('>').strip())}</blockquote>")
		elif bullet or ordered:
			flush_paragraph()
			tag = "ul" if bullet else "ol"
			if list_tag != tag:
				close_list()
				parts.append(f"<{tag}>")
				list_tag = tag
			item = bullet.group(1) if bullet else line[ordered.end() :]
			parts.append(f"<li>{_inline(item)}</li>")
		else:
			close_list()
			paragraph.append(line)
	flush_paragraph()
	close_list()
	return "\n".join(parts)


def text_sha256(text: str) -> str:
	"""SHA-256 of ``text`` with line endings normalised, so Windows and Linux checkouts agree."""
	normalised = text.replace("\r\n", "\n").replace("\r", "\n")
	return hashlib.sha256(normalised.encode("utf-8")).hexdigest()


def _load_approvals(legal_dir: Path) -> dict[str, Any]:
	try:
		data = json.loads((legal_dir / APPROVALS_FILE).read_text(encoding="utf-8"))
	except (OSError, ValueError):
		return {}
	return data if isinstance(data, dict) else {}


def publication_status(page: str, legal_dir: Path | None = None) -> dict[str, Any]:
	"""Every publication condition for ``page`` (read-only; used by the route and the CLI)."""
	legal_dir = legal_dir or LEGAL_DIR
	filename = _PAGES[page][0]
	status: dict[str, Any] = {
		"file": filename,
		"exists": False,
		"markers": [],
		"sha256": None,
		"approval": None,
		"approved": False,
		"text": None,
	}
	try:
		text = (legal_dir / filename).read_text(encoding="utf-8")
	except OSError:
		return status
	if not text.strip():
		return status
	status["exists"] = True
	status["markers"] = [marker for marker in DRAFT_MARKERS if marker in text]
	status["sha256"] = text_sha256(text)
	entry = _load_approvals(legal_dir).get(filename)
	if isinstance(entry, dict):
		status["approval"] = {key: entry.get(key) for key in (*APPROVAL_FIELDS, "sha256")}
		status["approved"] = (
			not status["markers"]
			and entry.get("sha256") == status["sha256"]
			and all(isinstance(entry.get(key), str) and entry[key].strip() for key in APPROVAL_FIELDS)
		)
	if status["approved"]:
		status["text"] = text
	return status


def load_published_text(page: str) -> str | None:
	"""The approved Markdown for ``page``, or ``None`` while it is missing, a draft or unapproved."""
	return publication_status(page)["text"]


def _nav(current: str) -> str:
	items = []
	for path, label in _NAV:
		marker = ' aria-current="page"' if path == current else ""
		items.append(f'<li><a href="{path}"{marker}>{html.escape(label)}</a></li>')
	return '<nav aria-label="Legal pages"><ul>' + "".join(items) + "</ul></nav>"


def _footer() -> str:
	return (
		"<footer><p>BALKAVACH is operated by "
		f"{html.escape(OPERATOR['name'])}. Questions or complaints: "
		f'<a href="mailto:{OPERATOR["email"]}">{OPERATOR["email"]}</a> · '
		'<a href="/contact">all contact details</a></p></footer>'
	)


def _document(title: str, body: str, nonce: str, *, path: str = "", description: str = "") -> str:
	meta = ""
	if description:
		meta += f'<meta name="description" content="{html.escape(description, quote=True)}">'
	if path:
		meta += f'<link rel="canonical" href="{CANONICAL_BASE}{path}">'
	return (
		'<!doctype html><html lang="en"><head><meta charset="utf-8">'
		'<meta name="viewport" content="width=device-width, initial-scale=1">'
		f"<title>{html.escape(title)}</title>{meta}"
		f'<style nonce="{nonce}">{_STYLE}</style></head>'
		f"<body>{_nav(path)}<main>{body}</main>{_footer()}</body></html>"
	)


def _headers(nonce: str, *, cacheable: bool) -> dict[str, str]:
	return {
		"Cache-Control": "public, max-age=300" if cacheable else "no-store",
		"Referrer-Policy": "no-referrer",
		"X-Content-Type-Options": "nosniff",
		"X-Frame-Options": "DENY",
		"Content-Security-Policy": (
			f"default-src 'none'; style-src 'nonce-{nonce}'; "
			"base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
		),
	}


def render_legal_page(page: str) -> HTMLResponse:
	_, title, path, description = _PAGES[page]
	nonce = secrets.token_urlsafe(16)
	status = publication_status(page)
	text = status["text"]
	if text is None:
		body = (
			f"<h1>{html.escape(title)}</h1>"
			'<p class="notice">This page is being prepared and will be available soon. '
			"For privacy questions, contact "
			f'<a href="mailto:{SUPPORT_EMAIL}">{SUPPORT_EMAIL}</a>.</p>'
		)
		return HTMLResponse(
			_document(title, body, nonce, path=path),
			status_code=503,
			headers=_headers(nonce, cacheable=False),
		)
	approval = status["approval"]
	version_line = (
		f'<p class="version">Version {html.escape(approval["version"])} · '
		f"Effective {html.escape(approval['effective_date'])}</p>"
	)
	rendered = render_markdown(text)
	# Show the approved version and effective date right under the page heading.
	heading_end = rendered.find("</h1>")
	rendered = (
		rendered[: heading_end + 5] + version_line + rendered[heading_end + 5 :]
		if heading_end >= 0
		else version_line + rendered
	)
	return HTMLResponse(
		_document(title, rendered, nonce, path=path, description=description),
		headers=_headers(nonce, cacheable=True),
	)


def render_contact_page() -> HTMLResponse:
	nonce = secrets.token_urlsafe(16)
	esc = {key: html.escape(value) for key, value in OPERATOR.items()}
	body = (
		"<h1>BALKAVACH — Privacy &amp; Grievance Contact</h1>"
		"<dl>"
		f"<dt>Operator</dt><dd>{esc['name']} ({esc['designation']})</dd>"
		f"<dt>Product</dt><dd>{esc['product']} — {esc['business']}</dd>"
		f'<dt>Email</dt><dd><a href="mailto:{esc["email"]}">{esc["email"]}</a></dd>'
		f"<dt>Postal address</dt><dd>{esc['address']}</dd>"
		f'<dt>Contact number</dt><dd><a href="tel:{esc["phone_href"]}">{esc["phone"]}</a></dd>'
		"</dl>"
		"<h2>How to reach us</h2>"
		"<ul>"
		"<li><strong>Privacy complaints and other grievances:</strong> email us with the subject "
		"“Grievance”, describe the problem and tell us the email address of your BALKAVACH parent "
		"account. You can also write to the postal address or call the number above.</li>"
		"<li><strong>Access or correction of personal data:</strong> email us with the subject "
		"“Data request”. Many details can be corrected directly in the app under Settings.</li>"
		"<li><strong>Withdrawing consent:</strong> a parent can switch off Talk to Panda’s microphone "
		"for a child in the app at any time. To withdraw consent for BALKAVACH as a whole, delete the "
		"account (below) or email us.</li>"
		'<li><strong>Deleting your account:</strong> in the app go to Settings → Delete account, or use '
		'the <a href="/delete-account">account deletion page</a> without signing in.</li>'
		"</ul>"
		"<p>So that we only act for the account holder, we may ask you to confirm a request from the "
		"email address registered to your parent account. Please do not send passwords or one-time "
		"codes.</p>"
	)
	return HTMLResponse(
		_document(
			"BALKAVACH Privacy & Grievance Contact",
			body,
			nonce,
			path="/contact",
			description="Contact details for privacy questions, grievances, data requests and account deletion at BALKAVACH.",
		),
		headers=_headers(nonce, cacheable=True),
	)


@router.get("/privacy-policy", response_class=HTMLResponse)
@router.get("/privacy-policy/", response_class=HTMLResponse)
def privacy_policy_page() -> HTMLResponse:
	return render_legal_page("privacy")


@router.get("/terms", response_class=HTMLResponse)
@router.get("/terms/", response_class=HTMLResponse)
def terms_page() -> HTMLResponse:
	return render_legal_page("terms")


@router.get("/contact", response_class=HTMLResponse)
@router.get("/contact/", response_class=HTMLResponse)
def contact_page() -> HTMLResponse:
	return render_contact_page()


@router.get("/account-deletion")
@router.get("/account-deletion/")
def account_deletion_redirect() -> RedirectResponse:
	return RedirectResponse("/delete-account", status_code=308)
