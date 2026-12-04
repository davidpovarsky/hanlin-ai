# Original Speech Host operation admission

`HanlinAppleSpeechHostRequest.decode(operationID:parametersJSON:inputCount:)` binds the original Host channel to `HanlinSpeechOperationRequest`. It returns that existing native request directly. The method does not resolve files, issue grants, request authorization, reserve locales, install models, construct a Speech analyzer, or create another transport/store.

The Host supplies an already-admitted fully qualified method identifier, such as `speech.transcribe_pcm`. Unknown families, unknown operations and unqualified names fail before parameter parsing. The original catalog and Host dispatch remain responsible for deciding whether that method is available and authorized.

## Operation-specific decoding

| Known operation | Accepted external inputs | Decoder and wire behavior |
| --- | --- | --- |
| `stream_format` | None | Raw parameter UTF-8 is limited to the original PCM 24MiB cap before `Data`/JSON; canonical native request uses `decodePCM` |
| `transcribe_pcm`, `detect_activity_pcm` | None | Same PCM pre-allocation bound; original finite format/chunk/context/event contracts remain authoritative |
| `transcribe_file`, `detect_activity` | Zero for inline audio, one for an original Host-authorized file | Original `decode(...externalAudioProvided:)`, with no newly imposed PCM wire cap |
| Other original Speech operations | None | Original native decoder and existing operation-specific fields/defaults |

Input counts are checked before any `Data` allocation or parameter decode. Counts do not represent resource authority: the original Host still owns the typed authorized input channel. The helper never accepts a JSON URL/path/grant/attachment in place of that channel. For file operations, the original native contract enforces exactly one external or inline source and rejects a duplicated or missing audio source.

The three PCM operations are selected from the already-known method identifier, before inspecting model-provided parameters. Their raw parameter string is checked against `HanlinAppleSpeechStreamLimits.standard.maximumWireBytes` before the first `Data(parametersJSON.utf8)`. The original `HanlinJSONValue` canonical decoder then requires an object, rejects any supplied `operation` value that differs from the known operation's exact raw string, and inserts the admitted operation. The canonical encoder preserves the original typed JSON semantics; no manual JSON parser or string splice is used.

`HanlinSpeechOperationRequest.decodePCM` performs the final native request bound after canonicalization. The inserted `operation` field contributes to that final size. A raw parameter object within 24MiB may therefore still be rejected when its canonical native request exceeds 24MiB. The host and native checks describe different serialized inputs and are both retained.

Existing file and legacy operations keep their previous wire behavior, including acceptance of a valid file request larger than the PCM-specific limit. This does not claim that arbitrary large file requests are inexpensive or that other original Host/caller gates are absent. It preserves the existing family contract without silently imposing the new streaming cap on file transcription.

## Outer envelope boundary

This helper receives the operation identifier and parameter JSON after the generic Tool or `apple.invoke` envelope has already been parsed sufficiently to identify the method. It cannot retroactively bound allocation or parsing of that outer envelope. No pre-bounded outer-envelope claim is made. Root-owned Tool/Broker dispatch must pass the already-admitted method, check file attachments before resolving them for PCM operations, and reuse this shared decoder.

## Native source semantics remain unchanged

The helper preserves nil native defaults, explicit `false`, empty option arrays, explicit companion engine/locale selection, the exact decimal `Int64` frame-position strings, and the original PCM layout. It does not infer a locale, companion, sample format, permission or model readiness. It also does not relax the native standalone-detector fence: actual paired analysis still requires the exact combined native asset status to be `installed` in the consuming context.

## Focused verification

The new `HanlinAppleSpeechHostBindingTests` suite defines 13 methods / 66 executions, covering all 15 original/new operations, identifier and body-operation mismatch rejection, file-count rejection before malformed JSON, the raw PCM UTF-8 bound, canonical-operation size contribution, exact frame strings beyond JavaScript's safe integer range, preserved nil/false values, exclusive file inputs, and a valid legacy file request beyond the PCM wire cap.

These are original-code Host contract checks. Decoding `install_assets`, `reserve_locale`, authorization or retention requests does not execute those native operations. The suite performs no Speech model operation, file resolution or analyzer construction. Prior streaming 51-case admission, four runtime asset skips and two-architecture iOS compilation are separate receipts and are not rerun by this suite.

At source `957ea21715c39d94473c717a6a0517cf77da6f8e`, the original four-module closure compiled on macOS and all 13 methods / 66 parameterized executions passed with zero failures or skips. The gate ran from 2026-12-04 10:47:14.074 UTC to 10:48:01.521 UTC as `job_300b81ed7619`, using two Swift jobs in its own source workspace and managed caches. All 207 production/resource files and the one selected test file remained byte-identical. The final canonical-size and oversized legacy-file checks executed against the real original codec; they were not replaced with mocks or reduced input limits.

The complete log SHA-256 is `d3a8a5b21b9642e1a94a849c86b5694c9f6d8aa1f3eba578f9afe30801e1c8f0`; the 208-file native source manifest SHA-256 is `ce45900d8734c5363268516e2b2c431c152464814951490b02d5510959ca7c3e`. The source manifest, original-package provenance, focused package, exact argv, capacity admission, actual start/result, log and released-lock verification are retained under `media/speech-host-binding/native-957ea217` in the completion evidence directory. The original Swift tools-version 6.2 and four production module targets/resources/settings were preserved; only the focused test target selects this new suite.

This doc-only acceptance successor leaves the tested helper and test bytes unchanged. The macOS gate does not constitute a new iOS run, actual speech recognition, or full App/Tool/Composer acceptance. The prior native analyzer asset skips remain unresolved and separate; no second installation or locale reservation was performed. Full App/Tool/Composer acceptance remains owned by the integration root.
