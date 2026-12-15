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
actual live voice/meter updates on an approved room. No media transmitted,
simulators started, builds, repo edits, or pushes were performed here.
