"""Public Privacy Policy and Terms pages: ``/privacy-policy`` and ``/terms``.

The text lives in Markdown files under ``app/content/legal/`` (``privacy_policy.md`` and
``terms.md``) so the owner can publish approved wording without a code change. A page is served
only when its file exists and contains none of the draft markers below. Until then the route
answers 503 with a short "being prepared" notice, so unapproved draft text (open ``OWNER ACTION``
or ``LEGAL REVIEW REQUIRED`` items) can never go public by accident.

Rendering supports a deliberately small Markdown subset (headings, paragraphs, lists, block
quotes, horizontal rules, ``**bold**``, ``code`` and ``[text](https://…)`` / ``mailto:`` links).
Everything is HTML-escaped first; any other link scheme is rendered as plain text. The pages run
no script, and a per-request nonce CSP allows only their own stylesheet.
"""

from __future__ import annotations

import html
import re
import secrets
from pathlib import Path

from fastapi import APIRouter
from fastapi.responses import HTMLResponse

router = APIRouter(include_in_schema=False)

LEGAL_DIR = Path(__file__).resolve().parent.parent / "content" / "legal"

SUPPORT_EMAIL = "hello@balkavach.tech"

DRAFT_MARKERS = ("OWNER ACTION", "LEGAL REVIEW", "NOT FOR PUBLICATION", "DRAFT")

_PAGES = {
	"privacy": ("privacy_policy.md", "BALKAVACH Privacy Policy"),
	"terms": ("terms.md", "BALKAVACH Terms of Service"),
}

_STYLE = (
	"body{font-family:system-ui,-apple-system,'Segoe UI',Roboto,sans-serif;line-height:1.6;"
	"color:#1f2937;background:#fff;margin:0;padding:24px 16px}"
	"main{max-width:760px;margin:0 auto}"
	"h1{font-size:1.75rem;line-height:1.25}h2{font-size:1.3rem;margin-top:2rem}"
	"h3{font-size:1.1rem}a{color:#1d4ed8}code{background:#f3f4f6;padding:0 4px;border-radius:4px}"
	"blockquote{margin:1rem 0;padding:.5rem 1rem;border-left:4px solid #d1d5db;background:#f9fafb}"
	"hr{border:0;border-top:1px solid #e5e7eb;margin:2rem 0}"
	".notice{padding:16px;border-radius:8px;background:#fef3c7}"
	"@media (prefers-color-scheme:dark){body{color:#e5e7eb;background:#111827}"
	"a{color:#93c5fd}code,blockquote{background:#1f2937}.notice{background:#422006}}"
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


def load_published_text(page: str) -> str | None:
	"""The approved Markdown for ``page``, or ``None`` while it is missing or still a draft."""
	filename, _ = _PAGES[page]
	path = LEGAL_DIR / filename
	try:
		text = path.read_text(encoding="utf-8")
	except OSError:
		return None
	if not text.strip() or any(marker in text for marker in DRAFT_MARKERS):
		return None
	return text


def _document(title: str, body: str, nonce: str) -> str:
	return (
		'<!doctype html><html lang="en"><head><meta charset="utf-8">'
		'<meta name="viewport" content="width=device-width, initial-scale=1">'
		f"<title>{html.escape(title)}</title>"
		f'<style nonce="{nonce}">{_STYLE}</style></head>'
		f"<body><main>{body}</main></body></html>"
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
	_, title = _PAGES[page]
	nonce = secrets.token_urlsafe(16)
	text = load_published_text(page)
	if text is None:
		body = (
			f"<h1>{html.escape(title)}</h1>"
			'<p class="notice">This page is being prepared and will be available soon. '
			"For privacy questions, contact "
			f'<a href="mailto:{SUPPORT_EMAIL}">{SUPPORT_EMAIL}</a>.</p>'
		)
		return HTMLResponse(
			_document(title, body, nonce), status_code=503, headers=_headers(nonce, cacheable=False)
		)
	return HTMLResponse(_document(title, render_markdown(text), nonce), headers=_headers(nonce, cacheable=True))


@router.get("/privacy-policy", response_class=HTMLResponse)
@router.get("/privacy-policy/", response_class=HTMLResponse)
def privacy_policy_page() -> HTMLResponse:
	return render_legal_page("privacy")


@router.get("/terms", response_class=HTMLResponse)
@router.get("/terms/", response_class=HTMLResponse)
def terms_page() -> HTMLResponse:
	return render_legal_page("terms")
