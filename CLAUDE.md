# doco-cd iOS client

Native SwiftUI app for viewing and controlling a doco-cd instance via its REST API.

## Rules
- SwiftUI + Swift Concurrency only. No third-party packages.
- Build models ONLY from files in fixtures/. Never guess fields; if a field is missing, ask.
- API reference is docs/api.md. Do not call endpoints not listed there.
- Never call delete endpoints. Never require a key with the `full` role.
- API keys live in Keychain only, never UserDefaults or logs.
- Write actions use the write key and must show a confirmation first.

## Scope
v1 = Projects, Runs, Reconcile (with sync windows), Jobs, Settings, ReconcileIntent. Anything else: stop and ask.

## Workflow
- One milestone at a time; finish with tests passing and a short summary.
- Run the decoding tests after any model change.
