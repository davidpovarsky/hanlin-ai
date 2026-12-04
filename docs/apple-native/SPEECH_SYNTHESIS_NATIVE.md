# Original Apple speech synthesis to audio

Source scope: APPLE-NATIVE-TOOLS-03, Asana task `1221037587993893`, master `1221037595047730`.
This leaf implements the missing shared synthesis-to-file operation. The original App
`TextToSpeech` playback controller and its `3b20b079` / `6bd4e07e` performance fixes remain
the original playback path. No audio-session, microphone, capture, external TTS or playback
implementation is added here.

## Shared API

`HanlinAppleSpeechSynthesisService.execute(_:outputURL:progress:)` uses
`HanlinSpeechSynthesisRequest` and returns `HanlinSpeechSynthesisResult`.
Operations are `capabilities`, `voices`, and `synthesize`. The family catalog accessor is
`HanlinAppleCapabilityCatalog.speechSynthesisOperations`; global/Host registration belongs
to the coordinating owner and is not part of this leaf.

Use `voices` to discover current installed non-personal voice identifiers and native language,
name, quality, gender and novelty information. An optional language filter compares the native
identifier exactly, ignoring case. Synthesis accepts either one returned `voiceIdentifier` or
one `language`; omitting both asks Apple's native default selector. The effective returned voice
must still exist in Apple's currently available list, resolve through Apple's identifier initializer
(which returns nil for a voice unavailable on device), and must not be a personal voice. Personal
voices are always refused until an original explicit host UI grant is integrated. No voice is
installed and no permission dialog is requested.

Synthesis takes plain `text`, native `rate`, `pitchMultiplier`, `volume`, and `container`
(`caf` by default or `wav`). It uses `AVSpeechSynthesizer.write` with a real `AVAudioFile`.
`outputMode` defaults to `inline`; its result contains actual native container bytes. File mode
requires one new `outputURL` supplied through the original typed host channel. Paths, URLs,
authorization tokens and SSML are not JSON request fields.

## Authority, bounds and lifetime

The original `HanlinAppleResourceOutput` validates a new destination, creates private call-owned
staging, and commits by exclusive native rename. It does not overwrite existing files or create
another artifact store. The original Media hash helper calculates the receipt's SHA256 and byte
count. The finished file is reopened with `AVAudioFile` and checked against the actual callback
frame count, sample rate and channel count before any commit.

Text is limited to 10,000 UTF-16 units and 40,000 UTF-8 bytes. Output defaults to 16 MiB and is
bounded to 32 MiB. Generated audio and native lookup/synthesis time each default to 60 seconds
and admit a maximum of 120 seconds. PCM callback bytes are checked before writing; the actual
closed container size is checked again. The file may have container overhead beyond the PCM
count, so exceeding either bound fails before publication. Native format changes, zero-frame
output and mismatched reopened files fail explicitly.

Voice lookup stays on a serial background queue because Apple's synchronous discovery can
block. Cancellation/deadline releases the caller and ignores a late read-only lookup result;
it cannot terminate Apple's internal synchronous query. A discarded result cannot start a
synthesizer. Each admitted synthesis call uses one native actor backed by Apple's original
`DispatchSerialQueue` executor. Construction, utterance configuration, write dispatch, native
stop and retained lifetime stay on that executor, outside the main actor and Swift's shared
cooperative executor. The non-Sendable synthesizer and utterance never cross actor isolation.
Owner initialization is passive; cancellation is checked on entry and again after construction,
before submitting an utterance. One lock owns
each call's file/continuation and resolves it exactly once; late PCM callbacks cannot recreate a
closed writer. Cancellation or failure stops the retained synthesizer before staging cleanup.
The deadline requests cancellation but cannot forcibly interrupt a synchronous native constructor,
write or stop call; teardown finishes when that Apple call returns. This is not a hard real-time API.

Progress reports actual written frames/bytes/audio seconds using a bounded newest-event stream,
without a fabricated percentage. A host progress callback must return cooperatively; it is not
forcibly interrupted. Cancellation before commit removes call-owned staging. Once exclusive
commit succeeds, its receipt is retained even if the completion observer cancels the task.

Receipts contain the native selected voice, utterance settings, exact decimal-string frame and
byte counts, both native input PCM and reopened output file formats, the file hash and actual
content type. Duration seconds are derived from exact frame count and native sample rate.
Only an artifact reference issued by the original host may be used for an Open/Share action.

## Verification status

Source is authored against the installed Xcode 27 public `AVSpeechSynthesis.h` and original
Hanlin resource/output/Media helpers. The native fixture suite uses an actually installed English
voice, CAF/WAVE decoding, nonzero real PCM, hashes, immutable existing destinations, concurrent
calls, cancellation before entry/after PCM/around commit, and actual byte/duration/deadline bounds.
Missing native voices fail the positive fixture; they are not silently skipped or downloaded.
The separately added executor case enters the actual native owner from the main actor and
checks execution before/after suspension. It creates no synthesizer and claims no native audio
or UI timing acceptance. The original real-PCM cases remain the native lifetime gate.

The serial-owner successor preserves frozen source `cef18efc` and its original prepared gate.
Its changed scope is the owner, service call-site, family catalog, this document and one test;
request/result contracts, the exactly-once PCM writer, original output helper and all existing
32 test cases are unchanged. The installed SDK declares `voiceTraits` and its personal-voice
trait available from iOS 17/macOS 14; `DispatchSerialQueue` has the same minima. Both are below
the original package's iOS 27/macOS 26 targets and the catalog's iOS 27 minimum.

Native execution, iOS compilation, shared Host/SDK/tool/UI bindings, full-app and physical-device
acceptance are **NOT_RUN** for this new leaf until separately recorded. The focused gate is prepared
for the existing original PRO03 queue; no competing native job is dispatched. Existing Tabular
source `5b18a929` and its original 24 PASS / 6 FAIL plus pending corrected 7-method/10-case gate
remain unchanged and separate.
