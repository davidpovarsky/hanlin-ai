import Foundation
import CloudKit
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptExtensions
import OSLog
import UIKit
import UserNotifications

/// Both native products install the same ingress before launch completes.
/// The service extension handles mutable remote alerts; this delegate also
/// handles local/nonmutable notifications delivered to or opened in the Host.
@MainActor
public class HanlinScriptingNotificationApplicationDelegate: NSObject, UIApplicationDelegate {
    private var notificationDelegate: HanlinNotificationCenterDelegate?

    public override init() { super.init() }

    // Standalone scripting has no agent owner. The original AI subclass supplies
    // its existing registered-context callbacks; these defaults grant no run.
    func registerAgentTriggerBackgroundTaskFromHost() -> Bool { false }

    func receiveAgentTriggerEvent(_ event: HanlinAgentTriggerEvent) async throws -> [UUID]? { nil }

    public func application(_ application: UIApplication,
                            didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        let delegate = HanlinNotificationCenterDelegate(previous: center.delegate) { [weak self] event in
            _ = try? await self?.receiveAgentTriggerEvent(event)
        }
        notificationDelegate = delegate
        center.delegate = delegate
        _ = registerAgentTriggerBackgroundTaskFromHost()
        return true
    }
    public func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                            fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        // Decode before crossing a task boundary; no credential/payload is written to diagnostics.
        let event = HanlinAgentNotificationIngress.push(userInfo)
        Task { @MainActor in
            do {
                guard let ids = try await receiveAgentTriggerEvent(event) else {
                    completionHandler(.noData); return
                }
                completionHandler(ids.isEmpty ? .noData : .newData)
            } catch { completionHandler(.failed) }
        }
    }
}

/// Native callbacks may arrive outside the main actor. Decode the immutable
/// event first; only its Sendable value crosses into the owning Host.
private final class HanlinNotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate {
    private static let logger = Logger(subsystem: "com.hanlin.ai", category: "NotificationIngress")
    private let previous: (any UNUserNotificationCenterDelegate)?
    private let receiveAgentEvent: @Sendable (HanlinAgentTriggerEvent) async -> Void

    init(previous: (any UNUserNotificationCenterDelegate)?,
         receiveAgentEvent: @escaping @Sendable (HanlinAgentTriggerEvent) async -> Void) {
        self.previous = previous
        self.receiveAgentEvent = receiveAgentEvent
        super.init()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> Int {
        #if HANLIN_MINIAPPS_SHORTCUTS
        // Snapshot value types before entering the original Bridge actor.
        let shortcutsIdentifier = notification.request.identifier
        let shortcutsHasSound = notification.request.content.sound != nil
        #endif
        await receive(notification.request.content.userInfo)
        await receiveAgentEvent(HanlinAgentNotificationIngress.notification(notification, actionID: nil))
        #if HANLIN_MINIAPPS_SHORTCUTS
        // The original SDK recognizes only its own request identifiers.
        // Unrelated notifications retain the existing Hanlin/delegate decision.
        if let options = await MiniAppsShortcutsNotificationPolicy.presentationOptions(
            notificationIdentifier: shortcutsIdentifier, hasSound: shortcutsHasSound) {
            return options
        }
        #endif
        // No original delegate meant no foreground presentation. Preserve that
        // behavior and any installed delegate's actual presentation decision.
        guard let previous,
              previous.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) else { return 0 }
        // Use the original Objective-C callback; Swift 6.4 cannot lower the
        // optional synthesized async forwarding thunk with C++ interoperability.
        return await withCheckedContinuation { continuation in
            previous.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { options in
                continuation.resume(returning: options)
            })
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier != UNNotificationDismissActionIdentifier {
            await receive(response.notification.request.content.userInfo)
        }
        await receiveAgentEvent(HanlinAgentNotificationIngress.notification(
            response.notification, actionID: response.actionIdentifier,
            responseText: (response as? UNTextInputNotificationResponse)?.userText))
        guard let previous,
              previous.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            previous.userNotificationCenter?(center, didReceive: response, withCompletionHandler: {
                continuation.resume()
            })
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                openSettingsFor notification: UNNotification?) {
        previous?.userNotificationCenter?(center, openSettingsFor: notification)
    }

    private func receive(_ userInfo: [AnyHashable: Any]) async {
        do {
            guard let event = try HanlinNotificationEvent.decode(userInfo: userInfo) else { return }
            try await HanlinScriptingPlatform.shared.receiveNotificationEvent(event)
        } catch {
            // Do not log notification text or fabricate a completed action.
            Self.logger.error("notification_event_not_enqueued")
        }
    }
}


/// The original delegate reports received notifications. This does not claim that a
/// scheduled request was delivered, or route one account's event into every SDK host.
private enum HanlinAgentNotificationIngress {
    static func notification(_ notification: UNNotification, actionID: String?, responseText: String? = nil) -> HanlinAgentTriggerEvent {
        let content = notification.request.content
        return .init(id: "notification:" + notification.request.identifier + ":"
            + String(notification.date.timeIntervalSince1970.bitPattern) + ":" + (actionID ?? "delivered"),
            kind: actionID == nil ? .notificationDelivered : .notificationAction,
            sourceID: "apple.notifications", occurredAt: notification.date,
            correlationID: notification.request.identifier,
            payload: .object(["notificationID": .string(notification.request.identifier),
                "actionID": actionID.map(HanlinJSONValue.string) ?? .null,
                "responseText": responseText.map(HanlinJSONValue.string) ?? .null,
                "categoryID": .string(content.categoryIdentifier), "title": .string(content.title),
                "body": .string(content.body), "userInfo": payload(content.userInfo)]))
    }

    static func push(_ userInfo: [AnyHashable: Any]) -> HanlinAgentTriggerEvent {
        let cloud = CKNotification(fromRemoteNotificationDictionary: userInfo)
        // APNs does not guarantee an application-visible stable delivery identifier.
        // A host-supplied identifier deduplicates redelivery; otherwise this UUID identifies
        // the actual received callback and makes no exactly-once claim.
        let suppliedID = userInfo["hanlinEventID"] as? String
        let notificationIdentity = cloud?.notificationID
        let notificationArchive = notificationIdentity.flatMap {
            try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true).base64EncodedString()
        }
        let subscriptionID = cloud?.subscriptionID
        let containerID = cloud?.containerIdentifier
        let id = suppliedID ?? UUID().uuidString
        return .init(id: "push:" + id, kind: cloud == nil ? .pushReceived : .cloudKitChanged,
            sourceID: subscriptionID ?? "apple.push", correlationID: subscriptionID,
            payload: .object(["notificationIdentityArchive": notificationArchive.map(HanlinJSONValue.string) ?? .null,
                "subscriptionID": subscriptionID.map(HanlinJSONValue.string) ?? .null,
                "containerID": containerID.map(HanlinJSONValue.string) ?? .null,
                "payload": payload(userInfo)]))
    }

    static func payload(_ value: [AnyHashable: Any]) -> HanlinJSONValue {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value),
              let decoded = try? HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded) else { return .null }
        return decoded
    }

}
