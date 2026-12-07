# Optional TaskWorkspace A2UI adapter — native contract acceptance

## Outcome and exact scope

**PASS: 27 of 27 authored native contract cases, 14 Swift Testing methods, no failures or skips.** The final run executed on macOS 27.0 with Xcode 27.0 / Swift 6.4 using the installed Apple xctest command and the actual linked original test bundle. The suite took 0.382 seconds; this is a test duration, not a performance benchmark.

The product files are unchanged from [d7f239d81244a6fc7137066d48f479dbd9f166fd](https://github.com/davidpovarsky/hanlin-ai/commit/d7f239d81244a6fc7137066d48f479dbd9f166fd). The final test source is [592f2d32724d085b2a24e377f923e9a389f45d8d](https://github.com/davidpovarsky/hanlin-ai/commit/592f2d32724d085b2a24e377f923e9a389f45d8d). Source, eight resolved dependency pins and all 199 test-bundle entries were checked before and after execution.

This gate covers the original A2UI processor, capability/schema serializer, validator, Node/data model, native component lookup and original TaskVisualizationKit interfaces. It exercises real async host-handler acknowledgment, failure and cancellation boundaries. The test host is explicit: it does not claim actual application database persistence.

**Not qualified by this result:** a mounted consumer in Hanlin, interactive rendered workspace UI, iOS device or simulator acceptance, full app integration, Share Extension, Snippet, physical-device behavior, accessibility, localization, or release distribution. The existing standalone Kit UI proof remains a separate result.

## Product architecture

The optional HanlinTaskVisualizationUI module contributes one component through the existing HanlinA2UICatalogExtension. The original schema and ComponentImplementation travel together through the existing configuration. The default catalog, default profiles and Studio remain unchanged.

The model supplies an exact host-issued workspaceID and an original presentation @path binding. A required host resolver supplies the original TaskWorkspaceSnapshot, optional existing display-state Binding, graph exclusion rectangle and original async TaskWorkspaceAction handler. There is no task DTO copy, store, task parser, renderer, event runtime or permission broker added here.

The source checks the original Node identity, workspace, binding path, PresentationMessageIdentity, live host authorization and mount lease. Domain actions additionally check the displayed snapshot. Each mounted/enabled interval receives a new local lease, so callbacks retained across disappearance/remount or disable/enable cannot become valid again. Both mode and original display-state binding writes use those checks. A normal snapshot refresh preserves the binding and view identity.

An action waits for the host's actual async handler. A void A2UI event dispatch is not a commit acknowledgment. After that handler successfully acknowledges a commit, subsequent view retirement or caller cancellation does not rewrite the completed outcome as failure. The host remains responsible for canonical authorization, persistence and cooperative cancellation of its own in-flight operation.

See [the API contract](../../Docs/SDK/TaskWorkspaceA2UIAdapter.md).

## Source and graph ownership

| Source | SHA-256 |
| --- | --- |
| HanlinTaskWorkspaceSource.swift | 96ed8de1656231e11f7c55f614a756b938d11c0f7f953f2de52d4cd5fd777e01 |
| HanlinTaskWorkspaceCatalog.swift | e37bee2bc4851c2e2ed5ad0ff3f3b38e01eeb1cb1606b33d3c94c8ca4e543cb8 |
| HanlinA2UITaskWorkspaceView.swift | bc0cb5272a5185ac8cebbf505940b23d706f22557b5cff2ad5b801eefa9d957c |
| Final HanlinTaskWorkspaceCatalogTests.swift | bdf30bd308cc339980d96325fb42b160ecd759db88c10e43a88437c623c19bd0 |

The product began at a0db859a6c2c1200b2bf615761f73ffdba9d68f9. Root's review identified two issues before native execution: a Boolean mount could revive old callbacks on remount, and the display-state binding bypassed the authority fence. Successor d7f239 fixes these with the identity-captured lease and guarded original binding. Root reviewed the complete successor and found no remaining source blocker.

Root owns the optional package product, target, test target and exact Kit pin. The independently published graph proof is [047aef7e6b2679ecf9ad089f4469479653b5481e](https://github.com/davidpovarsky/hanlin-ai/commit/047aef7e6b2679ecf9ad089f4469479653b5481e). Its original 129 targets, 58 products and 27 dependencies are preserved; only the optional target/test/product and TaskVisualizationKit dependency are added. Root manifest input SHA-256 is ca35031cbb4e956f2580637bd049d1d7ebb0db914d6b4cf87008c43e836565f4; generated root manifest SHA-256 is a55008422c61b51ab107bfb36ae8a2709e52f326112679077c7aa368d1c18ffb. That structural graph proof is distinct from this native contract gate.

Root also independently read the final raw runtime log and all 27 case identities. This review does not expand the acceptance scope.

## Actual native source closure

The private harness uses the original docs/a2ui/prepare_exact_pin_proof.py preparation mechanism, extended to project the actual later target dependencies and resources. The original preparation source has SHA-256 9ca1d52d75d51db676af512e5f49e71735ba8c1c85979a687b4b4cc2a4bd3606.

The closure contains 165 Swift files and 385 original resource files, 27,930,806 bytes before the separate exact Kit source. It includes full original HanlinPlatformContracts, HanlinLocalization, HanlinPresentationKit, HanlinRichUI, HanlinChatUI, HanlinA2UI, the three new product files and the authored test file. It does not replace dependencies with stubs.

The macOS-only projection uses the same actual source modules, maps the original Contracts product to its local original module, and omits only the original iOS/macCatalyst-conditional Markdown edge. It verifies and uses the exact original Kit source locally. No iOS object is substituted for a macOS build.

Private harness manifest SHA-256: 8f0d2c8e31c583fe27c2ffd42b2407ee28ce455e227d93321792c0820f0daf84.

Actual resolver-produced lock SHA-256: 4270414d04c34e26708ab52164f8b7a547816f9309f4a2e3956a9223534d7000. No Package.resolved was manufactured.

| Dependency | Exact revision |
| --- | --- |
| A2UI | 3ed9601862ecc78027e20ac80ad8b1b98a5d9079 |
| swift-json-schema 0.13.2 | c0a9375ea9cd3fd47d875c98ed7f027ea61c03cb |
| swift-collections 1.3.0 | 7b847a3b7008b2dc2f47ca3110d8c782fb2e5c7e |
| swift-syntax 603.0.2 | 79e4b74a295b6eb74a8b585e3a39d29e70c1dbd1 |
| SwiftSoup | bba848db50462894e7fc0891d018dfecad4ef11e |
| SwiftFlow | b8d018fbe8a7e154bbdc4aaab0dbacfae97ec280 |
| AdvancedKanban | 17c093670ca6198c9b86ed22cf9c7b0d5f527df9 |
| ForceGraph | 55354c76d179a3ebbe58199544442d5f5f10765c |
| TaskVisualizationKit, verified local source | 6492b3bc8c72f1cd8d83f1443df73f0d98b839a0 |

The full original app lock is retained only as comparison evidence, SHA-256 eaec08bc11dca7bc1c8b89cf0e7c783b0afab60137c1e7c6c586cd9af828f992. The focused harness explicitly constrains the canonical Collections and Syntax versions after the real resolver initially selected newer versions. The real resolver then produced the exact lock above.

## Named cases

[CASE_REVIEW.json](CASE_REVIEW.json) reconciles every method and parameter against the raw [RUNTIME.log](RUNTIME.log). Swift Testing's summary counts 14 methods; the parameterized methods expand to 27 cases.

| Method | Cases | Result |
| --- | ---: | --- |
| originalSchemaAndNativeBuilderRequireExplicitInstallation | 1 | PASS |
| originalValidatorRejectsUndeclaredShapes — missingMode, literalMode, taskRecords, callback, numericID, longID | 6 | PASS |
| originalModeBindingUpdatesBothWaysWithoutDomainOrRendererEvents | 1 | PASS |
| invalidResolvedValuesAndUnknownWorkspacesCannotDispatch | 1 | PASS |
| retainedActionCannotAdoptAnotherSourceOrLeaf — workspace, bindingPath, owner, snapshot, unmounted, disabled | 6 | PASS |
| retainedBindingCannotWriteAfterPathOrWorkspaceReplacement | 1 | PASS |
| originalRetirementPreventsFutureWorkAndKeepsIdenticalIDsIsolated — sealed, closed, hostRevoked | 3 | PASS |
| originalDisplayStateBindingTracksHostChangesAndSnapshotRefresh | 1 | PASS |
| retiredMountLeaseCannotReviveModeDisplayOrActionCallbacks — remount, reenable | 2 | PASS |
| nativeActionWaitsForTheOriginalHostCommitAcknowledgment | 1 | PASS |
| actualHostFailureIsPropagatedWithoutReportingACommit | 1 | PASS |
| cancellationPropagatesToTheWaitingHostAndPreventsFutureWork | 1 | PASS |
| acknowledgedCommitSurvivesLaterRetirementAndCallerCancellation | 1 | PASS |
| alreadyCancelledCallerNeverEntersTheOriginalHandler | 1 | PASS |

The runtime/wire catalog case requires the original native catalog's function set to be exactly @index, while the wire representation has no functions member and has the exact rejecting anyFunction union {not:{}}. It also checks explicit installation, native implementation lookup/render construction, and absence of domain or renderer events.

## Build, execution and artifact identity

Final build-for-testing: 7 December 2026, 19:05:36–19:05:47 UTC; exit 0, 10.57 seconds. Final direct runtime: 19:07:36–19:07:38 UTC; exit 0, 1.444 seconds; authored suite 0.382 seconds.

Toolchain: Xcode 27.0 build 27A266a, Swift 6.4 (swiftlang-6.4.0.34.1), macOS SDK 27.0, host macOS 27.0 build 26A428, native arm64 bundle. The Testing runtime separately reports its own target-platform string in the unmodified log; that string is not the product deployment target.

The actual command is retained in BUILD_RESULT.json and the compact proof. It uses the original generated scheme HanlinTaskWorkspaceProof, jobs 2, exact resolved packages, no automatic resolution, and the selected original test suite. Final build-for-testing was bounded to 60 seconds. Direct execution was independently bounded to 60 seconds. The namespace remained below the admitted 4 GB limit with at least 4 GB reserved for the OS and peers. No unrelated process or simulator was used.

The documented direct runtime command was:

    DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
    DYLD_FRAMEWORK_PATH=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/Library/Frameworks
    DYLD_LIBRARY_PATH=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/usr/lib
    xcrun xctest /Users/m1/builds/hanlin-taskworkspace-a2ui-3be487f3/DerivedData/Build/Products/Debug/HanlinTaskVisualizationUITests.xctest

Those variables apply to the test child only. No replacement runner, synthesized main, service restart, launchctl mutation, global trust setting or permission change was used. The initial legacy XCTest line reports zero XCTest-style methods; the subsequent original Swift Testing engine executes and reports all authored cases. A zero-test summary was never accepted as a pass.

| Evidence | SHA-256 |
| --- | --- |
| Final linked test binary | 737ac5d796a0e03913cbf2b9f5967ce30d7d499066185b8a7afd965dabc30ecd |
| Full 199-entry artifact manifest | 2090ac0730920273de11d8468f29364ad7b372c5a95657d78f4e2df48a680678 |
| Final raw runtime log | 9bbeb5262bea5df027bd1d3fa6fc32e2840f90cb97ee18a155f98b9057907861 |
| Final named-case review | cd2ad3cfd4d5d815bb041fce9f2b63c5e3a4583a6bf7827c0b61848771b0582f |
| Final build result | 161223f08515eea6d7792fecb2aa512d626d7da9323956c185df4a188614432f |
| Compact proof ZIP, 448,431 bytes / 115 original files | ea9fa65d4ac4df62598c67388941b8d03fcb4005be40422185c4d479f505e180 |

The exact A2UI build plugin and generator were reviewed before using the existing original CI invocation flag -skipPackagePluginValidation. They read 11 local schema/catalog JSON files and generate Swift under pluginWorkDirectory. Plugin SHA-256 is 91601e8696f428eb2a088a8dc897ce7c30a2c843377b4822b2bd0b5b491e5a6a; generator SHA-256 is 0d39e7e6ebdf922847bb82679250dc2ac67132d0515002055e3a0563b1bea972. The plugin sandbox and macro validation remained enabled. The exact review/admission receipt is preserved.

## Failures retained, with their actual limits

| Attempt | Actual outcome and correction |
| --- | --- |
| resolver01 | Original whole-app lock caused unrelated dependency fetches. The 4 GB guard stopped only the owned group at 51.7 seconds. Zero product test execution. Failure/log and original lock retained. Only verified closed unrelated bare caches were cleaned after inventory. |
| resolver02 | The real resolver produced a focused lock, but an assumed scheme did not exist and Collections/Syntax drifted from canonical versions. No compilation was accepted. The original -list result identified HanlinTaskWorkspaceProof, and exact canonical constraints were added only to the private harness before original resolution. |
| attempt03/execution01 | Xcode rejected the unenabled original A2UI build plugin before product compilation or tests. Zero tests. Review and the existing per-invocation CI route addressed this without global changes. |
| attempt03/execution02 | Compiler rejected the nested private @Observable test Host. Test-only 6a610abe makes it fileprivate for the generated same-file extension. Zero authored cases. |
| attempt04/execution01 | Five Swift Testing #require expansions lost the Sendable context of inline binding closures. Test-only 33789939 evaluates each existing call once before #require. Assertions and arguments remain intact. Zero authored cases. |
| attempt05/xcodebuild | The bundle linked, but the OS testmanagerd.control service was unavailable. The xcresult contains one synthetic system failure and zero authored cases. This OS helper gate remains blocked. |
| attempt05/direct xctest | All 27 authored cases ran: 26 passed, one failed because the test incorrectly expected runtime @index to be serialized. Exact original Catalog.swift and MessageProcessor.swift show the runtime/wire distinction. Test-only 592f2d32 asserts both boundaries and the exact rejecting function schema. The original failure, source and 82.94 MB failed bundle are preserved. |
| attempt06 | Changed tests built successfully; the documented direct xctest run passed all 27 cases on the unchanged source-bound bundle. |

The original v1 serializer proof is A2UI revision 3ed9601862ecc78027e20ac80ad8b1b98a5d9079: Catalog.swift SHA-256 4d24f6ad6748cb24789ec913a35f590ff39a3bc21566b6d248d193ce8872ac50 inserts the runtime system function; MessageProcessor.swift SHA-256 457bed304dab46b1671b0f38fee73389e6b5004392592304de24d0d0ff88f5a4 excludes reserved @ functions from wire catalogs and emits the rejecting empty function union. No production serializer was modified to fit the test.

The raw runtime also contains AddressBook sandbox-extension denial messages and NSCocoaErrorDomain 134020 model-configuration output. They are retained verbatim. The authored cases pass; this is not a diagnostics-free OS/application claim, and no system store was repaired or modified by the validation controller.

## Evidence custody and next gate

The compact proof [native-proof.zip](native-proof.zip), [manifest](COMPACT_MANIFEST.json), final and failed case reviews, raw logs, source manifest, actual lock and artifact manifest are committed alongside this report. The compact ZIP was read back locally and every contained file hash checked. It excludes large native bundles and raw xcresult directories; those remain in the original closed native workspace.

Full original evidence root:

    /Users/m1/builds/hanlin-taskworkspace-a2ui-3be487f3

Encrypted archive custody is now verified. One ordinary immutable helper upload completed at 19:47:56 UTC on 2026-12-07. A fresh download, metadata-preserving extraction and comparison completed at 19:52:03 UTC. All 1,420 recorded entries match their original file bytes/SHA-256, types, modes, modification times, flags, symlink targets, extended attributes and ACLs. The restored content manifest matches exactly; the original archive is unchanged.

The encrypted object is `dev_archive_crypt:evidence/HanlinTaskVisualizationUI/20261207-592f2d32-3be487f3/taskworkspace-a2ui-native-592f2d32.tar.gz`: 65,919,280 bytes, SHA-256 `ef77b4c04d613f5cb9d6ccf17e442a958a42b6bc0a876105dcf6fb3da6c3acc1`. It contains the closed source/evidence snapshot55898, original final and failed bundles, raw xcresults, controllers and receipts. [ARCHIVE_STATUS.json](ARCHIVE_STATUS.json), [custody manifest](ARCHIVE_CUSTODY_MANIFEST.json) and [raw custody proof](archive-custody.zip) record the exact commands and outcomes.

The earlier status-only 25-second timeout and pack01 failure (the installed Python lacked os.listxattr) remain preserved. Pack02 used the installed xattr tool and BSD tar's documented pax/Mac metadata/ACL/xattr flags. There was one upload and one get, no transfer retry, account/config change or local artifact deletion. The namespace used 3,930,759,168 bytes after restore, below the 4 GB cap. This custody result does not broaden the authored 27-case acceptance to a mounted consumer or full application.

The next gate is an explicitly installed, mounted original A2UI consumer with the real TaskWorkspace view and host-owned action boundary. It must verify all five modes, bidirectional binding, snapshot refresh, retained callbacks and asynchronous acknowledgment in the original UI host. That gate requires source ownership, an available original OS test host and a separate budget; it has not run.
