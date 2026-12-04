import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
@preconcurrency import UserNotifications

// Fixture wrappers stand in only for OS-created UNNotification/Response and UI
// presentation objects. Public UNNotificationRequest/content, all Hanlin payload
// decoders, immutable presentation validation and the durable queue remain real.
public struct NotificationFixture {
    public let request: UNNotificationRequest
}
public struct ResponseFixture {
    public let notification: NotificationFixture
    public let actionIdentifier: String
}
public enum ResponseDisposition: Equatable {
    case dismiss, dismissAndForwardAction, doNotDismiss
}
struct ConfigurationFixture {
    let notificationCategoryIdentifier: String?
    let store: HanlinScriptExtensions.HanlinScriptExtensionStore
}
extension HanlinScriptExtensions.HanlinScriptExtensionStore {
    init(hostConfiguration: ConfigurationFixture) { self = hostConfiguration.store }
}
private struct ViewFixture { var bounds = CGRect(x: 0, y: 0, width: 320, height: 360) }
@MainActor
private final class ModelFixture {
    var error: String?
    var receiptStatus: String?
    var request: HanlinNativePresentationRequest?
    var store: HanlinScriptExtensions.HanlinScriptExtensionStore?
    var storage: HanlinNativePresentationStorage = .shared
    var displayName = "MiniApp"
}
@MainActor
open class NotificationResponseControllerHarness {
    public typealias UNNotification = NotificationFixture
    public typealias UNNotificationResponse = ResponseFixture
    public typealias UNNotificationContentExtensionResponseOption = ResponseDisposition
    private let model = ModelFixture()
    private var payload: HanlinNotificationPresentationPayload?
    private var continuation: HanlinNotificationEvent?
    private var receivedNotification: NotificationFixture?
    private var notificationRequestID: String?
    private var sessionID = UUID()
    private var view = ViewFixture()
    private var preferredContentSize = CGSize.zero
    private let hostConfiguration: ConfigurationFixture

    init(store: HanlinScriptExtensions.HanlinScriptExtensionStore) {
        hostConfiguration = .init(notificationCategoryIdentifier: "hanlin.response.fixture", store: store)
    }
    private func loadViewIfNeeded() {}
    var admittedIdentity: HanlinScriptExtensionIdentity? { model.request?.identity }
    var admittedError: String? { model.error }

    func respond(to request: UNNotificationRequest, action: String = "open") -> [ResponseDisposition] {
        var callbacks: [ResponseDisposition] = []
        didReceive(ResponseFixture(notification: .init(request: request), actionIdentifier: action)) {
            callbacks.append($0)
        }
        return callbacks
    }

__ORIGINAL_METHODS__
}

private struct HanlinNotificationContentError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
