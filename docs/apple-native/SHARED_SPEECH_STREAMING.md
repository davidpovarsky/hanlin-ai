# Original Speech PCM streaming extension

## Scope and ownership

This extends the existing `HanlinAppleSpeechService` and the original Speech catalog. It reuses `AnalyzerModule`, `SpeechAnalyzer.Options`, native transcriber/dictation/detector result collectors and the existing `HanlinSoundPCMFormat` / `HanlinSoundPCMChunk` value types. The existing file/legacy entry points, microphone capture, `AVAudioEngine`, audio session and SoundAnalysis implementation remain under their original owners.

New operations are `speech.stream_format`, `speech.transcribe_pcm` and `speech.detect_activity_pcm`. `requiresAudio` retains its original file-only meaning. `requiresPCM` is true for the two PCM analysis operations; `isPCMOperation` also includes `stream_format`.

## Native Swift and finite wire entry points

```swift
var discovery = HanlinSpeechOperationRequest(operation: .streamFormat)
discovery.engine = .detector
discovery.companionEngine = .dictation
discovery.locale = "en-US" // Explicit scenario locale, not a service default.
discovery.pcmFormat = callerPCMFormat // Explicit capture/fixture preference.
let available = try await HanlinAppleSpeechService().execute(discovery)
// Validate available.assetStatus == "installed" and use its actual pcmFormat.
var request = HanlinSpeechOperationRequest(operation: .detectActivityPCM)
request.companionEngine = .dictation
request.locale = "en-US"
let result = try await HanlinAppleSpeechService().analyzePCMStream(
    request, format: nativePCMFormat, chunks: callerOwnedCooperativeSequence,
    progress: existingNativeProgressHandler)
```

`stream_format` queries the original module(s), combined `AssetInventory.status` and `SpeechAnalyzer.bestAvailableAudioFormat`. Detector analysis explicitly requires `companionEngine` (`transcriber` or `dictation`) and `locale`; these fields are also accepted by detector availability/format discovery. `engine` remains detector and is never reinterpreted as its companion. It does not reserve, install or prepare models, request permissions, capture audio or open a session. Analysis requires the exact combined native module assets to be `installed`. A locale in `installedLocales`, or detector-only installed status, is insufficient: `supported` does not mean installed. Discovery uses the module's original default options. Optional `pcmFormat` supplies the caller's natural format to Apple's `bestAvailableAudioFormat(compatibleWith:considering:)`. When no preference is given, a format-independent module can return Apple's documented all-zero ASBD wildcard. The response then has `requiresPCMFormatPreference: true` and omits `pcmFormat`, without inventing a sample rate, channel count or sample type. This is not a missing model. Analysis always negotiates with the exact typed caller format and checks both the shared PCM description and native `AVAudioFormat.isEqual` before accepting any chunk.

The typed stream request excludes `pcmFormat` and `chunks`: those arrive through its typed arguments. Finite JSON supplies both fields and uses the **same** pull-based native path through `execute`. The Host chooses `HanlinSpeechOperationRequest.decodePCM` using its already-authorized operation ID before allocating/parsing JSON. This bounded decoder accepts only the three new operations. All new operations reject external file inputs, and the Host must reject file attachments before resource resolution.

The original generic Speech file decoder starts with `Data(json.utf8)`, and the original `audioSnapshot` calls `fileSnapshot` with `maximumByteCount: nil`. There was no native family wire/file byte bound. No PCM limit is applied to those original operations. Generic `decode` additionally enforces PCM wire size after its original operation parse, but the Host must use `decodePCM` to enforce that bound **before** allocation.

## Exact PCM contract

The provided format must exactly equal the actual format returned for the selected native module when considering that caller preference. There is no implicit resampling, channel mapping, gap filling, clipping or sample dropping. The caller remains responsible for capture and any explicit conversion. Sample rate must be a positive integral value representable as `Int32`, so `CMTime(value: framePosition, timescale: sampleRate)` preserves exact native input time without passing through `Double`.

Chunk bytes use the original native little-endian PCM contract and exactly match the shared format, channel count, interleaving and frame count. Frame positions are canonical nonnegative decimal `Int64` strings. The first position may be nonzero; every later position must equal the previous exclusive end. Returned input start/end/frame counts are also decimal strings and remain exact beyond JavaScript's safe integer range. `audioDurationSeconds` is a convenience duration computed from admitted frame count, independent of a nonzero starting position.

## Explicit bounded behavior

These are Hanlin transport/retention limits, not claims about Apple's model limits:

