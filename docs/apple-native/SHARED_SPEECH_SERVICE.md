# Shared native Speech service

## Native owner and public entry points

The business implementation is in the existing HanlinScriptDeviceServices target:

- HanlinAppleSpeechService.execute(_:input:progress:)
- HanlinSpeechOperationRequest.decode(_:externalAudioProvided:)
- HanlinAppleSpeechService.nativeLegacyRecognizer(locale:requiresOnDeviceRecognition:requiresAvailability:)
- HanlinAppleSpeechService.startNativeLegacyRecognition(recognizer:request:resultHandler:)

The last two entry points are compatibility seams for the original voice-input UI and its existing injected task starter. They do not own an audio engine, microphone, audio session, recording file, generation counter or UI state. The original VoiceInputView adapter has not yet changed in this commit. The host's original recognition wrapper must delegate to execute during integration.

The family is speech. Its twelve native operation IDs are authorization_status, request_authorization, supported_locales, availability, asset_status, reserved_locales, reserve_locale, release_locale, install_assets, end_model_retention, transcribe_file and detect_activity. The original capability catalog describes every request key, response DTO and native source. Host exposure remains notExposed until the original broker/tool/consumer adapters are wired by their owner.

## Engines and input ownership

The default transcription engine is SpeechTranscriber using SpeechAnalyzer. DictationTranscriber and legacy SFSpeechRecognizer are caller choices. The detector engine is available for native VAD asset/status operations; detect_activity selects it directly. Unsupported engine options are rejected before file/model access.

The SDK accepts either an authorized HanlinAppleResourceInput or audioBase64, never both. The host must resolve any attachment/artifact handle before constructing the native input. The existing coordinated immutable resource snapshot protects file reads; no input network URL is fetched. A request-local temporary file materializes inline bytes because the native Speech file APIs require a URL.

On OS27, AssetInputSequenceProvider reads the original AVAsset and can select the caller's nonzero CMPersistentTrackID. macOS26 uses the public AVAudioFile analyzer input. The service never launches a second recording engine.

## Permissions and models

Legacy Speech requires the app's actual authorization. Permission prompting is an explicit operation and requires NSSpeechRecognitionUsageDescription. File transcription neither requests microphone permission nor starts recording.

Legacy requiresOnDeviceRecognition defaults to true. False explicitly permits Apple server recognition; native network/throttling/task-duration behavior is not hidden or converted into a Hanlin quota. SpeechAnalyzer engines remain on-device and are never silently replaced by the legacy network engine.

Asset installation/reservation/release are explicit native operations. Queries do not download models. Analysis requires installed assets. The reservation limit is read from AssetInventory.maximumReservedLocales. Public model retention, task priority, and OS27 ignoresResourceLimits options are caller selections; actual system/hardware constraints still apply.

## Result and cancellation semantics

SpeechAnalyzer results are consumed concurrently with analyzeSequence and finalized through the native input end time. Volatile results are emitted through progress only. The final transcript joins the native final segments using their own whitespace and punctuation.

All offsets are UTF-16. Native attributed runs can contain whitespace or several tokens; confidence remains absent where the native result does not provide it. Timestamps and frame durations are in seconds. Legacy alternatives, word-level alternatives, metadata and optional native jitter/shimmer/pitch/voicing arrays are retained without an arbitrary result cap.

Each legacy invocation owns one native recognition task and one result stream. Cancellation, failure and final completion share an atomic terminal owner. Synchronous callback-before-task-installation and late callbacks are handled without publishing stale results. Analyzer cancellation calls cancelAndFinishNow and awaits stream cleanup before deleting the owned immutable audio snapshot.

Apple consolidates model downloads and can retry them later. Cancellation of an initial installation attempt is not a guarantee that the operating system removed its persistent download request; asset_status and reserved_locales report the actual state.

## Evidence status at source delivery

- Installed Xcode27 public Speech headers and Swift interface were read.
- Native Speech implementation, catalog and focused tests are authored.
- Native compilation: NOT_RUN for this source.
- Native file transcription / model installation / microphone UI regression: NOT_RUN.
- The callback-owner unit test is a lifecycle test; it is not speech-recognition evidence.
- Native tests are run only by the root integration lane.

Focused tests include invalid/null/engine-incompatible input before effects, caller-selected options without product quotas, schema/native DTO parity, actual nonprompt discovery/reservation queries, native attributed timing and UTF-16 emoji offsets, unauthorized network input rejection, cancellation and one terminal callback owner.

## Hosted acceptance fixtures

The original hosted app test target contains HanlinAppleSpeechToolTests:

- actualSynthesizedSpeechTranscribesFromFileAndBytesConcurrently generates a real WAV through AVSpeechSynthesizer.write, analyzes it concurrently through the shared file and Data entry points, asserts the actual spoken words/timing/confidence/final segments and verifies source preservation.
- cancellationAfterActualNativeTranscriptSuppressesSuccessfulResult waits for a real native transcription event, cancels the owning task, releases the test progress barrier and requires CancellationError with no finished success event.

These selectors require the actual en-US SpeechTranscriber assets and an installed English synthesis voice. The fixture does not install models, acquire a microphone, replace native results or skip missing prerequisites. It removes only its own UUID-named temporary WAV. Both selectors are authored but NOT_RUN at delivery.

## Primary references

- https://developer.apple.com/documentation/speech/speechanalyzer
- https://developer.apple.com/documentation/speech/assetinputsequenceprovider
- https://developer.apple.com/documentation/speech/speechtranscriber
- https://developer.apple.com/documentation/speech/dictationtranscriber
- https://developer.apple.com/documentation/speech/assetinventory
- https://developer.apple.com/documentation/speech/assetinstallationrequest/downloadandinstall()
- https://developer.apple.com/documentation/speech/sfspeechrecognizer
- https://developer.apple.com/videos/play/wwdc2025/277/

## Acknowledged mutations and cancellation

Native authorization, locale reservation/release, successful asset installation
and completed retention requests retain their actual acknowledgment if Task
cancellation arrives afterward. operationAcknowledged is emitted only after an
actual successful native return (including an acknowledged no-op). Native
mutation errors are retained even if the task is cancelled because partial
system changes are possible; query the native state instead of assuming rollback.
Analysis/transcription cancellation still stops native work and throws
CancellationError. The authored native retention-boundary regression cancels the
current task only after SpeechModels.endRetention actually returns; native run
status remains pending the root-owned gate.
