# Shared SoundAnalysis service

Status: source implemented; native compilation, model execution, hosted integration and UI verification have **NOT_RUN** for this source until the integration owner's exact-SHA receipts are attached.

## Ownership and public operations

The original HanlinScriptDeviceServices target owns HanlinAppleSoundAnalysisService and its typed contracts. Source audit found no existing SNAudioFileAnalyzer, SNAudioStreamAnalyzer or SNClassifySoundRequest business implementation to extract. The service adds no capture engine, dispatcher, registry, permissions store or model downloader.

| Operation | Native implementation | Result |
| --- | --- | --- |
| sound_analysis.classifier_info | SNClassifySoundRequest(classifierIdentifier: .version1) | Actual labels, native identifier, effective window duration/constraint and overlap |
| sound_analysis.analyze_file | SNAudioFileAnalyzer | Actual time windows and classifications from one authorized audio input |
| sound_analysis.analyze_pcm | SNAudioStreamAnalyzer | Actual windows, frame counts and discontinuities from copied PCM chunks |

The public async execute(request,input:progress:) method accepts HanlinAppleResourceInput for an already authorized file or Data value. It reuses the original coordinated/security-scoped immutable file snapshot primitive. audioBase64 is the inline wire alternative. Exactly one file input is required; it is never resolved from an arbitrary path, URL or unscoped artifact identifier.

The same service exposes analyzePCMStream(request,format:chunks:progress:) for a caller-owned Sendable AsyncSequence of HanlinSoundPCMChunk. Capture, AVAudioEngine, microphone permissions and session phases remain with the existing input owner. HanlinSoundPCMChunk.copying(buffer,atFramePosition:) copies actual native buffer bytes before a realtime producer can reuse its memory.

Static catalog entries expose only the native Swift implementation. Host tools, free runtimes and MiniApp bridges are separately decorated by the original host integration; their existence is not inferred from these entries.

## Input, native constraints and output

PCM supports Apple's float32, float64, int16 and int32 sample representations, interleaved or one plane per channel. The format includes a positive finite sample rate and native channel count. Each chunk declares its exact frame position, positive frame count and base64 planes. The service validates every plane's byte count before native allocation. Actual AVAudioFrameCount, AVAudioChannelCount and AudioBuffer.mDataByteSize are UInt32 representations, not Hanlin quotas.

Frame positions and CMTime value/epoch are canonical decimal Int64 strings on JSON transports, preserving values beyond JavaScript's exact-number range. Native time results also expose timescale, flags and convenient seconds. Frame starts strictly increase; gaps and overlaps remain supported native behavior and are counted as discontinuities because Apple may reset analysis state.

Apple's version1 classifier supplies the actual supported identifiers. Unknown requested identifiers fail against that native list. Output filters are caller-selected:

- identifiers limits returned labels without claiming the model learned additional classes.
- minimumConfidence retains actual native probabilities at or above the requested value.
- maximumClassificationsPerWindow is optional; absent means all native classes, zero means an observed time window with no retained classes.
- includeWindows:false sends windows through the progress callback and reports their actual count without retaining them in the final result.

No default audio-duration, chunk-count, result-count or concurrency quota is added. Model/hardware limits and native errors remain visible. A slow progress handler can cause the async event stream to retain pending windows; callers control their progress processing and final retention. Native stream analysis itself supplies backpressure on a private non-realtime queue.

The installed SDK27 SNClassifySoundRequest header explicitly defines overlapFactor in [0,1), with default 0.5. The online property prose shows an inclusive upper endpoint. This implementation follows the installed header. Higher overlap increases native computational work. Unsupported requested window durations are rounded by Apple; classifierInfo returns the effective duration and the exact native enumerated-duration or duration-range constraint. The service does not report an unaccepted duration as effective.

Apple's built-in classifier uses the first input channel and performs native sample-rate conversion as necessary. This API does not invent a multichannel aggregation policy. Custom third-party CoreML models are outside the declared version1 contract.

## Completion, cancellation and errors

The invocation strongly retains its observer because Apple's analyzer retains observers weakly. Native state is serialized per invocation. Multiple service calls have independent analyzers and cancellation.

File completion requires native end-of-file plus terminal request completion. On error or cancellation, the service requests native cancellation and keeps its immutable snapshot alive until Apple's asynchronous file completion callback confirms the analyzer has stopped. Original inputs are never deleted or changed.

PCM is fed in order on a non-realtime queue. completeAnalysis is called only after the source ends. Native request removal stops observer callbacks. A producer must follow Swift cooperative cancellation: the service cancels and awaits its owned feeder task, but cannot forcibly terminate a custom AsyncSequence that ignores cancellation.

Progress stages are analyzing, window, finished or partial. Each window event comes from an actual SNClassificationResult; no percentage or fabricated progress is generated. observedWindowCount includes windows whose classes were filtered out.

A native failure after actual windows produces completionStatus:partial, failure domain/code/description, and only real results. A failure before any window throws. Cancellation throws CancellationError and suppresses normal completion. A successful short input may produce no windows; an empty result alone is never treated as evidence that a requested sound was absent.

## Acceptance fixtures authored

HanlinAppleSoundAnalysisTests contains:

- Parameterized strict JSON/null/unknown-field/source/PCM validation.
- Exact Int64 JSON round-trip above 2^53, legal discontinuities and caller-selected zero retention.
- Catalog-to-DTO keys, exact time schemas and honest initial exposure/verification.
- Actual native classifier metadata and effective options compared with Apple.
- Native AVAudioPCMBuffer copy and byte ownership across four sample types and two interleaving layouts.
- A generated, deterministic stereo audio CAF; direct Apple file analyzer controls compared with concurrent shared-service file/Data calls and the same PCM samples.
- A real caller AsyncSequence with a timeline discontinuity, progress-only retention and zero returned labels.
- Cancellation after the first real native window, preservation of the original authorized CAF and native lifetime cleanup.

Fixtures use actual framework/model calls. They do not inject classifier results, skip missing-model failures or mark a compile-only check as inference success. The integration owner runs these tests on the single coordinated Apple build host and records exact source SHA, native SDK/runtime and test outcomes.

## Primary Apple references

- https://developer.apple.com/documentation/soundanalysis/snclassifysoundrequest
- https://developer.apple.com/documentation/soundanalysis/snaudiofileanalyzer
- https://developer.apple.com/documentation/soundanalysis/snaudiostreamanalyzer
- https://developer.apple.com/documentation/soundanalysis/classifying-sounds-in-an-audio-file
- https://developer.apple.com/videos/play/wwdc2021/10036/

Installed SDK source verified read-only: iPhoneOS27.0.sdk SoundAnalysis.framework Headers/SNAnalyzer.h, SNClassifySoundRequest.h, SNClassificationResult.h, SNResult.h, SNTimeDurationConstraint.h, SNTypes.h and the arm64e-apple-ios.swiftinterface. No private symbol is used.
