# Post-149301 native SDK distribution

## Publication checkpoint

This document records the original native publication for app source `c96d2975a2fa80d60686d159b090e9e2bd74bfc8`, qualified in native generation 17. It accompanies the separate distribution commit containing the published `docs/native-artifacts.json`. The app build and runtime evidence remain attributed to the app source.

The actual published release is [sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a](https://github.com/davidpovarsky/hanlin-ai/releases/tag/sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a). Its [public catalog](https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a/native-artifacts.json) has SHA-256 `da5eaca19ca815eea02a232593d5ab2201864577fbf36dd1ae1617a37c3ad4cb`.

The original H1 cold consumer install/check is pinned to `45d5b1ea288f0b3abfb2b46f3e0bce1d04289203`. Its actual full revision, original installer/check receipts and final result are recorded in the [delivery task](https://app.asana.com/1/1219597879016953/project/1219603102275846/task/1220968704307165) and [SDK parent](https://app.asana.com/1/1219597879016953/project/1219603102275846/task/1219613181643838). This is an immutable publication checkpoint, not a live installation-status page.

## Swift consumer successor (H2)

H2 carries the single Swift correction from app source [`9f5128e7b1ec7d34733a44bf79fddaa9b7079dd3`](https://github.com/davidpovarsky/hanlin-ai/commit/9f5128e7b1ec7d34733a44bf79fddaa9b7079dd3): the direct Tools button now toggles its drawer, so a second tap closes it. Programmatic `HanlinComposerPopupCoordinator.open` remains idempotent and preserves the current route. The coordinator and original test assertions are unchanged.

All 16 declared native preparation inputs and the published native catalog/assets remain byte-identical to H1. The original source verifier remains authoritative. This Swift consumer revision does not rebuild, republish or restamp native binaries, producer receipts or the c96/G17 export provenance below.

The original H1 install and `--check` both exited zero; their retained result has SHA-256 `fa31ccbd51c2b352e381232e526291cb10125b857940c35ca423364bb4ddaf7c`. The H2 publication checkpoint precedes its own exact-pinned cold install/check. Its actual full Git pin, original command receipts and final installation result are recorded in the delivery task and SDK parent linked above. H1 results remain H1 results. App native/UI acceptance for the new Tools-button behavior is pending at this checkpoint and must be attributed to the actual successor app generation; SDK installation alone does not establish that runtime acceptance.

## Swift consumer successor (H3)

H3 carries the single Swift correction from app source [`57540c36c5c391cd554e12f2f703b244737ee927`](https://github.com/davidpovarsky/hanlin-ai/commit/57540c36c5c391cd554e12f2f703b244737ee927). The existing `hanlin-compact-chat-workspace` accessibility container now belongs to the inner workspace surface containing navigation and the persistent composer, separately from the outer scene container. Layout, navigation, gestures, state and original test assertions are unchanged. The exact source file is `AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinCompactChatWorkspace.swift`, SHA-256 `8e4f14e14bc9840f6b650fdde3039d2775cda5de53eb20ffc8e7ec7e2c8992fd`.

The H2 published revision remains `879fd3f0020a43454693117906b49a3db2b4fb50`; its completed original cold install, `--check` and native source verification retain result SHA-256 `adf905d608c515ce646e0ed960e1c43d2b5edffa51a5501bfeda6dad02a60271`. H3 does not relabel that installation or the failed G18 app acceptance as current success.

All 16 declared native preparation inputs are unchanged. The original catalog, 20 public archives and producer receipts retain their H1 provenance. This Swift-only correction needs no native re-export, binary rebuild, asset publication or restamping. The original source verifier remains authoritative for the complete input map and Node Host closure.

This immutable H3 source publication checkpoint precedes its own exact-pinned cold install/check. The actual distribution revision, original command receipts and final result are recorded in the delivery task and SDK parent linked above. App runtime and accessibility acceptance belong to the separate original G19 Apple pipeline; SDK installation alone does not establish them.

## Keyboard root and fixture successor (H6)

H6 carries the exact three-file app successor [`7c4cef60a3d539b4378d8bc345ac4c315391d00f`](https://github.com/davidpovarsky/hanlin-ai/commit/7c4cef60a3d539b4378d8bc345ac4c315391d00f), whose parent is `1be854fa97803a473be7f4a9eac662b76b0bcc73`. The selected `HanlinApplication` source includes `AI_HLY/MainTabView.swift`; its root-identity geometry probe now ignores all safe-area regions, including the keyboard region. The app test fixture explicitly disables CloudKit for its in-memory store and retains the ModelContainer through the asynchronous workload. The original UI test additionally checks the root identity before opening its modal. The two test files are synchronized in the distribution Git tree for exact app-source provenance; they are outside the selected SDK runtime source roots.

This checkpoint records source publication and the planned original-installer upgrade from the existing verified H5 consumer. It does not claim that the new app native tests have passed. The failed G21 native and stress attempts are retained. Root is independently running a fresh G22 build and all seven original native phases, affected supplemental cases and final visual/release gates. Current shipping-app acceptance belongs to those resulting receipts.

H5 remains distribution `e9c0cf7d13d75ee86ec293239eba8013b0a58f85`, app source `1be854fa97803a473be7f4a9eac662b76b0bcc73`, with actual original consumer upgrade/check/source-verification receipt `23c0227d90ef86e3963e84994e4cfdb76c6fa11da5ddd52e1e08182b7ce33ab5` and completion `c27b23cebd915e67553f75d3c854bdfd009bb6c6538ad34e3f2897715d796b8e`. H6 preserves all of that evidence and the installed H5 metadata before upgrade.

All 39 package pins and renderer `3233b4965317b73f68567b08e8509e4b7205da67` remain unchanged. The 16 declared native preparation inputs and all 235 Node fingerprint inputs, including their complete source roots, have been rechecked against the exact successor and remain unchanged. The existing 20 public native archives have been rehashed. The original catalog, runtime framework producer provenance, installer and native-source verifier remain unchanged. No native asset is rebuilt, republished or restamped.

The actual new distribution commit is distinct from app commit `7c4cef60a3d539b4378d8bc345ac4c315391d00f`. Final evidence under `/mnt/development/projects/evidence/hanlin-sdk-h6-keyboard-fixture-20261129` records that separate distribution/installed Git identity, exact app-tree equivalence apart from the three established distribution documentation/catalog files, and the original installer upgrade, `--check`, and complete `verify-source` results. This is an upgrade of the existing consumer using verified caches; no empty-host, cold-download, physical-device or TestFlight completion claim is made.

## Renderer quotation successor (H5)

H5 carries the exact four renderer-pin updates from app source [`1be854fa97803a473be7f4a9eac662b76b0bcc73`](https://github.com/davidpovarsky/hanlin-ai/commit/1be854fa97803a473be7f4a9eac662b76b0bcc73). The root package, presentation package, Xcode project and canonical Xcode lock now consume [`3233b4965317b73f68567b08e8509e4b7205da67`](https://github.com/davidpovarsky/hanlin-streaming-markdown/commit/3233b4965317b73f68567b08e8509e4b7205da67). The renderer applies attributed writing-direction metadata to eligible English quotations in an RTL paragraph while retaining the backing string, original links, citation ranges and selection identities.

The dedicated native TextKit 2 comparison retained baseline renderer `602842ce186a2e6c320a4d3243696ed30630baf1` and the same new geometry test. Baseline execution exited 65 with the four intended closing-quotation glyph-order failures. Candidate execution exited zero; its two dedicated cases Passed and all four curly/ASCII, narrow/wide geometry witnesses were accepted. Root inspected the actual four candidate image attachments and a failing baseline image. Native report SHA-256 is `b2736f23836434e30fa54528c8e0415166382d8ca8803606b10feeff23532c05`; root image-review receipt is `6184939d47a9669bdc5b7a945a17f0e04f474d6888b174d1ac7cba9644f0d84f`. The original 12 renderer acceptance cases remain unchanged.

The genuine strict Xcode resolver exited zero and produced the exact committed 39-pin lock. Its first verifier truthfully retained a failure because Xcode reordered 29 artifact metadata records. A separate reviewed finalizer verified complete row values and multiplicities, every actual source-control checkout, the unchanged other 38 dependency pins, protected controls and sealed historical products. It wrote the final source binding without rerunning resolution or editing the original failed receipt. Final source-binding receipt SHA-256 is `46192c37f8677e5bf5587cb2816d16cb1bd313053fa12bd7e43c425f7305eb52`; no upstream lock-file follow-up was required.

H4 remains distribution `a478f9acea85e9bd0a9dff27d07322f8d361ebd8`, app source `b09d0178ccc114c99ac5b61924d0eb55fa028166`, with actual original consumer upgrade/check/source-verification receipt `9874e552b5422e13f110d6fb111ab7223a3cbfe9e159ca2de589bd4c8ee6845f`. H5 preserves that history and qualifies the existing owned H4 consumer through the unchanged original installer, original `--check`, and original `verify-source`. Existing canonical Git objects and checksummed public native archives are reused; this is an upgrade, with no empty-host, cold-download or physical-device claim.

All 16 declared native preparation inputs and all 235 declared Node fingerprint inputs, including their complete source roots, were rechecked against the exact successor. They are unchanged. The separate per-target native dependency audit found no renderer dependency in any of the 15 runtime XCFramework products; source consumers such as `HanlinChatUI`, `HanlinAgentActivityUI` and `HanlinApplication` consume the new renderer through their source manifests. Audit SHA-256 is `7ca381de25438697194940685a9b081201467d8d64a3bc036d898014203ebd90`. Original catalog, all 20 public archives and producer provenance are retained, with no runtime asset rebuilding, republication or provenance restamping.

This source publication checkpoint precedes the new distribution revision's actual consumer upgrade. The final distribution SHA, H4 preservation inventory, fresh capacity admission, original command exits and resulting qualification are recorded under `/mnt/development/projects/evidence/hanlin-sdk-h5-rtl-quotation-20261129`. Installation success belongs to those resulting receipts. Fresh G21 app build, migration, complete phone/iPad/unit/renderer suites, stress, root visual review, signing and TestFlight delivery remain the separate root release lane; this SDK checkpoint makes no full app or TestFlight completion claim.

## Swift consumer successor (H4)

H4 carries the complete two-file product successor from app source [`b09d0178ccc114c99ac5b61924d0eb55fa028166`](https://github.com/davidpovarsky/hanlin-ai/commit/b09d0178ccc114c99ac5b61924d0eb55fa028166). `AI_HLY/MainTabView.swift` binds the scene identity to its existing native controller view only after same-window ancestry and actual geometry agree; its clear, noninteractive probe is not an accessibility element and carries no substitute test identifier. `HanlinCompactChatWorkspace.swift` restores the original workspace container and identifier. Original tests, controllers, assertions, child actions, navigation and product layout are unchanged.

The exact product bytes are:

| File | SHA-256 |
| --- | --- |
| `AI_HLY/MainTabView.swift` | `5d20646b692ec7f396712b7dab18ffe89c169983e14b9a50bbdd8ab28429e6c6` |
| `AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinCompactChatWorkspace.swift` | `9818c2289bcd2cb981f70f7a47b1bbf386979bc78ae1d2f5a2b557036b847841` |

This checkpoint follows genuine native generation 20 build/seal, authentic retained 149201 store migration, original model UUID selection/cold-reopen roundtrip, and the original follow-latest plus physical-sidebar-drag/reactivation pair. Both critical case nodes actually Passed; native execution, extraction and the original selected-test verifier each exited zero. Their immutable execution receipt is `e633c223f37086f7bff7493e3e3b1f24f1f7956e7f455dcb1a9ae8ebe0c8c01d`, with raw test JSON `b1dde1c8ac2a49b176007978671f97fc51cd5c45a4f9338ffbd93c1f91a9f792`. These passed gates do not establish the remaining complete phone/iPad/unit suites, final root visual review, signed archive/export or TestFlight delivery. Those continue separately on the exact current app source. Failed G18/G19 evidence remains unchanged.

H3 remains distribution `b2c0cb7a1f32daccf05863044b0b48b438bf2478`, app source `57540c36c5c391cd554e12f2f703b244737ee927`. Its genuine cold install, original check and native source verification retain result SHA-256 `89856ea359d5873884f61b168b1c97bf58737a104eea0fecbf7b7519beaf9a66`. H4 preserves that historical baseline and qualifies the existing owned consumer through the documented original installer upgrade, then the original `--check` and `verify-source`. The existing canonical Git object cache and verified native archive cache are reused. H4 does not claim an empty host, an empty native cache or a second cold download.

All 16 declared native preparation inputs and all 235 declared Node SDK fingerprint inputs remain unchanged. The original catalog, 20 public archives and producer provenance are retained; no native or Node artifact is rebuilt, republished or restamped. The original source and ownership verifiers remain authoritative.

This source publication checkpoint precedes the exact new distribution revision's consumer-upgrade execution. The actual full distribution SHA, preserved H3 baseline, capacity admission, original command exits and final upgrade result are recorded under `/mnt/development/projects/evidence/hanlin-sdk-h4-native-root-identity-20261129` and in the delivery records linked above. Installation success belongs only to those actual resulting receipts.

## Catalog compatibility repair

The preceding public catalog, from `0a8e90dcf81c1ce71d01555d64b07d0142362f1d`, had one incompatible entry in its complete 16-file preparation-input map: `Scripts/Expo/package-lock.json`. Its hash was `c08757cf46ac4d5c86a873f676af4a3be585db64ae2e1aa1e8288277d4eb63b8`; the current source hash is `3b31e1c8fd34145df900764a2cda013ab02ecea7f890c969ad5e0a92925d0dd8`. The source change updates only the pinned `@types/react` development dependency from 19.3.1 to 19.3.2.

The new catalog was produced by the original exporter from actual qualified files. The complete lock and all other declared source-input hashes remain authoritative. No old catalog hash, producer receipt or acceptance result was restamped, and the original source verifier remains unchanged.

## Original producer provenance

The retained SDK19 prepared catalog is `docs/agent-sdk/evidence/sdk19-native-reuse-149101-20261125/sdk19-original-prepared-catalog.json`, SHA-256 `3a8dc08f21556547720111e3ad31df314458f5cf75428adf2d69450965036a0d`. It remains historical **prepared** evidence. It was not promoted or edited.

ExpoUI and ExpoAsset retain their genuine earlier source-build identity `a85fc86c413d87679e62878cc4b7b512e925c36806a9b383daf095dab9c55159`. ExpoModulesJSI retains its earlier `c08757cf...` lock and version 58.0.23. The original export packages those qualified existing binaries and preserves their source-build receipts; it does not describe them as freshly rebuilt engines.

Current Node Host and Expo Widget support are packaged from their actual qualified bytes. The original exporter validates the Node archive against the current tracked Host source before packaging. Its acceptance fields explicitly record `validated-existing-binaries` and `reuse-producer-evidence`.

The native source root retained its authorized generated `HanlinDiagnosticsBuildProvenance.json` modification. Its SHA-256 was `ca47e657f90b27191094d352a331a48a97aff087dd4d739b9cbe8bc6c2672008`; the exact tracked-diff hash was `f64ef01797c9028449d8964c1f7bd6885b677257f2dd44139f9743cf8ee92579`. Both source status and generated provenance were preserved across export. The exporter has no global clean-worktree gate; it records the source revision and declared inputs and validates prepared support and the Node closure.

Generation 16's prerequisite failure remains a failure before Xcode. The authenticated two-helper Python restoration and the generation 17 qualifications have their own original receipts. No earlier failed receipt was relabelled.

## Executed export, verification and publication

The native owner ran the original full `export` and `verify` commands, both with exit code zero. The export contains 15 XCFramework ZIPs and five support ZIPs: 261,318,648 compressed bytes and 783,439,751 uncompressed member bytes. Member bytes are not filesystem allocation measurements.

The exact 21 files, including the original prepared catalog, were transferred through the established pinned SSH connection. Every size and SHA-256 matched, and the original verifier passed again on Oracle.

The original publisher created the content-addressed release, refused differing immutable assets, uploaded the actual files and independently downloaded all 20 public native/support URLs. A separate readback of the public catalog also matched exactly. All 21 remote release assets were observed; no prior release asset was overwritten.

| Original evidence | SHA-256 |
| --- | --- |
| G17 original export/verify result | `3f8fc2e0f11c0bea070c7aa63de3c7a43a39bf51eabc16e3500e9bc688c8eae9` |
| Original prepared catalog | `31038f38aca974e920b86df2f675ffc831d07bffcbf362f732aed4540e063fbd` |
| Transfer manifest | `91c64926aa7a5eae1697ac9426a197606c3bf2397f18415405cd2f994917b2a2` |
| Exact transfer and original Oracle verification | `7976eb3d60790e240cc44061c858a3501367eec73703598c4e3d346734540c73` |
| Original publication and public readback result | `9107425d22ee699714c700f5e7461b00ead35d35a7041f4d1086fcb7296aa1a0` |
| Published and publicly read-back catalog | `da5eaca19ca815eea02a232593d5ab2201864577fbf36dd1ae1617a37c3ad4cb` |

The operational evidence root is `/mnt/development/projects/evidence/hanlin-sdk-distribution-post149301-20261129`. The native export result retains the exact original build/seal, units, imported-store model roundtrip, public-client, source-reuse and Python-restoration receipt hashes. The original exporter/publisher script SHA-256 is `7aff0e079a3aa88bf68ff25323adae910fb15e43494754b4cf66caf412774334`.

## Exact-pinned consumer installation

The consumer fixture starts with no `Vendor/HanlinSDK` and an empty native archive cache. Its `HanlinSDK.lock.json` contains the complete published distribution Git revision and `products: ["HanlinApplication"]`.

The original `Scripts/SDK/install.py` performs installation and the same original command with `--check` verifies it. The planned `--source-cache` borrows Git objects from the verified canonical mirror; the receipt must explicitly disclose that source cache. The native archive cache starts empty, so the native/support files are downloaded from their published URLs. A prepared Mac native directory is not substituted for those downloads.

Retain both real exit statuses and the original installed receipts: exact revision/product, `packageName: HanlinSDK`, `checkoutMode: sparse`, `hostRelativePath: Vendor/HanlinSDK`, generated manifest hashes and native source/asset ownership. The original generator materializes the selected source/resource closure. The original `--check` verifies the source pin, selected products, generated ownership and native source/receipt requirements; it is not a second exhaustive hash audit of every installed binary.

The original installer script SHA-256 is `0dbaa3da8ed5b981c5994ce541382d00ab8f0c7b7cf2b9261c0eace85c108b1e`. Installation uses Python and the Swift manifest loader, and does not rebuild the engines. Apple host integration, signing and runtime behavior remain attributed to their actual Apple evidence.