| Bound | Limit |
| --- | ---: |
| Finite request UTF-8 wire bytes | 24 MiB |
| Decoded PCM input bytes | 16 MiB |
| Decoded bytes per chunk | 256 KiB |
| Chunks | 2,048 |
| Combined locale/context UTF-8 bytes | 64 KiB |
| Contextual strings | 1,024 |
| Native result events, including volatile revisions | 4,096 |
| Combined encoded native event payload bytes | 4 MiB |
| Final encoded response bytes | 4 MiB |

The actual limits are returned as `streamingLimits`. Input bounds apply to both finite and caller-owned sequences. An over-limit request or native result fails explicitly; it is not silently truncated into a completed transcript. Progress already delivered before a late failure is actual native progress, but the call produces no success acknowledgment or invented final result.

The original progress DTO is unchanged. Detector-only discovery reports `requiresCompanionTranscriber: true` and no analysis availability; it may still return genuine format/asset metadata. Paired results retain `companionEngine` and the actual effective locale. Actual final segments enter `segments`/`text`; actual final detector results enter `activity`. Volatile revisions are delivered through the original progress handler and counted against the event budget. The new result fields are `pcmFormat`, `requiresPCMFormatPreference`, `requiresCompanionTranscriber`, `companionEngine`, `streamingLimits`, `inputStartFrame`, `inputEndFrame`, `inputFrameCount`, `inputChunkCount` and `inputByteCount`.

## Backpressure, cancellation and lifetime

`AsyncSequence.map` requests each caller-owned chunk only when the native analyzer consumes its input sequence. A call-owned actor validates and copies a single chunk into an actual compatible `AVAudioPCMBuffer`, then returns Apple's `AnalyzerInput`. No unbounded producer queue or capture engine is introduced.

Native input consumption, the existing primary result collector and any explicit companion collector are structured child tasks of one native analyzer. PCM collectors share one atomic per-call event/byte budget; it is not a separate allowance per module. Activity-only calls drain actual companion results without retaining or exposing transcript text. File transcription keeps its original default engine/options and original file/provider inputs. Input errors, result errors and cancellation stop the same analyzer and cancel/join both children. A synchronized call-owned helper creates at most one native cancellation task and every exit joins it. The caller's `next()` and progress handler **must cooperate with Task cancellation**; Swift cannot forcibly interrupt arbitrary user code. The service does not claim bounded cancellation latency for a noncooperative source.

## Verification status

Production/test source `59582f35928444bcfc1bb01be816757bb00c78b8` compiled on native macOS and iOS27. The focused admission/discovery gate passed 12 methods / 51 executions, and both installed Expo and NativeScript compilers accepted the actual native-generated declarations with 11 positive specimens and 22 required type errors. The four model-dependent native analysis methods were then invoked separately and all four were **skipped** after their own exact combined native status query returned `supported`. They reached no analyzer. Compiler success, admission success, native model readiness, positive speech transcription, full App and device acceptance remain separate outcomes.

The new native tests are designed to use generated local silence and the actual negotiated paired format, exact mismatch rejection, original authorized local file input, default modern file transcription and cancellation of a cooperative caller sequence. XCTest records unavailable combined detector+dictation en-US assets/format as **skipped**, without model installation. Standalone-detector admission tests reach no analyzer and passed independently of paired model readiness. The four skipped analysis methods have not yet established even the native no-speech lifecycle; they also do not establish recognition accuracy, Hebrew support or positive live microphone transcription. The original file admission/schema compatibility tests were reused for the affected decoder/catalog regression surface.

## Preserved native negotiation finding

Initial source `39176ce8` compiled production but the new test target used the wrong original generator argument label; zero tests ran. Test-only `81010947` corrected that label. Its 54 contract/schema/original file-compatibility cases passed; three runtime cases failed at native format projection. This is preserved as a real interoperability failure, not relabeled as model unavailability.

The actual native SDK probe (`SpeechNativeFormatProbe.swift`, SHA-256 `e7311ffc74753a514d5af9f08faa734e9d32c72dc7430d1e1c8e9597700314b4`) then reported detector assets `installed`, a default/available ASBD with rate/channels/format ID/flags/byte counts all zero, and no changed locale reservations. Native `considering:` returned the exact caller Float32 mono16k, Int16 interleaved mono16k and Float32 non-interleaved stereo48k formats. This confirms Apple's documented wildcard behavior; it does not establish analysis success.

Primary API references:
- https://developer.apple.com/documentation/speech/speechmodule/availablecompatibleaudioformats
- https://developer.apple.com/documentation/speech/speechanalyzer/bestavailableaudioformat(compatiblewith:considering:)

