# doco-cd REST API reference (for Docmote)

Source: <https://doco.cd/latest/Endpoints/REST-API/> (upstream repo: <https://github.com/kimdre/doco-cd>).
Copied 2026-12-16. This is a condensed copy of the endpoint list, auth rules and parameters.
**It does not describe response bodies.** Response shapes come only from `fixtures/*.json`.

If upstream changes, update this file first, then the code.

## Basics

- Base path: `/v1/api` (health is `/v1/health`, outside the API path).
- HTTPS is optional on the server side (TLS cert and key settings). The app accepts `http://` or `https://` base URLs.
- The REST API is off when no API keys are configured (`API_KEYS` or `API_KEYS_FILE`, YAML list, loaded at startup only).
- Optional OpenAPI 3.2 spec when `OPENAPI_ENABLED=true`: spec at `/openapi/rest.json`, Swagger UI at `/docs/`.
- Runs are tracked in memory and are lost when doco-cd restarts.

## Authentication

- Send the key in the `x-api-key` header on every `/v1/api/` request.
- `401`: missing or invalid key.
- `403`: valid key without the needed permission.
- Unknown project/stack action paths return a plain-text `404`.

Each key has either a preset `role` or an explicit `permissions` list. Roles are cumulative:

| Role | Permissions |
| --- | --- |
| `read` | `health:read`, `jobs:read`, `runs:read`, `sync_windows:read` |
| `inspect` | read + `projects:inspect`, `stacks:inspect` |
| `write` | inspect + `jobs:trigger`, `mirrors:compact`, `poll:trigger`, `projects:control`, `stacks:control` |
| `full` | write + `projects:delete`, `stacks:delete` |

Docmote uses an **inspect** key for browsing and a **write** key for actions. It never needs `full`.

## Common query parameters

| Name | Type | Default | Meaning |
| --- | --- | --- | --- |
| `context` | string | `default` | Docker context to target |
| `timeout` | integer | `30` | Timeout in seconds |

## Endpoints Docmote may call (v1)

| Feature | Method | Path | Query (default) | Permission (min role) | Body | Documented status codes |
| --- | --- | --- | --- | --- | --- | --- |
| Health | GET | `/v1/health` | none | separate access rules | none | `200` healthy, `503` unhealthy (body has `details`, and `error` when unhealthy) |
| Runs list | GET | `/v1/api/runs` | `limit` (50, max 200), `status` (`accepted`, `running`, `succeeded`, `failed`, `skipped`), `trigger` (`webhook`, `poll`, `scheduled_job`, `mirror_compaction`) | `runs:read` (read) | none | |
| Run detail | GET | `/v1/api/run/{jobID}` | none | `runs:read` (read) | none | |
| Reconcile (poll run) | POST | `/v1/api/poll/run` | `wait` (true: wait for the poll run to finish before responding) | `poll:trigger` (write) | JSON array of poll configs | `202` when a sync window defers every deployment or all are paused (pause reason as `content`); `400` if `schedule` and a non-zero `interval` are both set |
| Projects list | GET | `/v1/api/projects` | `all` (false; true includes stopped), `context` | `projects:inspect` (inspect) | none | |
| Project detail | GET | `/v1/api/project/{projectName}` | `context` | `projects:inspect` (inspect) | none | |
| Start project | POST | `/v1/api/project/{projectName}/start` | `context` | `projects:control` (write) | none | |
| Stop project | POST | `/v1/api/project/{projectName}/stop` | `context` | `projects:control` (write) | none | |
| Restart project | POST | `/v1/api/project/{projectName}/restart` | `timeout` (30), `context` | `projects:control` (write) | none | |
| Recreate project | POST | `/v1/api/project/{projectName}/recreate` | `service` (optional), `timeout` (30), `context` | `projects:control` (write) | none | `409` if the source can't be verified or the commit can't be exported |

### Poll config body (`POST /v1/api/poll/run`)

A JSON array. Each item needs `url` (the Git clone URL). Upstream examples also show `reference` and
`deployments` (each with `name`, `working_dir`, `env_files`, `"pause": true`). `run_once`, `interval` and
`schedule` are ignored for API-triggered polls. Full field list: doco-cd's Poll Settings docs page.
Docmote sends the user's poll config as opaque JSON; it does not model it.

## Later (not v1, ask before using)

| Feature | Method | Path | Query (default) | Permission (min role) | Documented status codes |
| --- | --- | --- | --- | --- | --- |
| Jobs list | GET | `/v1/api/jobs` | `stack`, `context` | `jobs:read` (read) | |
| Run job | POST | `/v1/api/job/{jobName}/run` | `stack`, `wait` (true), `context` | `jobs:trigger` (write) | `200`, `202`, `404`, `409` |

## Never call

These exist upstream but are out of scope for Docmote. Do not add them to `Endpoint`.

- `DELETE /v1/api/project/{projectName}` (full)
- `DELETE /v1/api/stack/{stackName}` (full)
- `POST /v1/api/storage/compact` (write; storage compaction is out of scope)
- `GET /v1/api/sync-windows` (read; not in scope)
- All Swarm stack endpoints: `GET /v1/api/stacks`, `GET /v1/api/stack/{stackName}`,
  `POST /v1/api/stack/{stackName}/scale|restart|run`
