# MiniApps Shortcuts SDK host integration — 2026-12-07

## Scope and source
This is an isolated consumer integration, not a Hanlin release or a completed system acceptance.
The host source starts at Studio15b2857a21c60855cb90abbc4e438addf4a32997, preserving its newer
notification delegate split and Xcode graph. Original Get Result commits53bb576e,88da2df7,
3b895a7e,8a99aa6c were reviewed and integrated as separate commits before this host change.

The original iTorahShortcutsKit dependency is pinned to4d47d0b76e799155680adabc4b7d537f32ddcaeb.
That descendant includes PR2 e74078ec and the separately verified Compose publication repair
5e3f4a7a. Six generated host bindings are exact upstream installer output. The original
Hanlin Snippet renderer, Share Inbox, installed catalog, invocation queue and receipt store
retain ownership of MiniApp presentation/execution.

## Executed checks
-8/8 portable graph/ownership/storage tests, exact current pin. Raw output: portable-tests.txt.
-Original canonical localization generator --check:73 keys, en/he/zh-Hans, original18 retained.
-Original complete Xcode graph generator is idempotent with the actual native Swift manifest
dump of unchanged root Package.swift:127 targets,57 products. Its19 absolute workspace prefixes
were rebased to this analysis checkout only; no target/dependency/content was fabricated.
See generator-proof.json.
-SDK products compiled from their actual source for arm64 iOS27 in the package's own Swift5
mode. The exact six host binding files plus the actual thin Bridge notification policy
adapter then passed Swift6/C++20 typechecking with0 diagnostics.
-The first Swift6 host attempt found36 diagnostics caused by the one missing checked Sendable
conformance on BridgeShortcutValue. The upstream template was fixed; enum cases, identifiers,
parameter shapes, and Bridge runtime/storage stayed unchanged. The failure and repaired pass
are preserved in upstream evidence, not discarded.
-Read-only device enumeration on both Macs found0 physical devices at13:53 UTC. Simulators
were explicitly excluded; no physical result is claimed.
-git diff --check passed.

Native SDK/host proof:
https://github.com/davidpovarsky/iTorahShortcutsKit/blob/4d47d0b76e799155680adabc4b7d537f32ddcaeb/Evidence/Swift6Host-20261207/README.md

Compose proof:
https://github.com/davidpovarsky/iTorahShortcutsKit/blob/5e3f4a7a132345fa53a7613e01f8cfebb01d7586/Evidence/ComposePublication-20261207/README.md

## Behavior
Only HanlinMiniApps declares and links the two standalone SDK products. A MiniApps-only
compiler condition routes recognized Bridge foreground notifications through the original
SDK policy. The existing notification ingestion and previous delegate behavior remain in
place for all other notifications. The actual adapter compiles; the entire Hanlin delegate
closure still needs its full app build.

The existing MiniApp Run Action now uses HanlinShortcutResultFile.make, the same original
string/data/canonical JSON conversion used by exact Get Result. No stored invocation schema
or legacy Await behavior changed. The SDK uses a separate namespace within the existing
entitled App Group. The Bluetooth usage description is present and localized en/he.

## Explicit remaining gates
-Whole Hanlin app/delegate compilation and runtime: NOT_RUN.
-Complete Xcode package resolution and project Package.resolved refresh: PENDING. The new
dependency is fixed at an immutable Git revision in the generator/graph; no lock file is
claimed to have been resolved for the complete new graph.
-Get Result14 newly authored cases: compiler/typecheck proof only, runtime NOT_RUN.
-AppIntents metadata/system Shortcuts execution for this full Hanlin candidate: NOT_RUN.
-Interactive Snippet and Share return to the next Shortcuts action: NOT_RUN.
-Physical iPhone/iPad, Bluetooth, notification OS delivery: NOT_RUN.
-No signing/archive/export/TestFlight of the Hanlin candidate and no competing release/main
merge were performed. The original Hanlin integration/release owner retains that work.

Historical51 RC and15 source-integrity checks were not recounted as this candidate's tests.
The SDK's new original ActionsLab/NotificationLab native acceptance wave is tracked separately.
