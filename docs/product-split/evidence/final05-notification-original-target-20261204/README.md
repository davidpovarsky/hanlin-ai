# FINAL-05: full notification target compilation

## Result and exact scope

The full production `HanlinNotificationExtension` sources compile with their original `HanlinExtensionContracts` and `HanlinScriptExtensions` dependency graph on Mac2. The initial build returned 0 in 106.13 seconds. An incremental build with the current integrated Share store also returned 0 in 4.81 seconds.

This resolves the previous parse-only limitation for `HanlinNotificationService.swift`. It is a macOS arm64 SwiftPM target compilation. It is not an iOS app-extension archive, signing result, APNs delivery, Shortcuts acceptance, or a rerun of the five component tests. Those tests are separately recorded in `../final05-notification-delivery-20261204/`.

## Source qualification

- Notification implementation: `1747dee85fa171d197ead11639d8f5c0466b7da4`.
- Original Platform baseline: `0da39210a607792feb67ebfd3a25da7a1ec0c548`.
- All 487 Platform files (15,976,273 bytes) were compared against their exact baseline Git blob IDs before copying from the existing read-only Mac2 source donor.
- The initial build used those 487 unchanged files.
- The second build replaced only `Packages/HanlinPlatform/Sources/HanlinScriptStore/HanlinShareInboxStore.swift` with the current file from `db14c1fb0fca8c3a5578c9151df05e43ef070236`, SHA256 `15e8e558d319a9880b2b03719d812656f93d58b000f650014f96c64eea30d092`. The other 486 Platform files were unchanged.
- The actual compiled notification sources have SHA256 `9749f0fe2ce0823ae9faeea39d718283154b110df720bec02f8baa886e6c212d` (service) and `a4b62b10cbb9db99061aa929cda00dc32fb085ea572607daabc58043d7859efd` (per-delivery ownership).
- The verification driver selects the production target and its two original Platform product dependencies. It does not resolve the unrelated Expo binary products declared elsewhere in the full AppExtensions package. It introduces no dependency modules, mock types, source shims, or replacement engines.
- Six original upstream repositories were copied into an isolated cache, with the exact existing resolved revisions checked before compilation. The resolver output and unchanged pin verification are retained. No upstream producer was run.

The current-source join is deliberately explicit; this does not qualify every source change in the evolving MiniApps candidate. Native source applicability and the consolidated iOS candidate remain owned by the parent and original producer.

## Environment and commands

Mac2: `host_a7a5c99a2800101b`, normal `m1` account; Xcode 27.0 / 27A266a; Apple Swift 6.4 / swiftlang-6.4.0.34.1; arm64-apple-macosx27.0.0.

Workspace: `/Users/m1/builds/hanlin-final05-bridge-20261204/notification-original-target`

Isolated scratch: `/Users/m1/caches/managed/derived/87d840fa0a4b34d4d03ee8c8/notification-original`

Both builds used `--disable-automatic-resolution --jobs 2 --target HanlinNotificationExtension`. The recorded runner scripts contain the exact commands, own-file lock, cache paths, and pin checks. Existing unrelated jobs and caches were retained.

Initial resolve/build: 2026-12-04 01:53:10–01:55:03 UTC. Current-source incremental build: 01:56:59–01:57:05 UTC. Existing upstream warnings are retained in the raw logs.

## Evidence

`EVIDENCE_MANIFEST.json` records the checksummed transferred originals. `COMPILED_SOURCE.json` records the actual compiled source files and toolchain. The raw logs, runners, verification-driver manifest, lockfile, Platform Git-blob manifest, six upstream revisions, and current-source join are included.
