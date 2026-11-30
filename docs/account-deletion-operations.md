# Account-deletion storage cleanup — operations

Audience: the server operator. Covers the `deletion-retry`, `deletion-report` and `deletion-requeue`
commands (`balkavach-backend/app/cli.py`) and the job states in
`app/services/account_deletion_service.py`. Run every command from `balkavach-backend` with the same
environment as the API (`DATABASE_URL`, `STORAGE_PROVIDER`, `S3_*`).

## How deletion works

1. In one database transaction the account (or child) rows are deleted, sessions and device tokens
   revoked, and an `account_deletion_jobs` row is written with the photo storage keys to remove.
2. Right after the commit the API tries to delete those photos (attempt 1). If that works the job is
   `completed` and the API answers 204.
3. If any photo cannot be deleted, the API answers `503 deletion_incomplete`. The account is already
   gone; the app signs the user out and says cleanup is pending. The job waits for the retry command.

## Job states

| Status | Meaning | Picked up by `deletion-retry`? |
|---|---|---|
| `pending_storage` | Created; cleanup not attempted yet (e.g. the API process died after commit) | Yes, immediately |
| `storage_retry_pending` | An attempt failed with a retryable error | Yes, when its backoff has passed |
| `storage_failed` | **Terminal**: attempts exhausted, or a non-retryable error | **No** — operator action needed |
| `completed` | Every photo deleted, receipt written | No |

Retries only delete the storage keys listed in the job. They never touch account rows, so a retry can
never restore deleted data. An object that is already gone (`NoSuchKey`) counts as deleted.

**Retryable** (back off and try again): network errors, timeouts, throttling, S3 5xx, anything unknown.
**Non-retryable** (terminal at once): `AccessDenied`, `InvalidAccessKeyId`, `SignatureDoesNotMatch`,
`NoSuchBucket`, `InvalidBucketName`, `AllAccessDisabled`, `AccountProblem`, invalid storage key.

### Backoff and limits

After *n* failed attempts the next one is due immediately for *n* ≤ 1, otherwise after
`base × 2^(n−2)` seconds, capped. Defaults: `DELETION_RETRY_BASE_DELAY_SECONDS=300`,
`DELETION_RETRY_MAX_DELAY_SECONDS=21600` (6 h), `DELETION_RETRY_MAX_ATTEMPTS=10`, which gives about
16½ hours of retrying before a job becomes terminal. With a 15-minute schedule the effective spacing is
15 min, 15 min, 15 min, 30 min, 45 min, 1 h 30, 2 h 45, 5 h 30, 6 h.

## Commands

```bash
python -m app.cli deletion-retry [--limit 1-500]   # default 50 due jobs per run
python -m app.cli deletion-report [--limit 1-200]  # read-only JSON
python -m app.cli deletion-requeue <job-uuid>      # operator recovery for ONE terminal job
```

`deletion-retry` prints one line, for example:

```
deletion-retry processed=2 completed=1 failed=1 retry_pending=1 terminal=0 errors=0 not_due=3 locked=0 pending_total=4 terminal_total=0
```

| Field | Meaning |
|---|---|
| `processed` | Jobs attempted this run |
| `completed` | Finished this run |
| `failed` | `retry_pending + terminal + errors` |
| `retry_pending` | Failed this run, will retry later |
| `terminal` | Moved to `storage_failed` this run |
| `errors` | Unexpected exception; the job was rolled back unchanged and will be retried (the batch continues) |
| `not_due` | Waiting for backoff (or beyond `--limit`) |
| `locked` | Being processed by another worker right now |
| `pending_total` / `terminal_total` | Totals after the run |

Exit codes:

| Code | Meaning | Action |
|---|---|---|
| 0 | Nothing failed and no job is terminal | none |
| 1 | An attempt failed this run, or **any** job is in `storage_failed` | Check `deletion-report`; it keeps returning 1 until terminal jobs are resolved, so the alert does not go quiet |
| 2 | Storage not configured, or database error: nothing was attempted | Fix configuration |
| 2 (argparse) | Invalid arguments | Fix the command line |

Output and logs contain counts, job ids, attempt numbers and error *types/codes* only — never email
addresses, codes, tokens, credentials, storage keys or file contents. Log events:
`account_deletion.job_completed`, `account_deletion.job_retry` (warning),
`account_deletion.job_terminal_failure` (error), `account_deletion.job_error` (error),
`account_deletion.job_requeued` (warning), and `account_deletion.code_email_failed` (error, web
deletion codes).

## Inspecting failed jobs

```bash
python -m app.cli deletion-report
```

prints counts by status and the oldest terminal and pending jobs with `job_id`, `target_type`,
`attempts`, `last_error` (error types only, e.g. `ClientError:AccessDenied x1`), timestamps. It changes
nothing and exits 1 when terminal jobs exist.

## Recovering a terminal job

1. Read `last_error` in `deletion-report` and fix the cause (credentials, bucket name, permissions,
   lifecycle/Object Lock rules).
2. Requeue that job: `python -m app.cli deletion-requeue <job_id>`. This only works on
   `storage_failed` jobs. It sets the job back to `storage_retry_pending` with a fresh attempt budget and
   keeps the remaining keys; nothing is marked deleted.
3. Run `python -m app.cli deletion-retry` (or wait for the timer) and confirm the job is `completed`.

Never delete a job row or mark it completed by hand while photos remain in storage.

## Scheduling (owner action — not configured by this repository)

Recommended: every 15 minutes. Examples to adapt:

- systemd (VPS): `deploy/systemd/balkavach-deletion-retry.service` + `.timer`;
  `systemctl enable --now balkavach-deletion-retry.timer`; alert on unit failure (`OnFailure=`).
- Render: the `balkavach-deletion-retry` cron job in `deploy/render-cron-jobs.example.yaml`.

Monitoring: alert on any non-zero exit; additionally watch `terminal_total > 0` and a growing
`pending_total`. Evidence that scheduling works: `systemctl list-timers balkavach-deletion-retry.timer`
and `journalctl -u balkavach-deletion-retry` showing `deletion-retry … failed=0 … terminal_total=0`.
