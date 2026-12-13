# Original Share and form localization additions

## Source-only status

This two-resource proposal is based on PR68 commit `e46f792c95dd76c03a966c54d1fa1b260ccc0b1f`, tree `7a2dffaefc515be1a75c62b66ddc1f271cdc754c`. Root explicitly assigned these four additions as a separate future composition on the current resources. No production Swift/JavaScript file, test file, manifest, generated output, branch or ref was changed.

| Existing resource | Current blob | Proposed blob | Entry count |
| --- | --- | --- | --- |
| `Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/RichDocumentLocalizable.xcstrings` | `b66dbc399519781ba7d2a11e1fa255fe5caab9c9` | `b33612fd6ef59ec3abbdb03325273907d5492009` | 7 → 9 |
| `Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings` | `a52f7987f39fb43c47378d1ec7d20c00a71179ce` | `93790f77fec58b55dc38edd2f2cd3624004f95c1` | 1,502 → 1,504 |

The two proposed bodies are 5,035 and 777,945 bytes. The total change is **+2,162 bytes**, solely four exact original entries. Both modes remain `100644`.

## Original values

Every value and entry metadata field comes from the original donor commit `48f747530cf03290b1a72fce9a4b0ecbbb940050`. No translations are invented or normalized.

| Table / key and exact English value | Exact original Hebrew value |
| --- | --- |
| RichDocumentLocalizable — Check the highlighted form fields and try again. | יש לתקן את השדות המסומנים בטופס ולנסות שוב. |
| RichDocumentLocalizable — Form validation is unavailable for this content. Your edits have been kept. | לא ניתן לבדוק את הטופס בתוכן הזה. העריכות נשמרו בטיוטה. |
| Localizable — Waiting for a MiniApp result… | ממתינים לתוצאה מה־MiniApp… |
| Localizable — MiniApp | מיני־אפליקציה |

The two Localizable entries also preserve their original zh-Hans values: `正在等待 MiniApp 结果…` and `迷你应用`. Their source is donor Localizable blob `56d0735a5dfbb78de140a9e729b88f7a633663cd`. The Waiting entry retains the donor's absence of an extractionState field; MiniApp retains `extractionState: manual`. All supplied string units remain `translated`.

The two form-error entries come from donor RichDocumentLocalizable blob `b33612fd6ef59ec3abbdb03325273907d5492009`; both retain their original manual extraction metadata and en/he localizations. The current seven entries already match the original donor. Adding only these two entries produces the same whole donor body, proven by the insertion inverse; no older whole catalog was substituted without preserving the current content.

## Exact source-to-resource mapping

- The proposed original `OpenUICommitScope.swift`, blob `17754de0fb00194f7a9bb0aa9c8f3d81184dc64c`, supplies both error keys through `HanlinLocalization.resource(..., table: "RichDocumentLocalizable")`.
- The original optional Share controller `de877baa299240b2cb3511f2968ff813af2a7491` uses `String(localized: ..., bundle: HanlinLocalization.bundle)` for the Waiting label and MiniApp navigation title, without an alternate table. These belong to the default Localizable table.
- Current `HanlinLocalization.swift`, blob `42cd9a756ffafa173c74f54e131b670428d12e19`, exposes `Bundle.module`. Its resource helper forwards the exact caller table and locale and binds the resource to that bundle URL.
- Current canonical `Packages/HanlinPresentationSDK/Package.swift`, blob `c0e7dd3ccb68102040d047e736f75819bb253407`, declares the HanlinLocalization target with `.process("Resources")`.
- Current generated root `Package.swift`, blob `d1ef4fa493225e50202b9cc230ecda236214d6c8`, also declares HanlinLocalization at `Packages/HanlinPresentationSDK/Sources/HanlinLocalization` with `.process("Resources")`.

These are source mapping checks, not an observed compiled bundle or rendered localized UI. The form source and optional Share caller are separately proposed source, not claims of PR68 adoption. The five-file form/callback packet remains frozen at source receipt `313da61615982ef8ef221a8104a3276a44e18c3d`.

## Preservation and evidence

Both complete original catalogs were read and parsed. Every one of the **1,509 existing entries** retains its entire raw property body, value, and order relative to the other existing entries. Top-level metadata remains byte-exact, including RichDocumentLocalizable's `sourceLanguage: en`, Localizable's `sourceLanguage: zh-Hans`, and both `version: 1.0` values. No key is overwritten or duplicated.

The complete inverse has two insertion groups; the strict patch has two hunks. Whole forward and reverse checks reproduce both current and proposed bodies. Current path/mode membership and six immediate directory hashes were authenticated from immutable Git metadata.

- Complete inverse: `f9535828c4394157f1d0853c423b8c08088dfc74`
- Strict two-hunk patch: `b97a6a561aaf04dbb224bef0c4d38e9ec44b2bfe`

Resource compilation, generator execution, localization tests, mounted/native UI checks, owner adoption and Git integration remain **NOT_RUN / pending**. The sixth RichDocumentCommit test file is untouched and remains held for its separate Main owner join. Root owns composition with the current graph and original resource build.
