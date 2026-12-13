# Original rich Share AppIntents keys and translations

This source-only proposal closes the precise projection gap in the existing rich Share composition. It appends the original donor's 34 missing AppIntents key literals to the current generator and appends 31 missing donor translation entries to the already-reviewed canonical catalog. It creates no new generator, translation, runtime, or test harness.

## Exact composition boundary

| Path | Required preimage | Proposed postimage |
| --- | --- | --- |
| Scripts/SDK/generate_app_intents_resources.py | c685d1b7e59a15f42f104ae3cf36e6e8cf0a1750 | 1782c5ab16191537e5692bf27b64ffcffee1a6a8 |
| Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings | 93790f77fec58b55dc38edd2f2cd3624004f95c1 | 9de4adaf7d5559f797c45a19eb2451c3cf2f5597 |

The catalog preimage is the frozen resources2 proposal, source da2b1b0e96cdbd605b617967ee62434389e08939 and independent peer 1e39f3b06ef5d23bb9bbff6755337b29249fcb80. It is not asserted to be the live PR68/Main catalog. Root's separate 51-path map must first supply that exact preimage; this additive overlay follows it. The seven receiving PR68 paths and all other proposed source changes remain outside this packet.

## Original source and behavior

The donor is immutable 48f747530cf03290b1a72fce9a4b0ecbbb940050. Its projector cdc8f115f23a9711b3162443e1aa542dbdf4f937 supplies every new key literal. Its canonical catalog 56d0735a5dfbb78de140a9e729b88f7a633663cd supplies every new raw translation entry, including original en/he/zh-Hans values and metadata.

The current projector has 125 unique keys. The donor has 103; 34 are absent from the current selection. Among those 34, the existing proposed catalog already contains MiniApp, Try again and Value. Their current entries are preserved. The other 31 complete donor entries are appended without reserialization of the existing catalog.

The result has 159 unique selected keys and 1,535 canonical catalog entries. All 125 current selected keys retain their original order; all 1,504 existing catalog entries retain their complete raw bytes and relative order. No existing value or top-level metadata is replaced. The entire 3,174-byte original function/main suffix is exact. Original render(), render_shortcuts_host(), main(), error ordering and writes are unchanged.

The new original strings cover Get-result, request-cancellation, native snippet and Prepare-Share surfaces. The reused Prepare and Get intents explicitly name the HanlinAppIntents table. Successful generation with the former 125-key selection could not establish coverage of these strings.

## Proof and limits

COMPLETE-INVERSE.json records the two complete insertion strings, exact UTF-8/UTF-16 coordinates, whole preimage/postimage identities and every donor literal/raw-entry span. SOURCE.patch is a strict two-hunk patch with 736 inserted lines and no removed lines; whole forward and reverse application are verified as data. The catalog hunk's textual alignment is not a different semantic edit: the complete 21,380-byte insertion inverse proves all prior bytes are retained.

The static JSON checks establish no duplicate top-level catalog key and confirm translated, nonempty en/he/zh-Hans values for all 159 selected keys. These checks analyze source data. The original Python generator has not been executed, imported, syntax-checked or compiled here. No baseline/candidate test result is claimed.

Root has separately reported successful original inventory/reachability generation at PR70 and actual absence of Swift/Swiftc on the GCP PATH. Those observations do not accept this new source. The original regeneration recipe is c3972a685203a52e62253de73413b0525754b7f1; exact writer scope for the Root-to-Main/SQC join is 4604460c5d6031c6fd429053b79d029a5a2179c2.

## Remaining actions owned elsewhere

Root/Main/SQC still own receiving-source adoption and the actual composite identity. This packet is suitable for source review and later exact composition only. It does not update a tree, commit, ref or checkout.

Do not write AI_HLY/AI_HLY.swift, HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings, root Package.swift, the unified provenance receipt, project.pbxproj or compiled OpenUI assets from this packet. Those are outputs of the original separately qualified generators. All generation, resource compilation, AppIntents extraction, Apple tests, UI/Share/Shortcuts and native outcomes remain NOT_RUN.

Share separately owns the remaining eight absent tests, three existing test compositions, original waitForResult and public-cancellation source prerequisites. This packet does not alter those scopes or weaken any fixtures.
