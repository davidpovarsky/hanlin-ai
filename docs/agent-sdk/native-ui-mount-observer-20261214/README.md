# Original view mount observation — Development V4

## Source

This successor to contract commit `339255088b3fba4ba05eccd8e2f1d23f8e368027` adds `HanlinHostNativeUIMountObserver` to the original `HanlinChatUI` module and its existing dependency graph. The embedding host places the zero-size, noninteractive observer in the background of its original SwiftUI view. It renders no replacement screen or credential form and creates no tool call, dispatcher, component registry or result store.

The UIKit/AppKit probe observes actual native window attachment. It requires the host's exact expected-window check, a fresh original context, and the host's live authority callback. It emits a mount receipt only when attached to a visible expected window; UIKit also requires a foreground-active window scene. Repeated updates for the same exact request/window do not issue another receipt. A changed placement/schema/binding requires another matching receipt, even within the same call. Detach or hiding emits an unmount observation. Permanent dismantling stops queued and later notifications. Generation checks after host callbacks prevent older work from publishing a mount or rejection after synchronous reconfiguration.

The original `HanlinHostNativeUIRequest.matches` comparison is now public so the observer can reuse the same exact identity logic. Its comparison semantics are unchanged. `HanlinChatUI` gains a direct dependency on the already-present `HanlinHostContracts` product; no package pin or new package is introduced.

## Host obligations and limits

`onMounted`, `onUnmounted` and `onRejected` are observations. The original host must retain the live reservation and once-only result lifecycle, supply consent/revocation policy, select the installed factory and original scene, and choose how detach affects its original operation. An unmount observation is not proof of rollback and does not automatically cancel a tool call. Receipt construction and visibility are not proof of pixel content, user focus, consent or an effect. In AppKit, `isVisible` permits a visible non-key window; foreground/focus authorization remains with the host callback.

Credential values do not enter this observer. The host-owned original credential UI must still write to the original secure owner and keep secrets out of all model-visible channels. Actual Lab/Main/MiniApps and consumer integration, secure persistence, same-call suspension/resume, accessibility, RTL, dark/light, physical hardware and full SDK/app acceptance remain open.

## Executed verification

| Phase | Exact result |
| --- | --- |
| First observer compile | FAILED in the test fixture: its nested reference type needed explicit MainActor isolation. No tests executed. The implementation compiled. Raw log retained. |
| Corrected fixture / initial lifecycle fix | 7 AppKit tests PASS, including an actual NSView-to-NSWindow attachment. |
| Final independent-review fixes | 9 AppKit tests PASS at 2026-12-14 00:47 UTC. Added throwing reconfiguration and changed placement; strengthened dismantle testing. |
| UIKit source closure | `xcodebuild build` PASS for the iPhoneSimulator 27.0 SDK, arm64 and x86_64, with signing disabled. No simulator runtime test was performed for this observer. |
| Original contract tests | 14 new tests + 1 existing catalog test from the parent are REUSED_VERIFIED_PASS. Their input source is unchanged except for making the existing `matches` function public and adding its documentation. |

All compilations used exact original PlatformContracts/HostContracts sources and the actual new observer source. The temporary manifest compiles only this HanlinChatUI source file, not the complete Presentation SDK. There are no stubs for its production implementation. The AppKit tests use a project-owned test window; they do not display or validate a product's original settings/credential screen.

`evidence-manifest.json` identifies the complete compressed raw logs, their uncompressed hashes, input receipts and temporary manifest. The original test source remains under `Tests/HanlinChatUITests` for normal package testing after coordinated integration.

## Independent review

Elad (`/root/elad_linux`) reviewed the implementation without rerunning the tests. He identified late notification revival after dismantle, reentrant failure callbacks and exact-request mismatch when placement changed. These were corrected before the final nine-test run. Final reviewed source hashes:

- Host contract: `6f795a28ee4094b3424468ca99ce132eadcc3ecc7f6474453264e349947b464e`.
- Observer: `67aea91ca237d09d1ad50649d6f32771b2cd647c73b0e3016f3b37744f7d4134`.
- Tests: `d8e36dbd647f7b7667db602ce677ea05d91a5db499ed19d1c85850eb57ca31a1`.

Source delivery is scoped to NATIVE-UI-03 and the original shared contracts. The master and all broader acceptance gates remain open. Integration/release/signing/TestFlight stay with the coordinated Codex path.
