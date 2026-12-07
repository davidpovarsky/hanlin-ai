# Combined Shortcuts SDK / MiniApps source acceptance

Date: 7 December 2026. Branch: hanlin/shortcuts-integrated-20261207-3be487f3.

## Current integrated acceptance — 7 December 2026, 22:17 UTC

The product source cut is cc5c80c75e437b2275dd36e96d562e32a9212d80, built on916819b78b7 with the reviewed public-boundary successor8fc470. The earlier rows below retain their original source and runtime scope. No main merge, full new application build, physical acceptance or release is inferred from these receipts.

| Gate | Observed result for the exact source |
| --- | --- |
| Original OpenUI metadata | Native7 methods /10 expanded cases PASS,0 failure/skip on b05f135. All48 source/manifest inputs still match this integration. Root verified71 compact payloads, raw method/parameter records and7 XML rows.22.69181675s;402882560B maximum RSS;138514432B maximum allocation; original group closed. |
| Original TypeScript authoring |4 targeted cases PASS with original TypeScript6.0.3; original generator and freshness check PASS. Existing widget type is preserved, explicit OpenUI union shares the original map. Source version1.1.0;41 globals/24 objects/118 methods unchanged. Source67656e, raw logs8b4a7. No new staged distribution or native surface claim. |
| Original root manifest / Xcode producer | Actual native dump PASS in1.558s,131 targets/59 products/28 dependencies,29 source/manifest inputs verified. Original full project producer is byte-idempotent;2 apps/11 extensions, existing44-pin lock retained. This is graph qualification, not compilation of the new source. |
| Rich state and upper presentation |10 lower state cases plus26 upper methods/37 expanded cases remain NOT_RUN. Exact binary rejection and durable-state invariants are now required. Upper cross-package references are replaced with the original public error; validation calls and actual WK rejection oracles are corrected. |
| Original second SDK host conversion probe | Actual attempt02 compiler FAIL exit65 after23.7729s: stale example HostBindings missing checked Sendable. Original installer regenerated it at SDK QA1796757; successor build is a separate pending gate. Driver resource mismatch-j10 is retained; no runtime or physical result. Shipping SDK5361 remains separately qualified by its original compiler receipt. |
| Actual system Shortcuts / Snippet | New combined Prepare→Share→Get→next-action and actual Snippet remain NOT_RUN. Prior system Share host results and1900 native build do not qualify the new query or OpenUI adapter. |
| Archive custody | Metadata compact proof is verified. Root read the retained7,853,842-byte full local container and matched SHA256bee5113e…bf50. Original single encrypted put failed403 RATE_LIMIT_EXCEEDED. No remote checksum/restore succeeded. |
| Native UI resources | Mac2 free7,854,972,928B at22:06 was below the existing11,811,160,064B admission budget. No additional editor/UI window launched; original pins, device and evidence preserved. |

The actual authoring source, original native metadata receipts, corrected source review and current UI limits are retained respectively in:
- [OpenUI authoring](../OpenUIShareAuthoring-20261207/README.md)
- [Metadata root intake](../OpenUIPresentationMetadata-20261207/ROOT-INTAKE.json)
- [Public-boundary root intake](../OpenUIShare-20261207/ROOT-PUBLIC-BOUNDARY-INTAKE.json)
- [Independent review correction](../OpenUISharePeerReview-20261207/CORRECTION-AND-SUCCESSOR-REVIEW.json)
- [Archive custody](../OpenUIPresentationMetadata-20261207/archive/STATUS.md)

The iOS mounted fixture must preserve the four original package identities and original resource closure, and link one shared dynamic image. A flat single-package wrapper would hide access errors; duplicated static module globals would invalidate host/test coordination. Form rules, output-schema acceptance, full publisher/application compilation, physical iPhone/iPad, signing, Apple Validation and TestFlight remain separate open gates. The original notification20PASS/8FAIL result remains open.

## Earlier combined source and evidence — 7 December 2026, 21:26 UTC

The standalone host now pins iTorahShortcutsKit5361c3a2bf1dab155d70bd04e1ca30a3d58d98ed. Root reviewed and integrated the original OpenUI Share metadata/compiler/publication/state path, the optional existing renderer adapter, synchronous durable draft validation, input acknowledgment and permanent mount retirement. These new source files are pending their own native gates; the older acceptance rows below remain historical and cannot be assigned to this new combined candidate.

