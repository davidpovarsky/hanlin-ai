import UserNotifications
import iTorahShortcutsKit

/// Thin host adapter for the original Bridge policy. A nil result preserves
/// Hanlin's existing notification routing and previous delegate.
enum MiniAppsShortcutsNotificationPolicy {
    static func presentationOptions(notificationIdentifier: String, hasSound: Bool) async -> Int? {
        guard let options = await iTorahBridge.shared.presentationOptions(notificationIdentifier: notificationIdentifier, hasSound: hasSound) else { return nil }
        return Int(options.rawValue)
    }
}