The successor changes only Speech preference negotiation and its contracts/schema/tests/doc. SoundAnalysis and the shared PCM value types remain unchanged. Existing file/legacy input rules and collectors stay as previously qualified. The affected native analysis and preference/schema cases require their own successor gate; the 54-case receipt is retained separately.


## Native detector-only worker crash admission

The actual `085763f4` successor compiled and its three metadata/schema cases passed, but the first real detector analysis terminated xctest with signal 5. Apple's exact fatal message was `Cannot create SpeechDetector-only worker; use with a transcriber module` (`Speech/SpeechDetector.swift:230`). The other three selected native cases did not execute. This is neither an asset-unavailability skip nor analysis success.

The immediate source fence rejects detector-only file and PCM execution before native analyzer construction. The original advertised `detect_activity` file implementation had the same single-detector composition and is affected. Asset and format discovery remain native metadata observations and do not prove standalone analysis works. The explicit companion correction below replaces that unsupported composition; no implicit locale or model installation is introduced.


## Explicit supported companion correction

`companionEngine` is an explicit optional field in the shared request, required by both `detect_activity` and `detect_activity_pcm`. The existing `locale` is then the companion's requested locale. `engine` continues to identify the detector for these operations. Non-detector requests cannot provide a companion. No locale or engine fallback is selected.

The original module factory constructs the chosen `SpeechTranscriber`/`DictationTranscriber`. One `SpeechAnalyzer` receives `[detector, companion]`. Each module has its own actual result collector; companion errors fail the same session, and cancellation stops and joins input and both collectors. Companion result collection requests no optional reporting/attribute work and retains no transcript. The existing file `AssetInputSequenceProvider`/`AVAudioFile` path shares this original analyzer lifetime, while legacy `SFSpeechRecognizer` remains unchanged.

Apple explicitly documents that `SpeechDetector` only works in conjunction with one of these transcribers and that its results currently provide VAD model error reporting. No positive VAD rows, voice labels or event times are synthesized when native results are empty.

The 09:53 macOS27 read-only probe reported `SpeechTranscriber.isAvailable=true`, installed English locale identifiers, and Dictation's `en_US` locale. However, exact combined module asset status was `supported` for both observed configurations, and the combined compatible format was native16kHz mono Int16. This is a genuine setup dependency. Analysis and tests do not install models. The original explicit `install_assets` workflow remains separate; a download requires its own concrete scoped execution receipt, after which the exact combined status must be queried again.

The originally unverified `detect_activity` standalone composition is superseded by required explicit companion admission. Its source no longer claims standalone native success. The original unauthorized-URL regression has only the approved let→var / companion / locale additions so it still reaches resource rejection before any native analysis; every other original test remains byte-preserved.

Reference: https://developer.apple.com/documentation/speech/speechdetector

## Source-qualified execution receipts, 2026-12-04

The following receipts are retained separately; their overlapping cases are not added into a single inflated test count. Times here are UTC.

| Source / gate | Actual result | Evidence |
| --- | --- | --- |
| `39176ce8`, initial native compile | Production compiled; test target rejected the generator argument label; zero tests executed | `media/speech-stream-native-39176ce8/`, log SHA `03d73b663f446e887b75cd1ac234064e3653f831a88a88e76089214fbc8c71e7` |
| `81010947`, corrected test target | 54 contract/schema/original-file executions passed; three native cases failed at wildcard-format projection | `media/speech-stream-native-81010947/`, log SHA `f501e57cb7a8b2a5ac35f4a201a0424670abf3bd8910ef9361d21ec8acc8b00c` |
| `085763f4`, corrected native format negotiation | Three affected metadata/schema cases passed; the first detector-only analyzer crashed with signal 5; other three native cases did not run | `media/speech-stream-native-085763f4/CUSTODY-085763f4.json.gz`, original log SHA `4c21613254a1126f55c7621a2af05074b326c11749c5d1858cb5a6816bc6b48e` |
| `59582f35`, explicit companion admission | 12 methods / 51 executions passed, zero failures/skips, 10:07:51–10:08:03; no paired analyzer constructed | `media/speech-stream-native-59582f35/`, log SHA `0f2b221d2d1d7923d98101b17d5a6f669a691a6bd0975b8ce3752c7e92aaacc3` |
| `59582f35`, original four-module iOS27 compile | Generic simulator build-for-testing passed, `arm64` and `x86_64`, 10:18:23–10:19:54; zero executed tests | `media/speech-stream-59582f35-custody/ios/`, log SHA `75ad5028d2278d06f5c5c0cfc6a87bea447877fe6d4d1883e744eb8ea1f82e32` |
| `59582f35`, generated SDK type checks | Expo and NativeScript strict checks both passed; 11 positive / 22 expected-error specimens; compiler files unchanged | `media/speech-stream-native-59582f35/typescript/CROSS-RUNTIME-RESULT.json`, native-generated declaration SHA `55ada52acf072c9bdf7543ba3e72465e0074ddb6bc767fcf7d74f9c43072c188` |
| `59582f35`, runtime preentry | Supervisor initially assumed the iOS flat bundle layout; stopped before any native command or test | `PAIRED-RUNTIME-PREENTRY-BUNDLE-LAYOUT.json`; job `job_fe723725293a` |
| `59582f35`, four paired runtime methods | Four genuine native-assets skips, zero failures, no analyzer entry, 10:22:51–10:22:53 | `SPEECH-STREAM-59582f35-PAIRED-RUNTIME-RESULT.json`; job `job_f042ce3ce3a7`; log SHA `b1f6542c0bb78b7d5aaa0acd85ad61e45b2597b6da349ab68aa23621751d52f2` |

