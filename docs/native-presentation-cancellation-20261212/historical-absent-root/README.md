# Legacy public intent pre-cancellation

This is a source-only proposal above Hanlin Main `1b039c61c08ce315985d5d12a64dd9dc6aad13d9`.

## Production change

`HanlinRunScriptActionIntent.perform()` now starts with `try Task.checkCancellation()`. The 37-byte insertion rejects a task that is already cancelled before it constructs an invocation or resolves and writes the public store.

The rest of the method and file are exact. Entity/scoped-ID behavior, parameters, foreground continuation, command construction, enqueue protocol, return value, dialog, snippet and `openAppWhenRun` are unchanged. This is a pre-entry check; it does not claim atomicity against cancellation arriving later or rollback of an already-enqueued command.

## Meaningful public-entry regression

The existing `MiniAppsShortcutIntentTests` suite gains `preCancelledLegacyPublicIntentDoesNotEnqueueInFreshOwnedHost`. All eight prior methods remain exact.

The test creates a real Task, cancels that task with `withUnsafeCurrentTask`, records its cancelled flag, and then unconditionally invokes the public `perform()`. It does not call a throwing cancellation probe before the public method. Only a `CancellationError` from that public call satisfies the cancellation oracle; unrelated errors propagate. The real store root must remain absent afterward.

Use the same final test file in both source arms. The old method is expected to return normally and create queue state, causing the new assertions to fail. The corrected method is expected to throw cancellation before store creation. These are expectations only: both arms remain **NOT_RUN**.

## Required original-host boundary

The public method calls the default `HanlinScriptExtensionStore()`. The injected temporary stores in other tests do not redirect it. Its actual path is determined by `Bundle.main`, the entitled `group.com.itorah.chavrusachat` container, and the original MiniApps namespace `HanlinMiniApps/v1/ScriptingExtensions`.

The case is enabled only when `HANLIN_TEST_OWNED_LEGACY_INTENT_STORE_ROOT` is present. Absence is a visible skipped case, never a successful cancellation result or accepted test count. A present but invalid path, different bundle group/namespace, mismatched actual store root or existing store fails the precondition before the public method.

That input is only an exact path binding. It is not a storage override and does not prove ownership, isolation or freshness. An original owner must first admit a genuinely fresh, exclusively owned host/namespace with the original bundle configuration and entitlements. No such current host, exact selector or admission receipt is bound here. Each baseline/candidate arm needs its own qualified fresh scope; do not reuse a baseline-created public store or point the test at a user host.

The test does not delete public-store evidence created by a failed baseline. The separately admitted original owner retains responsibility for that exact host scope. No test-local group configuration, injected public-store override, new application Context or replacement executor is introduced.

## Status

Complete source/path joins, strict patch and whole inverses are verified as data. Swift syntax/type checking, compilation, the existing suite and this public-entry test are **NOT_RUN**. No public `perform()`, shared-store write, host, test, branch, reference or Main transition was executed while preparing this packet.

The separate NativePresentation lifecycle pair remains frozen and is not part of this change.
