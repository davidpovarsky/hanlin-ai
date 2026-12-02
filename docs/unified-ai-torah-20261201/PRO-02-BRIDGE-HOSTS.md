# PRO-02 original bridge host mounting

Source parent: hanlin-ai `80399bf4c932fe1ed864e93f4a82f6c874f1e530`.
Task: [PRO-02](https://app.asana.com/0/0/1221075583825090).
Acting built-in agent: `/root/corpus`; final integration and publication remain PRO-03-owned.

## Existing products and actual callsites

This change adds scene observation and native presentation glue to the **existing**
`HanlinExternalBridgeUI` product. It uses `HanlinExternalBridgeClient`,
`HanlinBridgeStatusStrip`, `HanlinBridgeSettingsButton`, `HanlinBridgeSettingsView`
and their original public contracts in place. There is no additional transport,
credential store, tool registry, permission store or session issuer.

The root HanlinSDK composition must include the original P3 package and this
additive source. Consumer packages take both original products from the same root
HanlinSDK graph; the existing application materializer must be coherently pinned
by its owner. Adding a second standalone SDK graph is not a substitute.

Consumers own these original mounts on their isolated feature branches:

| App | Native root owned by consumer | Authority qualification |
|---|---|---|
| Notebook | Existing Workspace root decorator installed from NotebookApp | Current cc967 main path has no original full Hanlin host/session. A nil factory exposes truthful setup-unavailable settings until the real factory is supplied. |
| Pinkha | SpaceHubCoordinatorView, above editor and Inspector/chat sheets | Existing immutable native router cannot mint a second session. A concrete original account/scene factory is required. |
| Maktabah | Original native scene root; chat/Inspector may project the same owner | Existing Composition can issue a genuine fresh session after an exclusive actual close/revoke/drain/dismiss handoff. Do not run this factory while the embedded registration is still active. |

## Public assembly

```swift
import HanlinExternalBridge
import HanlinExternalBridgeUI

// Retain one instance for this actual native window/account, above the chat sheet.
let scene = HanlinBridgeHostScene(
    appDisplayName: originalAppLabel,
    deviceDisplayName: originalDeviceLabel,
    scope: originalDisplayScope,
    makeInstallation: originalConfiguredExternalFactory
)

originalWorkspace.hanlinBridgeHost(
    scene,
    appearance: HanlinBridgeAppearance(
        tint: originalSemanticAccent,
        secondaryTint: originalSecondaryAccent
    ),
    settingsPlacement: .toolbar // Use .topInset when the original custom root hides toolbars.
)
```

`makeInstallation` is optional and is invoked only by the explicit Connect action.
It is an original native factory, not a model-provided callback. It returns:

```swift
HanlinBridgeHostInstallation(
    client: originalClient,
    sessionProvider: originalFreshExternalSessionProvider,
    validateHost: originalNativeSceneAccountAndSourceValidator,
    invalidateExternalAuthority: originalExactExternalRegistrationRevoker,
    drainExternalAuthority: originalExternalWorkersAndEffectReceiptsDrain,
    authorizeConnection: originalSystemOAuthPresentation,
    requestSelectionAccess: originalNativeSelectionOptIn,
    requestWriteAccess: originalNativeWriteOptIn
)
```

The installation owns one client. Reusing the same installation in a second
window is rejected without disconnecting the first owner. Hosts must also avoid
constructing separate installation values around the same client.

The validator checks the actual native scene/account/source, independently of
whether an external session is currently registered. The revoker is synchronous
and targets only this owner's exact external registration. It must never revoke
a successor or the embedded chat that later takes ownership. Both are rechecked
around asynchronous setup and control callbacks. No callback may wait for its
own `retire()` task from inside the operation being drained.

The optional native drain callback must await the ORIGINAL host's actual pending
execution tasks and receipt/journal reconciliation after revocation. A missing
callback or a failed/uncertain native drain prevents successful retirement. A
no-op, an elapsed timeout, or a cancellation request cannot supply this proof.
The factory itself owns cleanup if it throws before returning an installation;
it must not leave an unreturned native authority or writer running.

The original client uses the SAME admitted host integration and dispatcher.
`SessionProvider` must issue a new dedicated external session on every reconnect,
preserving the canonical conversation ID and original namespace. It cannot reuse
an embedded session ID, adopt historical grants, or create an account from a label.
The original external access envelope retains finite expiry and explicit alias,
selection and write opt-ins. Native consent and per-operation revision/receipt
checks continue in the original host.

P3 does not require local chat and external execution to coexist within one native
scene. A legitimate exclusive handoff may close and drain the local presentation,
observe its actual dismissal, then use the original scene issuer for a fresh
external session. The converse must successfully `try await scene.retire().value` before
explicit local-chat reopening. Four-app visibility is a separate acceptance case.
The P3 client retains its host/dispatcher pair; a reconnect provider must not swap
in an unrelated host while returning only a new activation.

## Lifecycle and visible state

The modifier mounts the original strip in normal layout, keeps the original
settings button available independently of the lease, and presents the original
settings Form. Host locale/theme remain inherited; the existing strip implements
lease expiry, RTL and Reduce Motion behavior. Generic inactive maps conservatively
to background. A native owner may additionally call `setAvailability(.locked)`
when its actual protected-data observation requires it.

The default settings placement uses the native toolbar. An original custom
navigation root that does not display SwiftUI toolbar items selects `.topInset`.
That option places the SAME original settings button in normal safe-area layout,
including when the original disabled strip is absent. Both placements share one
settings state and one original settings Form; consumers must choose one.

Observation and availability tasks are keyed by the original scene object's
identity. After a successful checked retirement, the native owner can install a
fresh scene for a later explicit connection without resetting its reader/editor
subtree. A still-active window therefore observes and activates the new scene;
neither task silently remains bound to the previously retired owner.

Observation never connects or opens OAuth. A nil factory has no connect, retry or
grant callbacks and uses P3's disabled state. It is not a fake offline/connected
snapshot. Setup-unavailable and cleanup-uncertain notices are localized in English
and Hebrew. Live snapshots come only from `client.states()`/`currentState()`;
buffered observations cannot overwrite a later native lifecycle fence.

`suspend()` synchronously invalidates external authority and joins pending native
setup/control callbacks. It is reversible for a temporarily hidden root; its
nonthrowing completion is **not** an effect drain or a handoff barrier.
`retire()` is terminal and returns the same `Task<Void, any Error>` on repeated
calls. At account/window teardown or an exclusive handoff, the native owner must
successfully `try await scene.retire().value` before admitting any successor. A
failure retains the closed owner and blocks replacement. A late factory result
is revoked and passed through the same native drain before this checked result
can finish, even when no installation existed when retirement began.

Source inspection of P3's original client confirms why the native drain is
necessary: `disconnect(false)` calls `stopRoute`, which cancels and removes its
connection/operation tasks. `HanlinExternalHostBridge.suspend` calls the original
dispatcher `invalidate`, which revokes and awaits `host.cancel`; neither joins
the actual pending effects. The new glue does not replace those components or
claim they provide a persistence barrier. `HanlinBridgeHostRetirementError`
reports only bounded missing-drain, failed-drain or bridge-cleanup categories.

The owner changes original context before `await scene.contextChanged()`.
Permission controls invoke the original native callbacks; their return values do
not optimistically change displayed grants. Enabling an opt-in additionally
requires a live original lease. Credentials remain in P3's original Keychain/OAuth
implementation. Failed disconnect/revocation is retained as typed metadata; no
token, document body, endpoint response or arbitrary error is placed in the UI.

## Validation and remaining acceptance

Eight new host-boundary methods are authored in `HanlinBridgeHostSceneTests`,
reusing P3's original BridgeTestHost and explicit synchronization barrier. They
cover absent configuration, no automatic setup/OAuth, late factory retirement,
synchronous source-validator reentrancy, single-window ownership, disconnected
permission enable rejection, localized notices, and a failed late-factory native
drain that blocks both initial and repeated retirement awaits. Credentials deliberately deny
before network access; these are not real-account/device tests.

The coordinating parent is the sole Native runner. No tests have been executed
by this author. P3's unchanged 54 native methods and 24 gateway methods must not
be described as rerun by this change. The one package-manifest edit adds UI to the
existing test target so these new tests reuse the original fixture source.

Actual issuer/account/resource/redirect configuration, the trusted identity
verifier, signed app/device identities, authentic external session issuance,
all three final root mounts, physical iPad, real ChatGPT, two-window behavior and
final coherent SDK pin remain separately recorded acceptance obligations.
