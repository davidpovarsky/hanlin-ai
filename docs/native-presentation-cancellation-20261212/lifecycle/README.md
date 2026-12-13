# Native presentation action lifetime

Source-only proposal for `davidpovarsky/hanlin-ai` above Main `1b039c61c08ce315985d5d12a64dd9dc6aad13d9`.

The current content view starts retry, toggle and button actions in unretained tasks. Its existing execution ID protects a newer request from an older result, but disappearance alone does not invalidate that ID or cancel those action tasks. The translation caller replaces the content view with `.id(sessionID)` and forwards its effects to the original session.

## Proposed change

The content view retains its current action task and associates work with the managed view task's lifetime. Request replacement and disappearance invalidate that lifetime before cancellation. Result, error and cleanup publication require both the lifetime and the existing execution ID to match. The original detached executor and its cancellation handler are retained exactly.

The public initializer, renderer, translation caller, request replacement guard and original session/storage contracts remain unchanged. Retiring the view does not claim rollback of native work or durable state that already committed.

## Focused original-host fixture

The existing `HanlinNativePresentationTests.swift` gains one UIKit-only method:

`testMountedActionRetiresOnUnmountAndFreshMountRemainsUsable`

The same final test file is intended for both the old-view baseline and the corrected-view candidate. All five prior test methods and the original publication helpers are preserved byte-for-byte.

The new method compiles and publishes a genuine ScriptWidget action into a private temporary catalog, passes an explicit private `extensionLocal` state root, and mounts the public content view in the existing UIKit test application's connected scene. It activates the original accessibility button, holds that private store's real transaction lock while the action is pending, removes the view, releases the lock, and mounts a fresh request. The fresh view must render and complete its own action; the old view must retain only its initial effect callback.

The window and accessibility traversal reuse the original `HanlinAgentHomeLiveMountTests.swift` route. The new fixture does not create a ModelContainer, application Context, runtime or executor. Its catalog, session and original ScriptWidget service files stay under the one UUID-named temporary scope. Missing UIKit scene or inaccessible original control is a failure, not a skipped regression.

This fixture directly drives the button path. Retry and toggle now use the same owned action helper, but their separate mounted controls, stale-error behavior and overlapping request replacements are not claimed as additional executed cases. The two-second settling observation is a test assertion window, not proof of process or descendant closure. Cancellation is not asserted to roll back previously committed state.

## Acceptance status

- Original-source and exact path/blob joins: verified by read-only Git data.
- Complete source inverses and strict patches: verified as data.
- Swift syntax/type checking, compilation and all six UIKit test methods: **NOT_RUN**.
- Old-view regression failure and corrected-view success: **expected only**, conditional on the original host and resources.
- Native host admission, exact current workspace/scheme selector and actual mounted-run receipts: **unqualified/pending Main owner**.

The original mounted fixture establishes the source form of a UIKit window and real control activation. It does not supply a current execution grant. No host, native test, runtime, workflow, branch or reference operation was performed for this proposal.
