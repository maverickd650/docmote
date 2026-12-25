# Fixtures

Real responses captured from your own doco-cd instance. Models in `DocmoteKit/Sources/DocmoteKit/Models/` are built **only**
from these files, and the decoding tests load them. Nothing here is invented.

## How to capture

**This repo is public.** Everything here gets published, so every file is sanitised before it's committed.

Run the capture script from the repo root. It only sends `GET` requests, so it changes nothing on the server.

```sh
export DOCO_URL=https://doco.home.lan          # your base URL (over VPN is fine)
export DOCO_INSPECT_KEY=...                    # inspect-role key
export DOCO_READ_KEY=...                       # optional: read-only key, for the 403 sample
export DOCO_HEALTHY_PROJECT=web                # a running project
export DOCO_STOPPED_PROJECT=old-app            # a stopped project
export SANITIZE_EXTRA="home.lan,nas01,myuser"  # private names to replace with "example"
scripts/capture-fixtures.sh
```

Then look in `fixtures/runs.json` for a succeeded and a failed run ID, and run it again with
`DOCO_SUCCESS_RUN=<id> DOCO_FAILED_RUN=<id>` set to capture the run details.

What `scripts/sanitize.jq` does to every response:

- Any field whose name looks secret (`password`, `token`, `secret`, `auth`, `credential`, `cert`, ...) becomes `"REDACTED"`.
- `NAME=value` strings (container env vars) keep the name and lose the value: `TZ=REDACTED`.
- `user:pass@` in URLs, email addresses and IPv4 addresses are replaced with placeholders.
- Your server's hostname and anything in `SANITIZE_EXTRA` become `example`.
- JSON types and structure are kept, so the models still match reality.

It's a safety net, not a guarantee. **Read every file before you commit it.** The script ends with
a leftover check that flags IPs, emails and your hostname if any slipped through.

To sanitise a file you captured by hand: `jq --arg extra "$SANITIZE_EXTRA" -f scripts/sanitize.jq raw.json > fixtures/name.json`

## Files needed for milestone 1

| File | Request | Notes |
| --- | --- | --- |
| `health.json` | `GET /v1/health` | Healthy response. |
| `projects.json` | `GET /v1/api/projects` | |
| `projects-all.json` | `GET /v1/api/projects?all=true` | Should include at least one stopped project. |
| `project-healthy.json` | `GET /v1/api/project/{name}` | A running, healthy project. |
| `project-stopped.json` | `GET /v1/api/project/{name}` | A stopped project. |
| `runs.json` | `GET /v1/api/runs` | Ideally includes at least one failed run. |
| `run-success.json` | `GET /v1/api/run/{jobID}` | A succeeded run. |
| `run-failure.json` | `GET /v1/api/run/{jobID}` | A failed run. |
| `error-401.json` (or `.txt`) | Any `/v1/api/` call with a wrong key | The script sends a fake key. |
| `error-403.json` (or `.txt`) | `GET /v1/api/projects` with a `read`-role key | Needs `DOCO_READ_KEY`. |
| `runs-failed.json` | `GET /v1/api/runs?status=failed` | Checks the filter the Runs screen uses. |
| `STATUS.md` | (written by the script) | Status codes and content types, and whether `/v1/health` works without a key. |
| `poll-config.json` | The body you'd send to `POST /v1/api/poll/run` | Not fetched from the server: sanitise your own config file with the `jq` command above. |

## Files needed for write actions (milestones 3 and 5)

These change state, so they aren't in the script. Capture them when it's safe (for example on a
throwaway project), with the **write** key:

```sh
export DOCO_WRITE_KEY=...
P=throwaway-project
for action in stop start restart recreate; do
  curl -sS -X POST -H "x-api-key: $DOCO_WRITE_KEY" -w '\nHTTP %{http_code}\n' \
    "$DOCO_URL/v1/api/project/$P/$action" | tee "/tmp/project-$action.raw"
done

# Reconcile: this triggers a real deploy. Send your real poll config file (not the sanitised copy).
time curl -sS -X POST -H "x-api-key: $DOCO_WRITE_KEY" -H 'Content-Type: application/json' \
  --data @/path/to/your-poll-config.json -w '\nHTTP %{http_code}\n' \
  "$DOCO_URL/v1/api/poll/run" | tee /tmp/poll-run-wait.raw
curl -sS -X POST -H "x-api-key: $DOCO_WRITE_KEY" -H 'Content-Type: application/json' \
  --data @/path/to/your-poll-config.json -w '\nHTTP %{http_code}\n' \
  "$DOCO_URL/v1/api/poll/run?wait=false" | tee /tmp/poll-run-nowait.raw
```

Remove the trailing `HTTP ...` line from each `.raw` file, sanitise it with the `jq` command above into
`fixtures/project-<action>.json`, `fixtures/poll-run-wait.json` and `fixtures/poll-run-nowait.json`,
and add each status code (and how long the waiting poll run took) to `fixtures/STATUS.md`.

## Optional but helpful

- `openapi-rest.json`: `GET /openapi/rest.json` if you can set `OPENAPI_ENABLED=true`. It may document
  response schemas, but the captured samples above still win where they differ.
- `jobs.json`: `GET /v1/api/jobs`, only if you use scheduled jobs (that feature is post-v1).