| Current gate | Actual result and scope |
| --- | --- |
| SDK5361 original products + seven unchanged Hanlin host files | Native compiler PASS18.238s +5.442s;50 compact payloads and28 original Git inputs verified. Original two loadItem deprecation warnings remain. No complete app/runtime claim. |
| Current immutable SDK pin | Original two focused pin/graph tests PASS; exactly one existing Xcode object changes revision; original44-pin lock unchanged. |
| Original Platform JSON → PresentationValue boundary d427 | Native baseline confirmed two-to-one Unicode key loss;11 methods/20 expanded candidate cases PASS;90 payloads/64 source inputs independently verified. |
| Original execution-target source1900 | Actual incremental build-for-testing PASS83.624s;535 source inputs and429 app/runner files bound;0 errors,1000 retained cloned-path warnings. Interrupted first build and its deadline overrun remain documented. |
| Actual system Shortcuts on1900 | New Prepare/Share/Get/next-action execution NOT_RUN. Cold UI window inspected the retained14-action workflow but the play action was stopped before event synthesis. Current Mac2 resource admission is blocked. Older95 routing1100 failure remains valid evidence for that older cut. |
| New OpenUI combined source | Root10 state cases +10 expanded metadata cases +37 upper expanded cases authored; NOT_RUN at this cut. Rich mounted Input requires a real app-hosted scene. |
| Original unified graph producer |27 source-verified native manifest inputs, only one new native evaluation; idempotent output retains131 targets/59 products/761 app sources. Exact root native evaluation PASS1.558s;131targets/59products/28dependencies;29 source manifests verified. Original full project generation is byte-idempotent;2apps/11extensions. |
| Original notification cold gate | Existing20PASS/8FAIL remains OPEN.5361 has compiler proof and an independent macOS copy-back causal probe; no new iOS cold/runtime pass is claimed. |
| Complete app, physical-device acceptance, Apple validation, TestFlight | Not qualified by this source cut; remain separate owner-coordinated gates. |

Source evidence: Evidence/OpenUIShare-20261207, Evidence/PresentationValuePlatform-20261207, Evidence/ShortcutsExecutionTargets-20261207 and SDK5361/ROOT-INTAKE.json. Source-only synchronous transaction review is separate from runtime acceptance. Ordinary sharing keeps its original lazy classifier and queue; no competing catalog, storage engine or hidden foreground fallback is added.

## Historical initial integration


This merge combines the published Share source eb540223bd32aa56838462f04043d565c819df49 with the published host source e19155df9f18c94fdbeab7767b7e86ca33856478, which includes latest Studio15b2857a. It preserves the newer original Share51db and Studio source rather than selecting one whole historical tree.

The integration keeps iTorahShortcutsKit independent. At this initial integration milestone its immutable host revision was2f4d762e0270e3b8766777cceb8ced527080e0d0. Six original generated host bindings remain unchanged. The thin notification policy adapter sends String/Bool values into the original Bridge actor; the shared delegate snapshots those values before suspension. The prior notification routing and previous delegate remain intact.

This is an integrated source milestone. It does not claim a full current app build, physical acceptance or distribution.

## Conflict decisions

Seven source/graph conflicts were reviewed. The incoming host's Share controller and loader are byte-identical to original0ccf207, an ancestor of the newer Share51db source. The tested eb540 versions therefore retain those incoming changes and their later body, rich-file, cancellation and MiniApp adapter work.

The exact result test keeps the stronger canonical receipt and stored-byte assertions from689de. Canonical localization on the Share side is a strict superset with no conflicting values. Its projection is regenerated by the original producer. The latest host Xcode project is the graph seed, and the combined original producer adds the optional Share product and original mounted-input test ownership.

A real object-ID collision was found: the Share branch had allocated AC1900000000000000000064, which the newer host already uses as a PBXBuildFile. The optional product now has the verified unused stable ID AC1FFA1F42462B3BE19E1A6A. The producer rejects occupied product identifiers instead of overwriting a different object. Final graph proof confirms the original build-file object is unchanged.

## Standalone package boundary

The original root manifest generator imported every Xcode remote package reference into the shared SDK fallback. After the host's standalone SDK link, that incorrectly demanded an iTorahShortcutsKit lock pin for the shared SDK.

The original producer now excludes a remote reference only when its complete explicit consumer set is the actual HanlinMiniApps application. It examines target package declarations and product references in every build phase, including copy/embed phases. A shared, orphaned, unresolved or canonical application dependency retains the original strict lock-pin behavior. Original Swift manifest dependencies and canonical application external packages remain authoritative.

