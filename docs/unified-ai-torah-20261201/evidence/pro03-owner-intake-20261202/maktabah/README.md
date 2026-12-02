# Maktabah routing-root retirement — independent source review

**Verdict: CLEAR for the bounded five-file source correction.** Native application qualification remains separate.

The review uses immutable public source `d6f73b37e75c91b7d75167284ff050e3f6e0b9db` against baseline `bbe843cb024a63a52e17bc23b2107bd9c373bcf3`. Its full Git tree `4b954cd9283703074ef0069852a3931ef7acaf97` is identical to local freeze `57b1952d121c135c23d06ed1bb06da233a586195`. All reads used immutable Git objects through the existing authorized Google mirror.

## Actual integration reviewed

The application path is `ReaderSceneIdentityReader` → `MaktabahNativeRoutingHost` → the retained `NativeRoutingRootRetirement` for the exact original `UIWindow` → original `Composition.mount` and `OtzariaHanlinChatOwner`.

A replacement synchronously revokes the prior request and begins its retained retirement. The new original constructor runs only after that predecessor succeeds. The caller rechecks the exact request, original window observation, root identity and current foreground state after suspension and native callbacks. Detach, manager/workspace-owner replacement, readiness loss and stale completion are fenced. An older disappearance callback cannot retire a successor.

The ChatOwner now returns one retained throwing retirement task. It joins the original P3 scene, external authority, local presentation SDK drain, captured presentation-completion/navigation/local-handoff tasks, and the routing mount joins its original guided-tour stop. All issued drains are joined even after a failure. The first failure remains in the per-window predecessor chain and blocks later factories. Canceling a mount waiter does not erase that chain.

Independent actual windows obtain distinct owners. The added weak-window table is lifecycle bookkeeping; it does not create another tool registry, permission store, dispatcher, SDK session or execution authority. Original native identity and original uncertain-effect handling remain authoritative.

## Source scope

Exactly five paths differ from the public baseline:

| Path | Change |
|---|---|
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift` | Retained checked retirement; existing same-owner configuration replacement is unchanged. |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingHost.swift` | Actual window/root lifecycle mounting through the checked predecessor. |
| `Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeRoutingRootRetirement.swift` | New helper in the existing original package. |
| `Source/ChavrusaText/UIRoutingHost/Tests/ChavrusaUIRoutingHostTests/NativeRoutingRootRetirementTests.swift` | Three focused XCTest methods using that same production helper. |
| `docs/pro02/MAKTABAH_ROOT_RETIREMENT_20261202.md` | Original owner's scope and handoff record. |

[REVIEW.json](REVIEW.json) records exact source blobs, SHA-256 values, diff identity, supporting callsites and unchanged boundary files.

## Test qualification

The source contains three unparameterized methods:

- `testHeldOriginalDrainBlocksReplacementButNotAnotherWindow`
- `testFailedOriginalDrainStaysBlockingAcrossRepeatedRootReplacement`
- `testStaleCompletionAndDisappearanceCannotPublishOrRetireSuccessor`

These use controlled retained task completions with the production retirement helper. They meaningfully check held/failed predecessors, same-window retention, independent windows and stale completion/disappearance. Their carriers do not instantiate the actual ChatOwner, UIKit root, Hanlin SDK or remote client.

The original `ChavrusaUIRoutingHost/Package.swift` remains unchanged and discovers the new source/test files in its existing targets. It retains the original `../../Otzaria/UIRouting` and `../../Otzaria/Actions` dependencies.

**This reviewer ran no native job.** The retrieved handoff at 07:33 UTC described these three methods as staged, before dispatch. Later runtime receipts belong to the native owner. No existing89-method cohort or prior SDK receipt was rerun or recounted by this review.

## Preserved open gates

`Vendor/HanlinSDK` remains `9bcdecfc829d446a773a78b249e894e204b1bcaa`. The app's TorahInspectorKit pin remains `968893c1eb902b7a78e227cb6df9aa26980f96f2`. The coherent canonical full-root SDK and consumer admission remain PRO-03 work.

The reserved original `MaktabahNativeRoutingComposition.swift` is unchanged: 334,397 bytes, SHA-256 `592481d6c389769ee18728a33d8b7394a1692677ccca270b1223a405f038dcb7`. Its existing prepared-source proposal requires the original owner's reconciliation against the accepted/current body. This correction neither applies nor closes that independent prerequisite.

Original window readiness still rejects UIKit presentation/dismissal transitions. This source finding does not prove actual UIKit dismissal timing or whole-app mounted-window behavior. Native compilation, real scene/Sheet behavior, genuine configuration/principal, shared-renderer adoption, device, live gateway and release acceptance remain separate.

Pinkha's repair had no immutable successor in the retrieved handoff. Its proposed typed configuration questions were forwarded to root, which supplied the canonical decision separately. The moving Pinkha source and the root's two materializer-contract files were not edited or peer-reviewed here.
