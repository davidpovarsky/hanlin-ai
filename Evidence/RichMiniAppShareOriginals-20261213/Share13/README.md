# Remaining original rich Share fixtures and invocation prerequisites

Status: SOURCE ONLY. Compilation, tests, configured AppIntents, mounted Share UI, Apple Shortcuts and physical-device acceptance are NOT_RUN for this proposal.

This packet finishes the remaining original fixture closure identified in 89d0a8bf5a2f5c5ca97a8f92efd27cdff6c6597b and source peer feb677fa47e9aeb394a5d4fd76223738c579051a. It adds eight absent Platform test files, composes three existing test files, restores the original legacy wait helper, and adds the original exact-ID cancellation intent. It does not recreate a test framework, loader, store, renderer, action catalog or execution engine.

## Exact source boundary

Repository: davidpovarsky/hanlin-ai.

Pinned receiver: e46f792c95dd76c03a966c54d1fa1b260ccc0b1f, tree 7a2dffaefc515be1a75c62b66ddc1f271cdc754c, sole parent 59f98710355a5c1cb395f5f1c7cdb0c2be6e97bd. This is the explicitly assigned receiving snapshot; it is not a claim about a later live branch.

Original donor: 48f747530cf03290b1a72fce9a4b0ecbbb940050, tree d5fef7333fbcc36da577350da37462635247cd85.

There are 13 paths: 9 additions, 4 modifications, no deletions, all mode 100644. Final source totals 266,392 bytes. Twelve postimages are exact existing donor blobs. Only HanlinScriptMiniAppRegistrationTests.swift is a targeted composition: it imports the first three donor diff groups and excludes the unrelated 191-line plural-capabilities addition.

| Path | Action | Receiver blob | Proposed blob | Bytes |
| --- | --- | --- | --- | --- |
| Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinCancelInvocationIntent.swift | add | ABSENT | 45d525c33b6c5c6fbf4ef60ee3016d122d331981 | 2040 |
| Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinInvocationSnippet.swift | modify | 3d72f3c82250aabc2084a5d3d431157721a39c22 | 7d52f9b129327304369a2ecc20f31664e7602b68 | 8988 |
| Packages/HanlinPlatform/Tests/HanlinScriptContractsTests/HanlinOpenUIPresentationMetadataTests.swift | add | ABSENT | 4435df1e691856a04a228eb26098a90e324221c6 | 3231 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinGetInvocationResultTests.swift | add | ABSENT | 9e95aaa5cd6034b0b6f561acbdca29da2fe5d576 | 21127 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinInvocationOutcomeTests.swift | modify | 23d3a7a6cee90ec04f43ebbb57aa159c3ab6c77b | 814ec0f05cfe59eb46a1dd9dc35be7b8bf77f5a1 | 14103 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinInvocationQueueTests.swift | modify | 477b432835a9dba0c0b9aa4220604845d61efba2 | e0a25d58fce3be8e11dd915a4998b1e2f7b52116 | 36601 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinNativeSnippetConfirmationTests.swift | add | ABSENT | 9a710f36a59a0e5d76384b2794ddf37c2a5f1362 | 30563 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinPreparedRequestStorageBudgetTests.swift | add | ABSENT | 168d347807031ef2df24bf7e008c16828c7052eb | 28317 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinRichPresentationStateTests.swift | add | ABSENT | 5b522638197a53faaced93454439cdfd89db3db5 | 20287 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppIngressTests.swift | add | ABSENT | c12916ebb40c9d93dd5a2784f3166afb874498a2 | 22941 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestFileTests.swift | add | ABSENT | fd8d41edd1b6ef67090182ec9715ef8d51e9e6ff | 13616 |
| Packages/HanlinPlatform/Tests/HanlinScriptExtensionsTests/HanlinSharedMiniAppRequestTests.swift | add | ABSENT | 1ba92afcb61a54582e4e8da3596f3abd1c137a7a | 17370 |
| Packages/HanlinPlatform/Tests/HanlinScriptStoreTests/HanlinScriptMiniAppRegistrationTests.swift | modify | 0c78fb55f9afdc694d773cbbecbb2c80e62c11fc | 8dd3b61094dfe4af51daa6c737330105a30c2291 | 47208 |

## What the two production prerequisites do

The original HanlinInvocationSnippet.swift successor validates the UUID before checking task cancellation and before resolving the default host store. It extracts the existing polling body into HanlinAwaitInvocationResultIntent.waitForResult(_:from:), so the original fixture can pass an isolated store. A recorded cancelled receipt throws CancellationError. The successful text/data/JSON result conversions, recorded deadline, 100 ms polling sleep and original snippet result remain intact. It does not start or replay an invocation and does not cancel a different owner.

The original HanlinCancelInvocationIntent parses one exact UUID and checks task cancellation before resolving the host store. Its original static helper delegates to the existing requestCancellation operation and returns the recorded status. That status is a snapshot; it does not promise that running work has stopped or drained. Missing command maps to the existing exact-result missing error. The original background execution declaration, conditional OS-27 execution targets, and HanlinAppIntents localization keys remain unchanged. Source's separately frozen projector/catalog packet owns resource projection; this packet does not duplicate it.

## Test preservation and meaningful oracles

