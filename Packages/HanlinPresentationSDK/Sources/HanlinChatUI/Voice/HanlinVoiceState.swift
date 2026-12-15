import Foundation

/// Presentation-only projection of the existing host's voice session.
/// A host remains responsible for microphone permission, media, model runs,
/// transcripts, audio routing and teardown. No microphone or network is opened here.
public enum HanlinVoiceConnection: Equatable, Sendable {
    case idle, connecting, connected, reconnecting, ended, failed
}

public enum HanlinVoiceActivity: Equatable, Sendable {
    case waiting, listening, thinking, speaking
}

public enum HanlinVoicePhase: Equatable, Sendable {
    case idle, connecting, reconnecting, listening, thinking, speaking, muted, ended, error
    case ready
}

public enum HanlinVoicePermission: Equatable, Sendable {
    case unknown, requesting, granted, denied, restricted
}

public struct HanlinVoiceTranscript: Identifiable, Equatable, Sendable {
    public enum Speaker: Equatable, Sendable { case user, agent }
    public let id: String
    public let speaker: Speaker
    public let text: String
    public let isFinal: Bool

    public init(id: String, speaker: Speaker, text: String, isFinal: Bool) {
        self.id = id
        self.speaker = speaker
        self.text = text
        self.isFinal = isFinal
    }
}

public struct HanlinVoiceSnapshot: Equatable, Sendable {
    public let connection: HanlinVoiceConnection
    public let activity: HanlinVoiceActivity
    public let permission: HanlinVoicePermission
    public let isMuted: Bool
    public let microphoneLevel: Double
    public let speakerLevel: Double
    /// Host-owned ordered entries with stable unique IDs; partials replace the matching ID.
    public let transcript: [HanlinVoiceTranscript]
    /// Sanitized, localized user-facing copy only; never pass raw provider errors.
    public let errorMessage: String?

    public init(
        connection: HanlinVoiceConnection,
        activity: HanlinVoiceActivity = .waiting,
        permission: HanlinVoicePermission = .unknown,
        isMuted: Bool = false,
        microphoneLevel: Double = 0,
        speakerLevel: Double = 0,
        transcript: [HanlinVoiceTranscript] = [],
        errorMessage: String? = nil
    ) {
        self.connection = connection
        self.activity = activity
        self.permission = permission
        self.isMuted = isMuted
        self.microphoneLevel = Self.normalized(microphoneLevel)
        self.speakerLevel = Self.normalized(speakerLevel)
        self.transcript = transcript
        self.errorMessage = errorMessage
    }

    public var phase: HanlinVoicePhase {
        switch connection {
        case .idle: return .idle
        case .connecting: return .connecting
        case .reconnecting: return .reconnecting
        case .ended: return .ended
        case .failed: return .error
        case .connected:
            // Muting the local microphone does not stop remote playback or processing.
            switch activity {
            case .speaking: return .speaking
            case .thinking: return .thinking
            case .waiting: return isMuted ? .muted : .ready
            case .listening:
                if isMuted { return .muted }
                return permission == .granted ? .listening : .ready
            }
        }
    }

    /// Never fabricate movement (or expose an old audio level after disconnection).
    public var visibleLevel: Double {
        switch phase {
        case .listening: return microphoneLevel
        case .speaking: return speakerLevel
        default: return 0
        }
    }

    private static func normalized(_ level: Double) -> Double {
        level.isFinite ? min(1, max(0, level)) : 0
    }
}
