# PRO-03 — Verified program intake snapshot (2026-12-02)

This snapshot records source-specific evidence inspected by the unified PRO-03 integration lane. The inspection reused original receipts, raw terminal lines, Git objects and source hashes. It started no native jobs and changed no other owner's source. These component results do not establish four-app or release acceptance.

## PRO-01

| Unit | Observed immutable source | Verified scope | Remaining acceptance |
| --- | --- | --- | --- |
| Integrated source checkpoint | `eb4a9c59e306edc49653ee3781cec12f5f126c48` | Clean observed worktree; 47 prepared-index files, 64 compiled store inputs and 15 presentation topic files match the checkpoint. Prepared evidence index still pins `e73c7e6e3e191ce58345597a672ea1ce2c524613`. | Active source, not the final application handoff. |
| Shared store | Tested final owner `56860a2315ba7d7cc76a8019bca5e7f32bd6f746` | 24 distinct new methods passed across successful retained native03/04/05; 5 existing methods passed individually in native02 at `7ade787a9547a8074e6b880e3e0199c57d76ee1c`. | Native02's overall test command failed on new tests later corrected. This is source-specific reuse across runs, not one final 29-method green run. |
| Presentation | `57a46572de69fbb0051a182b0818b4757f577f5c` | Source cohort matches. Original owner's independent review corroborates bounded initializer/targeted09/composer10 evidence. | Owner-reported 52 declarations / 73 expanded cases is not independently accepted as final aggregate qualification. Two original-owner follow-ups remain open. |
| Original application | Closed attempts04/05 at `50a8f25138be9b12a34d667f82a1cd1257d728b8` | Both exit65, zero tests. Attempt04 lacked generated A2UI schema output; attempt05 reported ambiguous `Method`. Later source fixes are present. | No later closed passing packet in the inspected handoff. 22 selected cases remain NOT_RUN: 10 history, 8 export, 4 installation. |

### Store counting rule

Retained native03 has 21 distinct new passing methods. Native04 has five passes, three new and two repeats. Native05 repeats one already-passing method. Their union is 24 new methods. Native02 has five passing pre-existing methods and one new pass repeated in03; its command nevertheless exited1. The five pre-existing methods are retained individually, not relabeled as a successful native02 run.

The source cohort and terminal evidence support reuse without replaying unchanged persistence checks. The original command-level failure remains recorded.

### Open PRO-01 contracts

The actual mounting APIs are `HanlinApplicationScene(context:sharedConversations:)`, `HanlinWorkspaceView(context:sharedConversations:deepLinkTarget:)` and `.hanlinApplicationContext(_:sharedConversations:)`.

`HanlinSharedHistoryInstallationFactory` receives the actual scene UUID. The host must supply the verified current app/account/workspace, real entitled directory, original renderer and the same access-lease instance used by the canonical SQLite store. Invalidate the old installation before identity or workspace replacement. History browsing does not create a fresh execution grant.

The original Session owner still owns trusted account mapping and durable legacy-writer cutover: stop admission, drain/save the original writer, verify canonical readback, then switch. A projected migration identifier or a local default account does not perform that cutover.

The existing presentation writer owns two findings in Asana stories `1221080815444528` and `1221080830199698`: deferred search-field font application after IME composition ends without changed text, and the appearance-precedence documentation distinction between merged SwiftUI appearance and typed UIKit/Markdown font routes. Composer evidence does not close search-field behavior.

Evidence root: `/mnt/development/projects/evidence/hanlin-unified-p1-20261202`.

| Receipt | SHA-256 |
| --- | --- |
| NATIVE-EVIDENCE-INDEX-PREPARED.json | `d6350ae457dfade028aee3ac4c596d102694d23d5dcd208646ee7dbf57261743` |
| store/native-final-56860a23/unpacked/evidence/FINAL-SOURCES.json | `6800325a6a711e2bbc1e1909e53c3a68c561cfd3e8bd4f9ce95c46dac77ca17b` |
| presentation/native-final-57a46572/NATIVE-EVIDENCE-INDEX.json | `50c3b87cfcbe520edb85fce0998379c4b3d44a4c4839284bf07427c854a487f0` |
| presentation/native-final-57a46572/FINAL-NATIVE-SOURCE-VERIFIED.json | `21ae6350f1472da1fb758e00818b10a6d7eb03103caf0b0cac0ea20f01a08d06` |
| history/native-attempt04-05/native-app-attempt04-05-50a8f25.tar.gz | `cef993fe152b106108e544de703902acec83a235bcc8c8f289a4355a05f5df47` |

The independently read original presentation root-review receipt has SHA-256 `f615cea798d88e1e398db38fc913ed49a055855123240fbb8acf88ae11fd5664`. Store and presentation retain successful encrypted put/restore receipts. No restore or native rerun was performed by this intake.

## PRO-02

