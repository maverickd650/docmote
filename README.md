# Docmote

A remote for [doco-cd](https://github.com/kimdre/doco-cd): a native SwiftUI iOS app that talks straight
to a doco-cd instance's REST API. No backend, no third-party packages.

v1 scope: Projects, Runs, Settings, and a Reconcile App Intent. See `CLAUDE.md` for the rules.

## Layout

| Path | What |
| --- | --- |
| `Docmote.xcodeproj` | Xcode project (Xcode 26+, iOS 26+, Swift 6). Folders are synced, so new files are picked up automatically. |
| `Docmote/Networking/` | `DocoClient` actor, `Endpoint` list, `DocoError`, `APIKeys` |
| `Docmote/Models/` | Response models, built only from `fixtures/` (empty until samples exist) |
| `DocmoteTests/` | Swift Testing unit tests; networking is mocked with `URLProtocol` |
| `docs/api.md` | The subset of the doco-cd REST API the app may call |
| `fixtures/` | Sanitised sample responses from a real server (see `fixtures/README.md`) |
| `scripts/` | `capture-fixtures.sh` and `sanitize.jq` for capturing those samples |

## Build and test

Open `Docmote.xcodeproj` and press ⌘U, or:

```sh
xcodebuild test -project Docmote.xcodeproj -scheme Docmote \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Set your team and bundle ID under Signing & Capabilities before running on a device
(the project ships with `com.example.docmote` and no team).
