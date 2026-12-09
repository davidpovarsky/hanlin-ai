# Tabs metadata for the existing gallery and Studio

The original0.18.9 catalog, native renderer and gallery already implement Tabs. The original metadata accessor exposes16 form/control definitions, so its existing gallery detail cannot offer Tabs or TabItem as a Studio design reference. This cut adds only their descriptive metadata and an affected contract regression in the existing test file.

## Product scope

Two original files only, on `ca1db73d3f93da56edf1f110700d39958755c902`, branch `hanlin/tabs-metadata-20261209-3be487f3`:

- `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/OpenUIComponentMetadata.swift`
- `Packages/HanlinPresentationSDK/Tests/HanlinChatUITests/OpenUIComponentMetadataTests.swift`

Tabs has an `items` list child slot. TabItem has required string `value` and `trigger` data, plus a `content` list child slot. TabItem joins the existing child-only set. Its value is the original item identity, not a state binding. Both descriptions keep empty actions/bindings. Original schema and renderers continue to own selection, content types, requiredness and topology.

The existing gallery callback and Studio serialization/explicit Continue path consume this addition without product changes. This is a design-reference description, not a new catalog registration, renderer, TSX adapter or Snippet capability. All16 old definitions, four complete asset tuples, cache and resource bytes remain exact.

## Validation

`SOURCE-CHECKS.json` records an executed read-only byte/scope check: four reverse replacements restore the two complete originals; all16 descriptor bodies/order and all four tuple blocks remain exact. Git product diffcheck passed. These are source checks, not Swift test results.

The original six test methods/seven authored cases remain; the exact child-only expectation gains TabItem. One new method runs over original and torah when the original Swift suite is executed, giving seven methods/nine authored cases in total. **All Swift tests, compiler, mounted UI and native acceptance remain NOT_RUN.** No mock parser or alternate test harness was used to claim their results. GCP Swift availability is observed only in the source-check receipt, without invocation.

## Evidence and handoff

`original/` and `source/` contain whole source bytes; PRODUCT.patch is the actual Git delta. The original schema and consumer readset is frozen separately at `H/presentation-tabs-metadata-gap-audit01` (manifest e1dc1bee). `upstream/` includes the exact read0.18.9 Tabs schema and implementation used to constrain this metadata. Source is the assigned independent reviewer; root owns integration and all native execution.

The new worktree's initial no-checkout index setup failure is preserved under sibling `setup/`. It was reconciled before any source edit using original Git read-tree; no existing worktree or tracked file was deleted or reset. Sparse omission is not evidence of missing source in Git.
