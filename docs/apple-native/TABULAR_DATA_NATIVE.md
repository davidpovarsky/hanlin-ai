# Original Apple TabularData service

This family continues APPLE-NATIVE-TOOLS-02 (`1221037366220835`) with one original `TabularData.DataFrame` adapter. The native framework reads and writes CSV, stores typed columns, filters and sorts rows, groups/counts, joins and computes numeric summaries. There is no second CSV parser, table store, file service or permission registry.

The complete adapter requires iOS 15.4 / macOS 12.3 because its CSV writer uses the public date-formatter API. Actual SDK execution, compiler, host, UI and device receipts are separate. This source leaf does not change the global catalog, broker, tools or SDK producers.

## Swift boundary and resource ownership

```swift
let request = HanlinTabularRequest(
    operation: .inspect,
    input: .init(csvOptions: .init(columnTypes: ["identifier": .integer])),
    rowLimit: 200)
let result = try await HanlinAppleTabularService().execute(
    request, input: originalHostAuthorizedCSVInput)
```

`HanlinAppleResourceInput` remains the original Host's typed data/file boundary. It is evidence of an already authorized resource, not a new grant. External files reuse `HanlinAppleResourceAccess.snapshot`, including security-scoped and coordinated reads. The operation reads the immutable snapshot and never overwrites the caller's file. The existing snapshot service stages a full copy before the family checks its size; the original Host remains responsible for staging/disk quotas. Memory-bound CSV parsing receives at most 8 MiB.

Each request input has exactly one source: a typed table, `csvBase64`, or the corresponding external typed resource. For an external CSV, `input: {}` (or only `csvOptions`) describes its interpretation; it is rejected if no external input exists. Joins have an independent `right` descriptor and `rightInput`. A resource cannot be combined with inline bytes/table for the same side. JSON URLs, paths and permission tokens are not admitted.

`HanlinTabularRequest.decode(_:externalInput:externalRightInput:)` rejects unknown, explicit-null and operation-irrelevant fields. The Swift service repeats semantic validation for requests built directly in Swift, before calling a native API with type/name/shape preconditions.

## Typed cells and missing values

Tables contain ordered columns with `name`, `type` and `values`. Every non-null value is a string interpreted using the declared column type. JSON null is the only missing cell in this typed representation. This avoids JSON's binary64 integer boundary and preserves native special floating values.

| Column type | Non-null scalar representation |
| --- | --- |
| `integer` | Canonical signed Int64 decimal, such as `"9007199254740993"`; no leading plus/zeros or fractional coercion |
| `boolean` | `"true"` or `"false"` |
| `float`, `double` | Native Float/Double decimal strings, or `"nan"`, `"+infinity"`, `"-infinity"` |
| `date` | Native Date's finite Unix-seconds scalar, within years 0001–9999 |
| `string` | The original string, including an empty string |
| `data` | Canonical base64, including the empty base64 string for empty Data |

For example, this input retains a large integer, an empty string and a missing value as different values:

```json
{
  "operation": "inspect",
  "input": {
    "table": {
      "columns": [
        {"name": "id", "type": "integer", "values": ["9007199254740993", null]},
        {"name": "label", "type": "string", "values": ["", "שלום"]}
      ]
    }
  }
}
```

Native CSV inference remains native. `csvOptions.columnTypes` requests typed columns. In the installed SDK, the direct native `CSVType.integer` decoder rejects `Int64.min`. For explicitly declared integer columns, this adapter composes original native CSV string decoding with original `DataFrame.transformColumn` and Swift's Int64 scalar initializer. This preserves the complete signed range without parsing CSV or replacing DataFrame. The direct-native failure is retained in the receipt, and out-of-range values still fail. Other declared types use their original CSVType. Apple’s default nil encodings include the empty string and several textual markers. Set `nilEncodings: []` when empty strings must remain present. This is an explicit CSV interpretation choice; the typed table codec never conflates null and empty strings.

CSV date parsing uses the original Foundation ISO8601 parser, or `dateEncoding: "unix_seconds"`. Typed dates always use the native Date scalar, independently of CSV formatting. Native Date has Double precision; its returned scalar records the actual native value, not a claim of arbitrary decimal precision.

Declared CSV integers use Swift's Int64 scalar grammar after native CSV decoding: leading signs/zeros are accepted and the result is canonicalized; surrounding whitespace, fractions and out-of-range values are rejected rather than silently trimmed or changed to null. Conversion errors identify the column and zero-based data-row index. This CSV scalar grammar is intentionally distinct from the canonical strings required by the typed JSON table contract.

## Operations

| Operation | Native implementation and admitted parameters |
| --- | --- |
| `capabilities` | Passive API presence, operation list, scalar conventions and bounds; accepts no resources |
| `inspect` | Native CSV constructor or typed `Column<T>` / `DataFrame(columns:)` |
| `select` | `DataFrame.selecting(columnNames:)`; required unique `columns`, preserved requested order |
| `filter` | Original `DataFrame.filter`; one typed predicate on a known column |
| `sort` | Original native typed sort; `column`, optional `ascending` |
| `drop_missing` | Original native row filter, optionally scoped to selected `columns` |
| `fill_missing` | Native `transformColumn` on one known typed column, with a validated replacement scalar |
| `group_counts` | Native `grouped(by:).counts()` and original missing group semantics |
| `join` | Native inner/left/right/full join on known columns of the same native type |
| `statistics` | Original `Column.numericSummary()` for selected or all numeric columns |
| `export_csv` | Original `csvRepresentation(options:)` for the complete admitted table |

