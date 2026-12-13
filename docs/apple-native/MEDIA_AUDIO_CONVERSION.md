# Explicit native audio conversion

## Scope and source

APPLE-NATIVE-TOOLS-03 (`1221037587993893`) requires native audio format conversion and export. This leaf adds five new files on `hanlin/completion-audio-conversion-a88b616f`, based on exact `ac53044fc7765c3979ee7e331a507b184c901698`. The first two-file API checkpoint is `be08d64538f165696f4af3a49108d895a8684fe7`; that checkpoint passed two portable Swift 6.4.3 grammar checks only.

The original `HanlinAppleMediaService`, eight-operation request/result/catalog files, Media tests, shared PCM contracts, input budget, resource coordinator and output commit implementation remain byte-identical. New methods are an extension of that original service. No capture/player/audio-session engine, model download, alternate export service or artifact registry is introduced.

Fresh scope proof is in `media/audio-conversion/OWNERSHIP-FINAL-PROPOSAL-01.json` (SHA-256 `f42a0a475415c2a4a240878a307e42d0fc3fba458644536a8525fb838cc94c80`) and `OWNERSHIP-DELTA-02.json` (`e958dab8299315270048c21390c1d441bbe3c15c5fa5d671cab8bd2c7065b88b`). The final delta covered 1,633 refs, 277 worktrees (236 physical, 41 explicitly unknown), actual processes on both Macs and GCP, Asana, Heartbeat and both peer workers. The retained `7dd89` owner has a dirty original Media catalog and MusicUnderstanding/SoundAnalysis work; all those paths are excluded.

Allocation: `ALLOCATION-01.json`, SHA-256 `4233e26e2f6f5c4635045d493ab972d15509026b9d5bed8c06e5aba343f69f0e`. Global catalog composition remains with its original PRO03 owner. Root owns later cleared Tool/Host dispatch and output registration. Native source availability is not a claim that the operations are globally runnable.

## Native API

```swift
var request = HanlinMediaAudioConversionRequest(
    operation: .convertAudio,
    targetFormat: .init(sampleRate: 48_000, channelCount: 2,
                        commonFormat: .int16, interleaved: false),
    container: .wav
)
request.channelMap = [0, 1] // Explicit source-channel selection.
let result = try await HanlinAppleMediaService().executeAudioConversion(
    request,
    inputs: [.fileURL(authorizedStereoAudioURL)],
    outputURL: newAuthorizedOutputURL
)
```

`HanlinSoundPCMFormat` and `HanlinSoundPCMCommonFormat` are the unchanged shared DTOs. Every target coordinate is required: sample rate, channel count, common representation and interleaving. The only output containers in this leaf are WAV and CAF. Unknown fields, explicit nulls, ambiguous resources and non-applicable options fail before native input access.

| Native operation ID | Behavior |
| --- | --- |
| `media.audio_conversion_capabilities` | Reads one authorized input, inspects its actual native formats, and initializes an actual converter for the explicit target. Returns no file and no receipt. |
| `media.convert_audio` | Uses `AVAudioConverter.convert(to:error:withInputFrom:)`, writes PCM through `AVAudioFile`, closes and reads the output back, then returns inline bytes or exclusively commits a new authorized file. |

The unique method name `executeAudioConversion` preserves the existing `execute` overload set. Its simple overload forwards to the same implementation with `.standard` input and conversion limits. The required-policy overload accepts `inputBudget: HanlinAppleMediaInputBudget` and `limits: HanlinMediaAudioConversionLimits`; both are trusted Swift configuration, not JSON authority.

The JSON decoder reuses the original Media wire budget before `Data`/Foundation JSON allocation. Exactly one `inputBase64` entry or one original typed resource is admitted. JSON never supplies a path, URL, output destination, grant or policy. Known external input uses the original stricter metadata-only wire bound. Generic outer Tool/`apple.invoke` envelope admission remains a separate Host concern.

## Native format semantics

