# CommunicationKit consumer seam (source proposal, not built)

Verified source owner branch Maktabah feature/meetings-v5-aviv-20261214,
e288d65c6898ee435f0faa5ecda078333bd37859. The package
Vendor/iTorahCommunicationKit/Package.swift declares iOS 16 / macOS 13 /
macCatalyst 16 and exact LiveKit Swift 2.21.0, LiveKitComponents 0.1.7 only.
Do not add the broad Hanlin SDK graph or raise platform deployment baselines.
Current Hanlin root and HanlinPresentationSDK package baselines are iOS 27 /
macOS 26. The consumer should link only the existing HanlinChatUI
product with HanlinVoiceUI once the owner approves its focused distribution and source pin.
No duplicate source files in a second SDK.

The proposed patch adds an optional accessory factory at the existing
CommunicationRoomPanel mounting seam. The factory takes the original
CommunicationSession; no new Room, token, microphone, participant, storage,
transport or transcript owner. Default nil preserves old hosts. The original
tokenProvider remains the final closure parameter for source compatibility.
The adapter Swift file is consumer-only. The existing native meeting controls
remain the only audio action authority; the shared view receives nil actions,
not duplicate controls. No unverified transcript capability is declared.

Exact LiveKit 2.21.0 upstream tag source was read:
- Sources/LiveKit/Core/Room.swift blob 334d75143c44b35b2c7ad9867af53e56fbc7a3dd:
  room connectionState / activeSpeakers / localParticipant, ObservableObject.
- Sources/LiveKit/Participant/Participant.swift blob
  b2d53506f3d80f6bc26c82f934935a35cbeb0165: public audioLevel, isSpeaking,
  isMicrophoneEnabled; state mutation invokes participant AND room
  objectWillChange on MainActor.
- Sources/LiveKit/Types/ConnectionState.swift blob
  e41ca5da8560e6d3b911111d4e1f3e4972f6a2bb: disconnected, connecting,
  reconnecting, connected, disconnecting.
- Sources/LiveKit/Participant/LocalParticipant.swift blob
  ba01bcc7a9e89d498dfa6c3e560ad616169adcfb: existing local setMicrophone.
  Adapter does not call it directly, leaving the existing control unchanged.

Connected or reconnecting rooms only mount the accessory. Local mic
publication is used as there-is-a-real-microphone signal, not a cached OS
permission grant; when unpublished permission remains unknown. Remote
speaking status is from actual activeSpeakers. Capture and playback meters
are zero when unavailable, and no timer is used. Room state changes repaint
the accessory. No thinking state or AI transcript is invented for human calls.
A voice-only agent may later reuse the same view with its own actual
agent state/transport and exact user consent.

Integration gates: check accepted host package pin and ownership with
Orly and Matan, review and apply patch to the actual latest source, compile
on each target deployment, test default no-accessory behavior, join/leave,
reconnect, microphone enable/mute/denial, HE/EN/RTL, compact Dynamic Type,
actual live voice/meter updates on an approved room. No media was transmitted, no simulator was started, and no native consumer build was performed. The two default-nil hooks were published as a separate draft in Maktabah PR #147 (head b14e5e60d1b4c7a616dd962c644691abfdf1b92d); the host patch is NOT applied.

## Additional source-only forwarding and host patches

- `communication-room-panel.patch`: first optional hook, unchanged.
- `meeting-invitation-forwarding.patch`: forwards the same optional factory
  through MeetingInvitationPanel while preserving the default old initializer.
  Base MeetingInvitationPanel.swift blob d866e11f918bbf32c088352a97c58c80fc35fc6a.
  The first two hooks may be proposed together independently of Hanlin pin changes.
- `otzaria-host-after-sdk-pin.patch`: **do not apply before coordinated SDK pin
  and product linking**. Adds the host-side adapter as a private type in the
  existing registered OtzariaStudyCallReaderPanel.swift, so no extra Xcode
  source-file membership is introduced. Base blob
  489ed7298220063ab9d52daa7c669f222c3243fb. It imports HanlinChatUI and LiveKit.
  The Maktabah host must already link compatible package products (including
  the accessible LiveKit module) and preserve the approved dependency graph;
  do not apply this patch alone to the old Meetings project.
  The standalone HanlinMeetingVoiceAccessory.swift file is a proposal
  reference, not another source to compile alongside this patch.

Both newly added patches and the initial patch passed one combined
`git apply --check` against exact GitHub-fetched e288d65 source files.
Read-only local verification /mnt/development/projects/meetings-aviv-v5-0357ceb2:
HEAD and live `git ls-remote --heads origin refs/heads/feature/meetings-v5-aviv-20261214`
e288d65c6898ee435f0faa5ecda078333bd37859;
tree c9762a0d49878184d61527db05767002ee437a62.
No compilation or runtime acceptance asserted.

Original owner links: https://github.com/davidpovarsky/Maktabah/pull/147 and https://github.com/davidpovarsky/hanlin-ai/pull/120. The current Otzaria branch has an existing HanlinSDK gitlink at 284b54803ab9708526cb19afcd5b89f36b72b141 but does not yet include the Meetings branch. The Meetings branch has no HanlinChatUI product linked. Preserve the current consumer pin until the owners qualify and coordinate its replacement.
