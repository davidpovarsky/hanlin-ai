// Proposed consumer composition only. Build in a native host which ALREADY
// depends on a compatible HanlinVoiceUI product and iTorahCommunicationKit.
// Do not add HanlinSDK itself to iTorahCommunicationKit.
import SwiftUI
import HanlinChatUI
import iTorahCommunicationKit
@preconcurrency import LiveKit

@MainActor
struct HanlinMeetingVoiceAccessory: View {
    @ObservedObject private var room: Room
    @ObservedObject private var local: LocalParticipant

    init(session: CommunicationSession) {
        self.room = session.room
        self.local = session.room.localParticipant
    }

    private var snapshot: HanlinVoiceSnapshot {
        let connection: HanlinVoiceConnection
        switch room.connectionState {
        case .connected: connection = .connected
        case .reconnecting: connection = .reconnecting
        case .connecting: connection = .connecting
        case .disconnected, .disconnecting: connection = .idle
        @unknown default: connection = .idle
        }
        let micEnabled = local.isMicrophoneEnabled()
        let remoteSpeakers = room.activeSpeakers.filter { $0 !== local && $0.isSpeaking }
        let remoteSpeaking = !remoteSpeakers.isEmpty
        let activity: HanlinVoiceActivity = remoteSpeaking
            ? .speaking
            : (micEnabled ? .listening : .waiting)
        return HanlinVoiceSnapshot(
            connection: connection,
            activity: activity,
            permission: micEnabled ? .granted : .unknown,
            isMuted: !micEnabled,
            microphoneLevel: micEnabled ? Double(local.audioLevel) : 0,
            speakerLevel: Double(remoteSpeakers.map(\.audioLevel).max() ?? 0)
        )
    }

    var body: some View {
        // Keep existing native mic/camera/screen-share/leave controls in
        // CommunicationRoomPanel. No simulated AI state or transcript.
        HanlinVoiceUI(snapshot: snapshot, actions: .init(), size: .compact)
            .frame(minHeight: 150, maxHeight: 220)
    }
}

// Mount from the existing approved host composition:
// CommunicationRoomPanel(session: session, voiceAccessory: { session in
//     AnyView(HanlinMeetingVoiceAccessory(session: session))
// }, tokenProvider: existingTokenProvider)