The authorized snapshot is opened with the original restricted `AVURLAsset` helper. It must contain one self-contained audio track, no other tracks, and no protected content. This operation is for files Apple accepts through `AVAudioFile`; existing Media extraction handles audiovisual-track extraction separately.

For an opaque CAF snapshot, the existing `UTType` MIME lookup can return nil even though the exact same bytes with a `.caf` suffix pass native validation. The new family-local fallback uses `AudioFileOpenURL` and `kAudioFilePropertyFileFormat` on the bounded local snapshot, requires the actual native CAF file type, and obtains its MIME from `AudioFileGetGlobalInfo(kAudioFileGlobalInfo_MIMETypesForType)`. It supplies that native value to the **same restricted asset** helper. No source copy, byte parser, container exemption or suppressed protected/reference error is introduced. Metadata failure falls back to the original asset error path. Native MIME also supplies the actual CAF output content type when `UTType` has no MIME.

The original source's native PCM common representation is retained while reading when one exists. This includes Int32 and Float64 sources, avoiding a hidden conversion through Float32. For a source with no common PCM representation, Apple's explicit Float32 processing format performs native decoding. The returned source file format and input processing format remain distinct.

Target bounds of 8,000...384,000 Hz and 1...32 channels are Hanlin policy, not a list of all Apple-supported formats. `AVAudioConverter` decides whether a concrete conversion exists. `AVAudioFile` decides whether the chosen container accepts the actual PCM settings. Unsupported native combinations fail; the service does not choose a different rate, representation or container.

The capability query does not open an output writer. Therefore `converterAvailable: true` does **not** prove file-container support, and `fileWriterVerified` remains false. Actual conversion sets that field only after native close and readback verify the output frame count and format.

The first native gate discovered an actual writer limitation: for both WAV and CAF, requested and processing ASBDs were Float64/64-bit, but `AVAudioFile.fileFormat` was Float32/32-bit. The installed `AVAudioSettings.h` lists `AVLinearPCMBitDepthKey` values 8, 16, 24 and 32. The existing production format guard correctly rejected those requests. Float64 output is **not accepted** by this verified writer; no silent downgrade or alternative writer is added. New focused negative cases require the actual 64/64/32 metadata, rejection and no publication. Verified emitted representations are Float32, Int16 and Int32.

Apple stores linear PCM files interleaved. A deinterleaved converter buffer is therefore reported separately from the actual stored file ASBD. Native mono formats can normalize interleaving equivalence; the response retains the original requested target and the actual native formats rather than claiming identical raw flags. No fabricated `AVAssetExportSession` preset appears in this receipt.

Channel-count changes require an explicit `channelMap` or `downmix: true`. A map has one entry per target channel, uses actual source indices, and accepts `-1` for silence. Map and downmix cannot be supplied together because Apple's map overrides its layout mapping. More than two target channels require the source's actual native channel layout and unchanged count. No speaker arrangement is inferred from a count.

Optional `dither`, `quality` and `algorithm` map to the original converter's public properties; omission leaves the native defaults. Prime method remains Apple's normal default, with actual native leading/trailing prime-frame metadata returned. There is no custom filter, resampler, PCM reinterpretation, leading-frame padding scheme or silence generator; the explicit `-1` channel map uses Apple's original behavior.

## Resource bounds and lifecycle

Inputs use unchanged `HanlinAppleMediaInputBudget`, its call-local ledger and `HanlinAppleResourceAccess.fileSnapshot(maximumByteCount:)`. Actual snapshot bytes are charged before native parsing. The original input defaults remain 64 MiB per inline value, 128 MiB aggregate inline, 2 GiB per external file, 4 GiB total snapshots and 1 MiB metadata overhead; this family additionally requires exactly one input.

Trusted conversion defaults are:

