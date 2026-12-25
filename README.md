# Docmote

A native iOS remote for [doco-cd](https://github.com/kimdre/doco-cd). See what's deployed, watch runs, and tell doco-cd to reconcile.

- **Projects:** container state and health, the deployed revision, and start, stop, restart and recreate
- **Runs:** live status, failure messages and container diagnostics
- **Reconcile:** poll a Git or OCI source now and follow the result, with sync window status
- **Jobs:** schedules, last results, and run now
- **Siri and Shortcuts:** a Reconcile action that asks first, then reports the result

## Requirements

- Xcode 27 or later, iOS 27 or later. There are no third-party dependencies.
- doco-cd with `API_KEYS` configured. Written against v0.145.

```yaml
API_KEYS: |
  - key: <long random string>
    role: inspect
  - key: <another long random string>
    role: write
```

Docmote browses with the `inspect` key, and only sends the `write` key once you confirm an action. Leave the write key out to make the app read-only. Docmote never deletes projects, so it doesn't need `full`. Both keys are stored in the keychain.

## Getting started

Open `Docmote.xcodeproj`, set your team and bundle ID under Signing & Capabilities, and run. **Explore with sample data** works without a server.

Plain `http://` works for IP addresses, `.local` names and single-word hostnames. iOS blocks it for other domains, so use HTTPS there.

If a login page such as an OIDC proxy sits in front of doco-cd, let `/v1/` through. Docmote never follows redirects, because that could send the API key to another host.

## Shortcuts

Add sources on the Reconcile tab first, then use **Reconcile Source** in Shortcuts, or say "Reconcile with Docmote". It needs the write key and an unlocked device, and always asks for confirmation, so it can't run unattended. If the deployment takes longer than about 20 seconds, it carries on and you check the result in the app.

## How it's organised

| Path | Contents |
|---|---|
| `Docmote/` | SwiftUI views, App Intents, the keychain, and saved settings |
| `DocmoteKit/` | API client, models, screen state, demo server and tests. Has no UI code, so it also builds on Linux |
| `docs/api.md` | Notes on the doco-cd API |
| `fixtures/`, `scripts/` | How to capture sanitised responses from your own server |

```sh
cd DocmoteKit
swift test

# Also test against a real server. This restarts and reconciles the named project.
DOCMOTE_LIVE_URL=http://localhost:8080 DOCMOTE_LIVE_KEY=... \
  DOCMOTE_LIVE_WRITE_KEY=... DOCMOTE_LIVE_PROJECT=... swift test
```

On Linux, add `-Xlinker --allow-shlib-undefined` if linking the tests fails on `swift::threading::fatal`.

## Limits of the doco-cd API

- It can't list the polls configured on the server, so Docmote keeps its own list of sources. **Find Deployed Sources** fills it from container labels.
- Run history is in memory. It's limited to 50 runs per trigger and is lost when doco-cd restarts.
- Swarm stacks have their own endpoints, which Docmote doesn't use yet.
