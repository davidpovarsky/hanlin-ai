# Tabs and TabItem descriptive metadata

This publication contains the two-file source extension reviewed against the existing react-ui 0.18.9 schema. The native renderer and gallery already contain Tabs. The change exposes its description, and its child-only TabItem description, through the existing metadata accessor so the existing gallery and Studio design-reference path can use them.

## Product change

- Tabs describes its `items` list child slot, with no new resolved selection data.
- TabItem describes required string `value` and `trigger`, its `content` list child slot and the existing trigger label. It is child-only.
- Both retain empty bindings and actions. Original schemas and renderers retain selection, child type, requiredness and topology authority.

All 16 prior definitions and their order, all four resource tuples, loader/cache behavior, original catalog IDs and existing gallery/Studio code are preserved. This change does not add rendering, TSX or Snippet support.

## Source and review

Authoring base: `ca1db73d3f93da56edf1f110700d39958755c902`.

`Source/` retains the complete frozen source cut and original byte reversals. `Readset/` retains the source/consumer/authority readset. `Peer/` retains Source's independent review and checks byte-exact. The earlier `Source/PLAN.json` peer-pending field is historical; the completed peer is `Peer/REVIEW.json`, SHA256 `cec258af1db71473085e6682bddbaf8f989187f70356e11d192dd4f76b06c33d`.

The actual source checks verified four reversals, all old definitions and resource tuples, and the exact two-path Git diff. The independent peer found no blocking source issue. Both modified paths are outside the frozen A2UI 837 input paths and 14 authored paths; packet03 remains unchanged. That membership check is not a native qualification of the new source.

## Test status

The original six methods and seven authored cases remain. The existing exact child-only assertion adds TabItem. One new method has original/torah arguments, yielding seven methods and nine authored cases in the affected Swift suite.

**Swift compilation, all Swift tests, mounted UI and native acceptance are NOT_RUN.** There was no Mac allocation, test replay, generated asset change or new runtime harness. A later native gate must use the integrated source and original `HanlinChatUITests/OpenUIComponentMetadataTests` suite.

The initial empty-index setup incident and source-read method corrections remain preserved in their original evidence. The full 2,691,217-byte empty-index status is retained at the durable GCP path recorded in `INDEX.json`; no existing worktree or source file was deleted.
