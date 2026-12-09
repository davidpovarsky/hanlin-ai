# Original RadarChart / Series metadata source cut

This cut adds two descriptions to the existing `OpenUIComponentMetadata` mechanism. The pinned react-ui 0.18.9 schema, native catalog and renderer, and local gallery already support RadarChart and its Series data children. The existing gallery requires a metadata definition before offering its original “Use as design reference” callback; Studio carries that same definition and provenance without converting it to a different runtime.

Only the original metadata file and its original test file change, on a fresh branch from accepted Table commit `e7d5be93f07e7e0942ea6f071313d190d8651f91`. All 20 earlier definitions/order and four authenticated resource tuples remain intact.

RadarChart describes required `labels: string[]` and the original `series` child list. Series describes required `category: string` and `values: number[]`, and is explicitly child-only. The existing native legend/disclosure remains local presentation state; no new state, binding or action is advertised. Original numeric and array schemas gain no plot-specific bounds. Native nonnegative/equal-length/three-axis plot eligibility and its full-data fallback are unchanged; these metadata tests do not qualify rendering or cross-renderer parity.

The two necessary existing aggregate memberships are extended, and two contract methods/six cases are added to the original suite. All 11 methods/22 authored cases are **NOT_RUN**. The actual checks here are source reads, five full-file reversals and a clean product diff-check. No Swift, native, test, resource helper, generator or Mac operation was performed.

The current TaskWorkspace source remains the original d7f adapter. Its historical 27-case contract acceptance does not qualify mounted Hanlin UI; that separate gate remains open. No TaskWorkspace, A2UI, Cartesian/other chart, renderer, profile, catalog, Studio or resource source changes are included.

`Readset/` retains the exact pinned schema/native/gallery/Studio source and fresh bounded Asana authority. The connector exposes at most 50 comments; no complete-story-history claim is made. `REVERSAL.json` carries the exact five edits; `SOURCE-CHECKS.json` and `TEST-LEDGER.json` distinguish source verification from execution.

Root owns integration and every actual native gate. Independent source peer was requested from Source; the immutable PLAN records its state at this freeze. Any later peer receipt is a separate artifact. No commit or push is part of this source handoff.
