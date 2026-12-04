# Original MediaIntelligence input admission

This leaf extends the existing public `VideoAnalyzer` service. The original `capabilities`, `key_frame` and `highlights` operations, correlation-only `sourceIdentifier`, exact native time values, self-contained-track restriction, protected-content checks, result projection and cancellation lifetime remain in place. It adds no analyzer, model store, file service, permission grant, parser or UI.

## Shared trusted policy and API

The service reuses `HanlinAppleMediaInputBudget` and its existing call-local input ledger without modifying either. Request JSON cannot set the policy. The existing public request `decode`/`validate` and service `execute` signatures remain forwarding entry points with `.standard`; explicit overloads add the required `inputBudget:` argument. The original `HanlinAppleResourceAccess` bounded, coordinated copy implementation is also unchanged.

The shared standard policy permits up to 64 MiB for an inline Base64 or caller-owned `Data` input, 2 GiB for an authorized file input, and 4 GiB for the total snapshot byte allowance. Its 128 MiB aggregate inline allowance and 64 input count are shared Media defaults; this family still accepts exactly one authorized video source. Request options use the shared 1 MiB overhead allowance. These are trusted Host policy values, not native Apple format or model limits, and can be changed by an authorized Swift caller through the same original policy type.

`decode` checks raw UTF-8 size with the public shared validator before constructing `Data` or decoding JSON. A known external video uses the options-only wire limit. Typed requests first bound their already-owned source identifier and encoded video length, then use the original Codable/JSON validation and an exact serialized-overhead check. Foundation remains the only JSON and Base64 decoder. Actual decoded byte counts handle padding-sensitive boundaries. The original nil/unknown/irrelevant fields and one-source contract remain strict. The outer generic Tool envelope and already-owned caller `Data` are separate boundaries; this leaf does not claim to undo earlier allocations.

## Two byte materializations, one authorized input

The existing URL-only native consumer needs a coordinated snapshot and a private copy with a detected MIME suffix. Both copies can coexist until the native analysis finishes. This implementation therefore caps the initial original bounded snapshot read by the smaller of the input-kind allowance and half the total snapshot allowance. Integer division rounds down, so odd byte budgets cannot admit two copies that exceed their total.

The original input ledger records the actual opened snapshot length once. Before native asset parsing, that length must also fit the remaining total reserved for the private native copy. After the existing `FileManager` copy, the service reads the private copy's actual length and checks both the remaining total and equality with its admitted source before constructing `MediaIntelligenceVideoAsset` or calling `VideoAnalyzer`.

The private copy is not another authorized user input: `maximumInputCount: 1` remains valid, and an original `Data` input does not acquire the external-file allowance or consume a second input slot. The private copy is made only from the already bounded, call-owned snapshot; no second caller path or grant is resolved. The copy and snapshot stay alive until the public async native operation returns, because that Apple API exposes no cancel method. Original cleanup defers and caller cancellation checks are retained. Original source files are unchanged.

This is input and snapshot byte admission. It is not a bound on decoded video frames, model memory, analysis duration, returned highlights or total process memory. No hidden asset download, microphone/camera access, playback or source mutation is added.

## Focused source and native verification

The new suite checks the integration boundaries using tiny trusted policies: invalid policy and raw UTF-8 admission before malformed JSON, typed and exact serialized metadata limits, real Base64 padding and both-copy accounting, rejection of request-supplied policy, preserved public signatures/passive discovery, actual bounded file and `Data` reads, and cancellation before an unissued source.

Two native cases generate a small four-second MOV with the original public `AVAssetWriter` pixel-buffer API. They execute the existing key-frame analysis at the exact combined two-copy byte budget through either an authorized file or caller-owned `Data`, with exactly one input slot. The opposite input kind must fail under its independently smaller allowance. Results retain the actual native timestamp, original duration and Hebrew correlation, and the original file bytes/digest are checked. These cases do not rerun the earlier MediaIntelligence cohort or claim a live user-media/device/UI scenario.

## Verified source and results — 4 December 2026

The tested source is `efb1103ba91e1f661910bf8cf8c8c931d48945c3`, tree `37ef8c6a032fa88ff52b0ba2fc63da8df4c6750b`, based on `acd1638e13140705c431631c6299c55987c5ca06`. The delivery successor changes this document only; the two production files and new test file remain identical to that tested source. Portable Swift 6.4.3 parsing passed for all three Swift files.

The actual macOS gate `job_a7f23436f44d` ran from 11:57:51.470 to 11:58:42.304 UTC and exited 0. It compiled the complete original four-module closure: 213 production/resource files and this one new test file, with no production source exclusions or replacement dependencies. Every one of the 214 manifest hashes and the focused package hash was verified before and after the gate. The original package's README exclusion is retained; its absent staged README warning and the unchanged SoundAnalysis weak-capture warning are preserved in the raw log.

| Acceptance scope | Actual result |
| --- | --- |
| New input-admission suite | 11 methods, 21 executions, 0 failures, 0 skips; planned and observed counts agree |
| Actual authorized file video | 37,542 source bytes; 75,084 combined byte budget; one input; native key frame 0.0 seconds; duration 4 seconds; source bytes unchanged |
| Actual caller-owned `Data` video | 37,542 source bytes; 75,084 combined byte budget; one input; native key frame 0.0 seconds; duration 4 seconds; source bytes unchanged |
| Original public forwarding signatures | Compiled and exercised; passive capability values agree |
| iOS, full App, Host/Tool, Swift/Expo/NativeScript consumer execution, physical device and user-media acceptance | Not run by this leaf |

The native environment was Xcode 27.0 build 27A266a, Apple Swift 6.4 (`swiftlang-6.4.0.34.1`), macOS 27.0 build 26A428, arm64. The exact SwiftPM filter selected only `HanlinAppleMediaIntelligenceInputAdmissionTests`, with two compiler jobs in its own managed workspace/cache. No prior MediaIntelligence, Media, ResourceAccess or other family tests were rerun. No model installation or simulator was used. Own compiler processes ended, the lease became terminal, and both owned locks were reacquired to verify closure.

The file fixture SHA256 was `a113943b34497d452eb2165f431fbb4ac8412919abf8ea52ee9d36d23b9d7292`; the separately generated `Data` fixture SHA256 was `b873310f32a740347aaa6e67603f25ce200e011f34c350d1ebb484350d571e8c`. The log SHA256 is `a3a5641debcce8807cdc12a2f6452210829b6490b66883d222684ba8ac633c2c`; the native test executable SHA256 is `8c9da7f602d3391205f7956030937a8fb6070c9383e0ed39b3ff506ca0dad538`. These are native observations of generated local media, not claims about arbitrary user media or model readiness.

Thirteen raw package, manifest, admission, start, result, log and closure artifacts were copied to the durable project evidence directory and each expanded file was independently SHA256-verified. The custody archive SHA256 is `b8f0b9759c99100f4cd8088658f8d15d645941c2554fc7450353b58514ab434b`; `NATIVE-CUSTODY-VERIFIED-01.json` has SHA256 `e7cc0693fbf94db6ec81270915db6de5a7de01480b651260635700ac1a296db7`. Evidence resides under `/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/media-intelligence-input-admission/`, with the original artifacts in `native-efb1103b/`.

An initial custody-only parser used an incorrectly escaped regular expression and failed to count parameterized log rows. Its failure is retained in `CUSTODY-PARSER-FAILURE-01.json`. Correcting that evidence parser recovered all 11 methods and 21 executions from the same original log; no source assertion, native test, native run or result changed. Shared Media budget and ResourceAccess prior receipts remain reused separately.
