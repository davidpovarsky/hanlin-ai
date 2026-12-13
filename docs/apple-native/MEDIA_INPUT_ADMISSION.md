# Original media input admission

The existing `HanlinAppleMediaService` remains the single AVFoundation implementation for the eight original media operations. This change admits request bytes and authorized input snapshots before native media parsing. It does not add a media engine, decoder, file service, capture/playback path, model, grant registry or artifact store.

## Trusted Swift policy

`HanlinAppleMediaInputBudget` is `Sendable`, is not `Codable`, and is supplied by trusted Host/Swift code. Request JSON cannot select it. Existing public `HanlinMediaRequest.decode`, `validate` and `HanlinAppleMediaService.execute` signatures forward to the same implementation with `.standard`. Explicit overloads add `inputBudget:` while preserving the native request/result types, options, output defaults and progress callback.

`validateWireByteCount(_:externalInputs:)` is also public so original Tool/Broker consumers in other modules can use this same pre-`Data` policy. It validates the trusted policy itself before either branch, including the known-external options-only path. It does not parse an outer envelope or create another limit definition.

| Policy value | Standard allowance | What it measures |
| --- | --- | --- |
| `maximumInlineInputByteCount` | 64 MiB | One JSON Base64 or already-owned `.data` input |
| `maximumTotalInlineInputByteCount` | 128 MiB | All in-memory inputs in this call |
| `maximumFileInputByteCount` | 2 GiB | One authorized `.fileURL` snapshot |
| `maximumTotalSnapshotByteCount` | 4 GiB | Actual acquired snapshot bytes across both input kinds |
| `maximumInputCount` | 64 | Input reads, including repeated references |
| `maximumRequestOverheadByteCount` | 1 MiB | Serialized request options/structure excluding inline media Base64 |

These are configurable Hanlin Host policy defaults, not Apple media-format, duration, pixel, frame, track or process-memory limits. The larger file allowance is independent of the inline transport allowance. A trusted caller may pass a larger valid budget for its authorized workload. A `.data` input remains an in-memory input even when a Host obtained those bytes from an attachment; a typed `.fileURL` is needed to use the external-file allowance. The helper cannot undo allocation that already occurred in an outer Tool envelope, attachment resolver or caller-owned `Data`.

The 64-input allowance is not a cap on requested frame times or composition clips. Existing media options and exact decimal `Int64` time values are unchanged. The original 513-frame-time / 257-clip source assertions remain intact; the original suite is not relabeled as newly executed.

## Request admission

The known external-input count and trusted budget are checked before the request string becomes `Data` or JSON. Raw UTF-8 has a checked wire ceiling derived from the aggregate inline allowance's Base64 expansion, additional padding for separate inputs, and request overhead. When the original Host supplies an external-input count, there can be no inline source set, so its raw request is bounded by the options/overhead allowance alone. Verbose escaping and whitespace count toward the wire limit.

Typed Swift requests already own their strings and arrays. A source-value lower bound is checked before the original Codable validation creates JSON. That original encoder uses unescaped Base64 slashes for validation, allowing the exact encoded option/structure bytes to be checked separately. Foundation remains the only JSON and Base64 decoder. Encoded Base64 length is admitted before decoding; actual decoded byte counts enforce padding-sensitive per-input and aggregate boundaries afterward. Validation processes known inline sources sequentially rather than retaining a decoded array.

The source-value check is a lower bound, not a replacement JSON encoder or a promise that Foundation allocates no intermediate memory. Exact serialized overhead is checked after the bounded encoding. Unknown fields, forged destinations, nil/false semantics, native export options and the original exclusive inline-versus-external input contract remain enforced.

## Actual snapshot accounting

Runtime starts its own call-local ledger. It resolves one input at a time, admits its remaining allowance, and calls the existing `HanlinAppleResourceAccess.fileSnapshot(...maximumByteCount:...)`. The original coordinator, regular-file descriptor check, bounded streaming copy and failure cleanup are reused unchanged. No cached source URL size is treated as proof that a file will fit.

After each snapshot is acquired, its opened file's actual length is charged before constructing that input's `AVURLAsset`. In-memory inputs consume both the inline and overall snapshot allowances; files consume their file and overall allowances. Reusing a source URL or `Data` value consumes another read and its actual bytes. File-plus-data compositions therefore share one actual aggregate while keeping the inline allowance independent. A source that grows beyond the supplied remaining bound is still rejected by the original bounded copy helper.

Inline values are decoded only when their turn is reached, after previous reads have consumed their allowance. No second all-input `Data` array is created. Owned snapshots are cleaned on success, failure and cancellation. Existing output staging, commit acknowledgments, post-commit cancellation semantics, original source bytes and native export/frame behavior remain in their original implementations; those output files are not rewritten by this change.

## Focused verification plan

