# Published legal pages

`https://api.balkavach.tech/privacy-policy` serves `privacy_policy.md` from this folder, and
`https://api.balkavach.tech/terms` serves `terms.md` (see `app/api/legal_pages.py`).
`/contact` (operator and grievance details) is always served; `/account-deletion` redirects to
`/delete-account`.

A page is published only when **all** of these are true; otherwise it answers **503 "being
prepared"**:

1. The file exists and is not empty.
2. It contains none of `OWNER ACTION`, `LEGAL REVIEW`, `NOT FOR PUBLICATION`, `DRAFT`.
3. `approvals.json` has an entry for the file whose `sha256` matches the file's current text and
   whose `approved_by`, `approved_on`, `version` and `effective_date` are filled in.

Any edit after approval unpublishes the page until it is approved again. The page shows the
approved `version` and `effective_date` under its heading.

Check the state at any time (read-only; exit 0 only when both pages would be published):

```bash
python -m app.cli legal-status
```

## Recording an approval (only with real approval evidence)

1. Make sure the text in this folder is exactly the text that was approved.
2. Run `python -m app.cli legal-status` and copy each file's `sha256`.
3. Create `approvals.json` here:

```json
{
  "privacy_policy.md": {
    "sha256": "<sha256 from legal-status>",
    "approved_by": "<name, role>",
    "approved_on": "YYYY-MM-DD",
    "version": "YYYY-MM-DD",
    "effective_date": "D Month YYYY"
  },
  "terms.md": { "...": "same fields" }
}
```

4. Run `legal-status` again: both files must show `published: YES`. Record the approval in
   `docs/release/legal-review-register.md` §4.
5. Commit, deploy and restart the API. Then raise the consent version in the admin panel
   (`consent_versions.parent_guardian_terms`, currently `2026-10-draft`) to the approved `version`,
   so every parent is asked to accept the published documents.

Supported Markdown: `#`–`####` headings, paragraphs, `-`/`*`/`1.` lists, `>` quotes, `---`,
`**bold**`, `` `code` `` and `[text](https://…)` or `mailto:` links. Other HTML is escaped.
