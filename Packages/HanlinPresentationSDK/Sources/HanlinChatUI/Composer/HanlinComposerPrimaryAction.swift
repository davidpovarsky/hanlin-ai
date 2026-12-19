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

/// Registration can precede the first ready render. Only a positive,
/// matching endpoint may advance an explicit request to microphone capture.
public enum HanlinLiveAdmissionDecision: Equatable, Sendable {
    case waitForMount, reject, start

    public static func mayRequest(modelAvailable: Bool, hasForm: Bool, hasDraft: Bool) -> Bool {
        modelAvailable && !hasForm && !hasDraft
    }

    public static func resolve(ownsRoute: Bool, registered: Bool, matchesRegistration: Bool,
                               matchesSource: Bool, acceptsInput: Bool, ready: Bool, cancelled: Bool = false) -> Self {
        guard !cancelled, ownsRoute, matchesRegistration else { return .reject }
        guard registered else { return .waitForMount }
        guard matchesSource, acceptsInput else { return .reject }
        return ready ? .start : .waitForMount
    }
}