| Bound | Default |
| --- | --- |
| Published file bytes | 1 GiB |
| Returned inline bytes | 32 MiB, also constrained by file limit |
| Input and output frames | 1,000,000,000 each |
| Input and output duration | 7,200 seconds |
| Cooperative native-phase deadline | 600 seconds |
| Each input/output PCM buffer | 8,192 frames |

An individual buffer can be configured between 1 and 65,536 frames through trusted Swift limits. Frame arithmetic and predicted PCM byte arithmetic are checked for overflow before writing. Actual staged file bytes are measured after every bounded write and again after native close. A single bounded native write and native container overhead can precede a failing size check; this is not a promise of a hard filesystem quota. An oversized result is never published or loaded into inline `Data`.

The input callback never requests more frames than the actual remaining native file length. This matters in SDK 27, where an over-EOF read can return an error. The callback's buffer remains alive and unchanged until the next callback or return from conversion. Native input errors are preserved outside the synchronous callback. A bounded no-progress check stops an unexpected stalled converter.

Task cancellation and the monotonic deadline are checked between native operations and inside callbacks. An individual synchronous Apple constructor, read, write or conversion call cannot be preempted. There is no detached worker, cross-task native-object access, second converter owner or audio engine.

Only the original `HanlinAppleResourceOutput` creates staging and performs the exclusive coordinated rename. It rejects existing destinations, including dangling symlinks and concurrent creators. Writer close, native readback, exact frame count, actual size and SHA-256 verification happen before publication. Any pre-commit failure removes call-owned staging; the input snapshot is always cleaned up.

After successful **file** commit, the receipt survives late cancellation and is not automatically replayed. Inline data has no file commit: cancellation from the final `completed` callback is checked before returning the payload. This final inline check corrects the specific issue found in root's independent review of `be08`; that pre-fix source remains preserved.

## Receipt and consumer composition

The result has `operation`, `capabilities`, optional `receipt` and `warnings`. Capabilities retain the requested target/container, exact decimal-string source frame count, source/processing/target ASBDs and actual converter settings. Optional native channel-layout data is Apple's own settings value, not a synthetic layout description.

The receipt contains the actual output mode, file type/MIME/extension, decimal-string byte and frame counts, SHA-256, original `HanlinMediaTime`, native stored and processing formats, and optional inline `Data`. `committed` is true only for an actual file commit; an inline result remains false. Counts are strings so JavaScript consumers do not round native Int64 values.

`HanlinAppleCapabilityCatalog.mediaAudioConversionOperations` is an additive two-descriptor selection. It reuses the original Media time schema, and names the bounded PCM schema projection separately so it does not conflict with the unchanged SoundAnalysis schema. The original generator overload accepts this descriptor selection for cross-runtime validation; no registry or generated source is duplicated.

The original Host should select this typed request before its old eight-operation Media decoder, reject missing/surplus input slots through the existing input channel, supply a new authorized destination only for file conversion, and register only the actual committed receipt through its existing generic `mediaOutput`/FileService path. Post-commit registration failures must retain the native receipt and expose publication failure without replay. No new Host/file store or model-visible path is required. UI may open only an original issued file reference after registration.

## SDK and verification status

Public declarations and semantics were read from the installed macOS 27 SDK in Xcode:

| Header | SHA-256 |
| --- | --- |
| `AVAudioConverter.h` | `48d1df7c5135c858a810d9b53e9991ca8d04181cc9b85b116afa8671aa5ea3a0` |
| `AVAudioFile.h` | `c0e18522881cf8343561971195124b8baed4da4603cd865547b74b52e820393b` |
| `AVAudioFormat.h` | `74e951250b7bae63d5f936004610edd0f94807dd4dedd63c7585866d2d00e881` |
| `AVAudioBuffer.h` | `5c2d435804c5fb0fb12cb18d0b5f617fc5982cb616030d1392ca687e78fe590d` |
| `AVAudioSettings.h` | `b7cb6ae66742ce24b983dadfe0a9a8f37efd6c3854f7662c48dafcc1f068e6a5` |
| `AVAudioChannelLayout.h` | `d865654625fb5079d6177d2af019fb7c577a3233d408a7a841c8afe42a71a278` |