All 39 existing test methods in the three modified files remain byte-for-byte identical and in their original relative order: 2 Outcome, 19 Queue and 18 Registration methods. Outcome adds one original parameterized method covering the actual handler outcome after cancellation. Queue adds seven original methods for exact cancellation, pre-cancelled admission and public validation ordering. Registration adds only four original schema methods. Its optional actions helper argument defaults to nil, preserving the existing actionIDs map used by current tests. The unrelated donor capability feature and its eight tests are excluded.

The eleven resulting test files contain 156 declared methods, including 117 newly supplied declarations. These are source counts, not expanded Swift Testing case counts and not execution results. Parameter arguments, assertions, fixture cleanup, signal actors, time limits and timeout values are not weakened.

The eight absent files retain the original request/inbox/provider interaction, exact invocation and result IDs, current installed identity and generation, immutable artifact checks, prepared-storage accounting, output-schema confirmation, stale-state and cancellation fences, and exact JSON metadata oracles. No historical 28-case ingress result or other native result is transferred to this receiving composition.

## Original fixture and host requirements

The current Packages/HanlinPlatform/Package.swift is unchanged at 2a948c9bea501e20cce094a6d906f3baffc2f9bd. The eleven files join the existing HanlinScriptExtensionsTests, HanlinScriptContractsTests and HanlinScriptStoreTests targets. Their existing product/module graph, Apple SDK dependencies and resources still require coherent integration and actual compilation.

HanlinSharedMiniAppRequestTests.Fixture is the original common fixture used by the request-file, ingress and storage-budget tests. It creates a fresh UUID temporary root, passes an explicit root to the original store, publishes the original fixture descriptor, and retains its cleanup. The other store-backed fixtures likewise retain their original isolated temporary roots. There is no production AppGroup or user-store test injection.

The public Get, legacy Wait and Cancel fixture methods intentionally require an unconfigured package test host. They first verify the absence of the original host-configuration Info key and a genuine notConfigured result for an ordinary valid-ID call. They then self-cancel before the public perform await to test cancellation/UUID ordering. These tests must not be repurposed as a configured application fixture. They do not establish public perform success in an app, Shortcuts discovery or an Apple Share flow.

The prepared-storage suite imports Darwin and changes an owned fixture directory to 0500 to require a real permission-denied write while preserving reservation accounting. Its oracle requires an ordinary non-root Apple process. The original permission restoration and cleanup remain intact; no privileged execution or test relaxation is proposed.

The original AppExtensions Share, mounted UIKit/WebKit, schema-adapter and RichDocumentCommit fixtures remain in their separate frozen packets. Their platform and host requirements are not satisfied by these Platform source files.

## Mechanical proof and preservation

MAP.json: 96aebdc9d9e98437d928c72a13228b7f28f55ea1.
INVERSE.json: 2840cf072cfbe868577da4a0b3282a69b9387eeb.
PATCH.diff: dc17e385f9934a636370c6dc2a0d79b1194f443f.
DEPENDENCIES.json: 3c6f6abd49051f5ce23254fa36b3cc6fb66df1e8.

The full forward and reverse byte proof contains 21 groups. The strict patch has 16 hunks, +3,296/-3 lines, and replays in both directions. The three removed lines are the legacy wait result-wrapper return and the two registration helper lines replaced by their original donor successors; no existing test assertion or method is deleted.

All thirteen path/mode joins use complete receiving and donor directory objects, with nine scoped tree hashes reconstructed for each role. Nine new leaves were proved absent. Applying only these thirteen paths in memory gives tree 5cfc0911f0be601ced7998fa5d688849b818ec40. Its 173 unchanged frontier entries retain all unrelated inherited leaves and subtrees. Removing the nine additions and restoring the four preimages reproduces every one of the nine receiving tree hashes and root 7a2dffaefc515be1a75c62b66ddc1f271cdc754c.

That tree is computed only. It has not been created, committed or referenced, and does not include the separate 51-path rich Share composition. It is not a standalone compiling product.

## Ownership and remaining gates

Root assigned this exact source-only scope; P and Source reported no active, pending, unpublished or equivalent writer in these paths. Root retains integration/publication and any execution authority. This author has not independently peer-reviewed its own proposal.

The frozen 28-path source packet, P's five UI/form/lifecycle files, graph inputs, two resource files, P's sixth test composition, original codec pair, b41 companions, five absent Share/Schema fixtures, sealed PR68 seven paths, Picker/Core M8 and Main publisher are unchanged by this packet. Source's fe6c69f9e72c2bdf71f3767eba4c50d082427822 projector/catalog handoff is external and source-only; its catalog 9de4adaf7d5559f797c45a19eb2451c3cf2f5597 follows 93790f77fec58b55dc38edd2f2cd3624004f95c1. Those pointers are sibling-attributed and are not a new independent review here.

The remaining gates are independent source review, Root/Main coherent composition, original graph/resource generation, actual compile and full original fixture discovery in a correctly qualified unconfigured Apple package host, and the separate configured-host/native Share/Shortcuts/physical requirements. No host, syntax check, compiler, test, generator, CI dispatch, tree/commit/ref mutation or app/device action occurred in this lane.

The source packet reuses the exact original method bodies and existing runtime. It makes no native acceptance, compiler compatibility, timing, storage-capacity or execution-readiness claim.
