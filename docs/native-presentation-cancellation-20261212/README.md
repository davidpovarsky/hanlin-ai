# Native presentation and legacy intent cancellation

This isolated candidate combines two reviewed fixes on original Main `1b039c61c08ce315985d5d12a64dd9dc6aad13d9`. Only four existing production/test files change. The original project, schemes, generated package manifest, locks and all other existing source stay unchanged.

## Native presentation task lifetime

The native presentation view now retains the task started by its button, retry and toggle paths. Unmount or task retirement invalidates the lifetime before cancelling the task. Success, error and defer updates require the current lifetime and execution identifier, so an old callback cannot publish into a retired view. Existing request replacement, public initializer, detached cancellation propagation and user state remain intact.

The added XCTest fixture uses the original UIKit host, public renderer/button and real private session transaction lock. It observes loading before removing the view, releases the lock, verifies that a fresh mount remains usable and checks that the retired callback does not publish. It creates no replacement runtime or ModelContainer and does not use the public AppGroup. Five original tests remain byte-exact.

The full packet and independent source review are in [lifecycle](lifecycle/README.md). This source review does not establish mounted execution, worker quiescence, durable rollback or every stale-error/request-overlap case.

## Pre-cancelled legacy public intent

The legacy `HanlinRunScriptActionIntent.perform()` gains only the first-statement `try Task.checkCancellation()`. Its existing parameters, successful enqueue and output behavior are unchanged.

The current regression calls that real public entry point from a self-cancelled child task. The child does not throw its own pre-call cancellation check; it catches only the entry point's `CancellationError`. Before and after that call, the fixture takes a bounded content snapshot of the original **initialized** ScriptingExtensions namespace under its existing transaction lock. It releases the lock before calling perform, so the lock cannot hide the baseline enqueue. All eight old test methods and the original command helper remain exact.

The snapshot refuses links, special files, hard-linked regular files, unstable reads, invalid names and exceeded limits (128 entries, 1 MiB regular-file bytes, depth 8). It compares paths, kinds, permission modes, sizes and full SHA-256 values. It neither redirects nor deletes the public store.

The full current packet is in [legacy-initialized](legacy-initialized/README.md). The earlier absent-root fixture and its source-only peer are preserved in `historical-absent-root/` as **superseded, never executed** evidence. Normal catalog/queue startup can create the original public store; the new fixture uses that initialized state.

## Original host requirements

[ORIGINAL-HOST-CONTRACT.json](ORIGINAL-HOST-CONTRACT.json) binds the existing project, schemes, targets and source selectors.

| Fixture | Existing scheme and target | Remaining admission |
| --- | --- | --- |
| Mounted presentation | AI_HLY / AI_HLYTests | Original UIKit scene and private-lock behavior; actual compilation and focused mounted execution |
| Legacy public intent | HanlinMiniApps / HanlinMiniAppsTests | Fresh owned simulator/AppGroup, normal startup complete, namespace producers/consumers quiescent, effective original entitlement and focused compiled Swift Testing identifier |

The legacy input `HANLIN_TEST_OWNED_LEGACY_INTENT_STORE_ROOT` only checks the real Bundle.main/default-store path. It is not a store override, isolation mechanism or proof of ownership. Missing input is an explicit skipped **NOT_RUN** case; invalid present input fails. The owner must admit each old/candidate arm separately and preserve any real baseline enqueue evidence. The fixture's per-snapshot lock does not establish quiescence while the lock is released.

Both fixtures reuse their original hosts. No new app, test runtime, scheme, runner, singleton reset or public user-store operation is introduced or executed in this source work.

## Evidence and current status

The lifecycle peer `a66c9ad893f13e6dc06e643a7eef37ec278ffb94` and initialized-host peer `a6d0498f3bf59c0fd75f611720705fd3e677cfa2` are source-only clear. Compilation, compiled test discovery, both baseline/candidate executions, host admission and process/device return remain **NOT_RUN/unqualified**.

`FINAL-INTAKE.json` lists the exact four replacements, all evidence additions and complete old-directory identities. Reversing those four leaves and removing this previously absent evidence directory must restore the original Main tree. No Main merge, branch/ref change or native execution is authorized by this evidence candidate.
