# Pass 3 execution evidence — 2026-10-30

Status as of 2026-11-01: TESTFLIGHT_DELIVERED_VALID / OWNER_DEVICE_QA_PENDING. Native renderer and package evidence is recorded below; actual WidgetKit interaction acceptance is open. The owner now explicitly requests TestFlight delivery with no further optional tests. See the dated owner delivery instruction at the end.

## Executed Apple evidence, separate from acceptance

- [41242542513](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41242542513), source `997d88bffd8cb2598bcf2772d783adb7514b24ca`, completed 2026-10-31T21:15:39Z: SUCCESS in 2m36s, 25 extension tests / three suites (including the parameterized 29 tags, ten charts, seven analyses/five installations), ten analyzer tests, seven JS tests. Adds raw `analysis-*.json` and `installed-*.json` for the exact fixture archive, entity, generation, family, program/source/compiler digests. Raw artifact `widget-package-evidence-41242542513` is retained at the run and locally under C:/Users/DAVID/.codex/backups/hanlin-widget-ci-41242542513. Production widget source is unchanged from the 5bfcf03b SDK/UI build; this commit adds test evidence only. These records use actual shared atomic installation in separate temporary stores with fixture IDs `installed.widget`/`package.widget`, generation 1/default variant/systemMedium. They are explicitly not real WidgetKit picker identities.

- [41239669157](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41239669157), source `5bfcf03b2114f1952a9fa8d46d92e2c4f3d1edc0`: both the source-built ExpoUI subset AND the original HanlinExpoWidgetNative renderer bridge compile/link against the real arm64 iOS 27 Simulator SDK with extension enforcement. The subset library SHA256 is `bf7a9b91ef42db69f4e77b4571153b9a3aba57cc5a7d8212ca7e98e3ea6ec456`. Its Mach-O header has APP_EXTENSION_SAFE; its dependencies are Apple frameworks/libraries. This is library evidence, separate from the final appex reachability audit and SpringBoard test.
- [41239674500](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41239674500), the SAME source SHA: package regression workflow SUCCESS after compact fixture updates. The earlier full package pass [41236149129](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41236149129) at `4b1ddb7b1b81915f1ed5ec9d7142d976cacc8660` executed 25 extension tests (including parameterized seven imports, five installations, 29 tag rasters and ten charts), ten analyzer tests, and seven JavaScript tests. The broad tag raster check remains PARTIAL semantic evidence.
- [41239679485](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41239679485), the SAME source SHA: actual app/appex build succeeded and the iPad Simulator UI phase started. Final UI results and built-product closure verdict remain pending; this entry does not claim a widget tap pass.
- Earlier [41235368692](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41235368692) at `e246235da785afcd6576b45aa94f0319cb644af8` built the app/appex and booted/staged the iPad mini (A17 Pro) simulator. Its first iOS renderer test failed on fixture staging before rendering; fixture archives are now bundled in the unit-test bundle and its staging parent is created explicitly. This obsolete run and 41235682966 were cancelled after newer source was dispatched; cancelled tests are not passes.

- [41235678022](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41235678022), source `33f1c66b2cd3b738752861933d2ecef19c4f3343`: Xcode 27.1 (27A9275), Swift 6.4, arm64 macOS. Seven archive analyses, all five valid archive installations and verified preparations, source Expo callbacks, named ScriptWidget actions/Boolean state, real A1/A2 registry creation, concurrent actions/publication/replay, artifact attacks, real old v1 reader/encoder, crash recovery and timeline storage persistence passed. The 25-test extension run had ONE failing helper-test assertion: it cast canonical Int64 JSON numbers to Swift Int. This assertion has been corrected, with a fresh run required. The ten affected analyzer tests passed. Overall run FAILED; no whole-suite PASS is inferred.
- The same run produced 29 native ScriptWidget tag rasters and ten chart-variant rasters. Charts compare valid native data with the original invalid-data output; grid/date/element-value assertions also passed. The broad 29-tag check only distinguishes the original unknown-tag diagnostic and is PARTIAL semantic evidence, not complete parity or WidgetKit acceptance. Raw PNGs are in its `widget-package-evidence-41235678022` artifact.
- [41073849232](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41073849232), source `1b15b961d612d4eaa2fb9a6f6a349d23970ccdde`: production Swift compilation and most affected tests passed; two ScriptWidget execution tests FAILED because SPM flattened `support.bundle`. Explicit resource-directory copying fixes that measured defect. Subsequent runs exercised the actual JSExport/source lifecycle successfully.
- [41073589471](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41073589471), source `507aa9d2eac8d4b2b0a23e75735000215cf105df`: `HanlinExpoWidgetNative` compiled for arm64 iOS 27 Simulator, including the original AnyChild renderer. The overall app build FAILED on a missing ScriptWidget `clockHandRotationEffect` helper. The public upstream SwiftUI helper has since been restored. No finished appex, SpringBoard action, xcresult or app/appex digest is claimed from this failed build.
- [EXISTING_EXPO_BINARY_AUDIT.json](EXISTING_EXPO_BINARY_AUDIT.json) records the actual prebuilt device/simulator framework hashes, Mach-O flags and load commands. Result for those OLD binaries: FAILED_EXTENSION_CLOSURE. ExpoUI/Core/Worklets load React/Hermes and lack MH_APP_EXTENSION_SAFE. The widget product now uses the separate source-built HanlinExpoWidgetSubset, while the foreground app retains its existing binary targets. The final appex closure must still confirm that the old frameworks are not reachable. The audit follows the extension executable's actual dependency graph, including Xcode's debug dylib, rather than rejecting unrelated foreground-only frameworks.

Earlier compiler failures were retained as raw run evidence: 41068302268 (MineGaugeViewSection Sendable), 41071355498 (missing upstream link fallback), 41072414347/41072421229 (nested shape MainActor), 41073204770 (test-only old/current error-type collision). Runs 41235364744 and 41235526183 then exposed the importer target's missing explicit compiler dependency, corrected in 33f1c66b. These failures are not accepted as execution passes.

The table below preserves the initial local-check record; subsequent matching Apple evidence above supersedes its NOT_RUN rows only for the stated scope.

Starting branch: integration/hanlin-dual-widget-engines-20261029; starting local/remote SHA: ce586667b7103a6c2c7243d33461768c51a9dd8d. The 55 dirty files were backed up outside Git at C:/Users/DAVID/.codex/backups/hanlin-widget-pass3-2026-10-30T12-58-01-757Z. Before-patch SHA256: 5aaa8d3ea937bd5cc6e6731a412e3104cf2e4be75088d568c0eac5cb8aa23c14. No other active Hanlin Codex chat was reported by the app inventory.

