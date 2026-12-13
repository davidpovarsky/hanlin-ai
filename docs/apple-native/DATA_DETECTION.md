# Foundation data detection

This family completes the explicit DataDetection portion of APPLE-NATIVE-TOOLS-03 (`1221037587993893`) using Apple's original `NSDataDetector`. It complements the existing NaturalLanguage engine and reuses its `HanlinNaturalLanguageRange`; it does not implement another tokenizer, date parser, phone parser or URL recognizer.

## Scope and source ownership

Six new files provide native contracts, the native service, the family catalog fragment, original Host request admission, focused native tests and this document. The isolated branch is `hanlin/completion-data-detection-a88b616f`, based on `4ac9d68ffd4008accb7a689dbb5b3b2af8544afc`. Global catalog registration, central Host/tool dispatch, UI and localization remain with the integration owner.

Before allocation, the 4 December 2026 census read Asana/HB and actual sources: 212 registered worktrees, 1002 local branch refs / 987 distinct HEADs and 1086 unique shared Swift blobs. No shared DataDetection implementation or dirty claim was found. Five Git ownership mismatches were resolved by direct source reads without changing Git safety settings. Both Macs' current source/job inventories were also checked. Missing old worktrees are recorded explicitly; they were not treated as evidence that an active task had ended.

## API

```swift
let request = try HanlinDataDetectionRequest.decode(
    #"{"operation":"detect","text":"שלום 👋 https://example.com/","types":["link"]}"#)
let result = try await HanlinAppleDataDetectionService().execute(request)
```

| Operation | Contract |
| --- | --- |
| `dataDetection.capabilities` | Passive checking types, UTF-16 encoding, actual service bounds and absence of locale/reference-date/open actions. |
| `dataDetection.detect` | Caller text; optional checking types, original `rangeUTF16`, match offset, page limit and serialized result byte budget. |

The five public native checking types are `date`, `address`, `link`, `phone_number` and `transit_information`. No spelling, grammar or regular-expression checking type is added to NSDataDetector's supported set. Missing `types` selects these five. An empty selection or duplicates fail admission.

The Host seam is `HanlinAppleDataDetectionHostRequest.decode(operationID:parametersJSON:inputCount:)`. It accepts exactly zero resource inputs and delegates to the same native request decoder. Supplied operation values must agree. Unknown, null or irrelevant fields—including JSON paths, grants, locale and reference-date overrides—are rejected before any native object is created. This family never resolves a file, fetches a URL or reads a system contact/calendar database.

## Native values and ranges

Each match retains its actual native type, full original UTF-16 location/length and unchanged matched text. Link/phone/date fields are copied only from the real native result. Dates use `Date` and the original shared temporal DTO codec. A returned time zone retains its identifier; an absent time zone remains absent. A date result includes the native duration, including zero; other kinds have no invented date duration. Native address/transit components retain the `NSTextCheckingKey` raw keys and original values. No Apple URL or action URL is synthesized.

The caller's range is validated by the existing `HanlinNaturalLanguageRange`, including rejection of split UTF-16 surrogate pairs. Results continue to use absolute positions in the unchanged original string, even when searching a subrange. UTF-8 byte offsets, scalar counts and displayed grapheme counts are not substituted. Mixed Hebrew/English, emoji and combining-character fixtures compare to the public Foundation API directly.

Apple controls recognition rules, installed language support, environment and relative-date interpretation. NSDataDetector exposes no public locale or reference-date setter through this API. No claim is made that every Hebrew address, date or transit pattern is supported. Empty native findings are valid empty results. Returned dates preserve the precision Apple supplied; the shared codec does not invent precision that the detector did not return.

## Execution and limits

Capabilities are passive. Each detection invocation creates a fresh non-UI actor, which owns its native detector and synchronous enumeration. The immutable source string is retained for the call. No native object crosses the actor boundary, and simultaneous calls do not share a detector or mutable source. Cancellation is checked before/after native construction and during reported progress/matches, and again before returning. Foundation provides no operation to forcibly interrupt a synchronous constructor or a callback-free search interval; cancellation is acknowledged when native execution returns to a check. There is no artificial hard-deadline claim.

The request is checked before Data/JSON allocation at 524288 UTF-8 bytes. Text is limited to 65536 UTF-16 units and 131072 UTF-8 bytes. A page defaults to 100 matches and allows 1...1000. The result byte budget defaults to 262144 and allows 1024...1048576 bytes. It bounds serialized output through the original DTO encoder. Each candidate is encoded once; the growing array is not repeatedly serialized. The accounting reserves the larger stop metadata and maximum-width next offset, so it can stop a few bytes early rather than promise optimal packing.

`offset` skips native matches within the requested range. It is not a UTF-16 offset. A page stops on the first observed native match it cannot return due to the match limit or output budget. Only then are `hasMore`, `nextOffset` and `stopReason` set. No total native match count is reported. A byte stop before the first returned match leaves the next offset unchanged; the caller must increase the budget or narrow the query. `hasMore: false` means native enumeration completed for that request. No overflow, partial value or silent truncation becomes a complete-result claim.

## Native verification contract

The focused original test source covers the five public checking types against direct NSDataDetector output; mixed text and absolute range parity; three paging sizes; invalid original UTF-16 boundaries; strict JSON/Host admission; wire/text bounds; cumulative native-result byte limits; empty findings; pre-entry cancellation and genuinely concurrent calls. Temporal round trips use the original DTO codec. The catalog fragment is checked separately without pretending that global registration already happened.

The first actual macOS gate at source `35e529cc85f5060f0f108563eb75f61debf63af6` compiled all195 production/resource files and executed14 methods/59 cases:58 passed and one byte-budget fixture failed with three assertions. The fixture assumed a1800-character URL would be recognized in full; the actual native detector returned a shorter link, so the expected first oversized result did not exist. The full failed receipt/log are preserved. All five real native types, including address/date/transit, passed direct native parity; there was no production compilation or runtime service error.

The test-only successor uses20 actual short native links to exercise cumulative byte-budget stopping, continuation and complete native order. A separate native-parity case preserves the long-input behavior without claiming complete URL coverage. Only these two changed/new methods need a new native gate. The other13 methods/58 cases retain their original evidence; production source remains byte-identical. The current suite declares15 methods/60 cases, which is not a claim that a full60-case successor run occurred.

iOS compilation is separately pending at this source checkpoint. Actual receipts must record the exact source/manifest, complete original module closure, native fixture output, selector counts, exit code and log. Source/Native/Host/App/device states remain separate. No full App, UI, external runtime or release acceptance follows solely from a native family test or build-for-testing result.

The separate types-validation branch consumes the original selected-descriptor generator overload `fe383fe530e226e2e3a6a40e22d39e1fff91de04` without registering the family. One new pure catalog test emits the actual original TypeScript declarations and descriptor schemas for semantic checking with the installed TypeScript compiler. It does not repeat native detection or change any production family source. That new method has its own gate; its presence changes the full source suite declaration to16 methods/61 cases, not the counts of already completed runs. This is transport-type validation, not execution through an Expo or NativeScript runtime.

Public API provenance: installed Xcode 27 `Foundation.framework/Headers/NSRegularExpression.h` and `NSTextCheckingResult.h`; Apple documentation for [NSDataDetector](https://developer.apple.com/documentation/foundation/nsdatadetector) and [NSTextCheckingResult](https://developer.apple.com/documentation/foundation/nstextcheckingresult).