The macOS and iOS gates contain all 197 original production/resource files and both actual Speech test files. Original dependencies, resources and iOS application-extension flags remain intact; no production file was excluded or replaced. The original 595 admission manifest is SHA `369ba4640e5cf8bbfe250347d7c8b1f427ddf460799e80d0acc89daa4129d60d`. The paired runtime uses the identical existing native test binary with `--skip-build`; its source and binary hashes remained unchanged. Its temporary setup harness adds only an executable target that is not invoked by the tests. The documentation-only successor preserves every 595 production/test blob.

### One explicit original-service setup and its consumer boundary

After an independent review of the five production files, the original overflow guard, and the exact setup driver, one explicit request was run at 10:19:42–10:19:43:

```json
{"operation":"install_assets","engine":"dictation","locale":"en-US"}
```

It used the original `HanlinAppleSpeechService.execute` → `assetInstallationRequest` → optional `downloadAndInstall` path, including existing progress/cancellation/acknowledgment handling. The driver had an exclusive-create durable receipt and no automatic retry. It constructed no analyzer and did not release/reset reservations or install another language.

In that setup executable, before-state was `supported` for dictation and the exact detector+dictation pair, with no reserved locales. The request returned successfully with `changed: false`, status `installed`, and reservations `["en_US"]`. Its original `changed` value reports that no installation-request download was performed; it must **not** be interpreted as no system mutation. Apple's request creation can reserve an unreserved locale even when it returns no download request. The subsequent original-service query in the same executable confirmed paired status `installed` and actual 16kHz mono Int16 interleaved PCM. Only the `operationAcknowledged` progress event was emitted; no download byte count was exposed or inferred.

The complete durable setup receipt is `media/speech-stream-59582f35-custody/setup/SPEECH-ASSETS-DICTATION-EN-US-59582f35-ONCE.jsonl`, SHA `2332ba60e73317902720638f14bae354becd910c77c6f532fc6a2cf37035e16b`. Setup snapshot free disk changed from 76,811,890,688 to 76,811,292,672 bytes while other native builds were active; this is a machine-wide observation, not a measured asset download size. The exact setup executable is SHA `7dd1d27ed7d2bbbf94026f080302631ef6a8e412866820b294b5d7b909e18634`.

When the separate XCTest consumer re-queried the same configured pair, it received `supported`, so each of its four analysis methods skipped before native construction. No second installation was attempted and the installed-only guard was not weakened. Apple's documentation defines locale reservations per app, while downloaded assets are shared between apps. A consumer-context difference is therefore a plausible explanation for the observed mismatch, not a proven result about XCTest's internal asset identity. Readiness must be established by the actual consuming host; the setup executable's receipt cannot substitute for that host's query.

Primary references:

- https://developer.apple.com/documentation/speech/assetinventory
- https://developer.apple.com/documentation/speech/assetinventory/reservedlocales
- https://developer.apple.com/documentation/speech/assetinventory/reserve(locale:)
- https://developer.apple.com/documentation/speech/assetinventory/assetinstallationrequest(supporting:)

Positive paired file/PCM processing, actual cancellation joining, positive transcription, App/UI binding and device acceptance remain unaccepted by these four skipped methods. Any further native setup must be an explicit separately recorded operation in the actual consumer context, rather than a hidden download in analysis or a repeated installation disguised as a test.
