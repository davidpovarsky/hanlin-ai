# Wave 3 media ownership and operation coverage

Source audit: Apple lane bc9085c9ef78ea5c457c1b6a52e519f86a5a0c14. This is the execution map for the approved current scope in Asana 1221037587993893. Items below remain required delivery work; they are not an optional backlog. Implemented source and native verification are reported separately.

## Existing production owners

| Capability | Existing owner | Reuse and extraction boundary |
| --- | --- | --- |
| Chat voice capture, engine taps, phase/cancellation, injected regression seams | AI_HLY/Views/Components/VoiceInputView.swift | Keep the original capture/session owner. Shared Speech native-recognizer helpers already replace duplicate recognizer construction without moving the engine. New analysis consumes authorized files/copied caller PCM. |
| System speech synthesis and chat/provider TTS playback | AI_HLY/Services/ChatServices/TextToSpeech.swift | AVSpeechSynthesizer, AVAudioPlayer, voice selection, pause/resume, delegate state and audio-session changes already exist. Extract the native synthesis/control business into the shared native service; preserve provider generation, SwiftData cache, message identity and UI owner. No second playback registry. |
| Existing audio presentation | AI_HLY/ChatView.swift; AI_HLY/Views/Components/ChatViewComponents.swift; APIManager.swift | Reuse current playback/preview and cached audio artifacts. System APIs are shared below the presentation; do not create another audio preview component. |
| SDK camera capture | Packages/HanlinAppExtensionsSDK/Sources/HanlinCameraCaptureUI/HanlinCameraService.swift and HanlinCameraPreviewSource.swift | The actor owns AVCaptureSession, authorization, generation cancellation, native device input/photo output and the actual preview source. Expand this owner for supported cameras/formats, authorized capture and recording. Do not add a second AVCapture engine in DeviceServices. |
| Older app camera capture | AI_HLY/VisionView.swift | An AVCaptureSession still exists here. Its eventual delegation to the original SDK camera owner requires a narrow lifecycle/UI handoff; this audit does not delete or replace an active capture path. |
| System Music playback snapshot and permission | Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeMusic.swift | Extract MediaPlayer read/authorization into shared Swift, keep original widget manifest permissions, execution-current checks, read cache and callback ownership. Extend supported player/library actions in the same native service. |
| Authorized file snapshots | Packages/HanlinPlatform/Sources/HanlinScriptDeviceServices/HanlinAppleResourceAccess.swift | Reuse coordinated/security-scoped immutable snapshots for AVFoundation assets, Speech, SoundAnalysis and related analysis. The host owns artifact and profile resolution. |
| Native image/PDF output and artifact handoff | Existing DeviceServices Vision/PDF services and original host artifact paths | Reuse original scoped-output registration and presentation. AV export adds no registry or filesystem permission grant. |

No existing production AVAssetExportSession, AVAssetImageGenerator, AVMutableComposition, AVAssetReader or AVAssetWriter implementation was found outside reference/test/evidence source. No production MusicKit, ShazamKit, MusicUnderstanding or MediaIntelligence business implementation was found. Those native framework paths can be introduced once each in the shared service target.

## Arbitrary limits versus real native constraints

ScriptWidgetRuntimeMusic currently truncates text to 256 characters/512 UTF-8 bytes and drops duration/position above 604800 seconds. These are product restrictions, not MediaPlayer limits. Their extraction must remove them while retaining finite/meaningful native values and the original widget scope/current-execution checks.

VoiceInput, TextToSpeech and camera lifetimes are not count quotas. Audio-session exclusivity, interruptions, route changes, OS capture availability, native formats, entitlements, privacy permissions and library/content rights remain real constraints. Existing capture generation checks prevent stale work and must remain.

Shared SoundAnalysis now uses actual AVAudio/CoreAudio UInt32 frame/channel/byte representations, native classifier labels and native overlap/window constraints. Optional result counts are caller-selected. No input-duration or stream-count ceiling was introduced.

## Current source already delivered

| Family | Source coverage | Native evidence |
| --- | --- | --- |
| speech | 12 operations: native locale/authorization/assets/retention and file transcription; original legacy recognizer helper reuse | New Speech source and hosted synthesized-audio fixtures await exact-SHA native gate |
| translation | 7 operations: languages, pair/text availability, readiness, text/batch, explicit native UI language preparation; public shared formatted-text helpers | New Translation source, native UI host and fixtures await exact-SHA native gate |
| sound_analysis | 3 operations: actual classifier info, authorized file analysis, copied PCM/AsyncSequence analysis | Source checks only; model fixtures and concurrent/cancellation tests authored, NOT_RUN |
| natural_language | 16 operations in the integration owner's single native service | Root owns current native correction/integration receipts |

## AVFoundation file-processing slice

The next shared family is media, with a single HanlinAppleMediaService:

