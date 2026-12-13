import HanlinExtensionContracts
import Foundation
import HanlinScriptExtensions
import OSLog
import UserNotifications

open class HanlinNotificationService: UNNotificationServiceExtension, @unchecked Sendable {
    private let suppliedConfiguration: HanlinExtensionHostConfiguration?

    open var hostConfiguration: HanlinExtensionHostConfiguration {
        suppliedConfiguration ?? .init()
    }

    public override init() {
        self.suppliedConfiguration = nil
        super.init()
    }

    public init(configuration: HanlinExtensionHostConfiguration) {
        self.suppliedConfiguration = configuration
        super.init()
    }

    private static let logger = Logger(subsystem: "com.hanlin.ai", category: "NotificationIngress")
    private let stateLock = NSLock()
    private var deliveries: [UUID: HanlinNotificationDelivery] = [:]

    open override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else {
            contentHandler(request.content)
            return
        }
        if let category = hostConfiguration.notificationCategoryIdentifier {
            content.categoryIdentifier = category
        }
        let deliveryID = UUID()
        let delivery = HanlinNotificationDelivery(content: content, handler: contentHandler)
        stateLock.withLock { deliveries[deliveryID] = delivery }

        persistMiniAppEvent(in: content, delivery: delivery)

        guard let value = content.userInfo["media-url"] as? String,
              let remoteURL = URL(string: value) else {
            finish(deliveryID)
            return
        }
        let task = Task { [weak self, delivery] in
            guard let self else { delivery.finish(); return }
            if let attachment = try? await self.attachment(from: remoteURL) {
                delivery.update { $0.attachments = [attachment] }
            }
            self.finish(deliveryID)
        }
        delivery.attach(task)
    }

    open override func serviceExtensionTimeWillExpire() {
        let pending = stateLock.withLock {
            let pending = Array(deliveries.values)
            deliveries.removeAll()
            return pending
        }
        // Cancel actual download work and deliver each request's own best content.
        pending.forEach { $0.finish() }
    }

    private func persistMiniAppEvent(in content: UNMutableNotificationContent,
                                     delivery: HanlinNotificationDelivery) {
        guard content.userInfo[HanlinNotificationEvent.userInfoKey] != nil else { return }
        let metadata: [String: String]
        do {
            guard let event = try HanlinNotificationEvent.decode(userInfo: content.userInfo) else { return }
            let store = try HanlinScriptExtensionStore(hostConfiguration: hostConfiguration)
            let receipt = try HanlinNotificationInvocation.enqueue(event, in: store)
            metadata = ["invocationID": receipt.invocationID.uuidString.lowercased(),
                        "status": receipt.status.rawValue]
        } catch {
            let reason: String
            switch error {
            case HanlinInvocationQueueError.duplicateIdentity: reason = "duplicateIdentity"
            case HanlinInvocationQueueError.invalidEnvelope, is DecodingError: reason = "invalidEnvelope"
            case let failure as HanlinInvocationDispatchError: reason = failure.failure.rawValue
            default: reason = "storageUnavailable"
            }
            // An ingress rejection is not an invented action-result receipt.
            metadata = ["ingressStatus": "rejected", "reason": reason]
            Self.logger.error("notification_event_rejected: \(reason, privacy: .public)")
        }
        delivery.update { $0.userInfo[HanlinNotificationEvent.deliveryInfoKey] = metadata }
    }

    private func attachment(from remoteURL: URL) async throws -> UNNotificationAttachment {
        let (temporaryURL, response) = try await URLSession.shared.download(from: remoteURL)
        let suggestedName = response.suggestedFilename ?? remoteURL.lastPathComponent
        let destination = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appendingPathExtension((suggestedName as NSString).pathExtension)
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return try UNNotificationAttachment(identifier: "media", url: destination)
    }

    private func finish(_ deliveryID: UUID) {
        let delivery = stateLock.withLock { deliveries.removeValue(forKey: deliveryID) }
        delivery?.finish()
    }
}
