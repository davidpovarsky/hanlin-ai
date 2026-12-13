# Original Speech file input admission

This leaf bounds the existing non-PCM Speech request and its original audio-file preparation boundary. It reuses `HanlinAppleMediaInputBudget`, the original call-local input ledger and the bounded `HanlinAppleResourceAccess.fileSnapshot`. It adds no decoder, file service, recognizer, analyzer, recording engine, model installation, audio-session mutation or permission store.

## Trusted policy and compatibility

`HanlinSpeechOperationRequest.defaultFileInputBudget` is public Swift policy using the unchanged Media type. Its only difference from Media's defaults is a **32 MiB request-overhead allowance**. Existing accepted test `legacyFileWireLargerThanPCMLimitKeepsOriginalAdmission()` supplies a contextual string of 24 MiB + 1; Media's 1 MiB metadata default would regress that actual qualified file contract. The separate 32 MiB allowance retains it while adding finite non-PCM context and wire admission. It is Hanlin policy, not an Apple language-model limit or an assertion that every admitted string is useful to the native recognizer.

Other defaults remain 64 MiB per inline input, 128 MiB aggregate inline bytes, 2 GiB per authorized file, 4 GiB total acquired input bytes, and 64 input entries. Speech still accepts exactly one audio input. Caller-owned `Data` uses the inline allowance; a typed authorized file uses the file allowance. The policy is not Codable and cannot be set through request JSON.

Existing public function signatures remain forwarding entry points. Required `inputBudget:` overloads are added to request `decode`, request `validate` and service `execute`. The original PCM-specific entry point, PCM frame accounting, Analyzer/Streaming/Legacy engines, native asset operations, microphone ownership, original Host helper and its test file are unchanged. PCM retains its 24 MiB wire, 16 MiB decoded input, 64 KiB context and other original limits; the non-PCM policy is not a replacement PCM limit.

## Before allocation and native parsing

The file decoder validates raw UTF-8 wire bytes before creating `Data` or parsing JSON. An external audio resource excludes inline audio, so its JSON is bounded by the options-only overhead allowance. Without an external resource, the same unchanged Media helper computes its overflow-checked aggregate Base64 wire ceiling. A generic mixed-operation outer Tool or `apple.invoke` envelope is a separate root-owned boundary; this leaf does not claim to bound an allocation that happened before the selected decoder was called.

Typed non-PCM values are admitted before their existing strict JSONEncoder validation: text is counted by UTF-8 bytes; contextual string and option element counts are counted even when values are empty; all text counts are added against the same finite overhead. Encoded audio length is checked before Foundation decodes it. Exact encoded metadata punctuation and escaping are checked afterward. The file-validation encoder uses `withoutEscapingSlashes`, so actual Base64 slash bytes do not masquerade as metadata overhead. The original PCM encoder retains its previous settings.

Foundation remains the only JSON and Base64 parser. The actual decoded byte count handles padding-sensitive limits, while malformed or empty Base64 keeps the original `speech_invalid_audio_base64` error. Existing unknown fields, explicit nulls, one-source exclusivity, locale/engine requirements and explicit detector-companion admission remain strict.

The original service supplies the selected input-kind and remaining aggregate limit to `fileSnapshot` before copying source bytes. It opens the completed call-owned snapshot, measures its actual length and records it once in the original ledger before native audio parsing. If admission fails after copying, the original snapshot cleanup executes. The snapshot remains alive through the unchanged native operation and its existing deferred cleanup. Original source bytes are never modified.

This is a bound on admitted request/input bytes. It does not bound decoded PCM buffers, model memory, native processing duration or result size, and cannot undo the allocation of already-owned caller strings or `Data`.

## Focused verification scope

The new suite contains 12 methods / 30 executions. It checks policy and raw UTF-8 ordering, pre-encoding aggregate text/count bounds, exact escaped metadata, actual Base64 padding, retained malformed-input errors, rejection of serialized policy/authority, original public function references and early cancellation, real file versus `Data` and total snapshot limits, and invalid policy before legacy authorization or resource access.