| Executed check | Actual result | Scope |
|---|---|---|
| node --test Scripts/Widgets/Tests/compiler-and-actions.test.mjs | EXECUTED_PASS, 7 tests, Node 22.17.0 / Windows and Node 24.5.0 / CI | Original bundle JS, real JSX compiler, callback props, slots, reachable module closure, typed script storage model, reproducible ZIP bytes. Does not test JSExport, native views or WidgetKit. |
| swift build --target HanlinScriptContracts | EXECUTED_PASS, Swift 6.3.3 / Windows, 34.24s | Portable contracts only. ZIPFoundation/zlib environment warnings remain outside this target. |
| swiftc -frontend -parse affected Swift sources | EXECUTED_PASS | Syntax only; no Apple typechecking. |
| Apple SDK symbol lookup | EXECUTED_PASS for lookup only | [41061281231](https://github.com/davidpovarsky/apple-devtools/actions/runs/41061281231), xcode-27-arm64 image 20261026.0314.1. SetValueIntent and value/ValueType found; iOS availability 18. Raw log is retained locally. No project compilation. |
| Failed SDK dispatch attempts | FAILED before any job executed | 41060887409 and 41061048365: local helper passed runner labels without the JSON encoding now required by its remote workflow. Corrected with a structured dispatch; no project source ran in these attempts. |
| New Swift widget suites | NOT_RUN | Actual importer/installer, source actions, A1/A2 creation, concurrency/replay, artifact attacks, historical v1 encoder/reader, interrupted publication and state preservation are implemented as tests. Await Apple execution. |
| SpringBoard widget native UI | NOT_RUN_SIMULATOR_UI | No Home Screen tap is claimed from an intent helper or a foreground preview. |
| Signed physical iPadOS 27 | BLOCKED_DEVICE | No connected/provisioned signed iPad test was performed. See DEVICE_ACCEPTANCE_CHECKLIST.md. |

Historical [40994342575](https://github.com/davidpovarsky/hanlin-ai/actions/runs/40994342575) at e92265179d044d30f04827863e849674767ef136 passed the prior 11 selected foreground Expo UI tests. Importer/publication/extension dependencies changed here; this is historical evidence, not a new widget result or an automatic reuse decision.

Frozen Chat check: all four paths have zero diff from the actual starting SHA ce586667. Comparing 37ba73ba to the starting SHA already shows changes in ChatView.swift, ChatViewBottom.swift and ChatViewComponents.swift (1,592 insertions / 1,998 deletions); those historical changes were not reverted. ChatandFile.swift also remains untouched.

Fixture archive and per-source SHA256 values: [SHA256.json](../../Fixtures/Widgets/SHA256.json). All five positive archives imported, installed and prepared in 41242542513; Invalid-Cases was rejected; Mixed-Native-Widget is an intentionally rejected ABI-0 optional fixture, DEFERRED_OPTIONAL. ZIP creation alone is not import or render evidence.

Native source provenance is in UPSTREAM_SOURCE_MANIFEST.json. Source-built ExpoUI subset/bridge linkage is verified. Final app/appex closure, executable digests, memory/latency metrics and simulator interaction results remain pending. B03 IPv4 ordering and B04 explicit RN bounds remain mitigations without new embedded-device evidence. Asana has not been modified.

### Measured shared-install program digests

Run 41242542513; source 997d88bf; all generation 1, default variant, prepared family systemMedium. See its raw installed JSON for full entity IDs/compiler/source hashes. Declared family support is not a claim that every family was placed.

| External archive | Checked program SHA256 | Shared import/install/prepare | Home Screen/native interaction |
|---|---|---|---|
| Expo Counter | 74eaec3afa3bad340b776ea6da684a64d7ed9b457e54ff77a64804c4730bd917 | EXECUTED_PASS | Pending |
| Expo Visuals | ac8505d2e796fcad8d73118a213c322e602eff7ebd12f7f273725153ebfb9d5f | EXECUTED_PASS | Pending |
| ScriptWidget Dashboard | 615f49752eccbcbc00dc1de1c1fa6ddc1e2b7ac1fbdad7406f4e286fa5465154 | EXECUTED_PASS | Pending |
| ScriptWidget Actions | 8d861ea10fd864c8b0c2c846277bc3bf36485071d6d353c20cbf981919317781 | EXECUTED_PASS | Pending |
| Legacy Regression | No native program; actual tagged legacy tree | EXECUTED_PASS | Pending |
| Mixed Native | ABI 0 intentionally unsupported | Rejected / DEFERRED_OPTIONAL | Not applicable |
| Invalid Cases | Unsupported/invalid metadata | Correct rejection | Not applicable |

Local reproducibility recheck on 2026-10-31: locked esbuild regenerated both 102,063-byte ExpoWidgets.bundle resources byte-for-byte, SHA256 `cad96de7b40d7ae2a5234af49fecdb06e30eb44da062e5ae32dc68bd751e7a00`; git reported no resource changes. All 133 copied-source local SHA256 values matched the source manifest. The seven Node compiler/action/archive checks passed again on Node 22.17.0 / Windows in 2.63 seconds. These timings are test/tool durations, not widget launch or memory performance.

## Full iPad Simulator result and owner synchronization — 2026-11-01

Run 41239679485 at 5bfcf03b finished FAILED (46m37s). Actual build-for-testing, staging, all 25 shared extension tests and ten analyzer tests passed. Native iOS renderer results: testInstalledExternalSourceRendersThroughAnyChild PASS (2.270s), testOriginalTextConcatenationPreservesNativeTypeAndChildStyles PASS (0.021s), testOriginalSlotsMatchNativeOverlayBackgroundAndMaskPixels PASS (0.171s); testOriginalChartAndGaugeReceiveTheirTypedNativeData FAILED (1.193s), because Gauge children were not projected to its original currentValue slot. The source adapter now forwards Gauge/Label/Progress children; an inverted Gauge range renders a diagnostic; those follow-up changes await a new Apple run.

Seven NativeAPI UI tests and Production DynamicPackageSwitching/LifecycleAndUninstall/SearchableContentAndEvents passed (ten foreground UI cases total). Production SwiftUIProbeEndToEnd failed when the host exited while closing its Expo surface; this is not a proven B04 fix and must be rerun/diagnosed. All three new widget UI methods failed: Expo and legacy at Edit Home Screen, ScriptWidget at finding its package details. The raw failure hierarchy shows the selected Dock icon menu contains New Window / Show All Windows / Options, while the real Home Screen icon was offscreen (x=1065 in a 744-point viewport). The test now navigates to the visible non-Dock Home Screen icon. ScriptWidget-only packages use the existing Add Apps package list; the helper now opens that list when no canonical hub card exists. Actual native presses remain NOT_RUN, not a tool-access waiver.

Built-product audit found ZERO React/Hermes loads and ZERO missing dependencies in the extension closure. It FAILED because the shared Foundation-only HanlinPlatformContracts PackageProduct dylib lacked MH_APP_EXTENSION_SAFE (SHA256 eb01e9b97e5e6d2561af1abc9fcf4304d91a28bd1f500603e45f9d7c7f78a2f9). Compile-time application-extension enforcement plus the matching linker flag are now set for this target on iOS; no binary is patched and no flag-only PASS is claimed before rebuilding. Raw xcresult/logs/appex ZIP are in C:/Users/DAVID/.codex/backups/hanlin-widget-ci-41239679485, including the original evidence.zip, decoded Home Screen PNG and failure accessibility trees.

The user explicitly requested synchronization of intervening edits on 2026-11-01. Merge 4721fc125267e9c9c068d52e3fa3325f1eae9a77 preserves all four owner commits through b5ce6f60d827436a4d39219dc08e9c4144012ed0 from fix/hanlin-organizerdock-source-parity-20261101 (27 paths, no conflicts). Owner run 41255137841 at 16164009 is overall FAILED; its per-case reported results remain in its own ledger, without a blanket PASS claim here. The owner changed ChatView.swift and ChatViewBottom.swift; these intentional imported owner changes supersede the earlier four-file zero-diff checkpoint. This widget work adds no further edits to those Chat files. ChatViewComponents.swift and ChatandFile.swift remain untouched from ce586667. The uncommitted LimudPremiumBuild/widget.tsx draft remains untouched in the original hanlin-ai worktree. An unrelated generated ci-performance-report.json (INCOMPLETE_MEASUREMENTS) was preserved outside Git at C:/Users/DAVID/.codex/backups/hanlin-widget-sync-20261101/ci-performance-report.generated.json; it is not evidence of completed performance measurements.

## Additional executed corrections — 2026-11-01

- Run [41262728948](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41262728948), b26056b6379bec450a902d68d363099e5332357e, SUCCESS: 27 extension tests, including all 29 semantic pixel-input cases and frozenIntegerPropsPreserveOriginalJSCNumberSemantics, plus ten analyzer/seven JS tests. The measured prior semantic run 41261944370 at 76e6b938 failed four cases: integer spacing/length were ignored and the Text test supplied nested elements where the original API expects string children. The Hanlin frozen-value adapter now supplies NSNumber like JavaScriptCore; the Text test uses the original contract. The intervening 41262416853 at d554931e failed compilation because canonical HanlinObject.mapValues requires Hashable values; plain native Dictionary conversion fixes that type error. No upstream builder rewrite was needed.
- Run [41263527148](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41263527148), 23ee9f15951864382762bcbba442a219f9424d8d, SUCCESS (3m11s): 28 extension tests / three suites, all 29 semantic variants, ten analyzer and seven JS tests. Adds passiveLegacyNavigationCannotCoverNativeOrNestedButtons. Historical passive legacy navigation is retained only without a nested button. Expo/ScriptWidget root URLs remain disabled; their original native Link/Button routes are retained. Installed Dashboard/Actions/legacy PNGs are rendered from actual imported/installed artifacts by the original builders. These PNGs retain transparent backgrounds; black glyphs are present even when a dark image viewer makes them hard to see. They are macOS native rasters, not Home Screen screenshots.
- Run [41261389588](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41261389588), 6e3e7f54795fdbac507c0accc75a32a12d54b242, finished FAILED (56m06s): synchronized owner source builds successfully; the actual appex reachable closure audit PASS has no unsafe libraries, missing dependencies or React/Hermes. All five HanlinNativeWidgetRendererTests PASS (2.170s total), including repaired Gauge/Label/Progress children. All eleven foreground UI cases PASS, including the previously failing Probe close/relaunch. The three Home Screen UI methods FAILED at line 150: Add Widget was absent after the test selected the underlying app Icon instead of the gallery Cell. Raw AX identifies collection view add-sheet-collection-view and its ChavrusaChat Cell; the corrected helper scopes selection to that collection. No native OS action pass is inferred. The full raw artifact is 13066353143, 943542872 bytes, SHA256 645518ff025fe21ff4c51df704df6532b048fd43d2b5a3a9b02167bf2c515d25; the small closure artifact is 13065847409, SHA256 e3ee787b28ffe35cfc199207706a1431089ffe774b91bd1c62023baeb5df260a. This run predates the later NSNumber/passive-legacy follow-up; matching widget iOS execution remains required.

Impact decision for the next native-widgets run: inspect the entire 6e3e7f54-to-target range. Changes are confined to the extension-only passive legacy URL modifier, frozen ScriptWidget numeric/native dictionary conversion, their package tests, native Home Screen test helper/diagnostics, and evidence documentation/tooling. Foreground Probe/Searchable/NativeAPI assertions, fixtures, Expo host/runtime implementations and their transitive binary inputs are unchanged. The eleven individually passing foreground methods in 41261389588 are REUSED_VERIFIED_PASS for that unchanged scope; they are not represented as executed in the next restricted run. The five iOS renderer tests and three failed Home Screen methods execute in the restricted run. Package tests execute again because the native dictionary conversion and its Unicode regression assertion changed.

The earlier Probe crash has now been extracted from the raw workflow diagnostic report: AI_Hanlin captureTime 2026-10-31 21:20:01.2547 +0000, EXC_BAD_ACCESS/SIGSEGV, faulting thread 2 in Hermes DynamicStringPrimitive -> JSError -> ExpoModulesJSI JavaScriptPromise.reject -> JavaScriptRuntime.schedule. This is a foreground JSI lifetime failure, distinct from the extension closure. The current host initializes its borrowed AppContext runtime with nil scheduler/dispatch; the pinned public EXReactSchedulerDispatch.h describes a weak React scheduler path. This is an inspected follow-up direction, not an executed root-cause fix or a reason to call B04 closed. Raw crash JSON is C:/Users/DAVID/.codex/backups/hanlin-widget-ci-41239679485/AI_Hanlin-crash.json.

## Actual artifacts and measured observations at 6e3e7f54

Run 41261389588, Xcode 27.1 (27A9275), Swift 6.4, arm64 iPadOS 27 Simulator. Its artifact contains the actual app/appex archives, original xcresult, exported screenshots/accessibility/video attachments, package/build/UI logs, native dependency audit, signatures, sampled RSS and filtered committed App Group state. Locally extracted build-logs are under C:/Users/DAVID/.codex/backups/hanlin-widget-ci-41261389588; the downloadable raw artifact remains at the run. Simulator signatures are ad hoc, TeamIdentifier not set: these are simulator testing products, not a signed physical-device IPA.

| Built product | Actual SHA256 |
|---|---|
| AI_Hanlin-simulator.app.zip | fd65e983cdde1d50e174fe66ac350ba075e63ed812fc2bb0b25d9d6fd119e334 |
| HanlinScriptingWidgets-simulator.appex.zip | 19a8709ba513af9bbcf8b13d06ea579b87b2926cbb26d13959c3595b02625d7a |
| App executable | 3086276ed176e30c2390874b0736b49a852bb4b1d0a6d922f99e5659092071e0 |
| App debug dylib | cfd2b3d4eaa4cc6ca41ae85dc4db7285b17bee6b2f89082f5857be89b44507bf |
| Extension executable | eb67b809f4318539aced0799ad5526d896029a34628c59a271f107a7a4666db7 |
| Extension debug dylib | 4c048538c2b5d2a2dc1e11d799ffa788113371f7b81a44b18e6887b5f6cfd07d |

The filtered state trace was captured at 2026-11-01T02:24:58Z, committed snapshot SHA256 cb809d5f593b53f7b75b57fa5c26ddbf02f576d6c73eefb619c8e3067fd21650. It contains 24 family-specific published records across four families and six genuine registry instances. Expo Counter installation is install-script-223f41cf6894ec65347ec59e, generation 1, widget entry: A1 variant 58d7c464-dc1c-4de5-a850-1a7b5334b4f4, A2 4091bca3-e9cd-40cc-bea4-c410cb2b9978. ScriptWidget Actions installation is install-script-b567e179bfc7e661414077ad, generation 1: Script A1 variant 1176b698-dfc3-41d2-8382-46d2e7677a16. No widget states exist because native OS actions were never reached. Published family records are not four-family Home Screen proof.

Sampled RSS: extension 878 samples/one process, 2026-11-01T01:50:21Z–02:24:53Z, largest observed 214224 KiB; host 481 samples/17 process IDs, largest observed 812000 KiB at 01:59:44Z. The nominal two-second sampler has scheduling gaps. These are simulator process RSS observations, not peak resident memory, physical-device budgets, VM leak proof or a successful configured-widget stress test.

Run [41266251371](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41266251371), source 3188558ac7390e9912edcffb0a91e4f1e39c208d, SUCCESS (2m10s): exact originalScriptWidgetHTTPUsesBoundedRealTransport passes in 0.832s. A temporary loopback Python server exercises real URLSession transport and the JSC Promise contract: five methods, JSON/raw bodies, headers, 503 response metadata, binary base64, request-count bound, oversized response, prohibited file redirect, timeout and file URL rejection. This is macOS widget HTTP evidence; it does not close embedded Node B03 or device HTTPS/TLS.

Run [41266957877](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41266957877), source bb1e417a3a4100ee62863a65e3bfcdfc051cdf5d, SUCCESS (2m15s): exact installedProgramPreparationAndActionMeasurements passes in 1.967s. Raw native-program-measurements.json records actual installed source compile/publication and three preparations per fixture, each with a fresh VM. These are five isolated macOS installations, not five configured OS widgets. First/repeated preparation milliseconds: Counter 11.729 / 8.714 / 8.458; Visuals 11.452 / 10.043 / 9.815; Dashboard 13.396 / 10.343 / 10.405; Actions 20.233 / 12.416 / 10.224; legacy 2.053 / 1.049 / 0.899. Source action plus commit: Counter increment 12.664ms; ScriptWidget sync 14.070ms. Memory peak and WidgetKit/device latency explicitly remain NOT_MEASURED.

Focused iOS semantic run [41266730932](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41266730932), fdb59d5a0cc720305a63346aa1d648823b7c8949, FAILED in 10m23s before executing its two selected methods: test teardown called an actor-isolated instance helper from XCTest's nonisolated override. Run 41265958805 at c6fcd063 failed on the same test-only diagnostic call (18m41s), after its ten analyzer and all 28 extension tests passed, including the Unicode-key numeric/native-value regression. Its raw artifact 13067552338 has SHA256 b10f68b64db51c6653ff3d58d6679fd72bf9be5972e59a0760544be16c400368. This is not a new app/appex build PASS or any Home Screen result. The teardown now captures the selected surface inline, preserving XCTest isolation without suppressing diagnostics or declaring self Sendable.

Run 41267146654 at bffb8092 FAILED compilation because the new multi-package test supplied an array to the authoritative installed-ID Set parameter. Corrected run [41267451217](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41267451217), a1efb9ff0d778fd8d52e350b71632dab343e2ec9, SUCCESS (2m06s): sameSourceActionTargetAcrossInstalledPackagesAndVariantsIsIsolated passes in 1.062s. Two real atomic installations use the same source/target; A1/A2 and the second package retain 8/9/10 independently after republishing and cold reload, while the untouched default has no state. This is shared-store semantic evidence, not OS picker proof.

Run [41267448297](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41267448297), the same a1efb9ff SHA, is IN_PROGRESS for exactly the two new native semantic/wire methods and three still-unpassed Home Screen methods. The optional exact-path workflow input skips package regression execution in this test-only scope; package evidence is explicitly reused from 41265958805 (28 + ten tests), 41266251371 (HTTP), 41266957877 (measurements) and 41267451217 (cross-package target isolation). The new helper parameters default to the exact former constants; existing fixture inputs and assertions are unchanged. Production code remains identical to c6fcd063. The eleven foreground methods retain their documented unchanged dependency scope. Neither skipped package tests nor reused passes are represented as executed in this run.

Local CI tooling verification at a1efb9ff: Python 3.10 / Windows, `python -m unittest Scripts.CI.Tests.test_cache_and_ci_optimization`, 32 tests PASS in 5.307s. Expected negative-case timeout/install/measurement messages are part of those passing assertions. That existing suite leaves an INCOMPLETE_MEASUREMENTS report in the repository root; it was inspected and moved outside Git to C:/Users/DAVID/.codex/backups/hanlin-widget-sync-20261101/ci-performance-report.local-ci-regression-030533.json. It is not widget performance evidence. The board records the isolation follow-up. A fresh read-only Asana check confirmed all five relevant dual-engine/original ScriptWidget/E2E/parity/optional mixed tasks remain completed=false, last modified 2026-10-29. No Asana writes occurred.

## Continued corrective evidence — 2026-11-01, 12:00 UTC onward

Run 41267448297 at a1efb9ff FAILED build-for-testing in 16m57s on the new test's `any View` environment expression; its attachment lifetime diagnostic was a cascade. Test-only fix 5cf8c0228cbab44ea01e333a62d0243aa4c24c65 wraps the original AnyChild in AnyView before applying environment. Corrected run [41304461973](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41304461973) built the actual simulator app/appex and passed the reachable dependency audit: no unsafe/missing/forbidden libraries. Its two native semantic/wire and three Home Screen methods remain in progress. Small raw artifact widget-native-build-evidence-41304461973 retains that closure and exact executable hashes. App stub/debug SHA256: 296113738e3407d992be92397ae07206c7a713f607369073ea7cbc65df6ebb9a / 568ce8f8d9f05ca39befbc1da2d2dca13f8150d57ec8498117c91b7d523833f9; appex stub/debug: 96f9f45274748beee83b893f942764775324f2617a79f630ca2456b653ff6c72 / 8b087bcf4169d704af1edccf15c62ce71f798c8ab40a3a73e61d80ed7e6c3c7e.

Source inspection found a real original ScriptWidget Gauge hazard: negative section trim can construct an invalid ClosedRange; NaN/huge string sections can trap during Int conversion; nonpositive thickness divides by zero. Narrow guards preserve original valid rendering and emit native diagnostics for those malformed props. Run [41305235263](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41305235263), e020ee11c8230d28448fd1eb69bccdccc218cc36, SUCCESS (2m06s): all six original-native rendering methods pass, including twelve exact negative Gauge pixel references, two distinct valid original needle rasters, 29 semantic variants, 29 broad tag rasters, ten chart variants, integer/Unicode bridging and grid/date semantics. Initial pre-fix Gauge crash execution was NOT_RUN; the specific unsafe arithmetic was source-inspected, not invented red evidence.

Aggregate prepared-material limits had a separate measured failure: run [41305995723](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41305995723), 10054e594d4aaef29fbe6dd205d27cb122fc556b, FAILED exactly scriptWidgetBoundsFlattenedChildrenAndAggregatePreparedMaterials in 0.117s with three issues: oversized flattened scalar children, aggregate material across elements and aggregate properties were all accepted. Corrective 971ca8e4632d7bdac0ea3e08540239f31ffe5572 counts value children and applies one 256-KiB material/1-MiB encoded DTO budget and preparation deadline. Run [41306244662](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41306244662), that same SHA, SUCCESS: seven affected methods / one suite pass in 2.435s, including all three rejection cases, valid 500 scalar children, staged-storage rollback on preparation failure, actual five fixture installations/preparations, named/Boolean actions, cold timeline writes, helper/file storage, real HTTP and fresh execution measurements. Unaffected original native raster methods retain their separately executed e020ee11 evidence. None of these tests substitutes for native OS intent taps.

Fresh 971ca8e4 raw preparation first/repeat milliseconds: Counter 9.351/7.182/8.659; Visuals 17.414/8.941/5.867; Dashboard 10.479/9.411/8.639; Actions 7.287/6.669/5.762; legacy 0.756/0.683/0.663. Measured source action plus commit: Counter 11.959ms; ScriptWidget sync 8.147ms. Seven selected tests shared this macOS runner; no direct speed comparison, physical peak memory or WidgetKit latency claim is made.

Unsigned physical-target artifact preparation: [41304605637](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41304605637), 5cf8c022, FAILED in RuntimeCore preflight before app compilation: eight existing Runtime settings localization keys were missing. Commit 036fe92134cd0ffc182ace8fcf359277e03e9c36 adds only those catalog entries in en/he/zh-Hans; 196 Runtime and 129 MCP required keys pass local validation. Run [41305503511](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41305503511), 036fe921, is the artifact-only arm64 Release build using the existing manual workflow, iOS deployment target 27.0 and testflight_upload=false. Its planner selects only ipa_packaging/device_build/nativescript_dependencies; simulator tests, RuntimeCore release pipeline and TestFlight are skipped. The historical workflow/artifact filename contains iOS26; actual deployment/SDK metadata, not the filename, determines platform. This run predates the later aggregate preparation budget and cannot be labeled an exact final-source artifact. No signed physical acceptance is claimed.

## Owner delivery instruction — 2026-11-01

[נועם | DEV] [MAIN_SESSION] The owner explicitly requested upload of this version to TestFlight without additional optional tests, followed by owner testing on iPad. This supersedes the earlier TestFlight prohibition for this delivery only. Public App Store release, main merge and Asana writes remain unauthorized. The extra UI retry (41308904140) and unsigned-device retry (41309874110) were cancelled for this change of priority; neither is a pass. No physical-device acceptance is claimed.

Latest executed iOS evidence: run [41304461973](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41304461973) at 5cf8c0228cbab44ea01e333a62d0243aa4c24c65 passed both new native renderer methods (17 independent references in LTR and RTL/accessibility, plus raw/tagged/date publication/action roundtrip) and the actual safe appex closure. Its three Home Screen UI methods failed at Add Widget. The subsequent whitespace-tolerant selector and host-termination ordering fix in bbd5406a42505d183600cde0a95d7a45ebb54a8a remain unexecuted. WidgetKit interaction acceptance transfers to owner iPad QA.

Unsigned run [41305503511](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41305503511) produced an IPA successfully, but used Xcode 27.2 Release Candidate and is not accepted as stable-SDK evidence. The selection fix at 7f041dc935e124470a89112111c0fba4961caf36 excludes RC/beta names and isolates DEVELOPER_DIR per job. The signed delivery workflow already selects only stable Xcode names and now also isolates DEVELOPER_DIR per job. Existing archive/signature/upload verification is retained; optional tests are stopped.

Original ScriptWidget Gauge safety/raster cases passed in 41305235263. Material/node budgets have measured RED evidence in 41305995723 and seven affected integration methods PASS in 41306244662, including rollback of staged storage after rejected preparation. These are macOS package results, not iPad/WidgetKit acceptance.

## TestFlight delivery completed — 2026-11-01

[נועם | DEV] [MAIN_SESSION] [Run 41310977352](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41310977352) at 279f0ead777b961728ed91386c136e7e33659c36 finished SUCCESS. Stable Xcode 27.1 / SDK 27.1 signed Release archive/export, all five bundle signature/provisioning checks, App Store Connect validation and upload passed. Version 0.7.3 / build 87401 is VALID in Apple processing, observed 2026-11-01T14:00:38Z. Temporary signing material cleanup passed. No extra optional tests were dispatched. See [delivery record](TESTFLIGHT_87401_DELIVERY.md) for exact IPA/artifact hashes. Physical iPad/WidgetKit acceptance remains with the owner.

## Pass 4 — Owner physical iPad reproduction on 0.7.3 (87401) and corrective verification — 2026-11-03

[נועם | DEV] [MAIN_SESSION] On 2026-11-01, the owner installed signed TestFlight build `0.7.3 (87401)` (source `279f0ead777b961728ed91386c136e7e33659c36`) on a physical iPad (`OWNER_EXECUTED_FAIL` / `DEVICE_QA_FAILED` for `Hanlin-ScriptWidget-Actions.scripting` Package Information and Add Apps widget-only tap routing):
1. `Hanlin-ScriptWidget-Actions.scripting` imported and installed at generation 1 (`widgets/widget.json`, `scripting-jsc`), but in **Package Information**, `Widget instances` was empty, `Copy from` had no selection, `Create independent instance` was disabled, and raw `invalidArtifactReference` was rendered in red.
2. Tapping widget-only packages in **Add Apps** attempted to launch them as foreground apps and showed `Script App Error: invalidArtifactReference`.

### Root cause and source-level fixes (Pass 4: P4-01 through P4-06)
- **P4-01 (`/private/var` App Group canonicalization vs `standardizedFileURL` mismatch in `HanlinScriptExtensionStore.swift`):** On physical iOS/iPadOS devices, `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)` returns `/private/var/mobile/Containers/Shared/AppGroup/<UUID>`. In `withLock`, `createDirectory(at: root, ...)` created `<container>/ScriptingExtensions` on disk. In the prior `rejectSymlinks(to: url)`, `root.standardizedFileURL` stripped `/private` to `/var/mobile/.../ScriptingExtensions` because the directory existed on disk, whereas non-existent child targets (`commit.json`, `pending.json`, new artifacts) kept `/private/var/mobile/.../ScriptingExtensions/...` because `NSString.standardizingPath` only resolves `/private/var` when the full path exists on disk. Thus `target.path.hasPrefix(base.path + "/")` failed 100% of the time for non-existent child files under `/private/var` or `/private/tmp`, throwing `HanlinScriptExtensionStoreError.invalidArtifactReference`. Fixed by canonicalizing the trusted parent container via `canonicalManagedRoot(for:)` while keeping the `ScriptingExtensions` leaf unresolved and walking every relative component from index 0 (`ScriptingExtensions`) to the leaf with `Darwin.lstat` (`S_IFLNK` / `S_IFDIR`), preserving `O_NOFOLLOW` and SHA-256 verification.
- **P4-02 (Two-store non-destructive consistency & recovery in `HanlinScriptingPlatform.swift` / `HanlinWidgetInstance.swift`):** `installPreview()` now commits `store.install`/`store.update`, clears the import preview, and isolates any subsequent `refreshExtensionSnapshot()` failure into `widgetPublicationDiagnostics[installedPackageID]` and `lastWidgetStorageDiagnostic` without leaving a false foreground `.failed` alert on `NativeAppsHubView`. Added `republishWidgets(for:)` for idempotent per-package recovery and `HanlinWidgetInstance.isDefault`.
- **P4-03 (Actionable Package Information error & retry UI in `ScriptingPackageCenterViews.swift`):** `ScriptingInstalledPackageDetailView` auto-selects `Default` in `Copy from`, performs one idempotent `republishWidgets(for:)` recovery attempt if `widgetInstances` is empty for an enabled native widget package, and renders a structured diagnostic card (`"Widget configuration unavailable — storage validation failed"`, correlation ID `HWG-<12hex>`, `Retry Widget Publication`, and `Copy Diagnostic`) instead of raw `invalidArtifactReference`.
- **P4-04 (Widget-only routing in `HanlinAtomicScriptStore.swift`, `HanlinMiniAppHost.swift`, `NativeAppsAddSheet.swift`, `NativeAppsHubView.swift`):** Added `hasLaunchableApp`, `hasWidgetEntrypoint`, and `isWidgetOnly` on `HanlinStoredPackageSnapshot`. Excluded widget-only packages from `HanlinMiniAppHost` foreground registration; tapping a widget-only row in `NativeAppsAddSheet` opens `ScriptingInstalledPackageDetailView` (`Package Information`) instead of calling `launch(...)`.
- **P4-05 & P4-06 (Privacy-safe structured diagnostics & extension resilience in `HanlinScriptExtensionContracts.swift` and `HanlinScriptingWidgets.swift`):** Added `HanlinWidgetStorageDiagnostic` with redacted relative paths and deterministic `HWG-<12hex>` correlation IDs across host and widget extension.

### Executed Pass 4 Apple CI runs
- [41557382911](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41557382911) (`494c37c3eefb3414f7a494887538a15f0fe6aac2`, `widget-package`): 7 JS tests PASS, 10 `HanlinScriptAnalyzerTests` PASS, 29 `HanlinOriginalScriptWidgetRenderingTests` PASS, 29/30 `HanlinDualWidgetEnginesTests` PASS (`pass4PrivateVarAliasedRootCleanLoadArtifactStoreAndSnapshotPublishSucceeds` and `pass4SymlinkAndTraversalSecurityRejectsManagedTreeLinksWithDiagnostics` PASS); 1 test (`pass4TwoStorePublicationFailureRecoveryAndEntrypointRouting`) FAILED on fixture filename lookup (`Hanlin-Expo-Tasks-Store.hanlinExpo` not in `Fixtures/Widgets`).
- [41558037474](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41558037474) (`1e479c22b4099f400386abe99b6521fb9cb32878`) and [41558575311](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41558575311) (`0b34b7e64a078a3b56ab6a597dabf1af95a9879a`): intermediate test-only compile failures on `HanlinPackageEntrypointDescriptor` initializer arguments in `HanlinDualWidgetEnginesTests.swift`.
- [41559080533](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41559080533) (`3daf6e2b4d1c11880cb88c26074d48dbbcb98f2f`, `widget-package`): **SUCCESS** in 2m54s on Xcode 27.1 (`27A9275`) / Swift 6.4 arm64 macOS. All 7 JS tests PASS, all 10 `HanlinScriptAnalyzerTests` PASS, and all 29 Swift Testing methods in `HanlinDualWidgetEnginesTests` + `HanlinOriginalScriptWidgetRenderingTests` PASS (including `pass4PrivateVarAliasedRootCleanLoadArtifactStoreAndSnapshotPublishSucceeds`, `pass4SymlinkAndTraversalSecurityRejectsManagedTreeLinksWithDiagnostics`, and `pass4TwoStorePublicationFailureRecoveryAndEntrypointRouting`). Production `Packages/HanlinPlatform` source is identical between `3daf6e2b` and `35fa7b06`.
- [41559518146](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41559518146) (`3daf6e2b4d1c11880cb88c26074d48dbbcb98f2f`, `full`): FAILED in `build-for-testing` on `installed.record.installedPackageID` and `@MainActor` isolation on `safeMessage(_:)` in `HanlinScriptingPlatform.swift`. Fixed in `35fa7b06dcf6ae68e2ad13d0a27176e45de9767e`.
- [41561161396](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41561161396) (`35fa7b06dcf6ae68e2ad13d0a27176e45de9767e`, `full` simulator UI on iPadOS 27 Simulator): `build-for-testing` and `audit-native-products.mjs` **EXECUTED_PASS**; `testWidgetOnlyRowOpensPackageInformationNotApp` **EXECUTED_PASS** (157.814s). `testInstalledScriptWidgetPackageInformationShowsDefaultInstance` failed to launch on the first simulator boot due to `SBMainWorkspace Busy ("Application com.itorah.chavrusachat is installing or uninstalling")`.
- [41564460036](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41564460036) (`35fa7b06dcf6ae68e2ad13d0a27176e45de9767e`, focused rerun of `testInstalledScriptWidgetPackageInformationShowsDefaultInstance` on iPadOS 27 Simulator): **SUCCESS** in 27m42s (`testInstalledScriptWidgetPackageInformationShowsDefaultInstance` **EXECUTED_PASS** in 169.717s, verifying `Hanlin-ScriptWidget-Actions.scripting` installation, `Default` instance display in Package Information, absence of `invalidArtifactReference`, and `Secondary` instance creation).

### Owner-authorized Pass 4 TestFlight delivery — `0.7.3 (88001)` — 2026-11-03

[נועם | DEV] [MAIN_SESSION] At the owner's explicit request on 2026-11-03, signed TestFlight workflow [41568291224](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41568291224) was dispatched on `integration/hanlin-dual-widget-engines-20261029` at `bac84e3a3968daba9768c6525ffd21be52f45d28` (containing Pass 4 source `35fa7b06dcf6ae68e2ad13d0a27176e45de9767e`) and finished **SUCCESS** in 43m57s (signed job `125694985379` in 39m01s). Stable Xcode 27.1 (`27A9275`) / iOS 27.1 SDK archive/export, app + four extension signature/provisioning checks, App Store Connect validation (`2026-11-03T03:18:08Z`), and upload (`2026-11-03T03:21:06Z`) passed. Version `0.7.3` / build `88001` reached Apple processing state `VALID` at `2026-11-03T03:31:19.6882290Z`. Signed IPA SHA256: `0c02d6fb98918e6310546a99459eeee3928e6f029d586aec4cbf3da87e80769b`; retained artifact `ChavrusaChat-signed-ipa-88001` (ID `13202017641`, `260154676` bytes, ZIP SHA256 `d54eb553f5d9a1118af64bd1b2b5b2ad34b00ce7408a377952148739603d4e46`). See [delivery record](TESTFLIGHT_88001_DELIVERY.md). Physical iPad retest of build `0.7.3 (88001)` remains `OPEN` / `OWNER_DEVICE_QA_PENDING`.

## Pass 5 — WidgetKit system picker repair & 87901 Chat/OrganizerDock V3.3 synchronization — 2026-11-03

[נועם | DEV] [MAIN_SESSION]

### 1. Two-Branch Integration Provenance
- **Widget Integration Branch (Pass 4):** `integration/hanlin-dual-widget-engines-20261029` @ `a6a836cd665b4d76107f1708ef17b30d7680e24d` (signed 88001 code at `bac84e3a3968daba9768c6525ffd21be52f45d28`).
- **OrganizerDock V3.3 Branch (Pass 3.3):** `fix/hanlin-organizerdock-v33-final-repair-20261101` @ `35b9782bda76e2b2789d0532d22cf71a1a3f3500` (code at `c7b8d0127ddd980f29735aba8ae7fc4a3d8c0207`).
- **Shared Merge Base:** `279f0ead777b961728ed91386c136e7e33659c36`.
- **Synthetic Tree Object:** `2b153a84626d40cad6537b2f3b8c6981c51690f8` (clean text merge, exit code 0).
- **Task Branch:** `fix/hanlin-widget-picker-dock-unified-20261103`.
- **Merge Commit:** Normal non-destructive merge preserving full commit history from both lines.
- **Classic Chat Invariants Verified:**
  - `AI_HLY/Views/Components/ChatViewComponents.swift` (identical to `279f0ead`)
  - `AI_HLY/Views/Components/ChatandFile.swift` (identical to `279f0ead`)
  - `APIManager.swift` (identical to `279f0ead`)
- **Eleven Approved V3.3 Chat Paths Preserved:** `ChatView.swift`, `ChatViewBottom.swift`, `HanlinComposerPopupView.swift`, `HanlinCompactChatWorkspace.swift`, `HanlinComposerSessionBridge.swift`, `HanlinOrganizerDock.swift`, `HanlinOrganizerDockState.swift`, `HanlinPendingFirstTurn.swift`, `ListView.swift`, `HanlinOrganizerDockParityTests.swift`, `AgentRuntimeConversationUITests.swift`.

### 2. WidgetKit System Picker Root Cause & Fixes
- **Root Cause 1 (`EnumerableEntityQuery` & `EntityStringQuery` Missing):** `HanlinScriptPackageEntityQuery` only conformed to basic `EntityQuery`, lacking `allEntities()` and `entities(matching:)`. In iPadOS 27 WidgetKit, editing the `@Parameter` on `HanlinWidgetConfigurationIntent` requires an enumerable/string query to populate the system configuration picker sheet.
  - *Fix:* Conformed `HanlinScriptPackageEntityQuery` to `EnumerableEntityQuery` and `EntityStringQuery`, implementing `allEntities()` and `entities(matching:)` backed by `selectableWidgetEntities()`.
- **Root Cause 2 (`availableEntities` Enumerated Snapshots, Not Instances):** The old implementation enumerated `snapshot.widgets` instead of `snapshot.widgetInstances`, creating mismatch with user-created instances and per-family templates.
  - *Fix:* Created `HanlinSelectableWidgetEntity` and `selectableWidgetEntities()` on `HanlinScriptExtensionSnapshot`. Performs an authoritative join between `widgetInstances` and active family templates, filters inactive installations, formats clean labels (`package name · engine · variant`), and sorts deterministically (Default first, then alphabetical).
- **Root Cause 3 (Default Retention on Republish):** In `publishWidgetTemplates`, `previous.isEmpty ? [base] : previous.map(...)` would permanently drop `Default` if previous instances only contained custom variants.
  - *Fix:* Idempotently restores `Default` if missing from `previous`, preserving all custom variants (`A1`/`A2`), settings, revisions, and migrations.
- **Root Cause 4 (Cross-Process Error Diagnosability):** Entity query errors in the extension process were held in ephemeral in-memory storage.
  - *Fix:* Added `recordDurableQueryDiagnostic` writing atomically to `latest-query-diagnostic.json` in the App Group, exposed to host Package Information via `extensionStore?.latestDurableQueryDiagnostic`.
- **Root Cause 5 (Family-Specific Error Clarity):** `HanlinWidgetPreparation.prepare` now checks if the widget exists for other families, throwing explicit `"This widget does not support the \(family) size."` rather than a generic stale-generation error.

### 3. Added Regression Unit Tests
In `Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinDualWidgetEnginesTests.swift`:
1. `testNativeEntitySuggestionsReadPublishedDefaultAndVariants`: Verifies all 3 engines (expo, scriptwidget, legacy), Default and A1/A2 instances, label formatting, and deterministic sorting.
2. `testNativeEntityLookupResolvesOnlyExactIDs`: Verifies exact ID resolution, rejection of unknown IDs, and exclusion of disabled/inactive installations.
3. `testRegistryAndTemplateJoinHandlesFamilyAndOrphans`: Verifies supported family join, explicit family mismatch error, and exclusion of orphan instances without templates.
4. `testNativePublisherRepairsMissingDefaultWithoutLosingA1A2`: Verifies idempotent Default restoration when previously missing, with variant and state preservation.
5. `testDurableQueryDiagnosticCrossProcess`: Verifies durable diagnostic persistence and loading across process boundaries.

### 4. CI Validation Evidence (Pass 5)
- **Workflow Run:** [41720700203](https://github.com/davidpovarsky/hanlin-ai/actions/runs/41720700203) (`widget-package` on `fix/hanlin-widget-picker-dock-unified-20261103` at `9967d20a`)
- **Outcome:** **SUCCESS** in 5m14s on Xcode 27.1 / macOS arm64.
  - Job `126212374892`: `Compile widget source and execute package regression tests` — **SUCCESS**.
  - Compiler and fixture semantics: 7 JS tests passed (0 failed).
  - Package regression test suites:
    - Suite `Scripting extension snapshot store`: passed in 8.495s.
    - Suite `Pass 3 installed widget programs, actions and transactions`: passed in 9.374s.
    - Suite `Original ScriptWidget native rendering`: passed in 9.376s.
    - Total Swift Testing package tests: 41 tests in 3 suites passed in 9.377s (including all 5 new Pass 5 regression tests).
    - Suite `Static Scripting analyzer`: 10 tests passed in 0.046s.
  - Retained artifact: `widget-package-evidence-41720700203`.

### 5. Status Verdict (Pass 5)
- **Code & Local Integration:** `CODE_READY_DEVICE_PENDING`.
- **Signed TestFlight Delivery:** NOT DISPATCHED (requires separate explicit owner instruction).
- **Asana Status:** READ-ONLY (no tasks created, modified, or completed per project instructions).
- **Physical iPad Verification:** `OWNER_DEVICE_QA_PENDING`.

---

## Pass 7 execution evidence & physical iPad remediation — 2026-11-05

### 1. Owner Device Regression Diagnosis
- **Context:** TestFlight build `0.7.3 (89101)` on `iPad15,3`, iPadOS `27.2 (24B119)`.
- **Symptom:** Physical Home Screen **Edit Widget → Widget instance** displays:
  `HanlinScriptExtensions.HanlinScriptExtensionStoreError -4`.
- **Enum Bridging:** In `HanlinScriptExtensionStoreError`, case 4 is `.integrityMismatch`.
- **Root Causes:**
  1. `checkedRevision` and `decodeEnvelope` threw `integrityMismatch` directly without writing typed diagnostics to `latest-query-diagnostic.json`.
  2. In `writeRevision`, interrupted or 0-byte revision files prevented new writes because `FileManager.default.fileExists` was true, leaving a corrupt file on disk that subsequent `load()` calls rejected.
  3. Historical v1 store snapshots encoded via standard `JSONEncoder` produced minor serialization differences against current canonical serialization; lacked historical encoder fallback in `decodeEnvelope`.

### 2. Remediation Strategy & Structural Fixes
1. **Self-Healing Non-Destructive Write:** `writeRevision` verifies existing file contents and digest before skipping write; safely rewrites 0-byte or corrupted revision files.
2. **Durable Query Diagnostics at Throw Sites:** Added `decisionPoint: .revisionIntegrityMismatch` and `.envelopeIntegrityMismatch` in `HanlinWidgetStorageDiagnostic.DecisionPoint`.
3. **Storage Consistency Report:** Added `HanlinStorageConsistencyReport` with redacted SHA prefixes and file sizes (zero private user data) and `store.generateConsistencyReport()`.
4. **Host UI Integration:** Scripting Package Center detail view "Copy Diagnostic" now copies `platform.storageConsistencyReport()?.redactedReportString`.

### 3. Pass 7 Regression Test Suite
Added in `HanlinDualWidgetEnginesTests.swift`:
- `testPass7StorageConsistencyReportAndDurableDiagnostic`: Validates fresh, committed, and tampered storage states with exact diagnostic recording.
- `testPass7HistoricalV1StoreEnvelopeCompatibility`: Accepts historical v1 envelopes without integrity mismatch.
- `testPass7InterruptedRevisionWriteOverwrittenAndClean`: Verifies self-healing recovery of interrupted/corrupted 0-byte revision files.
- `testPass7SelectableWidgetEntitiesCrossProcess`: Verifies extension process query resolution for Default and A1 instance variants.

### 4. CI Validation Evidence (Pass 7)
- **Workflow Run:** [42059943062](https://github.com/davidpovarsky/hanlin-ai/actions/runs/42059943062) (`widget-package` on `fix/hanlin-pass7-audio-widget-integrity-20261105` at `bda44783` / `7fa09d67`)
- **Outcome:** **SUCCESS** in 5m16s on Xcode 27.2 / macOS arm64.
  - Job `127358491449`: `Compile widget source and execute package regression tests` — **SUCCESS**.
  - Compiler and fixture semantics: 7 JS tests passed (Node 24.5.0).
  - Package regression test suites:
    - Suite `Scripting extension snapshot store`: passed in 6.465s.
    - Suite `Pass 3 installed widget programs, actions and transactions`: passed in 7.309s.
    - Suite `Original ScriptWidget native rendering`: passed in 7.310s.
    - Total Swift Testing package tests: 45 tests in 3 suites passed in 7.310s (including all 4 new Pass 7 regression tests).
    - Suite `Static Scripting analyzer`: 10 tests passed in 0.091s.
  - Total tests executed: 62 tests (55 Swift tests + 7 JS tests), 0 failures.
  - Retained artifact: `widget-package-evidence-42059943062`.

### 5. Status Verdict (Pass 7)
- **Code & Test Status:** `TESTFLIGHT_UPLOADED_VALID_OWNER_DEVICE_PENDING`.
- **Signed TestFlight Delivery:** `TESTFLIGHT_DELIVERED_VALID` — Build `0.7.3 (89401)` successfully built, signed, archived, and uploaded via GitHub Actions run [42098595922](https://github.com/davidpovarsky/hanlin-ai/actions/runs/42098595922) (Artifact: `ChavrusaChat-signed-ipa-89401`, source `00830202`).
- **Asana Status:** READ-ONLY.
- **Latest Physical iPad Verification (2026-11-09):** `OWNER_EXECUTED_FAIL_89401` — owner confirmed failures and supplied the Home Screen instance-picker integrity-error screenshot plus microphone route-change self-stop. The conditional diagnostic button was inaccessible to the owner; do not repeat that collection request. A real fractional-timestamp historical-envelope regression was reproduced and corrected in follow-up, with 40 store/dual-engine tests plus seven JS tests passing in [42528052562](https://github.com/davidpovarsky/hanlin-ai/actions/runs/42528052562) at `8305fff7`. This does not prove repair of the owner's exact persisted store. See [approved execution report](../voice-recording/APPROVED_PLAN_2026-11-08.md); no new distribution or physical PASS.

## 2026-12-11 — Expo generated-output collision protection

### Existing f191 Host and shipping-documentation result

[Run 48850931167](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48850931167), job `150215845851`, executed the original Host and shipping-documentation route at `f191d0ee5689491b3fb939112cd395a1cb3c0b16`: **356 tests, 355 passed, 0 failed, 1 skipped**. All 43 authoring callbacks passed; the skipped long-running Node deadline case remains unaccepted. The documentation check passed 14 source blocks, 7 JSON blocks and all four guide projects. The [execution review](evidence/expo-output-collision-intake01/F191-HOST-ACTUAL-PEER.json) and [subsequent artifact review](evidence/expo-output-collision-intake01/F191-ARCHIVE-ACTUAL-PEER.json) bind these results and the archived source/SDK bytes to that exact run.

### Focused Expo collision regression

The original callback `Expo resources cannot replace generated bundles or source maps` ran with the same final test source `13c94798` in both arms, using genuine retained SDK tooling. Baseline `b941d413` produced **0 passed / 1 intended failure** when a resource overwrote `bundle.js`; that failure stopped the callback before its source-map case. Candidate `d0850731` produced **1 passed / 0 failed**, with no skip or cancellation. Its one callback completed both sequential `bundle.js` and `bundle.js.map` cases, including exact input preservation, the collision diagnostic and absence of a published output. These are two cases within one counted test. All 43 older callbacks were unselected. See the [actual result](evidence/expo-output-collision-intake01/EXPO02-RESULT.json) and [independent review](evidence/expo-output-collision-intake01/EXPO02-ACTUAL-PEER.json).

### Combined integration status

The integration candidate combines that authoring guard and regression with `prepare-runtime-host.sh` source `931e72cd`, which supplies its already-staged SDK to the original `npm test` invocation through `HANLIN_AUTHORING_EXPO_SDK`. **The combined producer, full Host suite and shipping-documentation CI are PENDING on the combined source.** The prior f191 result does not accept this added callback or producer change. Generated audit/reachability documents and source fingerprints must come from the original preparation route for the combined source. Apple native builds, simulator/device execution and physical Shortcuts/Share/Snippet acceptance are **NOT_RUN by this change's recorded validation**.

## 2026-12-11 — Combined Expo protection: exact 2aa Host/docs and archive acceptance

The original combined-source gate recorded as pending above completed at `2aa25b2182455c22522e241fa133ac0a2bcbf285` (tree `bda71f14320b42c1eaf05993eef01096ab610703`). [Run 48878622324](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48878622324), Ubuntu job `150313930354`, completed successfully at 21:27:51 UTC. This acceptance is scoped to that exact source.

The full original Host suite reported **357 tests: 356 passed, 0 failed and 1 skipped**, with no cancelled or todo tests. All **44 authoring callbacks passed**. The sole skip remained `actual Node job crosses 300 seconds with no hidden deadline`. The original producer `931e72cd` supplied its already staged genuine SDK to the added Expo callback; its one counted test completed both sequential `bundle.js` and `bundle.js.map` collision cases. The original shipping-documentation check passed **14 source examples, 7 JSON examples and four projects**, with zero diagnostics and the existing ten exclusions. All six other workflow jobs were skipped.

The actual provider artifact `16571680888` was independently acquired and checked: 86,463,616 bytes, SHA256 `0d2bbe7b8175e5cbc9f59e90ef0530bd0be1686375868b5dc9a01c9f92dc91a0`. The inner Host ZIP was 82,073,780 bytes, SHA256 `4a37b248e5af31b1399025e1edf8308c4ac8bdad8b4cb8dbbbd1cfbf5fba1ec8`. The bounded data-only inspection checked all 28,872 entries, all 25,759 declared SDK payloads with no extras, the complete 466-row current source vector, 48 Host files, 27 guides and four prepared documents. The vector SHA256 was `afdc6ab8fa6eaecf3838c2c792d16d5094b20149f50080b06d7f556ca6d7b1d0`. The exact current four-document patch and derivation are retained; generated provenance was not inherited from f191.

[Current evidence and immutable object map](evidence/host-docs-2aa25-ci01/README.md) anchors the full CI log/provider, independent CI review, both actual custody results and closures, the original readers and their exact inputs, and the final [integrated archive review](evidence/host-docs-2aa25-ci01/ACTUAL-PEER.json). The data inspection did not rerun tests, a producer or a fingerprint command. Repeated physical observations confirmed all recorded process groups were absent and retained source/archive identities were unchanged.

The binary archive remains in owned volatile tmpfs custody; **encrypted archive transfer is pending**. This record does not accept a later commit's freshly generated fingerprint, a Mac proof import, Apple/native execution, or physical Shortcuts/Share/Snippet and next-action behavior. The earlier entries and their historical scopes remain unchanged.

## 2026-12-11 — Get MiniApp Result: public pre-cancellation

The exact candidate `8ba4b9d88948bf125747272bc80739f0644e6c8f`, based on `2f494cc6b5874c0627d48b88cc461294fe99a2a1`, adds `Task.checkCancellation()` after invocation UUID validation and before default host/store resolution. Invalid UUID precedence, ordinary host resolution and the exact-invocation result reader remain unchanged. The tested production `f40e47bd` and final test `7d35f2a7` are retained exactly, including the nonfatal `var intent` warning.

The original `widget-package` workflow selected only `preCancelledPublicGetPreservesUUIDValidationBeforeHostResolution`. [Baseline run 48893726877](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48893726877) at `7e2ae935` compiled successfully and reported one intended failure from `.notConfigured`. [Candidate run 48893835961](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48893835961) at `8ba4b9d8` reported one selected test passed. Both used the same final test, Xcode 27.2 (`27B52`) / Swift 6.4.2, and each passed nine original JavaScript prerequisites. The ten earlier Get methods were unselected; no full eleven-method / twenty-case execution is inferred.

[Focused evidence and independent acceptance](../miniapp-sdk/evidence/get-result-pre-cancel01/README.md) retain the complete provider/logs, both artifact identities and all six raw members, original source/gate snapshots and the separate in-memory artifact-reader terminal. Acceptance covers the public pre-cancelled call and malformed-ID precedence in the real unconfigured package host. Configured-app operation, real Shortcuts/Share/Snippet next-action behavior, simulator/device UI and physical acceptance remain open. The original workflow and all dependency locks are unchanged.



## 2026-12-12 — public Cancel pre-cancellation boundary

The original public Cancel entry now checks task cancellation after UUID validation and before resolving the default store. The 37-byte production addition preserves the existing request-cancellation helper, background execution policy, invocation identity and all 25 older queue-test methods. The candidate source/test blobs are `45d525c33b6c5c6fbf4ef60ee3016d122d331981` and `e0a25d58fce3be8e11dd915a4998b1e2f7b52116`.

Original workflow `360824688` compared baseline `88e2c51a9f7ece13df38eade48fa900c719556c6` ([run 48902933029](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48902933029), job150398342190) with candidate `969d93057328f15753cac9a5711f87c965962302` ([run 48902935824](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48902935824), job150398351550). Both are direct children of `b197251cf171040b7e308cccb5a678b1409d67eb` and use the same final test. Both compiled; the single selected baseline test failed as intended with `.notConfigured`, and the candidate's single selected test passed. Each original Node prerequisite passed9/fail0/skip0. Two other workflow jobs were skipped in each run. Xcode27.2/27B52, Swift6.4.2; GitHub Actions runner, not Scaleway.

Full native comparison and exact ZIP/member custody are in [the Cancel evidence record](../miniapp-sdk/evidence/cancel-public-pre-cancel01/README.md). Source counts26methods/30expandedcases are not executed totals. No configuredhost, realShortcuts/Share/Snippet/device result is inferred. Integration preserves the exact tested Packages tree; its docs/evidence update is not a new CI run or new acceptance for historical results.

## 2026-12-12 — Run Script Action public pre-cancellation boundary

The existing public `HanlinInvokeScriptActionIntent` now checks task cancellation after its original generation/JSON/identifier validation and command construction, before resolving the default host store. Its foreground policy, queue, continuation and original ten test methods remain unchanged. Candidate production `f5f9e4f05bac7ae9eb0b139966f746b479ae6f3f` and final test `c8ff155cedc08fa73c38d4cb0e74794b98d42e53` received source peer `2775b798` and actual native peer `051e8409`.

The unchanged original workflow compared baseline `fac081098abf01769d25fd789d997feff77c7b08` ([48906503004](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48906503004), job 150410669179) with candidate `f88a0d695a37a41aa3a462d014b333ca36c80c83` ([48906505780](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48906505780), job 150410678763). Both are direct children of `84a6273d42513e5bc43b9ca4d9c8a04bebafc5d1` with the same final test. Both compiled (398.73s/361.98s); the baseline's one selected test reproduced `.notConfigured`, and the candidate's one selected test passed. Each original Node prerequisite passed 9 / failed 0 / skipped 0; two other workflow jobs were skipped. Xcode 27.2/27B52 and Swift 6.4.2 on original GitHub Actions runners, with no Scaleway allocation and no CI rerun.

[Full source and native evidence](../miniapp-sdk/evidence/run-script-public-pre-cancel01/README.md) includes exact ZIP/member custody, complete job/provider records and the retained initial response truncation followed by two complete read-only artifact fetches. Candidate 11 methods / 17 expanded cases are source counts; no full-suite, configured-host, actual foreground/Shortcuts/Share/Snippet/device acceptance is inferred. Exact tested Packages identity is preserved in the integration; no new integration-head execution is claimed.

## 2026-12-12 — Public Await cancellation before host resolution

The original `HanlinAwaitInvocationResultIntent` now checks task cancellation after UUID validation and before resolving its default host store. Its existing wait loop, terminal mappings and `openAppWhenRun = true` policy remain unchanged. The 37-byte addition and 1,414-byte appended public regression preserve every original source/test byte outside those additions.

The unchanged original widget-package workflow compared baseline `17395b015ee0ff89c670e8043b5c27033c8ee216` ([48910202298](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48910202298)) with candidate `d579c985a00e697116b378541da7a8518efea138` ([48910205263](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48910205263)), both direct children of `0269272d`. Both compiled (328.01s/356.90s). The baseline's one selected test reproduced `.notConfigured`; the candidate's same one selected test passed. Both original Node prerequisites passed 9 / failed 0 / skipped 0, with two other jobs skipped per arm. Xcode 27.2/27B52, Swift 6.4.2, original GitHub Actions runners.

[Full source and native evidence](../miniapp-sdk/evidence/await-public-pre-cancel01/README.md) retains source/ownership intake, independent reviews, complete logs/provider records and all six original artifact members. Each exact ZIP was read in one complete call without native replay. Source counts of 12 methods / 21 expanded cases are not full-suite execution. No configured-host, actual foreground, real Shortcuts/Share/Snippet/device or standalone SDK native acceptance is inferred. The integration preserves the tested candidate's complete non-doc source; no new integration-head CI execution is claimed.

Independent actual native peer `897a13ef` accepted the one selected comparison and original Node prerequisites without correction or replay.

## 2026-12-12 — Combined Get, Queue and Widget Host regressions on integrated source

The unchanged original widget-package workflow ran all three suites together at exact integrated commit `0cc5a010e113cbf44a68fcca433768708b8995cf`, after the public Get, Cancel, Run Script Action and Await pre-cancellation fixes were composed. [Run 48913081955](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48913081955), job `150433171867`, completed successfully on attempt 1. The full package compiled in 286.09 seconds on Xcode 27.2/27B52, Swift 6.4.2, arm64 macOS 27.0.0.

Swift Testing reports **49 tests in 3 suites passed**. The complete log joins every one of the 49 source methods to an actual start and PASS. Eight parameterized methods additionally record all 27 argument starts and their explicit case-count PASS lines; with the 41 non-parameterized methods, this establishes **68 expanded cases passed**, without counting those cases as another test run. The Get, Queue and Widget Host suites account for 12/26/11 methods and 21/30/17 expanded cases. The original Node prerequisite independently passed 9, failed 0 and skipped 0. Both other workflow jobs were skipped by the unchanged widget-package scope.

[Complete source qualification, provider records, logs, coverage mapping, original artifact custody and independent review](../miniapp-sdk/evidence/combined-native-three-suite01/README.md) are retained together. The 10,413-byte original artifact has SHA-256 `c40ce936d7efcda1e6a6fac9804b0a6438e0b0459aee006292bf67fe7caab2d2`. After transient context restoration, a second read-only retrieval recovered the same immutable three log members; no native execution was repeated.

This is actual combined macOS package acceptance for the exact integrated source. Real Shortcuts/Share/Snippet interaction, physical iPhone/iPad, current standalone SDK iOS-host builds, signing and distribution remain separate open gates. A later documentation-only successor preserves the entire tested non-doc source; it is not represented as another native run.


## Live Activity native-branch TypeScript discrimination — 2026-12-12

The existing `NativeSurfaceLiveActivityOptions` now excludes `scriptWidgetEntrypointID` and `widgetInstanceID` with optional-never properties. The existing source and packaged facade fixtures retain their prior assertions and cover structural mixed-selector values. The original native selector/object-state behavior remains unchanged; object-state values may still match the ScriptWidget branch.

Actual original producer job `job_2ef49f51ff5f` completed naturally in30.8s. With identical final fixtures, the old production type failed the original source-valid gate (exit1); candidate `--write` and `--check` both passed. The candidate passed19 original Node cases (13 top-level+6 nested), zero failures/cancellations/skips/todo. Compiler fixture gates are separate and are not counted as extra Node tests. No detailed baseline diagnostic vector or downstream baseline acceptance is claimed.

The actual generator produced10 outputs,9 changed. Beyond their original four-source digest banners, only the68-byte optional-never declaration insertion differs; package.json and all JavaScript bodies are unchanged. All12 product-path preimages were read at a224 and the nine outputs were published from actual captured bytes. Independent peer `43eb3357b708e64cdcc70179db1384b100dd76ff` accepts this exact source/actual scope.

Independent physical closure `f55abf1a1f6be8709a2c3b90dfef92a64c3ee8e1` joins58 source/output files,18 logs,19 event lines and10 known PID/PG pairs absent twice at03:50:41.544/.804UTC. Complete89,749-byte RESULT SHA256 `1904291c80b7bef68c67141e2f9b972c5eac4c203dc1fe383dfbc36838c2db59` was recovered exactly; first observer inventory error and later transport truncation remain documented, with no execution replay. Peak sampledRSS644,231,168B was below its separately admitted1.5GiB bound; earlier128MiB qualification remains RESOURCE_FAIL.

[Full source, actual evidence and scope](../miniapp-sdk/evidence/live-activity-native-discriminator01/README.md). No Apple/Expo/full Host/physical Shortcuts acceptance, new integration-head CI, SDK repin, workflow change, main merge, signing or distribution is inferred.


## 2026-12-12 — Bridge locale identifier aliases: selected original package acceptance

Integrated source: exact released `MiniAppContracts.swift` blob `3012590cafa556107fe7ad830e39043b323d14cc` (+178 bytes), corrected real Foundation fixture `e8808ca06e6da94fb8608edc32f38f2e8c5eebf7`, and the existing workflow's `bridge-package` selection `9467c6d1a1d01cb4faa5da5372f3398f8355e803` (+505 bytes). This reuses the original catalog and focused job; no engine, store, catalog or workflow was added.

[Baseline run 48931041235](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931041235), exact head `9ffa1ff7f8378c897d0d243e91a9004ec4121148`, compiled and failed only the four intended en_GB/sr_Latn_RS title/subtitle lookups. [Candidate run 48931043256](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931043256), exact head `454832f1b8bab96d47abae82519f784a397955c2`, compiled and passed both selected Swift methods: three parameterized cases plus the ordinary exact-key precedence case. Both original Node prerequisites: 9 PASS, 0 failures/skips/cancellations/todos. Xcode 27.2/27B52, Swift 6.4.2, Node 24.5.0.

Initial runs 48929206047 and48929208447 remain FAILED with six/two issues. The corrected fixture changes only an invalid Foundation input-spelling assumption; actual catalog assertions remain intact. Full first and corrected logs, provider metadata, all six raw artifact members, independent peer and Root acceptance are [retained together](../miniapp-sdk/evidence/bridge-locale-identifier01/README.md). Root independently reconstructed both production additions and all six workflow groups, and verified all raw artifact identities/whole-console joins.

Scope: selected locale suite only. Exact Bridge package source is carried into the integration by tree identity; no new CI execution on the integration commit is asserted. Full Bridge/app Host/Share/Snippet/Shortcuts/physical-device/signing/distribution gates remain separate. Core capability-set QA and execution are outside this commit.


## 2026-12-12 — Original MiniApp capability-set registration: selected package acceptance

The released68929 donor was composed with current responseValidatorFactory/cancellation/redacted-audit and Host schema/expectedAction boundaries. Two singleton APIs retain full replacement semantics; new Set registration stores capabilities/factory/handler atomically. The Host registers action∩app capabilities once. Source peerd989ac37 and Root verified the exact four-file/6-group135+/18− composition.

[Original run48931640615](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931640615), exact candidate154cecc8d5dfde79f8f9972e39a7f104576fa889, workflow360824688/widget-package, attempt1, SUCCESS. Swift11methods/22expandedcases (18actual argument starts+4ordinary) including all19old response cases and both new capability/factory cases. The donor's7internal outcomes are one framework test. Original Node9PASS/0FAIL/0SKIP/0CANCEL/0TODO. Xcode27.2/27B52,Swift6.4.2,Node24.5.0; build335.10s.70warning lines remain in full rawlog0405b0fb; no compiler-error or warning-free invention.

Artifact16598690807:10,431B/84d31d5b8b0423cc650e5f0ac723ca30f4567604a3875dd3ae4f33293875ff43;3members61,134B all read/CRC/hash checked and durably published. Package/toolchain whole-console joins exact. Node whole-span join removes exactly one recorded interleaved swift-driver stderr line. [Complete source, execution, custody and limits](../miniapp-sdk/evidence/core-capability-set01/README.md).

The whole HanlinPlatform tree is tested2bb177799107e615677e22f62e139b2a528174c0; the separate Bridge update cannot change this package's local dependencies. Existing widget-package route remains equivalent but the actual run is bound to old workflowd977, not claimed rerun on integrated9467. The app Host file is source-reviewed only. Installed manifest plural parsing and the real two-capability+schema Host fixture remain pending; real Shortcuts/Share/Snippet/devices/standaloneSDK/signing/distribution are NOT_RUN here. No absent-API baseline or unselected suite was invented.


## Original collision-index custody — actual export preserved (2026-12-12)

Evidence: [original exporter custody](../miniapp-sdk/evidence/expo-collision-index-custody01/README.md). Job `job_b730b82a9b8b` exited 0 in 5.91 s: one POST, one full GET, all 1,898,858 stdin bytes delivered, sampled inclusive peak 82,059,264 B under 128 MiB. The exact gzip `dba1e103deb75459e97ab166c2705c09339050d3` contains all 28,872 file and 4,399 directory rows; decompressed SHA-256 `ab13e39e8f5832c25f5f95d1c858636b5a8cb0e8876837fd20d2dbe3493f2668` equals the original terminal digest. This fills durable row custody; the earlier truncated stdout remains truncated and historical failed attempts remain failures.

Root acceptance `ec636dbb475e4cda2158dafb4333bc22b04058df` checks the complete provider/stdout/source-input identities and known-process closure twice. Source indexes/payloads/recovery ZIPs remain intact. No repeated payload comparison, resource retirement, native/physical acceptance, SDK repin, lock edit or deployment is claimed. Any later retirement requires fresh separate admission and the original automatic sibling backup. This commit changes evidence only; the accepted Core and Bridge source cohorts remain identical.


## Installed action capability declarations and current generated docs (2026-12-12)

The original HanlinScriptStore manifest adapter and original Node audit now accept plural action `capabilities` with presence-based precedence over the legacy singular `capability`. Order, duplicates and empty arrays are preserved; explicit invalid/null plural values fail the indexed manifest/schema validation instead of falling back. An absent plural field retains the entire legacy route. No new registry, action engine or app-level permission grant is introduced. The installed Expo fixture uses two capabilities plus input/output schemas; its original Host acceptance method is authored and source-reviewed but remains **NOT_RUN**.

The six source paths were frozen at `b9b916126d4104a8d0b41cbeacede7c298dffa5c`. The final intake also contains the independently accepted Bridge change below. All nine modified source/workflow paths versus `bc1b05757edf45c215a20bb420c8320130ea1ad7` are pinned in source preflight `09ba10ac5b6424a757561805baedca27e64281cd`; final integration does not relabel earlier executions as runs of its new head.

| Actual gate | Baseline | Candidate | Scope |
| --- | --- | --- | --- |
| Original Swift ScriptStore suite | 24 methods / 50 expanded cases pass; 6 methods / 29 cases fail, 64 issues | 30 methods / 79 expanded cases pass, 0 issues | Runs 48936924873 / 48936926854; original 22 methods/34 cases plus 8 methods/45 cases |
| Original manifest audit | 0 pass / 3 fail | 3 pass / 0 fail | Existing Node test command and exact 25-file source input |
| Original Host-only CI | Not a new baseline run | 356 pass / 0 fail / 1 original skip, 357 total | Run 48938887904, job 150518786526; other six jobs skipped |
| Installed native Expo Host fixture | NOT_RUN | NOT_RUN | Source acceptance does not execute the app |

Both Swift arms also passed the original Node9 suite. The complete Swift logs retain 27/28 unique ANSI-normalized repository warning headers; the old plain-text count of 8 was incomplete. The Host run retains 75 npm warning lines. No warning-free or full-app acceptance is claimed.

The actual Host artifact `16601438528` is 86,532,037 bytes, SHA-256 `d331ec9c9a050e080aca35eb5f9d59ba0e0e171e9c428e622edcedfb893671f4`. All 17 members were CRC/hash checked; 14 metadata members totaling 178,964 bytes were retained. The accepted corrected collector exited 0 in 7.09 seconds, and its recorded PIDs/process groups were absent in two closure samples. The prior pre-GET tmpfs refusal remains a separate failed attempt. Root metadata acceptance is `2d4216ab7b18dc3e9fa6952b246949deef18f2e4`; full raw custody and limits are in [the capability evidence](../miniapp-sdk/evidence/installed-action-capabilities01/README.md).

Four generated documents were recovered from that actual run's 95-hunk patch, with exact positions, context, counts and whole-file inverse checks; independent peer `7dde275acebc9e55dc740692d4e3af91d319e731` is clear. Their original producer remains `b9b916126d4104a8d0b41cbeacede7c298dffa5c`. The 104 documented source inputs are unchanged by the later Bridge files and workflow filter; no producer rerun or fabricated integration-head timestamp was used. The reachability matrix still has 100 source-derived cells and **zero executed end-to-end cases**.

## Bridge insert rejects a changed selection anchor (2026-12-12)

The original `MiniAppTextEditing` insert route now performs the same byte-exact UTF-8 selection-anchor check already used by replaceSelection, after its existing range check. The production delta is 125 bytes. One new test method was appended; all four existing methods retain their exact source bytes. The existing bridge-package workflow only adds this exact test-filter value to its original condition.

| Original CI arm | Head | Swift result | Original Node result |
| --- | --- | --- | --- |
| Baseline, run 48944394059 / job 150536687554 | `8b3a6365928a7d2e994ac733dc68926730e3e854` | 4 pass, 1 failed method with exactly 2 issues | 9 pass, 0 fail/skip/cancel/todo |
| Candidate, run 48944395958 / job 150536690980 | `443de38c8e0e52702013ea32b373ea68d5e55ff5` | 5 pass, 0 issues | 9 pass, 0 fail/skip/cancel/todo |

Both builds completed before test execution (39.09 s / 55.74 s). Baseline failures are the two new throws expectations for changed Hebrew/canonical Unicode selection bytes, not compile failures. The two QA trees differ only in the 125-byte production guard. All other original jobs and both cache steps were skipped. There were exactly two dispatches and no retries or reruns.

Root acceptance `388b4d16f4fd04402a7ce1f706e5445bad4913cd` joins full consoles, provider metadata, original reader and all six raw artifact members (8,496 bytes). Five members are exact contiguous console spans after timestamps; the baseline Node log is the documented ordered projection that removes only one interleaved swift-driver line. No PID/process-group closure is asserted because this original reader did not record them. [Full Bridge evidence](../miniapp-sdk/evidence/bridge-insert-anchor01/README.md).

This intake changes no SDK version or dependency lock and performs no Main merge, signing or distribution. Installed native Host, physical devices, real Shortcuts/Share/Snippet interaction and returning data to the next Shortcut action remain their separate pending acceptance gates.


## TaskWorkspace mounted UI prerequisite failure — 2026-12-12

Actual original run48948741841/job150550670334/attempt1 used exact integration3657b16492ab3309b52c689d56a984369c449c11. Project generation succeeded, then package resolution exited74 because the pinned private task-visualization-kit c26ea9b07345e0950d2849830bb6e8883016d626 could not authenticate its HTTPS clone. Compilation and XCTest were not reached; the six selected original methods remain NOT_RUN. All28 unrelated jobs were actually skipped.

Actual tools: Xcode27.2/27B52, Swift6.4.2, XcodeGen2.48.0. This generated UI project has no iTorahShortcutsKit dependency. Original performance phase measurements were preflight24s, preparation2s, resolution63s and diagnostics6s; estimated savings are not measurements or test acceptance.

One bounded artifact read naturally returned0 in0.79s. All23 members were read/CRC/hash checked;18 complete path bodies totaling10,826B are retained and five larger environment/proof bodies are hash-only. The156,556B ZIP has SHA256 2a7542973b66c50ec8d3833d48f152113b815cc0b38bab5b51aa0a6afd3463ea. No ZIP publication, full prepared inventory custody or independent process/simulator closure is claimed.

Root957381ceecb7e6dc3680a3c222f574f025c00f0b independently read all25 unique evidence objects/164,455B and joined the actual provider, logs, source, artifact and all retained bodies. See docs/miniapp-sdk/evidence/taskworkspace-ui-20261212. Final source-integration peer e0b8025b84837eb9f74fe56dbd4f4c759ea76350 is also anchored under installed-action-capabilities01.

The next prerequisite is the existing owner's authorized read route for TaskVisualizationKit. No unchanged redispatch, source workaround, credential/secret creation, new Main merge or release occurred. Product/workflow/lock trees remain exact3657; no execution on this evidence-only descendant is inferred.