Filters support equality/inequality and ordered comparisons for numeric, date and string columns; `contains` is string-only. Booleans and binary data support equality/inequality. Missing cells do not satisfy ordinary comparisons, including `not_equal`; use `is_missing` or `is_present` explicitly. Binary data sorting is not exposed. Native ordering of equal values, missing values and groups is retained, without a custom stability guarantee.

Grouping preserves Apple's result names. The group key `count` is rejected because the native aggregate also uses `count`, avoiding a duplicate-column precondition. Grouping currently exposes counts, not arbitrary aggregate expressions.

Joins require disjoint non-key column names. The native shared key may have the same name on both sides. The boundary rejects other overlaps before entering native suffix/duplicate-column behavior; callers can rename typed input columns explicitly. Returned names include Apple's actual side suffixes even for disjoint value columns; these are not guessed or stripped. Key types must match exactly. Null-key matching is Apple's actual behavior and is tested against the original native call, without imposing SQL semantics.

## Bounds, previews and exports

Inputs admit at most 8 MiB, 10,000 rows, 128 columns and 250,000 cells. Supplied typed scalar strings admit at most 1 MiB each. Native CSV parsing requests the maximum plus one row and rejects any overflow; it does not quietly treat a prefix as the complete input. Invalid or malformed native CSV errors propagate.

Preview defaults to 200 rows and admits at most 1,000 rows / 100,000 cells. Every data result reports `rowCount`, `returnedRowCount` and `truncated`. The preview's typed table is intentionally a preview when `truncated` is true; passing that preview to another call does not reconstruct omitted rows. Retain the original input and request the required operation directly.

Before a join, a conservative cross-product bound includes unmatched rows for outer joins. The adapter also bounds potential serialized byte expansion from large repeated cells before the native join. Some large sparse joins are therefore refused. This is explicit resource admission, not an alternative join implementation. The same conservative output accounting bounds previews and full exports before serialization; it accounts for JSON escaping and base64. The native CSV byte result is additionally checked against 16 MiB.

`export_csv` returns actual native bytes, byte count, media type, extension and full result row count. Its optional table preview may still be truncated; the CSV includes all admitted rows. The original Host can retain these bytes as an artifact and issue its own durable file reference. The family never invents an Open URL or writes to a model-specified destination.

CSV options include headers, delimiter, nil encoding, LF/CRLF and date formatting. The default Unix-seconds date formatter preserves the native Date scalar. Optional Foundation ISO8601 output has the formatter's own subsecond precision, and the result states that limitation. Native CSV quoting/escaping is owned by Apple.

## Numeric summaries and cancellation

The adapter returns Apple's counts, mean, sample/statistical deviation as produced by the SDK, minimum, maximum, median and quartiles. It does not recompute or rename the statistic's mathematical definition. Integer summaries use Apple's Double arithmetic, so large integer summary values may round; original integer-column minima and maxima are additionally returned as exact decimal strings. Nonfinite/all-missing native statistics remain explicit native special-value strings.

Cancellation is checked before resource access, around synchronous native operations and inside native filter/transform callbacks. The framework does not expose an interruptible async CSV/join API; in-flight native interruption is not claimed. There are no external table mutations to retry or acknowledge.

## Verification and remaining acceptance

The focused tests use original native DataFrame/Column calls and real local UTF8 CSV bytes. They cover quoted multiline Hebrew, Int64 extremes, every column type, null versus empty strings, original-file preservation, exact filtering/sorting, selection, missing-value transforms, grouping, four join kinds, native null-key parity, numeric statistics, full CSV export beyond preview, date/null round trips, malformed CSV, scalar/name/type/shape admission and row/byte expansion limits.

The first original native package gate compiled and executed 14 methods / 30 cases: 24 passed, six failed. One failure established the native CSV Int64-minimum decoder limitation; five join assertions incorrectly expected names without native suffixes. Its complete log and original source hashes are retained. The corrected gate selects seven methods / ten cases covering the affected CSV/type/join paths and the new full-range/empty-table boundaries. Other original passed cases are reused; this is not a claim that the corrected source already passed its outstanding gate.

The final handoff records the exact local/public commit mapping, manifest, native job receipt and separate iOS compile receipt. Shared Host/broker/SDK exposure, built-in tool and rich UI presentation, full-app and physical-device gates remain separate and are not inferred from package execution.

## Primary API references

- https://developer.apple.com/documentation/tabulardata/dataframe
- https://developer.apple.com/documentation/tabulardata/dataframe/init(csvdata:columns:rows:types:options:)
- https://developer.apple.com/documentation/tabulardata/csvreadingoptions
- https://developer.apple.com/documentation/tabulardata/csvwritingoptions
- https://developer.apple.com/documentation/tabulardata/rowgrouping/counts(order:)
- https://developer.apple.com/documentation/tabulardata/dataframeprotocol/joined(_:on:kind:)-7u2tw
- https://developer.apple.com/documentation/tabulardata/numericsummary

The installed Xcode 27 public `TabularData.swiftinterface` is preserved with the native evidence. No private API or inferred SDK symbol is used.
