# Original OpenUI native selections and polar charts

This unit adds native mappings for the existing `Chips`, `ChipItem`, `OptionCards`, `OptionCard`, `RadarChart` and `RadialChart` names. The original `openui.original@1` and `hanlin.torah@1` schemas, parser, evaluator, state owner, actions and public Swift initializers remain the integration boundary. No new component grammar or model-visible catalog is introduced.

## Selection behavior

The native controls project the evaluated item list into adaptive native buttons. They retain the original item identities, per-item disabled flag, streaming disablement, scalar single-selection and array multiple-selection shapes. Empty item identities remain omitted. Each selected control exposes a localized accessibility value, selected trait and a minimum 44-point target.

The finite value/default projection follows the pinned `@openuidev/react-ui 0.18.9` selection helpers (MIT). Existing form keys and `{ value, componentType }` wrappers stay in the original `NativeRuntime` store. No second form store or independent binding evaluator is added.

| Situation | Existing semantics retained |
| --- | --- |
| Single selection | String value; toggling it off sends the bridge representation of the original `undefined` clear. |
| Multiple selection | Ordered string array; adding and removing an item preserves the remaining order. |
| Untouched default | Normalize to the original scalar/array shape, hydrate only after streaming completes, and suppress an implicit external state callback. An explicit commit or action can publish the actual snapshot. |
| Missing value versus stored null | A missing value is eligible for the original default hydration. Initial explicit null is not rewritten as missing; the display normalization can still show its default. |
| Single default cleared by the user | The direct original undefined-value effect can re-apply a default. The existing state wire serializes undefined as null: a confirmed host null snapshot remains null in the actual form payload, while display normalization can still show the default. These are distinct boundaries. The original React store subscription can also publish a later default rehydration. The mounted caller-round-trip test therefore compares the action to the latest observed same-generation caller snapshot at the actual submit boundary, without assuming that the first null update is final. That native consistency check remains an Apple acceptance gate. |
| Required field | Use the existing core validator with the same scalar/array validation projection as the original React field. Empty required selections prevent the original primary submit action. |
| Source refresh | An unchanged already-hydrated local selection default does not become a new persistence event. Actual changed declared state still emits through the original callback. |
| Pending input | The original Swift pending-value overlay, edit/event sequence, state acknowledgement and generation boundaries remain in use. |

Option card Markdown and image children use the existing native child routes. Local preview therefore retains its link stripping, URL-image acquisition suppression and dedicated canonical action callback. The optional original `Icon` component remains explicitly unsupported in native mode; it is not advertised as supported or guessed from an unrelated icon library.

## Chart behavior

Both mappings use evaluated labels and numeric series only. They have native polar drawing, local legend toggles, semantic fonts and an accessible complete data table. A legend toggle changes presentation state only; it cannot mutate a form, invoke an action or acquire a resource. Values changing within the same labels/series identity retain local legend choices.

Radar plots require at least three string labels, unambiguous series names, matching dimensions and finite nonnegative numbers. Radial plots require matching string labels and finite nonnegative numbers. Other supplied data remains in the complete data table with a localized explanation. Missing cells remain missing; negative, pending or malformed values are not converted into fabricated zeros. Empty inputs show the localized empty state.

The radial scale comes from the largest visible supplied value. Values such as 25 and 50 have lengths in a 1:2 relationship; they are not assumed to be percentages. A supplied zero remains zero. Radar values use the actual largest visible series value. No sample series is used. Entrance animation is disabled, consistent with the original generated chart configuration.

Finite chart values use the view's actual SwiftUI locale with 1–17 significant digits. Nonzero magnitudes below `0.0001` or at least `1e12` use scientific notation to keep the text bounded without rounding a supplied tiny value to zero. Ordinary integer fixture labels remain unchanged. The table's visible text and accessibility value use the same formatter, as do radial legend values. Missing and nonnumeric cells retain their existing representation; the stored numbers, chart geometry and OpenUI wire are unchanged. This policy is confined to the new polar chart rather than changing the shared `PresentationValue` display behavior.

## Reproducible source and generated assets

Run the unchanged `Scripts/OpenUI/build.mjs` with the exact existing lock and an explicitly resolved local esbuild binary. The four changed outputs are the bundled `bridge.js`, catalog manifest and the two generated prompts. Other generated resource files must remain byte-identical. Native support is added only for the six implemented names; the original schema/catalog identifiers stay unchanged.

The source audit records pinned helper hashes, package/lock hashes, generated output hashes and actual test commands. Tooling is private to the isolated author worktree; no dependency directory, temporary build module or evidence staging file belongs in the commit.

## Verification and acceptance boundaries

The new Node suite runs the actual original library parser/evaluator, original `NativeRuntime` and shipping bridge. It covers native support metadata, the pinned helper oracle, local untouched defaults, streaming, null/missing distinctions, form namespaces, required validation, single clear/default re-application, actual chart data, delayed edits/stale generations and strict-preview child/action behavior. Source-derived fixtures never stand in for native rendering or network observation.

Because `native-runtime.mjs` changes, the original input-order and local-preview suites are affected and must run with the new unit. Unrelated accepted suites do not need repetition.

The authored `OpenUINativeSelectionChartTests` suite has distinct evidence levels:

- Pure Swift selection/data/geometry projections and finite numeric display boundaries with explicit locales.
- Ordinary public SDK block mounts with real profile, message state, part and bundled WK assets; default locality, explicit commit behavior and an actual canonical native form action delivered exactly once to the dedicated preview callback.
- Actual original React DOM controls in WK for clear/action caller-round-trip consistency, disabled item and multiple selection. The test records original Swift state callbacks and completion of the original update call, then captures the latest same-generation caller snapshot and activates the existing submit button in one JavaScript turn. Update-call return is not described as a React render/effect acknowledgment. The resulting action must match that independent snapshot exactly; an unsynchronized mismatch fails with its trace. Without a default, the observed echo and action must contain explicit null. With a default, the observed boundary is restricted to null or the actual default, and default-aware selection remains checked. No universal hydration settlement is claimed.
- Actual public native OptionCard image child with a mandatory observed live URL request and zero corresponding preview requests. If the platform loader cannot be observed, the test fails rather than claiming zero acquisition.

The original-app `HanlinOpenUINativeSelectionChartUITests` uses the existing metadata-only agent fixture, editor and Home preview in English and Hebrew. It exercises real native button taps, default/required/single/multiple behavior, disabled items, selected accessibility values, actual chart values and local legend state, portrait/landscape/portrait, retained editor draft and cancelled unsaved configuration. It adds no provider or alternate screen. The actual fixture is a Debug/HANLIN_TESTING route, not a Release-fixture claim.

Apple SDK typechecking, original native test host membership, WK/runtime execution, iOS/macOS presentation and screenshots remain **NOT_RUN** until admitted and executed by the integration owner. Linux parsing and Node passes are never described as native acceptance. The final evidence packet records actual portable results separately from these pending gates.