The initial `f892a2ad` suite contains 15 methods / 34 parameterized executions. It checks invalid/overflowing trusted policies, input-count and raw UTF-8 admission before malformed JSON, exact Base64 padding boundaries, independent aggregate padding, rejection of JSON policy/destination fields, typed and serialized option limits, and the original public function signatures/options. The public-validator successor adds two methods / six executions described separately below.

Actual native cases generate a small local WAV through `AVAudioFile`. They inspect real native audio at exact byte boundaries, demonstrate that a file may fit while the same in-memory bytes exceed its distinct inline allowance, reject an oversized opened file before an input is admitted, charge repeated-file and mixed data/file reads, preserve the original bytes, and cancel through the existing progress/cancellation seam before a later unissued source or unrelated export. Exact aggregate-positive cases cancel after both real snapshots have been admitted; they are input-admission acceptance, not an export-success claim. No gigabyte fixtures, mocked resource service, model operations or permission prompts are used.

At frozen source `f892a2adb41ffd6c0160563d72e1f556df9f1f71`, the original four-module closure compiled on macOS and all 15 methods / 34 parameterized executions passed with zero failures or skips. Actual native job `job_fbaa59e1b8eb` ran from 2026-12-04 11:12:48.231 UTC to 11:13:29.850 UTC with two Swift jobs. All 210 production/resource files and the one selected test file remained byte-identical. The original allocated source, required package dependencies/resources/settings, actual binary, log, exact command, measured capacity admission and released-lock proof are retained under `media/media-input-admission/native-f892a2ad` in the completion evidence directory.

The complete native log SHA-256 is `f1181601a7d8de6d3d63fcb3c0bd09c5bddbff58dc50fbdf06418ee309e24ec9`; the native source manifest SHA-256 is `d1af7465c8f1b0c785f7ab07e6681b81ff7ea257d850777d22a1fadf9fee7f6a`. The initial authored/planned count of 35 was an arithmetic error: the actual method counts are `10 + 4 + 2 + 1 + 3 + 1 + 4 + 1 + 1 + 1 + 1 + 1 + 1 + 2 + 1 = 34`. The original planning receipt is preserved. Every authored method executed; no test/assertion was removed, skipped, changed or rerun for that reporting correction.

An existing weak-capture warning at `HanlinAppleSoundAnalysisService.swift:319` remains in the full log; that separately owned source was not changed. The receipt above remains qualified to its original `f892a2ad` production/test bytes. Existing Media/Resource tests were not rerun. New iOS compilation, full App/Tool/SDK consumer acceptance and output/performance/device gates remain separate and are not claimed by this macOS gate. The original `HanlinAppleResourceAccess.swift` production SHA-256 is `ee995fb6264f6a021a51c51ff35c68f71754e72acae334f2ac4c2f34e71941a5`; its prior native receipt is retained separately and is not claimed as freshly executed.

## Public validator successor

Independent root review identified that the same wire validator also needs to be callable by the original Tool/Broker module. The narrow successor exposes that method publicly and checks policy validity before choosing either wire branch. The original request/service callers already validate their policy before calling it, so their defaults and checks remain in place. The `HanlinAppleMediaContracts.swift` and `HanlinAppleMediaService.swift` bytes and the original 15 test methods are unchanged by this successor.

Two added methods define six direct-validator executions: invalid/overflowing policies on both branches, and exact/excess/negative wire counts for inline and external inputs. At frozen successor `948d4ad6f535ebe6301ac3d521fb647439eec55a`, only those two methods ran, with all six executions passing and zero failures or skips. Actual native job `job_70289c8500b2` ran from 2026-12-04 11:23:50.262 UTC to 11:23:59.724 UTC, incrementally compiling the original four-module closure in the same released, isolated Media cache with two Swift jobs. The other 209 source files and original package manifest were unchanged; all 211 inputs matched their qualified hashes after execution. The earlier 15-method / 34-case receipt retains its original source and provenance and was not rerun.

A separate plain `import HanlinScriptDeviceServices` client, without `@testable`, successfully typechecked the public call against the actual compiled modules and macOS 27 SDK, targeting arm64 macOS 26. This compiler invocation ran at 11:25:05.477–11:25:10.907 UTC and produced no diagnostics. It verifies external-module visibility; it is not an App or runtime test. Its exact command, source and imported module hashes are retained.

The successor native log SHA-256 is `5f89bb74cbaf82ea469e302d2da787e0f65caea7d5f972fe18e46ef679e952eb`, and its source manifest SHA-256 is `8c46af1e20baa5ae21033c1dc942d3d773ea6450c157e8dcd1dca092492a5b16`. All 14 custody files were transferred, expanded and hash-verified under `media/media-input-admission/native-948d4ad6`; archive SHA-256 is `668e558e38f30dc214293b222af332e221276bf0eb269d3c5344bf726f307aca`. Both owned locks were free after the phase. This final documentation update changes no production or test bytes. No iOS/App/Tool/SDK runtime, output export, performance or device acceptance is inferred from these bounded results.