The initial five-file source `084e912a5047cb7638b55b1fc878462ba4a6a740` compiled all 225 original production/resource files. Its new test target failed before execution because Swift Testing rejects nested `#require` expansion. The test-only successor `e31ed7d80d20a85ac11eb1eebcff541210ebca0c` separates those two unwraps; production bytes are unchanged. The second gate executed 26 methods / 70 cases: 67 passed and three failed (the two unsupported Float64 output expectations and opaque six-channel CAF admission). These failures remain preserved, not relabeled as skips or positive acceptance.

The native ASBD/header/MIME diagnosis is `FORMAT-DIAGNOSIS-01.json`, SHA-256 `36d4043554fb3f27564a21f63021f6a2eb1fb0bb2f879889cb40a8b7a4e132b7`. It also retains a diagnostic-only harness crash from force-unwrapping the absent MIME, followed by the corrected harness's complete native results. The production service did not crash. Native file-type MIME `audio/x-caf` made the identical opaque six-channel bytes pass the original protected-content and self-contained checks.

The revised suite defines 29 methods / 74 cases. The accepted 67 earlier executions are retained by scope. Only four methods / seven executions are scheduled for the correction: original six-channel CAF, two explicit Float64 rejection/no-output cases, two real CAF data/base64 inputs, and malformed/empty CAF error cases. The six prior positive Float32/Int16/Int32 WAV/CAF cases keep their assertions; they are not replayed to replace the failed Float64 expectations.

At this correction checkpoint its seven-case native successor, generated-schema/TypeScript consumer checks, iOS compilation, App/Tool/Host runtime and device/E2E acceptance are **NOT_RUN**. Source evidence and actual executed counts will be appended after their own gates. No old Media, Resource, Speech, MusicUnderstanding or SoundAnalysis cohort is scheduled for replay.

## Accepted scoped gates — 4 December 2026

This section supersedes the **pending** execution status at the historical correction checkpoint above. The four Swift source files remain exactly those at `b59b5b582efbf5fa8c2540cabbf967b45a6dde46`; this successor changes documentation only.

| Source / phase | Actual outcome |
| --- | --- |
| `084e912a`, original full production closure | All 225 production/resource files compiled; the test macro expansion failed before execution. **0 tests**. |
| `e31ed7d8`, first native execution | **26 methods / 70 executions: 67 passed, 3 failed, 0 skipped**. The original failures and raw log are retained. |
| `b59b5b58`, focused correction | **4 methods / 7 executions passed**, 0 failed, 0 skipped, at 14:32:48 UTC. This includes the three affected predecessor cases and four additional data/base64/error cases. |
| Public Swift client | Plain-import Swift 6 typecheck passed at 14:34:42 UTC, without `@testable`. The original simple function reference and required-policy overload both compile. |
| Original schema and two generated consumers | **4 schemas, 11 valid JSON fixtures (10 actual native DTOs), 30 invalid JSON fixtures, and 12 negative TypeScript cases** passed. Both installed Expo and NativeScript compilers passed strict semantic checking. |
| Generic iOS Simulator arm64 | Original four-module **build-for-testing passed** at 14:41:48 UTC; **0 runtime tests**, no simulator boot or device execution. All 226 source/resource/test hashes were unchanged. |

The current suite defines 29 methods / 74 executions. Its qualified acceptance is **67 retained predecessor passes plus 7 focused successor passes**, not a single full 74-case run. No original Media, Resource, Speech, MusicUnderstanding or SoundAnalysis cohort was replayed.

The first native execution proves actual Float32, Int16 and Int32 WAV/CAF outputs, native sample-rate conversion, explicit channel mapping/silence/downmix, Int32 low-bit preservation, bounded output and original exclusive publication/cancellation behavior. The corrected execution proves actual native CAF handling and rejects Float64 WAV/CAF publication without a precision downgrade. Reading Float64 source PCM is implemented, but a positive Float64 source fixture was **not executed**; it is not covered by the accepted Int32 precision case.

