/// A draft that is invalid or temporarily unsendable must never start the microphone.
public enum HanlinComposerPrimaryAction: Equatable, Sendable {
    case stop, send, live, unavailable

    public static func resolve(isResponding: Bool, hasText: Bool, hasAttachments: Bool,
                               canStartLive: Bool) -> Self {
        if isResponding { return .stop }
        if hasText || hasAttachments { return .send }
        return canStartLive ? .live : .unavailable
    }
}