The existing44-pin Xcode lock is byte-identical to both parents:
eaec08bc11dca7bc1c8b89cf0e7c783b0afab60137c1e7c6c586cd9af828f992.
No new lock entry or origin hash was invented. Native Xcode resolution of the added standalone host dependency is still a separate open gate.

## Actual graph validation

All27 original package manifests matched the hashes of their actual native Swift evaluations. The original manifest producer reused those valid evaluations with only the temporary source-root prefix relocated. It generated761 original application source entries and58 public products and passed its original freshness check.

The exact resulting root Package.swift, SHA3acb57ed42af18db96ffcc1bd98266376bf2c061510458b65ddaae8ae1ab223b, was then evaluated by native Swift on Mac1. It produced129 targets,58 products and27 dependencies. The raw native JSON has SHA209d867346c9820b562fa0077200680f2e8355417115a8b73107744d369db2ac. This was manifest evaluation, not package resolution or application compilation.

The original full Xcode generator consumed that exact native JSON and was byte-idempotent. Relative to the e191 host seed, exactly seven graph objects changed: two original mounted-test source references, its existing test source phase, the optional Share product, the MiniApps Share framework link and target declaration, and the SDK revision reference. Every other native target remains identical. The original occupied build object is preserved.

The shipping inventory remains two applications and eleven extensions. SDK linkage/compile opt-in has one executable owner, HanlinMiniApps; the optional interactive adapter has one shipping owner, HanlinMiniAppsShare.

## Executed focused checks

| Gate | Result |
| --- | --- |
| Original SDK host ownership, immutable pin, namespace, inventory and idempotence | 8/8 PASS |
| Optional Share product boundary and invalid dependency cases | 5/5 PASS |
| Original application package ownership, including shared/embed/orphan/unknown consumers | 7/7 PASS |
| Original manifest receipt freshness and non-mutating rejection | 5/5 PASS |
| Native exact root manifest evaluation | PASS,129 targets/58 products/27 dependencies |
| Original complete Xcode project generation | PASS, byte-idempotent |
| Original44-pin lock preservation | PASS, identical to both parents |

These25 focused Python methods are additional graph checks, not a rerun of the native104-case gate.

The prior Share qualification remains accurately scoped:104 native cases passed on the documented eb540 source cut, with real engines/stores/providers and complete source hashes. The combined source reuses the same changed Share/runtime files; later Studio and wider original dependencies still require the full consumer gate. See Evidence/ShortcutsShare-20261207 and Evidence/ShareNative-20261207 for complete logs and limitations. Historical failed attempts remain retained.

## Work continuing after this source cut

Mac1 is qualifying the six original host bindings and the new value-only policy against SDK2f4 using the actual Swift6/C++20 compiler. Its source hashes are frozen:
adapter48a1e88e3dbfff6bd32c3d908fa2f0184c47ae8269db35ff3c5bcb8d482a06ef;
shared delegate7a5d6bd2392e96a3f69fc195befb4d42dfb21d4109009bec358611a18673ba58.
Full shared-delegate/application qualification remains NOT_RUN until its complete real module closure is available.

The original AI SDK inventory/reachability producer is being extended on this combined source. It will preserve the existing100 runtime rows and distinguish source wiring from system UI acceptance.

Mac2 is executing the real system Share fixture with the eb540 adapter. The genuine Shortcuts app is present and launches; full interactive Share/Shortcuts output forwarding, cancellation and next-action acceptance remain open until actual terminal receipts.

Standalone SDK PR2 is merged into the existing feature branch atd78ee2. PR3 collects5e3f/4d47/2f4 for review. The original cold notification28-case gate remains20PASS/8FAIL; warm and instrumented successful runs do not erase that failure. Physical iPhone/iPad acceptance, full consumer build/locks, signing, archive/export, Apple validation and TestFlight remain open under their existing owners.

## Native compiler qualification received 2026-12-07 16:26 UTC

The scoped native gate that was pending at source publication is now verified. Original SDK revision 2f4d762e built its two products for arm64 iOS27 in 20.426 seconds. The actual six generated Hanlin bindings plus the primitive-only notification policy adapter typechecked under Swift6/C++20 in 6.051 seconds with zero diagnostics. Root independently matched all nine frozen source hashes, including the root manifest and uncompiled shared-delegate source, to consumer 825a6e and the integrated audit descendant. No valid native test was repeated.