| Unit | Source | Closed evidence and scope |
| --- | --- | --- |
| TorahInspectorKit | Tested local `88add2d51614cb444f1a96e0714f4676a07f93c5` = published `968893c1eb902b7a78e227cb6df9aa26980f96f2`; current docs checkpoint `9352f830cc991b5261463dc69f1fc686925d14ca` | 44/44 inputs match; 40 native methods passed: 10 AI lifecycle, 22 corpus/registry, 8 file-lease XCTest. |
| HanlinTorahTools | Tested local `81ace9c50a88e277b6c1baeb0b3bea045c396171` = published `4a1211b77f4fb13fc99aa6985dd9eb6eab5458d9`; graph/export local `7ddd0e75a82dec655abef743924316b58c1acd4b` = published `f74bf45fc848674b0c647d832364959ed4bff66f` | 714 Hanlin + 44 Kit inputs match; 13 actual methods passed. Successor changes graph/export/docs, with implementation/tests unchanged. |
| Notebook | Local `cc967005748d7f9f95d5f8e5e73d6e826805a821` = published `ce690426a983665c0231729b9ccc79cf311164f0` | 430 Notebook + 133 original Anytype + 44 Kit inputs match; 9 original session/editor + 3 Workspace methods passed. Earlier compile failure retained. |
| Pinkha | Committed `4ab15a39d6f7631a42035ddc7f732912ccd19db1`; prior original UIKit host `7779cdddcf058e0d6a4aef54c76f790589a03424` | Source mounting and persistence contribution; four UIKit methods authored, native pending. Separate dirty domain-tool edits are excluded from intake. |
| Maktabah | Local `0a292ca4f6be9743d6575638c8bfcc89c85efb3a` = published `7f9c3b0cd1b6593effaf1f03b983dfbf93d7bf03` | Committed original reader export; five focused tests queued at this source checkpoint. Active Zayit export edits are excluded. No live-corpus or app pass is claimed. |

The verified component union is **65 native methods**: Kit40 + Hanlin13 + Notebook12. All 13 constituent files in the consumer proof manifest match sizes/hashes, and raw terminals corroborate the 25 consumer passes. This is not a full-app count.

Use `HanlinTorahToolContributor` with the existing `TorahProviderRegistry` and `HanlinTorahHostAuthority.catalogAccess` / `invocationAccess`. Its tools and recognized execution remain on the same original host integration and dispatcher as internal and external AI.

A `HanlinTorahNativeQuoteInsertion` implementation is admissible only when the original editor supports an atomic expected-revision mutation and actual correlated receipt. A draft or void UI callback does not fulfill that write contract. Actual association adoption and Notebook's canonical managed-document identity resolver remain open.

Evidence root: `/mnt/development/projects/worktrees/torah-pro02-delivery-20261202/docs/unified-ai-torah-20261202`.

| Receipt | SHA-256 |
| --- | --- |
| native-kit-40/kit-native-r1-result.json | `810aa85ef10af16bb0b7120f78f16f6983d84d4054ae0ea6e69ef80e77456d7d` |
| native-kit-40/kit-native-r1.log | `13dbeea0a2a34ffb4e57779dc1d23d51a985575e207da470e728683ab11f8038` |
| native-hanlin13-notebook12/consumer-native-proof-manifest.json | `4ed911fb4ab75081e7c08e43aa7809f1c24ffea8b9ee461fda0121eecc5fa75c` |
| native-hanlin13-notebook12/hanlin-native-r1-result.json | `530ec5ae127ce61aa7c7de89118ccf5d4cc2d2f2178130106d4aa534f5650f20` |
| native-hanlin13-notebook12/notebook-native-r2-result.json | `782faebaec418709c0c82de97ba2d7632f1ee7206f9585b8eacc8436e646d395` |

P2's encrypted offload remains failed/retained after Drive403 quota errors in the inspected packet. No successful archive cleanup is inferred. Historical Zayit producer/archive/extraction provenance is distinct from current framework bytes, real search and installed-corpus acceptance.

## Ownership and remaining product gates

- [Unified PRO-01](https://app.asana.com/0/0/1221089653672602) retains its store/history/presentation work.
- [Unified PRO-02](https://app.asana.com/0/0/1221075583825090) retains Kit/providers/consumer contributions.
- [Unified PRO-03](https://app.asana.com/0/0/1221075810967698) owns this external bridge and coordinated program intake.
- Original central Hanlin main/SDK/release and original Session/Host/account authority remain with their existing owners.
- Original OTZ installer/reader and Unified Documents editor/storage/final publishers retain their scopes.

The current OTZ/Maktabah App coordination inbox is [1221080522033008](https://app.asana.com/0/0/1221080522033008). It preserves the original Maktabah App and following Hanlin priority. A later P2 package-slot request is not an allocation for the new Hanlin application candidate.

Actual trusted identity/cutover, signed shared App Groups, installed corpus and original checked publication/rollback, model-authorized durable editor writes, physical app/Hanlin/app kill-and-relaunch, composed native regression and release gates remain open. Parent tasks are not marked complete.
