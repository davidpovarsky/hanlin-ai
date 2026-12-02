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
| Presentation retained native evidence | Owner `57a46572de69fbb0051a182b0818b4757f577f5c`; includes actual six-role typography consumers and the mounted editor cancellation fix |
| History source and native staging | History owner `1871d9468e2`; original application attempts 01–03 used root `57c9452e6613beb3b510b10bb86ff467f7165757`; next combined source is `50a8f25138be9b12a34d667f82a1cd1257d728b8` |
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
| **A01 — migrate twice, preserve IDs/entries, rollback** | Component PASS: `migrationTwiceReadbackRollbackAndRetryPreserveExactIDs`, changed-source/after-edit conflict protection, retained checkpoint/checksum/counts, reversible replay, historical child UUID/space retention, owner-bound administration, schema-1 to schema-2 upgrade, and byte-exact retry cases. Original checkpoint bytes remain unchanged. | Eight real SwiftData exporter fixtures are authored and assigned to the original application runner. Downstream source exporters and actual producer cutover must be verified by their owners. No destructive source retirement or durable old-writer fence has been installed by this store lane. |
| **A02 — concurrent processes, CAS, crash/restart** | Component PASS: four actual writer processes; exact CAS conflicts; unchanged-operation retries; changed-payload rejection; lock-witnessed kill/reopen/fresh-process continuation. | This proves the canonical SQLite backend, not installed cross-app group entitlements or the final application kill/relaunch journey. Those remain A10/PRO-03. |
| **A03 — account/workspace/private isolation** | Component PASS: exact UTF-8 account/workspace isolation, canonical-equivalent-but-byte-distinct account separation, private/temporary lease rejection, account lease revocation and exact lease object binding. | The product must supply a genuinely verified shared principal. No mapping from legacy defaults or independent product accounts is inferred. Product authentication transition and installed-container tests remain required. |
| **A04 — immutable origin/context and one canonical conversation** | Component PASS: read without joining, explicit continuation and first-send atomic membership, stable canonical UUID, fresh-space membership deduplication, original per-execution namespaces, read-only unfinished assistant recovery, historical child IDs/spaces and byte-exact immutable entry prefixes. | A mounted original renderer/Session and downstream producer must use that same UUID and the fresh actual host context. The source seam alone is not a completed cross-app execution roundtrip. |
| **A05 — membership, revocation and deletion** | Component PASS: removal from one host list differs from origin-host revocation and explicit global tombstone; changed space cannot bypass revocation. Known migration IDs do not let a readable/removed/revoked/nonmember host read producer checkpoints or roll back history. Origin ownership survives rollback and tombstones. | Product actions and user-facing confirmations must invoke the intended operation. Physical account switching and final mounted history-list behavior remain product tests. |
| **A06 — attachments, structured replay and no execution grants** | Component PASS: content-addressed blobs, exact descriptor/hash readback, quota checks, account-scoped attachment access, inert opaque fallback, original structured/tool entries and original contexts, historical child recovery without live child-store authority. | App exporter fixtures cover real raw rich fields, malformed/future encodings, empty media, and host-only links. Actual host routing and original renderer behavior remain owner-validated; no tool execution or grant restoration is authorized by history reads. |
| **A07 — app history routes and MiniApps retained** | Source implemented: trusted app shortcuts in the original sidebar/compact library, central app history, original alternative-menu MiniApps route, search/sort/grouping/paging/states, safe restoration, source availability and membership history deduplication. Ten route declarations are authored. | Original application native execution remains pending at this snapshot. The executable default still does not supply a real shared-installation factory. Source routes and a passing project graph are insufficient to mark A07 complete. |
| **A08 — theme/default/context and simultaneous embeds** | Retained presentation native evidence includes actual UIKit mounts, original defaults, trusted descriptor resolution, context replacement, simultaneous host independence and exact legacy constructor-reference compatibility. | All six typography roles now have actual consumer/mounted evidence, including the editor cancellation followup. Final application composition and any consumer-specific registered font availability/licensing must still be verified; component mounts do not close the final product gate. |
| **A09 — RTL/LTR, schemes, Dynamic Type, widths, accessibility, keyboard** | Retained component mounts exercised dark presentation, RTL, Dynamic Type and contrast; original controls/default compatibility remain in the source path. | Final narrow iPhone/iPad screens, real keyboard/navigation, VoiceOver/accessibility traversal and physical layout acceptance are not complete. OS Reduce Motion/Reduce Transparency toggling was not executed; resolver/value behavior is distinct from an actual system-toggle test. |
| **A10 — app 1 → Hanlin → app 1 after kill/relaunch** | Canonical identity, migration and process persistence components are available. | **Open, PRO-03-owned physical gate.** Requires actual installed products, verified shared account mapping, common entitled conversation container, durable producer fencing, original renderer/Session bindings, same IDs/history, and the complete kill/relaunch roundtrip. No physical-device or distribution success is claimed. |
| **A11 — large history baseline, paging, responsiveness** | Component PASS: the measured 3,000-history fixture and complete cursor traversal; count and byte-bounded message pages; no skip/duplicate after byte truncation; aggregate preflight before large fingerprint buffers; metadata-first execution/checkpoint reads. | Mounted UI responsiveness, source-capture cost, initialization/search under realistic device load, memory pressure and authentication/lifecycle contention remain product measurements. The recorded idle main-actor roundtrip is not substituted for those measurements. |
| **A12 — original chat/streaming/agents/OpenUI/A2UI regressions** | Five affected original persistence cases passed. Presentation retained original mounted/default and constructor-reference coverage. Source reuses the original renderer, Session, host contracts and catalogs. | The original runtime owners retain their own canonical regression gates. This document does not convert older unrelated Session/OpenUI/A2UI results into acceptance of the final combined tree. Final changed-surface regression and consumer composition remain required. |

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
- Diagnostic attempt 08 is excluded from the passing totals. The typography contribution is eight unique declarations / ten expanded cases across those retained runs. Final physical application acceptance remains separate.

