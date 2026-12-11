# PR50 — recovered actual macOS package evidence

The original SQC run built and passed **15 test methods / 28 concrete invocations** of `HanlinTaskWorkspaceCatalogTests` at source `d32e74e286ef136ffb614d37ed524b3773ecfc63`. This includes the new capability-advertisement regression. The suite reports 0.390 seconds and `native.exit` is exactly `0\n`.

The retained time log brackets the original command at **2026-12-11 02:12:20–02:15:30 UTC**. The build log reports 178.82 seconds. Root retrieved the existing owner's files read-only at 03:09–03:13 UTC and an independent internal reviewer checked the complete evidence. No tests were repeated.

## Source and profile

The original installer selected the sole exported product `HanlinA2UI` plus `includeTestTargets=["HanlinTaskVisualizationUITests"]`. The actual generated package contains eight original targets; TaskVisualizationKit remains an optional adapter/test dependency at `c26ea9b07345e0950d2849830bb6e8883016d626`.

The original proof script checks selected tracked source bodies against Git and checks all 16 resolved checkout revisions and tracked cleanliness. Its saved before/after outputs are byte-identical and record 550 selected files / 27,960,861 bytes. The original installer/check outputs are also byte-identical. The actual generated package, generated metadata and complete resolved file match those receipts.

## Files

- `native.log`: complete original build/test stream, including warnings.
- `support-files.original.json`: exact provider output containing all 12 original support-file bodies and hashes: private lock, before/after proof, original proof script, install/check results, exit/time files, resolution, storage and seed records.
- `generated-files.original.json`: exact provider output with the actual generated package, metadata, resolved file and a current process-path observation.
- `PEER-REVIEW.json`: independent source/evidence membership review, exact test method/case map and limits.
- `ROOT-ACCEPTANCE.json`: Root's narrow acceptance and source/evidence identities.

Raw JSON providers are preserved byte-for-byte, including their physical timestamp representations. Individual embedded file bodies were independently verified without newline conversion.

## Limits

This is a **macOS selected package-suite result**. It does not establish a failing baseline, an iOS build, the original full runner's generic iOS step, app-hosted tests, mounted UI, persistent app commits, interactive Snippets, Share Extensions or Shortcuts execution. Existing test host/commit-gate fixtures remain explicit boundaries.

The owner reported Xcode 27.0 / 27A266a and Swift 6.4. The saved log reports Testing Library 2084 and `arm64e-apple-macos14.0`; a standalone exact tool-selection/launch receipt has not been recovered here. Exact native argv and retrospective known-PID/PGID closure remain unknown. The 03:13 check found no current command lines under the original SQC path; that is only a current observation.

No canonical manifest, product source, dependency lock, integration branch or release state changes in this evidence commit. PR50 remains a separate draft pending the remaining gates and source-owner integration.
