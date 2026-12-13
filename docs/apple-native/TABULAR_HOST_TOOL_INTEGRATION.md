# Original TabularData Host and tool integration

## Scope and current source

This extends the original native TabularData leaf5b18a929 into the existing global Apple catalog, HanlinSystemServicesBroker, AppleNativeTool and HanlinComposerConfiguration. It does not add a table engine, CSV parser, runtime, file store, renderer or authority. Original DataFrame processing, scalar semantics and admission limits are unchanged. The shared Host input channel already carries ordered resources; no Host protocol or SessionOwner modification is required.

## Binding and authorization

HanlinAppleTabularHostRequest is a pure adapter to the original HanlinTabularRequest decoder. Every non-capability operation supplies input; join also supplies right. Each side has exactly one typed table, inline csvBase64, or an object containing optional csvOptions backed by a separately authorized resource. Only external sides consume resource slots, in left-then-right order. Two inline sides need zero handles; inline-left/file-right uses resource0 for right; file-left/inline-right uses resource0 for left; two files use0/1. Surplus, missing, malformed, path-bearing or operation-mismatched inputs are rejected before attachment resolution. Self-joins may legitimately use the same authorized handle twice; the adapter does not invent an identity restriction.

The Host keeps original operation/capability checks and caller identity, then rechecks after native work. The builtin validates the complete native contract before resolving the existing attachment registry and retains the original lease/revocation handling. Runtime catalog exposure is projected from the actual original caller context. Discovering a descriptor is not a grant.

## UI, configuration and actual files

The original NativeUI cards and lists present rows, types, total/returned counts, native statistics and explicit truncation. Numeric-summary labels and precision explanations are localized; internal precision identifiers are not presented to the user. Missing values and empty strings have separate localized labels. Int64 and other typed scalar strings never pass through binary64 for display. Date type labels identify the native Unix-seconds representation; complete typed output stays in the original result store. No new table block or Presentation renderer is introduced.

Composer controls cover preview row limits, ascending sort and separate first/second CSV header/delimiter options. Optional booleans use the original three-state choice control (From your message/Yes/No), so an unset configuration does not display false while native CSV/sort defaults are true. Explicit false is preserved; unset/default model choices leave original parameters intact. CSV options merge with existing type/nil/date choices. Second-input settings apply only to joins, sort settings only to sort, and capabilities ignores data configuration. CSV controls cannot reinterpret a typed table.

CSV export uses the actual complete admitted native result, rather than the bounded preview. The tool verifies media type, extension, byte bound and decoded byte count, then retains bytes through the original scoped Host file service. Preview/share references exist only after that write succeeds. A later presentation/storage failure preserves the original native response under the existing nonretry path. No inferred URL, output path from JSON or source-file overwrite is introduced.

## Verification status

- Native Tabular leaf initial actual gate:24PASS/6FAIL/30. Its source corrections remain frozen at5b18; the focused7methods10cases and iOS compile are still NOT_RUN. Earlier22unaffected cases are preserved at their original inputs, not renamed as fresh success.
- New pure Host binding suite:5methods17planned executions, NOT_RUN. It covers all four join source combinations, single-source options, exact resource counts, malformed/unknown/path/null contracts, capability no-resource semantics and exact integer/missing transport.
- New original App suite:8methods8planned executions, NOT_RUN. It covers exact/missing/empty previews, malformed shape, Composer merges and irrelevant fields, rejection before attachment I/O, native/builtin catalog parity, actual counts/no invented file references typed-table configuration rejection, and untouched three-state settings preserving native/model defaults.
- Portable Swift6.4.3 grammar checks are recorded separately under native-continuations/TABULAR-PORTABLE-PARSE-*.json. They are not an Apple typecheck, native/App/UI run or performance measurement.
- Original AppleNativeLocalizable resources add61EN/HE keys (375total), including readable numeric-summary labels and precision explanations. New resources remain xcstringstool pending. Prior1590 source288-key compile proof remains historical and is not transferred to these additions.

The original shared Mac queue and SDK producer/consumer ownership are preserved. Formal component/App request:Asana1221156973891604. Public40cac is an earlier frozen source tree and does not include this successor until a new exact publication receipt is recorded.
