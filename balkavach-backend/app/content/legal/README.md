# Published legal pages

`https://api.balkavach.tech/privacy-policy` serves `privacy_policy.md` from this folder, and
`https://api.balkavach.tech/terms` serves `terms.md` (see `app/api/legal_pages.py`).

- Until a file exists, the page answers **503 "being prepared"**.
- A file that still contains `OWNER ACTION`, `LEGAL REVIEW`, `NOT FOR PUBLICATION` or `DRAFT`
  anywhere is treated as a draft and is **not** published (same 503).
- To publish: put the owner- and legally-approved text here (start from
  `docs/release/PRIVACY_POLICY_DRAFT.md` / `TERMS_AND_CONDITIONS_DRAFT.md`, resolve every marker,
  set the effective date), deploy, and restart the API.
- Supported Markdown: `#`–`####` headings, paragraphs, `-`/`*`/`1.` lists, `>` quotes, `---`,
  `**bold**`, `` `code` `` and `[text](https://…)` or `mailto:` links. Other HTML is escaped.
- After publishing, bump the consent version in the admin panel so parents re-consent.