| Operation | Native responsibility and parameters |
| --- | --- |
| inspect_asset | Load actual asset duration, readable/playable/exportable/composable/protected state and native media characteristics. Report native time flags rather than inventing finite values. |
| read_metadata | Read common and requested native metadata formats; preserve identifiers, key space, locale/language, typed values and data where available. Filters select actual metadata. |
| list_tracks | Enumerate/filter native tracks with stable IDs, media type, language, exact time ranges, enabled/playable state, dimensions/transform/frame rate, data rate and format descriptions. |
| export_capabilities | Discover native compatible presets and supported file types for the exact input, plus native estimates when requested. Never treat a preset name as proof of device/codec support. |
| extract_frames | AVAssetImageGenerator with caller times, real requested/actual timestamps, before/after tolerance, preferred-transform policy, native maximum dimensions, aperture and supported image encoding. Progress and per-item failures come from actual generator results. |
| export_asset | Native asynchronous export with explicit file type/preset, optional time range, metadata policy, network optimization and supported export options. Preserve source inputs. |
| extract_audio | Select actual audio tracks into the same composition/export path. Do not synthesize missing audio or access protected media. |
| compose | Compose caller-selected source tracks/ranges at requested timeline positions, preserve transforms and audio settings, apply supported native timing/volume choices, and export through the same single native export path. |

Input transport uses the original authorized resource resolver; native Swift also accepts already authorized ResourceInput values. Output can be directed to a new caller-authorized file URL supplied only through the typed Swift integration, keeping large videos file-backed. Wire JSON must not expose arbitrary file destinations. With no file destination, a typed inline output can be returned for callers that choose it. The existing host owns final artifact registration and preview.

Export must stage output separately, avoid replacing an existing destination, remove incomplete owned products on failure, retain actual native progress and distinguish cancellation from an already committed output receipt. The OS27 export resumption API is verified in SDK and remains part of the approved continuity integration: native resumable output/state must live in the original workspace/artifact/checkpoint infrastructure, not a new job registry.

## Remaining approved media coverage

| Area | Required operation families and integration |
| --- | --- |
| Capture/recording | Native camera/microphone authorization/status; available devices/formats/quality; explicit authorized photo/audio/video capture; start/stop/cancel; interruptions, route changes, background lifecycle; existing SDK camera and chat audio owners. |
| AVFAudio/TTS | Actual installed voices/languages, voice/utterance parameters, native speech file synthesis and existing playback controls; rate/pitch/volume boundaries from Apple; speech range/delegate progress; session/interruption/route state; user-owned concurrent operations. |
| Media conversion/encoding | AVAudioFile/AVAudioConverter supported conversion; AVAssetReader/Writer and VideoToolbox actual codec/capability discovery; image/frame-to-video encoding, native transforms and supported export presets. No codec availability guessed from enum presence. |
| MediaPlayer/MusicKit | Authorization, actual account/subscription state, native song/album/artist/playlist search, library/playlist actions supported by the SDK, authorized app/system player queue/transport/state, content URLs. Preserve content rights and report unavailable native media. |
| ShazamKit | Native file/authorized PCM signatures and music matching, actual matches/time data, catalog/account/entitlement availability, supported library actions; reuse caller capture instead of acquiring another microphone engine. |
| MusicUnderstanding | Verified SDK27 actor MusicUnderstandingSession accepts AVAsset or caller AVReadOnlyAudioPCMBuffer AsyncSequence; analyses include instrument activity, key, loudness, pace, rhythm and structure. Implement actual typed results/cancellation and incremental loudness where supported. |
| MediaIntelligence | Verified SDK27 VideoAnalyzer accepts HighlightAnalysisRequest and KeyFrameAnalysisRequest. FaceGroupAnalyzer has caller workingDirectory, asset insert/update/delete, update and native entity/face queries. Bind its required native persistent state to original authorized workspace storage; do not invent identities or a parallel artifact store. |

## Verified native references

Read-only installed iPhoneOS27.0 SDK verification confirmed public AVFoundation, AVFAudio, AVKit, VideoToolbox, MusicKit, ShazamKit, MusicUnderstanding and MediaIntelligence modules.

- https://developer.apple.com/documentation/avfoundation/avassetexportsession
- https://developer.apple.com/documentation/avfoundation/creating-images-from-a-video-asset
- https://developer.apple.com/documentation/avfoundation/avmutablecomposition
- https://developer.apple.com/documentation/avfoundation/avvideocomposition
- https://developer.apple.com/documentation/musicunderstanding
- https://developer.apple.com/documentation/mediaintelligence

Native output/control fixtures must verify source preservation, exact timing, track selection, image orientation, generated encoding/decoding, parallel calls, cancellation and committed-result behavior. Hosted capture/playback/UI/device evidence is separate from file-based model/compiler tests. No outstanding operation becomes available in the catalog until its actual native execution path and contract are implemented.