Original history/application evidence is rooted at:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/history/`

The actual generator/project checks and source inventory passed for 15 targets; `generated-a602/status.json` and the native source/overlay receipts record this. These are graph/source checks, not runtime tests.

The single original-application native owner uses:

`/Users/m1/builds/hanlin-unified-p1-history-36d7b502`

with its owned iPhone SE (3rd generation), iOS 27.2 simulator:

`C45B04EC-B606-4FF6-9D81-D54F0BC22702`.

Initial original-application staging is root `57c9452e6613beb3b510b10bb86ff467f7165757`, using the original AI_HLY scheme/module and original test target. The selection comprises ten history-route declarations, eight original SwiftData exporter declarations and four installation-boundary declarations: 22 selected cases. The combined source `50a8f25138be9b12a34d667f82a1cd1257d728b8` includes future profile/workflow/team preservation, nested dynamic profiles and original workflow identity rejection; the same eight exporter declarations cover them.

Attempt 01 stopped before compilation at package-plugin trust validation: exit 65, 218.83 s, actual xcresult test count 0. The runner then applied the repository's established native CI package/macro flags. Attempt 02 stopped at missing original Libffi native archives; two absent generated slices were recovered from a hash/recipe-verified original donor, preserving the five tracked files and all sixteen recipe hashes. Attempt 03 reached real original SDK compilation and stopped at the pre-existing Swift 6 throwing `&&` condition in `HanlinAppleHealthService+Operations.swift:124` (exit 65, 233.89 s, zero tests). The isolated source fix `e49e63175a98fb3bdf0cc76962367a352602fde4` uses the equivalent comma-separated conditional, retaining short circuit behavior. The next original-app run uses the combined source above. **The 22 original-application cases remain NOT_RUN at this evidence snapshot.**

Attempts 01–03 are retained in `history/native-attempt01-03/native-app-attempt01-03-57c9452.tar.gz`, 1,201,081 bytes, SHA-256 `7e8b693b7d4fc753173949669174b6ce9f7a97adde88823ae20a98f3c6c13d8f`; the single native owner also verified encrypted offload/readback.

The initial attempt's retained evidence is `evidence/native-app-attempt01.log`, `evidence/native-app-attempt01-status.json` and `evidence/native-app-attempt01.xcresult` under that Mac workspace; later attempts keep their own numbered status/log/xcresult. Dependency recovery is not a test result. Reuse the single owner's actual result; do not duplicate its active queue.

## Installation review and ownership boundaries

Read-only peer review at root `57c9452e6613beb3b510b10bb86ff467f7165757` covered `HanlinSharedHistoryInstallation.swift`, the original Scene/Components diffs and the installation tests. Evidence:

`/mnt/development/projects/evidence/hanlin-unified-p1-20261202/store/INSTALLATION-PEER-REVIEW-57c9452e.json`.

Two concrete issues were fixed during that review:

1. Equal context values did not establish that an installation held the store's actual revocation lease. The new installation requires the concrete canonical SQLite store and `isBound(to:)` identity, and the tests reject a separate lease with the same context.
2. Unconditional parent inheritance could expose a parent's coordinator inside a differently configured child. Nil-factory inheritance now checks validity and exact app/account/workspace. A mismatched child receives no inherited coordinator, while the parent's lease remains usable.

The scene factory is passed the actual receiving window ID. Embedded factory installations use their own stable component scene identity. Ordinary inherited components do not invent another account or App Group. Candidate cancellation, explicit invalidation, deactivation and disappearance revoke access; a rejected candidate is invalidated. The default original overloads remain available.

Source review found no further concrete blocker in those reviewed paths. This is a source-review conclusion; the four original-application installation tests remain a separate native gate.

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

For API usage, compatibility and the migration sequence, see the separately owned `Docs/SDK/HanlinSharedConversationsV1.md`. This acceptance record supplies the evidence and the open gates; it does not replace the contract guide.