The native output-generator declarations were reused from the first execution only after an exact inverse comparison proved that the successor catalog changed two limitation descriptions and left schemas, DTOs and generator code unchanged. The ten native response fixtures comprise eight unaffected predecessor results and two successor CAF results. Float64 rejection diagnostics are not counted as successful output DTOs. Generated declaration SHA-256: `575fdd6c2d882c71224d797a7a19e11c10eb30c303d2ecf65f98dba59bc2fee4`. Strict consumer fixture SHA-256: `a9df9f13f197009d9aa5234b5fd091db3eeeb9f7a264dbbe2e4390c1872ac433`.

The existing Expo package reports version 6.0.2 in package metadata while its actual compiler prints 6.0.3; this observed discrepancy is preserved. NativeScript package and compiler both report 5.9.3. Node is 24.22.0. Compiler entry/package files were hashed before and after and remained unchanged. No dependency installation or global cache modification was performed.

### Durable source and evidence

All evidence paths below are relative to `/mnt/development/projects/evidence/hanlin-completion-a88b616f/media/audio-conversion/`.

| Evidence | SHA-256 / scope |
| --- | --- |
| `NATIVE-CORRECTION-SOURCE-01.json` | `5ac4c932cab178fa23430cd09a0c0a947675d3239fdd47f9982e4f50b634bf81`; frozen five-file source and grammar receipt |
| `GCP-CUSTODY-01.json` | `41b7457fba1e9f4afdd74370e9d304a58d740cfe560d7183425b80ffddba682b`; 100 native evidence files verified |
| `GCP-IOS-CUSTODY-01.json` | `d3f05097933452e4418cc31a9cebacb89dfc28c1a959df56ecf9b5bf2e5ce310`; 15 iOS evidence files verified |
| `cross-runtime-b59b5b58-01/RESULT.json` | `f0b8a2d2359e2749b22970bead05af8848cbed278854a7fc47f0f7b53fb51188`; schema/strict consumer outcomes and unchanged compiler hashes |
| First 70-execution raw log | `73b3a108d2ff653641da64f2ef69f54d46978d7ba8665968e8081ba696c84cfa` |
| Focused 7-execution raw log | `9975ee8c4f9ae27832f0b8ba9a0493a477f7262738539882d0acc360b2cc7c9d` |
| Generic Simulator build raw log | `828e3a4cb010704f435a0a3455bd0d7161117663280d41d576167a5c0b6daf65` |
| Final native macOS test product | `05378ffdb851b297314bc28cd70021a04d5c0023201d6d63a9ffd461550dd50f`, 35,743,744 bytes |
| Generic Simulator test product | `800f75cf7d7556bcd139751426b7b18ef824ca7b10c2bf9ba817a00ff184ec75`, 43,913,040 bytes |

The native evidence includes the initial zero-test macro failure, all three first-run native failures, diagnostic-only MIME harness failure, two pre-spawn iOS preparation failures, final raw logs, original selectors, source manifests, native product hashes and released phase/lock receipts. Parent independently rehashed all 226 actual Mac source paths and their corresponding Git blobs, with no mismatch.

Configured process `TMPDIR` enumerations were empty after the phases, and individual tests assert their own UUID fixture/output cleanup. Foundation may select an OS temporary directory independently of that environment variable; these receipts do not claim absence of unrelated system temporary files or a complete system-directory survey.

The API example near the start of this document was source-reviewed but **not executed as written**. Actual fixture results above do not silently upgrade that example's catalog verification status. Global catalog composition, Host/Tool dispatch and file registration, App presentation/runtime, physical-device execution and release acceptance remain with their respective original owners. This leaf makes no claim that those later gates have run. The metadata-preserving encrypted artifact archive is recorded separately by its actual upload/restore receipt; GCP custody above is already complete.
