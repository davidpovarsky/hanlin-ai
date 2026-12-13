# Shared conversations — acceptance evidence and remaining gates

Status recorded on 2026-12-02. This document distinguishes implemented source, executed component evidence, original application tests, and final product acceptance. **It does not declare A01–A12 or the cross-application release complete.**

The governing specification is `docs/unified-ai-torah-20261201/PRO-01-HANLIN.md` at `refs/remotes/origin/docs/unified-ai-torah-20261201`. Tracking: [PRO-01](https://app.asana.com/0/0/1221089653672602), [MASTER](https://app.asana.com/0/0/1221075880840442). PRO-03 owns final composition, consumer pins, physical cross-application acceptance and release.

## Source and evidence identity

| Item | Exact identity / boundary |
| --- | --- |
| Canonical starting tree | `f2e6b256ae7b94a0da938f30bd2998d1003fe71c` |
| Store owner final code | `56860a2315ba7d7cc76a8019bca5e7f32bd6f746`; includes byte-exact replay/prefix change `99315ce3ec9e1e6413e38aa61f0d1418ba7a7e98` |
| Store baseline native snapshot | Root source head `7ebf6eda31f` recorded in `native-03.json`; root-creation correction SHA-256 `d249b15c61c6edcf83b5a466b5b34be5502358e72c85ea85d38adcbcf91cb6c2` |
| Byte-exact focused native snapshot | Root `890d7b9b83dddae10c0e2196b8ccc7c6ce390a81`, `native-04.json`, source manifest `SOURCE-03.json` |
| Final installation source reviewed | Root `57c9452e6613beb3b510b10bb86ff467f7165757`; actual store code corresponds to owner `56860a2315` |
| Eight original exporter fixtures | Owner `00eabf6af22de5810628668c7b3d592926f431f6`; test-file SHA-256 `d8fd110eccddaeb757f44ebe719765eac912f5268c02068e66ffdab52aef2674` |
| Presentation native evidence | Retained owner `57a46572de69fbb0051a182b0818b4757f577f5c` plus the separately executed unchanged-content search composition case at `e914bc376a2d3eb281d2bc2cf182e4794432b839`; search production change is `8673488c39518118e84f0f63ddba3f249a4efd3a`. |
| Original application native source | `1c4c01d70daed0dbc470c4294e7ee3475a693bbf`; actual original AI_HLY application and AI_HLYTests target, 29/29 passed, zero failures/skips/expected failures. History owner source `1871d9468e2` is included. |
| Final release pin | Not assigned by this document. Consume PRO-03's final immutable aggregate and source receipt. |

Google evidence root:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/`

Store native evidence was produced on the actual Scaleway Mac using Xcode 27A266a / Swift 6.4. Its runner workspace is:

`/Users/m1/builds/hanlin-unified-p1-store-4d8777a0-20261202/`

The workspace name identifies its initial staging snapshot. Later verified deltas and the per-attempt source receipts identify the actual tested source. It must not be treated as evidence that an entire final product at that initial commit was tested.

## Executed store evidence

The store owner did not run a second competing native suite. The root runner compiled the real original contract/platform/persistence source and the actual process-proof executable, then executed the following retained runs.

| Evidence under the Mac workspace's `evidence/` | Actual result | Interpretation |
| --- | --- | --- |
| `compile-01.json`, `compile-01.log` | PASS, real store/helper compilation, 42.728 s | Compilation of the selected original SDK components and process helper. |
| Native attempt 02 logs | Five affected original persistence declarations passed; new-store initialization exposed Foundation missing-path error 260 | The failed attempt remains evidence. Its new-store failures were not relabeled as passing. |
| `native-03.json`, `native-03-0.log`, `native-03-1.log` | PASS, 21/21 new store tests, no skipped cases; test execution 5.459 s, driver 9.715 s | Root-creation handling was corrected to accept missing-file codes 4 and 260 while preserving ancestor/symlink checks. |
| `native-04.json`, `native-04.log` | PASS, 5/5 focused declarations; driver 66.849 s including compilation | Three new byte-integrity cases plus the existing original-execution and migration/readback cases were executed against the changed source. |
| `native-05.json`, `native-05.log` | PASS, 1/1 updated lease/private/revocation declaration; test execution 0.014 s | Verifies exact lease object identity, including an equal-context but different lease; compiled against the final store delta. |

Together these retained runs cover **24 unique new store declarations**, with no skipped cases in the successful runs, plus the five affected original persistence declarations. This is combined evidence across source receipts and focused reruns, not a claim that all 29 declarations ran together on one final product tree.

The recorded native commands use:

```text
swift build --package-path /Users/m1/builds/hanlin-unified-p1-store-4d8777a0-20261202 --scratch-path /Users/m1/caches/managed/derived/2421fc5371a2d9bf5146d145/swiftpm --product HanlinSharedStoreProcessProof

swift test --package-path /Users/m1/builds/hanlin-unified-p1-store-4d8777a0-20261202 --scratch-path /Users/m1/caches/managed/derived/2421fc5371a2d9bf5146d145/swiftpm --filter HanlinSharedConversation

swift test --package-path /Users/m1/builds/hanlin-unified-p1-store-4d8777a0-20261202 --scratch-path /Users/m1/caches/managed/derived/2421fc5371a2d9bf5146d145/swiftpm --filter "migrationRetry|immutableExecutionPrefix|originalExecutionContexts|migrationTwice"
```

For the process cases, `HANLIN_SHARED_STORE_PROCESS_HELPER` names the real built executable recorded in `native-03.json`:

`/Users/m1/caches/managed/derived/2421fc5371a2d9bf5146d145/swiftpm/out/Products/Debug/HanlinSharedStoreProcessProof`.

### What the actual process and performance cases showed

Four distinct OS processes, recorded as PIDs 44470–44473 in that run, committed 80 distinct messages without loss. The crash case observed an actual acquired SQLite write lock before SIGKILL 9; the reopened database exposed zero partial committed messages, and a fresh process successfully continued writing. The test permits either the complete generation or none if termination races the commit. It does not accept a partial generation.

A 3,000-history fixture measured a 50-row SQLite page at 0.003810042 s, compared with 0.028834917 s for decoding the complete legacy JSON fixture. The recorded main-actor roundtrip was 0.000108916 s. These are one actual local component comparison. The roundtrip is not a mounted-product responsiveness or device-load test, and it does not prove that source capture, factory initialization, every search, or sign-out under writer contention is free of main-thread stalls.

## A01–A12 evidence map

“Component PASS” below identifies executed evidence for that part of the condition. “Open product gate” identifies work still required before the corresponding full acceptance condition can be closed.

| Acceptance | Implemented and executed evidence | Remaining boundary |
| --- | --- | --- |
| **A01 — migrate twice, preserve IDs/entries, rollback** | Component PASS: `migrationTwiceReadbackRollbackAndRetryPreserveExactIDs`, changed-source/after-edit conflict protection, retained checkpoint/checksum/counts, reversible replay, historical child UUID/space retention, owner-bound administration, schema-1 to schema-2 upgrade, and byte-exact retry cases. Original checkpoint bytes remain unchanged. | Eight real SwiftData exporter fixtures passed in the original application, including repeated import/readback/rollback, rich original rows, changed-source conflicts, unsaved/private rejection, limits and future/opaque payload preservation. Downstream source exporters and actual producer cutover must still be verified by their owners. No destructive source retirement or durable old-writer fence has been installed by this store lane. |
| **A02 — concurrent processes, CAS, crash/restart** | Component PASS: four actual writer processes; exact CAS conflicts; unchanged-operation retries; changed-payload rejection; lock-witnessed kill/reopen/fresh-process continuation. | This proves the canonical SQLite backend, not installed cross-app group entitlements or the final application kill/relaunch journey. Those remain A10/PRO-03. |
| **A03 — account/workspace/private isolation** | Component PASS: exact UTF-8 account/workspace isolation, canonical-equivalent-but-byte-distinct account separation, private/temporary lease rejection, account lease revocation and exact lease object binding. | The product must supply a genuinely verified shared principal. No mapping from legacy defaults or independent product accounts is inferred. Product authentication transition and installed-container tests remain required. |
| **A04 — immutable origin/context and one canonical conversation** | Component PASS: read without joining, explicit continuation and first-send atomic membership, stable canonical UUID, fresh-space membership deduplication, original per-execution namespaces, read-only unfinished assistant recovery, historical child IDs/spaces and byte-exact immutable entry prefixes. | A mounted original renderer/Session and downstream producer must use that same UUID and the fresh actual host context. The source seam alone is not a completed cross-app execution roundtrip. |
| **A05 — membership, revocation and deletion** | Component PASS: removal from one host list differs from origin-host revocation and explicit global tombstone; changed space cannot bypass revocation. Known migration IDs do not let a readable/removed/revoked/nonmember host read producer checkpoints or roll back history. Origin ownership survives rollback and tombstones. | Product actions and user-facing confirmations must invoke the intended operation. Physical account switching and final mounted history-list behavior remain product tests. |
| **A06 — attachments, structured replay and no execution grants** | Component PASS: content-addressed blobs, exact descriptor/hash readback, quota checks, account-scoped attachment access, inert opaque fallback, original structured/tool entries and original contexts, historical child recovery without live child-store authority. | All eight actual app exporter fixtures passed, covering real raw rich fields, malformed/future encodings, empty media, and host-only links. Actual host routing and original renderer behavior remain owner-validated; no tool execution or grant restoration is authorized by history reads. |
| **A07 — app history routes and MiniApps retained** | Source implemented with 10/10 original application route tests passed: trusted app shortcuts in the original sidebar/compact library, central app history, original alternative-menu MiniApps route, search/sort/grouping/paging/states, safe restoration, source availability and membership history deduplication. | The original application compiled, linked and executed the selected route cases. These are route/coordinator tests, not a complete visual UI journey. The executable default still requires the real shared-installation factory, original renderer/Session and product identity to activate the feature. |
| **A08 — theme/default/context and simultaneous embeds** | Retained presentation native evidence includes actual UIKit mounts, original defaults, trusted descriptor resolution, context replacement, simultaneous host independence and exact legacy constructor-reference compatibility. | All six typography roles now have actual consumer/mounted evidence, including the editor cancellation followup. Final application composition and any consumer-specific registered font availability/licensing must still be verified; component mounts do not close the final product gate. |
| **A09 — RTL/LTR, schemes, Dynamic Type, widths, accessibility, keyboard** | Retained component mounts exercised dark presentation, RTL, Dynamic Type and contrast; original controls/default compatibility remain in the source path. | Final narrow iPhone/iPad screens, real keyboard/navigation, VoiceOver/accessibility traversal and physical layout acceptance are not complete. OS Reduce Motion/Reduce Transparency toggling was not executed; resolver/value behavior is distinct from an actual system-toggle test. |
| **A10 — app 1 → Hanlin → app 1 after kill/relaunch** | Canonical identity, migration and process persistence components are available. | **Open, PRO-03-owned physical gate.** Requires actual installed products, verified shared account mapping, common entitled conversation container, durable producer fencing, original renderer/Session bindings, same IDs/history, and the complete kill/relaunch roundtrip. No physical-device or distribution success is claimed. |
| **A11 — large history baseline, paging, responsiveness** | Component PASS: the measured 3,000-history fixture and complete cursor traversal; count and byte-bounded message pages; no skip/duplicate after byte truncation; aggregate preflight before large fingerprint buffers; metadata-first execution/checkpoint reads. | Mounted UI responsiveness, source-capture cost, initialization/search under realistic device load, memory pressure and authentication/lifecycle contention remain product measurements. The recorded idle main-actor roundtrip is not substituted for those measurements. |
| **A12 — original chat/streaming/agents/OpenUI/A2UI regressions** | Five affected original persistence cases and seven affected original model-import state cases passed. Presentation retained original mounted/default and constructor-reference coverage. Source reuses the original renderer, Session, host contracts and catalogs. | The original runtime owners retain their own canonical regression gates. This document does not convert older unrelated Session/OpenUI/A2UI results into acceptance of the final combined tree. Final changed-surface regression and consumer composition remain required. |

## Presentation and original-application evidence

Presentation evidence is rooted at:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/presentation/`

The completed retained source snapshot has **52 unique declarations / 73 expanded cases** covered across corrected focused runs, including eight typography declarations / ten expanded cases. It was not one all-52 green run:

- Mac workspace: `/Users/m1/builds/hanlin-unified-p1-presentation-1d0dc93d`.
- `attempt03-summary.json`: 41 passed / 1 failed; the historical unordered-Set byte-equality test was then corrected. This attempt included eight new surface tests, four of them mounted, and nine original mounted profile declarations expanding to ten cases.
- `attempt04-summary.json`: descriptor suite 13/13 declarations, 21 expanded cases passed at source `00209440`.
- `attempt05-summary.json`: two exact legacy initializer-reference cases passed at source `5e4acbc4`.
- Source identity and review receipts: `FINAL-SOURCE.json`, `PIN-VERIFICATION.json`, `STORE-PEER-REVIEW-f877bbea.json`, and `STORE-PEER-REVIEW-99315ce3.json`.
- `attempt07-summary.json`: typography 7/8 declarations, 9/10 expanded cases passed. The one failing test assumed a UIKit trait flag; a real SF Mono diagnostic established the appropriate rendered-glyph assertion.
- `attempt09-summary.json`: corrected glyph and strengthened final rendered-Markdown hook, 2/2 passed.
- `attempt10-summary.json`: extended mounted editor cancellation, 1/1 passed, preserving exact text, selection and focus without a Binding write. Source `57a46572de69fbb0051a182b0818b4757f577f5c`.
- `attempt11-summary.json`: the single extended search case failed its zero-Binding-write assertion after the fixture inserted and then deleted different characters. The production font, content, focus and selection assertions passed, but the overall attempt is retained as failed.
- `attempt12-summary.json`: the same existing search case passed, 1/1, zero failures/skips, at `e914bc376a2d3eb281d2bc2cf182e4794432b839`; production source is unchanged from `8673488c39518118e84f0f63ddba3f249a4efd3a`. The corrected fixture uses public UITextInput calls to mark existing original characters and finish unchanged-content composition. It retains the immediate desired/default font, exact UTF-8 text, selection, focus, field identity and zero-Binding-write assertions. This is real UIKit composition behavior, not physical keyboard/IME automation.
- Diagnostic attempt 08 is excluded from the passing totals. Attempts 10 and 12 extend existing declarations and do not increase the 52 unique / 73 expanded retained coverage. The typography contribution remains eight unique declarations / ten expanded cases. Final physical application acceptance remains separate.

The final search receipt captures full toolchain stdout: Xcode 27.0 / 27A266a; Apple Swift 6.4 (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`), swift-driver 1.168.6; SDK 27.0. The actual simulator is arm64 SE3, iOS 27.2 / 24B8117. The selected case passed in 1.445 s and the runner exited 0 at 2026-12-02T04:07:19Z.

The retained 57a presentation archive is 72,796,746 bytes, SHA-256 `639444ccef7875b6664200105ff8ddd460e0f8796b67f65b4ad74adaf603e20d`, with verified encrypted offload and explicit restore of all 1,839 payload files, hashes, sizes and modes. The small final search delta is 547,691 bytes, SHA-256 `53e4dd159ca23b35458b9ff3d3e76e3c6124e82353edeff02f87eaf59e6a4003`; all 98 payload entries were verified after transfer/extraction on Google. The Mac and Google copies are retained. One encrypted-archive attempt returned Drive 403 `RATE_LIMIT_EXCEEDED`, exit 2; no remote offload/restore success or retry is claimed. The aggregate index records its closed handoff and raw archive error separately from the older successfully restored presentation archive.

SwiftUI explicit appearance fonts override the merged SwiftUI role values. UIKit Markdown, composer and search resolve the typed host descriptor directly; an opaque SwiftUI Font cannot automatically override a UIFont consumer. The original Markdown configuration transform retains its final override.

Original history/application evidence is rooted at:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/history/`

The actual generator/project checks and source inventory passed for 15 targets; `generated-a602/status.json` and the native source/overlay receipts record this. These are graph/source checks, not runtime tests.

The single original-application native owner uses:

`/Users/m1/builds/hanlin-unified-p1-history-36d7b502`

with its owned iPhone SE (3rd generation), iOS 27.2 simulator:

`C45B04EC-B606-4FF6-9D81-D54F0BC22702`.

The final original-application run is **PASS at source `1c4c01d70daed0dbc470c4294e7ee3475a693bbf`**. Attempt 10 compiled and linked the real original application/test closure, installed it on the owned simulator and executed the selected tests. The source remained clean before and after the run.

| Original AI_HLYTests suite | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| HanlinAppHistoryRouteTests | 10 | 0 | 0 |
| HanlinLegacyConversationExportTests | 8 | 0 | 0 |
| HanlinSharedHistoryInstallationTests | 4 | 0 | 0 |
| Existing HanlinCoreAIModelImportStateTests | 7 | 0 | 0 |
| **Total** | **29** | **0** | **0** |

This is 22 PRO-01 cases plus seven affected original regression cases; expected failures are zero. The structured xcresult contains exactly the 29 source-inventory identifiers, with no missing or unexpected names. The eight exporter declarations exercise the original SwiftData rows and canonical SQLite store, including future profile/workflow/team records, nested dynamic profiles and original workflow identity rejection.

Actual toolchain: Xcode 27.0 (27A266a), `Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1)`, target `arm64-apple-macosx27.0.0`. Actual test destination: arm64 iPhone SE (3rd generation), iOS Simulator 27.2, build 24B8117. Run 10 exited 0 after 154.08 s; the raw test log reports 29 tests in four suites passed after 1.485 s. It completed at 2026-12-02T03:48:05.922734Z.

The verified raw and structured Google mirror is `history/native-final-1c4c/`. Key receipts:

| Receipt | SHA-256 |
| --- | --- |
| `native-app-delivery-index.json` | `e11740664c578f909440879383f24427fa0ac531caa2468dc06ba607de97258e` |
| `native-app-final-handoff.json` | `90b4c4bca1ba0be22eac2b3e62d860c05e2ecb68e95f5128ab6163beb8586449` |
| Structured summary | `8d1a4ac864feaf98455aea88bb0edc4c7a91e4c3aab5db26c3e50ffae2c693d5` |
| Actual test tree | `ba11e08f89c8a0b765dc4bad38c5e5ccb97a5f717519df24a6086bf45746b3f4` |
| Raw test log | `737e18c6bb2420373145577106ac06a3210e8f294b3adecc2138ec75541f53d1` |

The frozen app run does not claim to execute every app test, physical UI acceptance or later presentation changes. The final topic adds a separate focused search-field IME proof; its exact source join is recorded in the aggregate evidence index.

### Retained original-application failures and compatibility repairs

Attempts 01–09 all exited 65 and executed **zero tests**. They remain recorded with their source, raw status/log/xcresult and repair. Dependency restoration and source compilation are not counted as runtime passes.

| Attempt | Actual stop | Resolution on the isolated topic |
| --- | --- | --- |
| 01 | Package-plugin trust validation | Reused the repository's established native CI package/macro flags. No global trust settings changed. |
| 02 | Missing original Libffi native archive payloads | Restored two absent generated slices from the verified original donor; five tracked files and sixteen recipe hashes unchanged. |
| 03 | Original Swift 6 throwing boolean condition | Replaced the throwing `&&` condition with equivalent comma-separated short-circuit conditions. |
| 04 | Original A2UI generated source scheduling | Ran the original pinned preparation producer. All seven original preparation stages passed. |
| 05 | MCP protocol/type-name ambiguity | Qualified `MCP.Method` against the Objective-C runtime name. |
| 06 | Original UI-test teardown isolation | Inlined the existing screenshot attachment statements in synchronous teardown, retaining cleanup/order. |
| 07–08 | Original unit-test source compatibility | Preserved the progress-handler alias, corrected two Testing.Comment interpolations and one resource argument label, and moved one throwing request lookup out of the assertion macro. |
| 09 | SwiftData model crossing continuation isolation | Kept the original model on MainActor and used a Void continuation only to wake the waiter. The seven unchanged affected test bodies were added to attempt 10 and passed. |

Archives for attempts 01–03, 04–05 and 06–09 were offloaded and explicitly restored, with matching hashes and readable tar contents. Their source/status/log/archive lineage is in the delivery index.

The successful attempt-10 bundle is `native-app-attempt10-1c4c01d.tar.gz`, 219,790 bytes, SHA-256 `dc5cabe3da12a21e42c8bec4ee0c89b23aa1e88f059dae5aee894d876c14d3b8`. It contains 113 tar members, including the complete xcresult, and is verified on both the Mac and Google server. Its one archive-helper upload returned Google Drive HTTP 403 `RATE_LIMIT_EXCEEDED` before upload while resolving the archive root; helper exit 2. No remote archive/restore success is claimed for this successful bundle. Raw error SHA-256: `9cee60252f8546cee2c8cc2f27afb0d861462481fd70c794cecc4b9b1d8de333`. Both local copies remain retained, with no cleanup or retry loop.

## Installation review and ownership boundaries

Read-only peer review at root `57c9452e6613beb3b510b10bb86ff467f7165757` covered `HanlinSharedHistoryInstallation.swift`, the original Scene/Components diffs and the installation tests. Evidence:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/store/INSTALLATION-PEER-REVIEW-57c9452e.json`.

Two concrete issues were fixed during that review:

1. Equal context values did not establish that an installation held the store's actual revocation lease. The new installation requires the concrete canonical SQLite store and `isBound(to:)` identity, and the tests reject a separate lease with the same context.
2. Unconditional parent inheritance could expose a parent's coordinator inside a differently configured child. Nil-factory inheritance now checks validity and exact app/account/workspace. A mismatched child receives no inherited coordinator, while the parent's lease remains usable.

The scene factory is passed the actual receiving window ID. Embedded factory installations use their own stable component scene identity. Ordinary inherited components do not invent another account or App Group. Candidate cancellation, explicit invalidation, deactivation and disappearance revoke access; a rejected candidate is invalidated. The default original overloads remain available.

Source review found no further concrete blocker in those reviewed paths. All four original-application installation tests subsequently passed at `1c4c01d70daed0dbc470c4294e7ee3475a693bbf`, including actual-lease identity, scope inheritance and revocation. This does not supply the production identity/container factory.

## Product gates that still require implementation or owner evidence

### Real installation factory

The executable default has not been configured with a production `HanlinSharedHistoryInstallationFactory`. The composing product owner must provide:

- A verified app/account/workspace identity and a fresh context for each actual receiving scene.
- A real entitled conversation container URL; source entitlement declarations alone do not establish installed provisioning compatibility.
- The trusted application registry and original same-UUID conversation renderer.
- An explicit fresh execution context and the original Host/Session authority for continuation.
- Sign-out, account/workspace replacement and lifecycle invalidation through the actual bound lease.

No constant such as a legacy `default`, Hanlin's `local-personal-library/swiftdata`, or an independent downstream account is automatically promoted to a shared principal. The corpus and credentials remain outside the conversation database.

### Durable old-writer fence and cutover

A readback receipt and `migratedConversationIDs` do not stop a legacy writer. The retirement set only hides a duplicate UI projection.

Before a production conversation changes writer, its original producer owner must stop admission, drain/cancel pending writes, save a clean source, and persist a fence that survives relaunch. Import/readback must then succeed before the producer switches to the canonical writer and publishes the migrated UUID. Rollback must reject later canonical mutations and may re-enable the old producer only through that owner's verified reverse transition.

The original `HanlinAppAgentSessionOwner` authority and other active producer ownership were deliberately not overwritten. No dual writable source of truth or implicit automatic migration is claimed. Downstream Otzaria/Pinkha/Notebook history export and producer availability must be reconciled with their actual owners.

### Final physical and regression acceptance

PRO-03 must combine the final immutable source, publish the consumer SDK pins, verify installed common-container entitlements, and perform A10 with real products and the same IDs/history after kill/relaunch. A09's final device layout/accessibility/keyboard work and A11's mounted responsiveness measurements remain distinct gates. The relevant original runtime owners must attach A12 results for the final changed composition.

No automatic cleanup of original source history, final merge, signing change, TestFlight upload or deployment follows from this document.

## Handoff and retained evidence

The store-owner source manifests are under `store/source-01` through `store/source-06`; the eight-fixture source receipts are `store/exporter-tests-02/MANIFEST.json` and its future-profile followup `store/exporter-tests-03/MANIFEST.json`. They identify exact file hashes and preserve the distinction between source checks and root-owned native execution. The failed wrong-architecture Google Swift attempt remains recorded under `store/syntax-01` as pre-execution NOT_RUN.

The closed store-native archive reached `VERIFIED_OFFLOAD_OK` at 02:41:36 UTC on 2026-12-02:

- Archive: `dev_archive_crypt:evidence/HanlinAI/unified-p1-20261202-c54c8f9f/store/hanlin-unified-p1-store-native-56860a23.tar.gz`.
- Size: 177,672 bytes. SHA-256: `16065031d1e04a8291c0900b769d094864fb6816120e6bdd9b870b964125ae61`.
- `FINAL-SOURCES.json`: 64 original compiled source-file hashes; manifest SHA-256 `6800325a6a711e2bbc1e1909e53c3a68c561cfd3e8bd4f9ce95c46dac77ca17b`.
- Toolchain: Swift 6.4, `swiftlang-6.4.0.34.1`, `clang-2100.3.34.1`, target `arm64-macos27`.
- Local evidence is retained. A separate explicit get to a new Mac restore path succeeded at 02:53:34 UTC with `VERIFIED_RESTORE_OK`, the same byte count and SHA-256. Google `store/native-final-56860a23/EXPLICIT-RESTORE-RECEIPT.json` retains the receipt. `ROOT-SOURCE-MATCH.json` confirms all 64 compiled source hashes match the integrated root with zero mismatches.

The root runner uses the existing development archive workflow. Archive manifests/checksums and the final aggregate source receipt take precedence over transient workspace names. Do not delete active builds, overwrite an active worktree, rerun another owner's native queue, or assign a final production SDK pin from an intermediate snapshot.

The machine-readable source/receipt join is [HanlinSharedConversationsNative-20261202.json](Evidence/HanlinSharedConversationsNative-20261202.json). The concrete original-owner activation/cutover handoff remains [Asana 1221080523101007](https://app.asana.com/0/0/1221080523101007).

For API usage, compatibility and the migration sequence, see `docs/SDK/HanlinSharedConversationsV1.md`. This acceptance record supplies the evidence and the open gates; it does not replace the contract guide.
