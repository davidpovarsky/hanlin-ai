# Original speech synthesis completion cancellation

## Scope and original contract

This three-file correction starts at
d03457bc94249a4e3d57fed511f6d44e7317beed and changes only the final cancellation
boundary of HanlinAppleSpeechSynthesisService.execute. It adds a dedicated native
regression suite and this document. APPLE-NATIVE-TOOLS-03 is Asana task
1221037587993893 under master 1221037595047730.

The original serial native owner, AVSpeechSynthesizer.write, actual AVAudioFile
writer, installed non-personal voice selection, output staging/cleanup, exclusive
file commit, deadlines and public request/result shapes remain unchanged. The
original chat TextToSpeech playback controller, microphone/audio-session paths,
Translation and other active owners are outside this scope.

## Corrected behavior

The service already checked cancellation before inline bytes were delivered and
before the original exclusive file commit. It then awaited the final completed
progress callback and returned the result for both output modes. If that final
callback cancelled the current task, the direct inline API returned an audio
payload despite the cancellation.

After the final callback returns, inline output now checks Task cancellation.
A cancelled call throws CancellationError and its original deferred resource
cleanup removes private staging. No inline payload escapes to the caller.
The native work may already have finished: the completed progress event records
that fact, while cancellation still suppresses delivery of the in-memory result.

File output keeps its existing behavior. Once the exclusive native file commit
has succeeded, the actual receipt is returned even if the completed observer
cancels the task. There is no post-commit cancellation throw, file replay, false
rollback, new publisher or overwrite. The receipt's existing committed field and
all operation defaults remain unchanged.

The original Host wrapper already checks cancellation for inline results after
the service returns, while preserving actual committed-file acknowledgments.
This correction closes the direct Swift/native service difference without
changing that Host, Tool, global registration, schema or UI.

## New focused verification

HanlinAppleSpeechSynthesisCancellationTests authors two methods / three cases:

- CAF and WAV inline completion callbacks cancel their actual task after genuine
  native PCM. Each call must throw CancellationError, record one completed event
  with actual positive frame/byte/duration values, and remove private staging.
- WAV file completion cancellation must retain the actual committed file and
  receipt. Assertions reopen it with AVAudioFile, compare native frame/format
  values and SHA-256/byte count, read complete non-silent PCM, and check that only
  the committed file remains in the test's new owned UUID directory.

The tests use an actually installed standard en-US voice discovered through the
original service. Missing native voices fail the positive fixture; they are not
silently skipped or downloaded. The suite is serialized and the native runner
must supply its own process TMPDIR. It creates no player, microphone capture,
audio session mutation, personal-voice prompt or language/model installation.

The initial source-freeze receipt records AUTHORED_NOT_RUN. Its portable Swift
grammar, exact whole-file inverse and independent source review remain source
checks, separate from the actual native acceptance below. The sole native gate
compiled the original complete four modules and selected only this new suite
after fresh actual source, capacity, workspace and cache admission.

The original 15-method / 33-case native service cohort at
2894ff2786e50262ca54c9903410d967ab3aa744 is reused, not rerun. Its receipt is
media/speech-native-2894ff27/native-speech-concurrency-2894ff27-receipt.json,
SHA-256 80af9b725ad1b05d0df6dd1914a8978343295bc69573d6729fad99ad86d8a541.
The original file-CAF commit-boundary case and prior inline-WAV success remain
separate evidence. Host admission, transport, iOS, App, UI and physical-device
gates are not included in this correction's new focused acceptance.

Evidence:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/media/speech-synthesis-cancellation

## Actual native acceptance

Tested source: 653bb9ad7353603a65cadc5de983794cd58e906b. The original macOS
four-module gate job_b98aaccb7a3f started on 4 December 2026 at
19:04:24.163827 UTC and finished at 19:05:46.451084 UTC with exit 0.
Both new methods / all three executions passed, with no failed or skipped case.
SwiftPM used one build worker and selected only
HanlinAppleSpeechSynthesisCancellationTests.

The CAF and WAV inline cases exercised actual installed standard-voice native
synthesis, reached the completed callback, cancelled the same invoking task, and
threw CancellationError without returning the payload. The WAV file case reached
the same callback and cancellation but returned its actual committed receipt.
It verified the file through AVAudioFile, native frames/format/duration, complete
non-silent PCM, SHA-256 and byte count. Each case checked its permitted private
staging/output cleanup. The runner supplied one newly created, owned process
TMPDIR; no shared user output directory or clipboard was touched.

All 238 staged files (237 original production/resource files and the one new
test file) remained identical before and after execution. The original focused
Package.swift preserved its four modules, flags, resources and platforms; only
fixture/test-target names changed. The existing absent README exclusion warning
and unchanged SoundAnalysis weak-capture warning remain in the raw log. This
leaf does not claim to fix either warning.

Native raw log SHA-256:
608a1ddaa622c4480b6dc4b98b85a3d86e041484973fc62f5a1648a32c6dd94e.
Native result SHA-256:
2c8e81994193414aca6104bedb700fc8221b35095e23a0a7f5e7680f228c2b6e.
The 238-file source manifest SHA-256:
c2bebf8c9c5c3933567b24ac73e4df72ca729a7cf6f2a5dc5d2bd5c08e95cb50.

At 19:07:41 UTC both owned PIDs were absent, the original workspace lock was
successfully acquired and released, and the managed lease was terminal. The
36,349,200-byte test executable was rehashed without rerunning it:
c48a369c716c5ae462068c24185f287d0a29a13da14dcda0ad3ef035a9e9fdc4.
Sixteen bounded raw/source/package/runner/admission/result/log/release artifacts
were copied to the project evidence directory with identical hashes. All 238
source-manifest rows were also verified against tested Git blobs.
NATIVE-CUSTODY-01.json records those independent checks.

The final successor changes this document only and preserves both tested Swift
files byte for byte. There was no second native execution, old 15/33 replay,
iOS/App/Host/transport/physical-device gate, playback, microphone, personal-voice
authorization or voice/model installation in this correction.
