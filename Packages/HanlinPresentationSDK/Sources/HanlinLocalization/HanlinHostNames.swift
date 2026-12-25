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

    /// One of the SDK's own sentences, with the host's name for the assistant.
    public static func string(_ key: String, table: String? = nil) -> String {
        current.naming(HanlinLocalization.bundle.localizedString(forKey: key, value: key, table: table))
    }

    /// Puts the host's name where a translated sentence says Hanlin. Replacing it in the finished sentence, rather
    /// than a `%@` in each table, covers every language and leaves the other hosts' sentences as they are. The
    /// separate Hanlin MiniApps app and the names of formats stay.
    public func naming(_ sentence: String) -> String {
        guard assistant != "Hanlin" else { return sentence }
        let name = NSRegularExpression.escapedTemplate(for: assistant)
        // A Hebrew prefix joins a Hebrew name without the hyphen it has before a Latin one.
        let isHebrew = assistant.unicodeScalars.first.map { (0x05D0...0x05EA).contains($0.value) } ?? false
        let pattern = "(?:AI )?Hanlin(?: AI)?(?![\\w-]| MiniApps| Script)"
        var result = sentence
        if isHebrew {
            result = result.replacingOccurrences(of: "\u{05BE}" + pattern, with: name, options: .regularExpression)
        }
        return result.replacingOccurrences(of: pattern, with: name, options: .regularExpression)
    }
}
