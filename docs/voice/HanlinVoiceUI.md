# HanlinVoiceUI — shared native voice presentation

Asana: 1221530539768300. This is a scoped source contribution, not a new
agent, speech, playback, storage or communication engine.

## Host integration

The public `HanlinVoiceUI` and `HanlinVoiceOrb` live in the existing
`HanlinChatUI` SDK product. The host passes a current
`HanlinVoiceSnapshot` and only the `HanlinVoiceActions` it actually
supports. The host remains the sole owner of permissions, session lifecycle,
media, conversation identity, transcript history, model/provider selection,
cancellation and routing. Invoke actions on the main actor; the host must
guard in-flight commands, generation changes and teardown.

- **Hanlin dictation:** the existing `SpeechRecognizer.audioLevel` is real RMS.
  The existing recording interface uses the shared orb with its established
  RMS normalization. Recording, authorization, stop, insertion, optimized
  draft and cancellation owners are unchanged.
- **Hanlin turn-based voice:** in an active chat, stop dictation and
  review the text. “Send and read reply aloud” uses the registered composer
  with a plain text draft. Forms, attachments, quotes and home drafts keep
  their existing send paths. Only the successful, persisted answer of the
  admitted group can reach the chosen speech provider. The sheet uses no
  message audio cache. Speech activity follows actual playback, with no
  simulated speaker level. Interrupt stops speech. End cancels only the
  matching live turn and closes the sheet. Dismissal and backgrounding
  detach the observer and stop playback while preserving the chat.
  Returning to dictation requires a new tap to record.
- **CommunicationKit / Meetings:** current Kit owns `CommunicationSession.room`,
  joining/leaving, participant observation and microphone opt-in. Bind room
  connection state, actual participant speaking/levels, and the existing
  microphone actions; do not create another Room or token provider. A
  peer-to-peer connection must never invent AI thinking/transcript events.
  Current CommunicationKit module has a lower deployment target and does
  not depend on Hanlin SDK; prefer an optional host-supplied accessory,
  rather than a reverse dependency or duplicated voice renderer.
- **Nim:** mount the same presentation only where the canonical channel
  reports a supported authorized voice session. Do not expose unsupported
  controls or access messages without authorization.

Only pass user-facing sanitized error strings. A transcript list is an
ephemeral presentation input: use stable unique IDs and replace partials by
ID instead of duplicating entries. Do not retain or upload media/transcripts
in this presentation layer.

## Upstream comparison and design

- Murmur 0.2.0: MIT, exact revision
  `84642c44862856cfbd092d429e613cd889dde289`; iOS 17/macOS 14; no
  GitHub Release objects observed. Its Metal shader/render lifecycle needs
  separate performance and consumer qualification. To avoid importing an
  unqualified shader dependency into the actively released SDK, this slice
  uses an original bounded vector contour (four paths, 73 points each),
  animated only on real level changes, with Reduce Motion support. It does
  not vendor Murmur or its artwork; parity/performance still needs measured
  device acceptance.
- LiveKit SwiftUI agent starter (MIT): exact revision
  `9f390e34249498e4ad6c11f258a46855e35b3f32`. LiveKit Swift SDK 2.21.0
  (Apache-2.0), revision `d7fa66c27009e15b04ccec7807fbd928a2e473ff`.
  CommunicationKit already pins the SDK; do not import the starter app.
  Its Agent Session.isConnected includes connecting and reconnecting.
  Derive readiness from actual room connection state, not that boolean.
  Preserve provider capabilities and transcript finality.

## Acceptance boundaries

State projection tests verify disconnected/stale media, mic authorization,
muting versus remote speech, thinking, invalid levels and visible transcript
values. A focused standalone SwiftUI compile/test does not validate the
full app, SDK export fingerprint, accessibility, simulator screenshots,
physical microphone/route, live AI or LiveKit transport, native consumer
integration, signing or TestFlight. The release owner coordinates these
gates on the current integrated candidate.

## Coordinated source handoff

Hanlin PR #120 contains the shared UI and dictation integration. Maktabah PR
#147 publishes the two default-nil accessory hooks against e288d65; it does
not change the current SDK pin or mount the unqualified consumer proposal.
The host patch is recorded in communication-proposal/ and must not be applied
before the owners join the actual compatible app and SDK dependencies. Both
PRs are draft; full integration and release remain open.
