# Legacy public cancellation in the original initialized host

This is a test-only successor to the unexecuted absent-root fixture `f383c355a9fc066d844327d9372adc21118392e9`. The production first-statement guard remains exactly `9c7c5e1a72a071d4e29d0d21b8642038d6d1513e`. The source base remains Hanlin Main `1b039c61c08ce315985d5d12a64dd9dc6aad13d9`. No host, public intent, source compilation or test has been run.

## Why the fixture changes

Normal MiniApps startup creates the original public store. The checked-in app's `MiniAppsLibrary` alias names `HanlinMiniAppsCatalogView`, whose automatic task refreshes the original provider. That refresh calls `HanlinScriptingPlatform.restore()`, whose empty-queue scan uses `HanlinScriptExtensionStore.withLock`; the lock creates the same `HanlinMiniApps/v1/ScriptingExtensions` directory used by the legacy public intent. The separate foreground queue path can do the same. The catalog scan does not require UIApplication.active.

Therefore an absent public root cannot be assumed merely from a fresh simulator. The predecessor fixture and its source-only peer are retained as superseded evidence, not treated as executed failures. This successor accepts the original initialized namespace and tests the unchanged invariant: an already-cancelled public invocation throws `CancellationError` and does not add, change or remove namespace content.

## Genuine public call and admission

The same `preCancelledLegacyPublicIntentDoesNotEnqueueInFreshOwnedHost` method remains in the original `HanlinMiniAppsTests` target. All eight prior methods and the old command helper are byte-exact.

The input `HANLIN_TEST_OWNED_LEGACY_INTENT_STORE_ROOT` still binds the real absolute default store path. It neither redirects `Bundle.main` nor changes the original AppGroup or storage namespace. Missing input disables the case visibly: **skipped/NOT_RUN, never an accepted pass**. Invalid present input fails.

Before enabling it, the original owner must separately admit a fresh owned simulator/AppGroup, the actual configured host, completed normal startup, and quiescence of all other namespace producers/consumers for the observation interval. The path, a snapshot, an empty queue or a successful lock is not proof of ownership or quiescence. The normal host and original runner remain unchanged.

The child Task cancels itself, records its cancellation state and unconditionally calls real `HanlinRunScriptActionIntent.perform()` once. The child catches only that method's `CancellationError`; it performs no throwing cancellation check first and uses no replacement executor. Unexpected errors propagate.

## Bounded read-only snapshots

The fixture opens the already-existing regular `.transaction.lock` with no create flag and uses the original Darwin `flock` protocol. Each snapshot acquires the lock nonblocking and releases it before returning. The lock is **not held across public perform()**, so the old source remains free to make its real enqueue. A busy lock fails; there is no retry, sleep or fabricated clock.

The private helper admits at most 128 entries including the root, 1 MiB of aggregate regular-file bytes, and depth 8. It includes hidden files and directories. It rejects symlinks, special entries, hardlinked regular files, invalid path components and unstable identities. File reads use bounded 4 KiB buffers and check the original declared size. Before/open/after identities and a final identity pass detect movement during each snapshot.

The comparison covers relative paths, directory/file kinds, permission modes, regular-file lengths and SHA-256 digests of complete bytes. It does not assert unchanged access times, persistent inode identities across two snapshots, ACLs or extended attributes. Read-only locking and reads are not claimed to preserve atime. Root/store content is never created, rewritten or deleted by the snapshot helper.

## Expected outcomes and limits

With an admitted initialized and quiescent original host:

- **Old production + this final test:** the real legacy public call is expected to enqueue and return rather than throw cancellation. The cancellation assertion and the unchanged-content assertion should reject it. This is source-derived, not an observed result.
- **Guarded production + the same test:** the first statement should reject before queue work; both snapshots should match and cancellation should be observed. This also remains unexecuted.
- Any independent producer changing the namespace, busy lock, missing initialized lock, unsupported entry, excessive size or unstable read fails the case. Such a failure is not reclassified as an expected old-source regression or a pass.

Each actual arm requires its own original-owner admission and retained results. The fixture does not delete old-arm queue evidence or reset a shared runtime, AppGroup or ModelContainer. It makes no claim of rollback, global process closure or atomic cancellation after entry.

The complete inverse contains all nine cumulative source groups back to Main1b and all six refinement groups back to f383. The cumulative strict patch has three hunks; the fixture-only refinement has four. The lifecycle pair `775da257` / `d50869a4` remains separately frozen. Combined tree publication is held for independent review of this successor.
