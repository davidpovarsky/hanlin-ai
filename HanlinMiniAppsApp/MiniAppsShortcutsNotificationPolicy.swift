import UserNotifications
import iTorahShortcutsKit

/// Thin host adapter for the original Bridge policy. A nil result preserves
/// Hanlin's existing notification routing and previous delegate.
enum MiniAppsShortcutsNotificationPolicy {
    static func presentationOptions(for notification: UNNotification) async -> Int? {
        guard let options = await iTorahBridge.shared.presentationOptions(for: notification) else { return nil }
        return Int(options.rawValue)
    }
}