Three positive cases generate a small local WAV with the original `AVAudioFile` API inside a newly created UUID fixture directory. They use the production audio preparation boundary at the exact actual-byte allowance through authorized file, caller-owned `Data` and inline Base64. The resulting snapshot is opened and decoded by actual `AVAudioFile`; frame count, sample rate, channel count, input-kind distinction, source hash and unchanged original bytes are checked. These cases construct no SpeechAnalyzer or recognizer and claim no transcription success.

The only prior case selected for this changed-default compatibility risk is the unchanged `HanlinAppleSpeechHostBindingTests.legacyFileWireLargerThanPCMLimitKeepsOriginalAdmission`. Its original source and assertions are retained; the other 65 prior Host executions are not selected. The source-qualified native outcome is recorded below.


## Verified native result — 4 December 2026

Frozen source `78f8ed12f74e2b8cbded55f5d338f145f7d8d835`, tree `4a63846d65706be69576e1f4a153c54ba638287b`, passed the actual original four-module macOS gate `job_8cf8f2320fc2` from 12:54:16.306564 to 12:55:04.628660 UTC with exit 0. The complete 219-file closure contained 217 original production/resource files and two original test files, with no production exclusions or replacement dependencies. The only existing README exclusion remains the original Package setting. All 219 source hashes and the focused Package hash remained unchanged.

Observed execution was **13 methods / 31 cases, zero failures and zero skips**. This comprises the new **12 methods / 30 cases** and precisely one unchanged earlier compatibility method/case, `legacyFileWireLargerThanPCMLimitKeepsOriginalAdmission`. The other 65 prior Host cases and all earlier Speech analysis/model cohorts were not selected.

The actual native file, Data and Base64 WAV cases each read **5,376 source bytes**, **320 frames at 16,000 Hz**, one channel, at an exact 5,376-byte snapshot allowance. All three preserved the same original source SHA-256 `defa907c5e0ef281be1c90a806a3192d2266215e7cd836dfd051dc9cbce62210` and reported `analyzer_created=false`. They validate the original resource/audio decoding boundary, not speech transcription.

Native log SHA-256 is `1d5042aee34b9409e74bd029fb1a3bdc0b8b6d526ad77444a9195f2c528b1135`; the original compiled test executable is 34,382,240 bytes, SHA-256 `0763d9eb645032f354d43a4f104b4f958e7ec5ae782373881d9631ac161ab9ea`. Thirteen raw evidence files were copied and independently rehashed under `media/speech-input-admission/native-78f8ed12/`. The gzip custody SHA-256 is `26f047d24a3c847a2843cbe30923185bc649edca01d71eeab19e89119b49a0ef`; the custody receipt SHA-256 is `6ac3d17cc1709bdd587899139f4fbd921aa45da9de04d068fd50f7210b22d07c`.

The unchanged shared SoundAnalysis weak-capture warning and the original excluded-README absence warning remain in the full log; neither was hidden or patched in this leaf. Own supervisor/Swift processes ended, the original managed lease became finished, and both own workspace/package locks were independently acquired and released after completion. Actual aggregate free-disk change during the gate was about 0.44 GiB; it is an observed machine-wide delta, not an exclusive process-allocation measurement.

Portable Swift 6.4.3 grammar checking passed for the three changed/new Swift files before native dispatch. This leaf does not claim iOS compilation, App tests, live microphone, positive SpeechAnalyzer recognition, physical-device or release acceptance. Earlier failed/skipped native receipts remain separate as described below. This final documentation update preserves all three tested production/test blobs byte-for-byte.

## Earlier evidence remains source-qualified

The earlier `81010947` receipt contains 54 contract/schema/file-compatibility passes **and three native format failures**. `085763f4` contains the preserved detector-only process crash after three metadata/schema passes. The explicit companion source `59582f35` has 12 methods / 51 admission passes, separate two-architecture iOS compilation, and four real runtime skips because the actual XCTest consumer reported combined assets as `supported`. Those skips reached no analyzer and are not analysis success.

The one explicit dictation/en-US setup remains a separate original-service mutation receipt. This work does not repeat it, release or reserve locales, change model identity, weaken readiness admission, or replay the previous native cohorts. The original Host 13-method/66-case receipt remains separate; one justified affected compatibility case may be rerun without relabeling the entire older cohort. App, native speech recognition, live microphone, physical-device and release acceptance remain separate gates.