The original commands, logs, product hashes, source freeze and precise boundaries are retained in [NativeHost-2f4/README.md](NativeHost-2f4/README.md). Full shared-delegate compilation, full application compilation, native Xcode dependency resolution, real system roundtrip, physical and release gates remain open. The source-audit delivery c28b160d extends only the original producer/records and preserves all100 canonical runtime rows; it is not OS execution evidence.

## Combined source refinement and original audit, 2026-12-07 16:51 UTC

Product source is frozen at c704b563a1be33184056575121390e0da4995e4f. It adds the reviewed original Share-controller terminal-winner fix, the original codec bounded overload plus canonical Prepare/Show/Run JSON admission, and two accessibility containers around original native actions. The controller race and accessibility changes still require their exact real-system qualification; they are not credited with the earlier immutable eb540 UI results.

The complete original PlatformContracts module and tests executed natively on the codec source:29 functions,39 observed parameter-expanded invocations,0 failures/errors/skips. Root verified the authentic XML and raw-log hashes. See [JSON evidence](../ShortcutsJSONBounds-20261207/README.md), which also distinguishes actual decoder execution from source-only Prepare.perform ordering.

Original SDK inventory and reachability producers were regenerated and checked from this source. Four focused audit methods passed; all100 canonical runtime rows are unchanged. Root independently verified156 source references against103 unique exact Git files. The source record continues to mark the four result routes source-wired/E2E=false. [Audit evidence](../ShortcutsReachability-20261207/ACCEPTANCE.md) retains exact commands and earlier failures. No native run was repeated during intake, no dependency lock was fabricated, and full application/Shortcuts/physical/release gates remain open.

## 7 December 2026: actual system Share and cancellation error follow-up

Product source is now95dfb60041f3e8ea913c2dfa39a5515104068cce. Its original invocation executor preserves the actual drained handler error after cancellation; eight new outcome cases and the preserved three original cases await native qualification. Source peer review is retained under InvocationCancellationOutcome-20261207. This source patch has no native PASS yet.

The separately frozen eb540 original Share candidate passed three actual system activity/extension UI cases. Root read and checked the archived raw success/cancellation receipts, exact invocation IDs, actual Get JSON, next host computation, before/after cancelled bytes and native logs. See ShareSystemUI-20261207/ROOT-INTAKE.json and README.md. Actual system callback returned zero items; exact-ID Get worked in the qualification host. Full Shortcuts next-action execution, interactive Snippet and physical acceptance remain open.

The original source audit was refreshed for95dfb600:104 SDK inputs,156 source anchors/103 unique files, unchanged100 canonical runtime rows. All write/check commands passed. The first sparse-input preparation failure remains in attempt04; attempt05 records the exact104-input hydration/hash proof and successful refresh. Raw logs are retained verbatim even though the repository ignores ordinary .log files. No runtime qualification is inferred from this refresh.

## 7 December 2026: current-source native outcomes, system Share and optional TaskWorkspace

The current Share/executor product cut remains 95dfb60041f3e8ea913c2dfa39a5515104068cce. The actual original native outcome suite now passes 11 expanded cases across three methods and one suite, with zero failures/skips. The original 535-input closure, binaries and App Intent descriptors remained unchanged. Runtime took 23.124 seconds including the runner; the suite took 12.281 seconds. This closes the earlier pending native gate for the original cancellation outcome correction.

The same product cut passes three actual system Share terminal cases: durable success, actual persistence error, and cancellation. Exact original invocation receipts were observed before the corresponding system callbacks. The success path returned zero system items; exact-ID Get returned the stored typed result and the qualification host's next computation consumed it. This is system Share acceptance, not a completed Shortcuts action chain. Earlier baseline failures remain in the three-cut archive.

A separate actual system Share accessibility test passes: the original action identifier remains accessible under the parent content container, the real button changes count to1, durable Get returns1 and the host computes10. That proves the current Share surface only; it is not a Snippet accessibility claim.

Root independently verified every member of the compact proofs and the actual raw summaries, including the 11 cases versus three methods distinction. See ../ShareTerminalSystem-20261207/ROOT-INTAKE.json and ../ShareAdditionalGates-20261207/ROOT-INTAKE.json. The original three-cut encrypted archive has a verified remote restore (175,640,625 bytes, SHA256 f0d1d805430c462ce47713813cd8512fc73fbcf2e1179cb4d03abe28fa82a5a6). Additional 11/accessibility full xcresults are retained on the owned Mac; their separate encrypted offload is still pending.

