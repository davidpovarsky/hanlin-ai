import Foundation
import UserNotifications

/// One received notification owns its content, callback and download work.
/// Expiry and late completion may race, but neither can affect another delivery.
final class HanlinNotificationDelivery: @unchecked Sendable {
    private let lock = NSLock()
    private var content: UNMutableNotificationContent?
    private var handler: ((UNNotificationContent) -> Void)?
    private var work: Task<Void, Never>?

    init(content: UNMutableNotificationContent, handler: @escaping (UNNotificationContent) -> Void) {
        self.content = content
        self.handler = handler
    }

    func update(_ mutation: (UNMutableNotificationContent) -> Void) {
        lock.withLock {
            guard let content, handler != nil else { return }
            mutation(content)
        }
    }

    func attach(_ task: Task<Void, Never>) {
        let finished = lock.withLock {
            guard handler != nil else { return true }
            work = task
            return false
        }
        // Expiry can precede assignment of the task created by didReceive.
        if finished { task.cancel() }
    }

    @discardableResult
    func finish() -> Bool {
        let pending = lock.withLock {
            let pending = (handler, content, work)
            handler = nil
            content = nil
            work = nil
            return pending
        }
        pending.2?.cancel()
        guard let handler = pending.0, let content = pending.1 else { return false }
        // Never invoke system callbacks while holding the mutable-state lock.
        handler(content)
        return true
    }
}
