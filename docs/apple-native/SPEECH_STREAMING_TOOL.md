# Original Speech streaming Tool and Composer

This integration uses the existing `AppleNativeTool(kind: .speech)`, original
Speech service, native request/response DTOs, canonical JSON codec and Host
authority. It introduces no microphone owner, audio session, capture queue,
resampler, model installer or alternate recognition provider.

## Explicit detector configuration

The original Speech composer now offers a detector engine for native discovery
and an explicit companion choice: use the message, SpeechTranscriber, or
DictationTranscriber. Activity operations keep their original detector identity;
a companion never changes their meaning into transcription. The requested
locale remains explicit. A legacy engine cannot execute PCM operations.

The companion is projected only for operations that accept it. The original
request validator still checks full operation/engine/locale compatibility.
Missing options keep the message's parameters. Invalid settings and malformed
reporting options reject transactionally before a modified request is returned.

## Partial results

The existing partial-transcript switch now applies to both modern file and
PCM transcription by selecting Apple's original `volatileResults` reporting
option. Other reporting options keep their values and order. Explicit false
removes that option; absence preserves the original request. Legacy file
recognition retains its existing `reportPartialResults` and
`requiresOnDeviceRecognition` fields. Activity-only companion results remain
drained privately by the shared service and are never shown as transcripts.

## Native result details

The existing Speech result card retains its original copy actions, final and
partial transcript rows, actual activity rows, warnings, metadata and exact
decimal frame fields. Additional children present only actual returned PCM
format and streaming limits. A missing wildcard format stays absent; no sample
rate, channel count, readiness, successful analysis or synthetic event is added.
The detail projection never starts an operation or mutates the original DTO.

## Transport boundaries

The original Tool and Broker now call the shared known-operation
`HanlinAppleSpeechHostRequest` decoder. Direct Broker dispatch selects Speech
before its generic parameter Data/JSON allocation. The shared decoder applies
the PCM wire bound before that allocation and rejects external audio files for
all three PCM operations. The Tool validates through the same decoder before
resolving an attachment; its original outer envelope has already been parsed.
Existing file/legacy decoding keeps its original limits and resource channel.

The generic `apple.invoke` envelope and mixed legacy/PCM Speech Tool envelope
discover their operation through the original canonical decoder. Their outer
conversion is a separate boundary; no whole-envelope preparse limit is claimed
for these mixed-operation routes. There is no substring operation sniffing,
second JSON parser, or new limit imposed on the old file API.

## Verification ledger

The new App suite declares 11 methods / 21 executions. It covers explicit
companion/locale projection, preserved detector identity, modern PCM/file
partial choices, original legacy keys, transactional rejection, absent native
format, exact reported limits and unchanged DTO bytes. It invokes no model,
microphone, asset reservation or installation.

These are authored App tests until the original full-App owner executes them.
Portable Swift grammar/source review is separate from App compilation/runtime.
The shared Speech admission51 PASS, iOS two-architecture compile PASS,
setup receipt and four genuine native-assets SKIPs remain tied to their own
exact source; none is reclassified as live PCM acceptance by this UI change.