The official Shortcuts UI imported the signed share workflow and displays all14 original actions. Actual execution is currently pending first-action/Ask Each Time resolution. No full Shortcuts output/next-action success is claimed. The workflow uses the original Prepare, installed entity picker, exact command UUID and original Get; it does not depend on the latest request or silently open the main app. Interactive Snippet, physical iPhone/iPad and release gates remain open.

The optional HanlinTaskVisualizationUI product now has an exact original Kit pin and the original generated graph. Native generation and root manifest evaluation pass at 131 targets/59 products/28 dependencies, with all previous129 targets/58 products/27 dependencies unchanged after source-directory relocation. The original full Xcode generator remains byte-idempotent; the application does not link the optional product and its44-pin lock is unchanged. See ../TaskWorkspaceA2UI-20261207/Graph/README.md.

The adapter reuses the original A2UI schema/session and original TaskWorkspaceView. Its reviewed mounted-view lease and display-state binding reject stale callbacks without adding a store or queue. The separate27-case native gate is pending: the initial real compile reached a test-only private @Observable Host visibility error, retained as a failed zero-runtime cut; the published one-token fileprivate correction is being qualified separately. Prior Kit-only four-test success is not adapter acceptance.

The editable Share form gap is now traced to original OpenUIBlock, input state and commit acknowledgment scope in ../ShareEditableInputs-20261207/SOURCE-TRACE.md. This is a coordinated source/acceptance proposal. The current native-widget renderer does not implement text fields, and no form or marked-text preservation claim is made.


## Native adapter and SDK0475 consumer intake — 7 December 2026

The original optional TaskWorkspace A2UI contract gate executed 27 of 27 cases (14 Swift Testing methods), with zero failures or skips, on production source d7f239d81244a6fc7137066d48f479dbd9f166fd and final test source 592f2d32724d085b2a24e377f923e9a389f45d8d. Root read the original Mac result/log and verified all115 compact payloads plus the archive manifest. The documented xcrun xctest route uses the same linked native bundle. The unavailable Xcode testmanagerd service, preceding26PASS/1FAIL wire-catalog oracle result and original runtime diagnostics remain recorded. Mounted consumer/UI/Share/Snippet/physical acceptance is separate. See ../TaskWorkspaceA2UIAdapter-20261207/ACCEPTANCE.md and ROOT-INTAKE.json.

Standalone SDK source0475f1153ad302bf41aa3c0d0cd4a9335ed79f0f includes the qualified vCard filename fix. Its two original products built for arm64 iOS27 in17.575s, then all seven unchanged Hanlin consumer source files passed Swift6/C++20 typecheck in5.255s. Root independently matched all28 original inputs and55 compact native payloads to published evidence34b0a6c7237880d51b56a30fb4f943b418f30c95. No runtime cases are added by this build. The original cold-notification20PASS/8FAIL result is still open. See ../SDKHost0475-20261207/ROOT-NATIVE-INTAKE.json.

The original Scripts/SDK/miniapps_shortcuts.json now pins0475. The unchanged original update_project.py consumed the previously verified native root graph, after only19 recorded source-prefix relocations. Full producer output was byte-idempotent before and after. Exactly one XCRemoteSwiftPackageReference changed; all8 existing host graph tests passed. The original shared SDK graph and44-pin application lock are unchanged. The actual whole-application resolver/full build is NOT_RUN and belongs to the original application/release owner. See ../SDKHost0475-20261207/ROOT-PIN-PRODUCER.json.

Official Shortcuts import and first system permission evidence3f821 was intaken:72 payloads and16 original source anchors verified. The14-action imported workflow reached the original iOS Allow prompt; it has not yet completed Share→Get→next action. A fixture-only SpringBoard allowlist amendment remains staged, with no private permission bypass. Fresh Mac2 admission stopped before mutation while an actual peer keyboard archive/UI job was active. VReader has separately delivered its true terminal/release.

Evidence retention remains source-specific. The full vCard archive was actually uploaded, restored and verified. New SDK native proof and additional Share evidence encountered403 RATE_LIMIT_EXCEEDED; original artifacts remain local and compact evidence is published. These failures do not imply remote custody PASS. No feature/main merge, full-app signing or TestFlight was performed by this integration lane.
