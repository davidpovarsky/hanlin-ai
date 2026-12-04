# FINAL-05 completion conflict — 2026-12-04

## Product change

Base: `0da39210a607792feb67ebfd3a25da7a1ec0c548` (existing PRO-03 candidate with original SDK 73ff).

`HanlinExternalMiniAppSession.finish` previously returned normally whenever a durable result already existed, even when that result differed from the attempted completion. Consequently `miniapps.complete` reported `{"ok":true}` for a conflicting output or for an output after another session cancelled the same invocation.

The session now retains the actual durable result and throws the existing `MiniAppBridgeError.conflictingResult` on conflict. Identical retries remain successful. The original durable store already enforced this rule; no new transport, schema, engine or public API was introduced.

Two regression cases were added to the original `HanlinMiniAppsTests/CrossAppInvocationTests.swift`:
- `testConflictingCompletionIsRejectedWhileIdenticalRetryRemainsIdempotent`
- `testStaleSessionCannotAcknowledgeCompletionAfterAnotherSessionCancels`

## Executed verification and limits

Mac2: Xcode 27.0 / 27A266a, Apple Swift 6.4. The focused macOS component uses the three original Bridge source files unchanged, exact production mailbox/restore/perform/return/completeJSON/finish/failure/localized method bodies, and the exact new XCTest bodies. Its small scaffold excludes engine loading and UIKit rendering; `view` and `releaseEngine` are verification scaffolding. This is **method-level result arbitration**, not full app, simulator, engine, WidgetKit, physical-device, signing or release acceptance.

| Input | Executed cases | Failures | Exit |
| --- | ---: | ---: | ---: |
| Baseline completion method | 2 | 2 | 1 |
| Candidate completion method | 2 | 0 | 0 |

Baseline failures were precisely the two false-success assertions. The identical-retry, durable-result preservation, pending-outbox and cold-restore assertions were retained. No assertions were weakened.

Command: `swift test --scratch-path /Users/m1/caches/managed/derived/ac8737a4531caf33939246e6/completion --filter CrossAppInvocationTests`.

UTC run: 2026-12-04 01:04:58–01:05:13. Raw Xcode test log display uses the Mac's local clock. Raw logs, source digests and explicit scope are adjacent. The initial `mac-storage build` wrapper setup attempt selected xcodebuild and stopped before any test; its diagnostic is retained in the external evidence, and the actual tests used SwiftPM directly with an owned exclusive process lock and isolated cache.

Full reproducible inputs, scaffold, runner, originals and raw evidence:
- Mac2: `/Users/m1/builds/hanlin-final05-bridge-20261204`
- GCP: `/mnt/development/projects/evidence/hanlin-pro-coordination-20261201/FINAL-05/bridge/completion-conflict-20261204`

Original app execution of the two new selectors remains **NOT_RUN** at this checkpoint and is handed to the coordinated new MiniApps native acceptance build. Existing producer run 47237753102 / attempt 1 / job 144721102200 on source 73ff remains owned by OTZ-PRO-03; it was not relaunched. Existing 8401 signing/release evidence is unchanged.
