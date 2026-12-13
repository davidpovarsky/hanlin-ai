# NaturalLanguage input admission

This leaf adds trusted input bounds to the original `HanlinNaturalLanguageRequest`
and `HanlinAppleNaturalLanguageService`. It retains all 16 original operations,
request key sets, results, UTF-16 scalar-boundary validation, null/foreign-field
rejection, native engines, model availability, asset-request behavior and cancellation.

## Trusted policy and entry points

`HanlinAppleNaturalLanguageInputBudget` is a `Sendable` Swift value. It is not
`Codable` and is never read from request JSON. The host can explicitly provide a
different positive, representable policy. A caller cannot expand it by adding JSON
fields, and invalid policies fail before request processing.

| Standard bound | Value | Accounting |
| --- | ---: | --- |
| One semantic string | 1 MiB of UTF-8 | Text, comparison text, identifiers, language keys, labels and surface forms |
| All semantic strings | 8 MiB of UTF-8 | Every occurrence counts, including repeated values and repeated gazetteers |
| Compiled gazetteer data | 16 MiB decoded | Separate from semantic strings; encoded length and exact decoded bytes both checked |
| Collection elements | 65,536 cumulative | Every array element and dictionary entry, including vectors, nested gazetteer forms and repeated collections |
| Request JSON | 128 MiB of actual UTF-8 | Checked before `Data` or JSON parsing; canonical typed serialization checked as well |

The old public symbols remain source-compatible and forward to `.standard`:

```swift
HanlinNaturalLanguageRequest.decode(_:)
HanlinNaturalLanguageRequest.validate()
HanlinAppleNaturalLanguageService.execute(_:)
HanlinAppleNaturalLanguageService.dominantLanguage(in:)
```

Explicit trusted overloads add `inputBudget:`. The original optional synchronous
`dominantLanguage(in:)` returns `nil` when standard admission rejects input. Its
new throwing overload distinguishes that failure from an absent language result.
Accepted text reaches the same original `NLLanguageRecognizer` helper directly;
this synchronous route does not serialize JSON or create a second analyzer.

The public host pre-parser seam is:

```swift
try HanlinAppleNaturalLanguageInputBudget.standard
    .validateWireByteCount(parametersJSON.utf8.count)
```

The selected original request decoder still applies complete request validation.
Central `AppleNativeTool.swift` and `HanlinSystemServicesBroker.swift` hooks belong
to the integration owner and are outside this five-file leaf.

## Admission order and original behavior

The JSON entry first validates the policy and actual UTF-8 wire byte count. It then
uses the existing Foundation `JSONSerialization` and `JSONDecoder`, retaining the
original top-level and nested-field validation. There is no alternate parser.

The typed entry validates string, binary and collection admission before
`JSONEncoder`, collection grouping/copying, Foundation Base64 decoding, native
model lookup or native analysis. Cumulative accounting compares each next count
with the remaining allowance before adding it, preventing integer overflow.
Base64 expansion is checked as `ceil(bytes / 3) * 4` without evaluating `bytes + 2`.
An unrepresentable encoded allowance is an invalid trusted policy.

Compiled gazetteer Base64 is deliberately excluded from the semantic-string
counter. Its separate encoded-length bound runs before the unchanged strict
`Data(base64Encoded:)`; actual nonempty decoded data is checked before
`NLGazetteer(data:)`. Padding can produce different byte counts for the same
encoded length, so both checks are necessary. The internal input-only encoder uses
`.withoutEscapingSlashes` so legal slash-heavy Base64 is not charged as an optional
serialization expansion at an exact canonical wire boundary. No outbound result
codec is changed. Actual incoming JSON bytes, including caller-supplied escaping
and whitespace, still count toward the wire limit.

The original validation and execution paths each decode compiled gazetteer data.
Both decodes now apply the same admission checks. This leaf does not claim a
single decode or retain a second compiled-data cache.

Each async invocation checks cancellation before validation and retains the
original per-invocation worker, cancellation object and native recognizer/tokenizer/
tagger/embedding lifecycle. This leaf adds no download, model installation, file
snapshot, storage, renderer, permission prompt or persistent registry.

## Verification scope

Source `610d578329bc4ce9f73bdff397c8799951a57cf1` completed the new
`HanlinAppleNaturalLanguageInputAdmissionTests` suite: **16 methods / 43
executions PASS**, with zero failures and zero skips. The actual Mac2 phase ran
13:53:56–13:54:43 UTC on 4 December 2026, using Xcode 27.0 (27A266a), Apple
Swift 6.4 (`swiftlang-6.4.0.34.1`, `clang-2100.3.34.1`), and the native
`arm64-apple-macosx27.0.0` target. The cases exercise:

- Invalid/overflowing trusted policies and the public exact wire boundary.
- Oversized malformed JSON rejected before its parser, exact Hebrew/combining/
  emoji UTF-8 boundaries, aggregate repeated values and cumulative collections.
- Vector and text rejection before the original encoder's nonfinite-value error.
- Independent compiled-data allowance, encoded versus decoded Base64 boundaries,
  actual Foundation validity parity and slash-heavy canonical wire equality.
- No serialized policy grant and exact old public function symbols.
- Actual native tokenization preserving original UTF-16 geometry, native gazetteer
  compile/reopen at the exact binary allowance, the original legacy recognizer,
  and cancellation before both policy validation and native entry.

The gate compiled the complete original four-module dependency closure:
HanlinPlatformContracts, HanlinScriptContracts, HanlinScriptServices and
HanlinScriptDeviceServices. It selected only the new suite through the original
SwiftPM runner with two compiler jobs. All 225 manifest files were hash-verified
before and after execution; there was no source drift. An independent plain-import
client then typechecked the existing and new public symbols against the actual
built module, with exit code zero. It did not use `@testable` or replacement types.
Existing NaturalLanguage, Resource, Vision, PDF and other native suites were not
replayed. The existing SoundAnalysis weak-capture warning was retained in the raw
log and was not modified by this leaf.

The exact source tree is `c28dad3ddecb2b8f1853221dd68994553689f5c9` and its
225-file manifest SHA-256 is
`91f844db366d344c6080de3bf3badffefb30d50c8802503b6b95abee0464a24f`.
The raw native log SHA-256 is
`e6933dec04effb471a1582923fecd57bcb37916a01cb837945fb1bb97ba08f00`.
The closed 290-file archive contains exact sources, built products, original
commands, compiler identities, raw logs and the own-workspace lock-release receipt.
Its SHA-256 is
`d4b11986bb1dd6dd07a3bb923008c1344d38d30fb61f9e25294f62d5d5351ad2`.
Custody verification and the original encrypted archive receipt remain separate
from test acceptance. The documentation successor changes none of the four
tested Swift files and retains the original 610d source attribution.
The first encrypted offload attempt returned a Google Drive rate-limit error;
its failure is retained. Both the Mac2 archive and the independently verified
GCP copy remain intact. Any later qualified offload result is a separate custody
receipt and does not replace that failure or rerun the native gate.

These are input admission bounds. They do not establish a bound on native model
memory, output accumulation, execution duration or overall process memory. The
existing caller-selected `maximumCount`, native embedding dimensions, supported
models and explicit asset requests retain their original behavior. The initial
wire parse can allocate within the admitted wire size before typed collection
admission; no streaming JSON or zero-allocation claim is made. App/Tool/Host UI,
physical device, live model downloads and release acceptance remain separate.
No iOS Simulator, permission prompt or full App/Host/UI gate was executed for this
leaf. No model asset was installed or downloaded during the focused native gate.

## Ownership and source provenance

The isolated leaf starts at `ac53044fc7765c3979ee7e331a507b184c901698` on
`hanlin/completion-natural-language-input-a88b616f`. Only the existing
NaturalLanguage Contracts/Service, new InputBudget/InputAdmissionTests and this
document are owned. Root retains central Tool/Broker/catalog and publication.

Fresh ownership evidence is under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/natural-language-input`.
`OWNERSHIP-03.json` inspected the actual worktrees, refs, Heartbeat and both Macs;
44 inaccessible or removed worktrees remain UNKNOWN. The prior two contract
variants only differ in already-fixed scalar/null handling and contain no input
budget. `ALLOCATION-01.json` is the original root's exact five-path allocation.

The immediate pre-write census is `OWNERSHIP-05.json`. A transient sparse-index
status in the newly active Agents/MiniApps worktree was independently checked in
`FOREIGN-INDEX-06.json`: its NaturalLanguage index blobs were unchanged, its
scoped diffs were empty, and its actual edits belonged to Workflow UI. That owner
and all 44 unknown worktrees remain distinct from this leaf.

Final source identities, the unchanged tested Swift blobs and exact five-file
scope are recorded in `SOURCE-VERIFIED-22.json`. Native acceptance is recorded in
`NATIVE-ACCEPTANCE-01.json`, with the original job result and raw log alongside it.
`NATIVE-CUSTODY-VERIFIED-01.json` records the verified GCP copy;
`REMOTE-ARCHIVE-01.json` records the independent original archive operation.
The source profile, products and all prior receipts are retained.
