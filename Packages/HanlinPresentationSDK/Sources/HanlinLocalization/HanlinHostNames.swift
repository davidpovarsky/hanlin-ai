import Foundation

/// The two names the SDK's own sentences insert. A host that never sets them
/// keeps "Hanlin" for both.
///
/// Set `HanlinHostNames.current` once, before the first SDK screen appears.
/// Names of the separate Hanlin AI and Hanlin MiniApps apps, of model
/// providers and of file formats do not follow this setting.
public struct HanlinHostNames: Hashable, Sendable {
    /// What the host calls the assistant.
    public var assistant: String
    /// The app as the person finds it on the Home Screen and in Settings.
    public var application: String

    public init(assistant: String = "Hanlin", application: String = "Hanlin") {
        self.assistant = assistant
        self.application = application
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var stored = HanlinHostNames()

    /// Read from any thread: tool and network code builds sentences too.
    public static var current: HanlinHostNames {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
