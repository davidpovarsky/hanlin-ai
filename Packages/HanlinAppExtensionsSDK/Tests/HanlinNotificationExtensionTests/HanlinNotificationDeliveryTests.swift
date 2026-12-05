import Foundation
import Testing
import UserNotifications
@testable import HanlinNotificationExtension

private final class NotificationDeliveryRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var received: [String] = []
    private var cancelled = 0

    func record(_ content: UNNotificationContent) {
        lock.withLock { received.append(content.body) }
    }

    func recordCancellation() {
        lock.withLock { cancelled += 1 }
    }

    var bodies: [String] { lock.withLock { received } }
    var cancellationCount: Int { lock.withLock { cancelled } }
}

private func notificationDelivery(_ body: String, recorder: NotificationDeliveryRecorder)
    -> HanlinNotificationDelivery {
    let content = UNMutableNotificationContent()
    content.body = body
    return HanlinNotificationDelivery(content: content, handler: recorder.record)
}

@Test func notificationDeliveriesCompleteInReverseOrderWithoutCrossingContent() {
    let firstRecorder = NotificationDeliveryRecorder()
    let secondRecorder = NotificationDeliveryRecorder()
    let first = notificationDelivery("first", recorder: firstRecorder)
    let second = notificationDelivery("second", recorder: secondRecorder)

    second.update { $0.body = "second with media" }
    #expect(second.finish())
    first.update { $0.body = "first with media" }
    #expect(first.finish())
    first.update { $0.body = "late first" }
    second.update { $0.body = "late second" }
    #expect(!first.finish())
    #expect(!second.finish())
    #expect(firstRecorder.bodies == ["first with media"])
    #expect(secondRecorder.bodies == ["second with media"])
}

@Test func notificationExpiryCancelsOwnedWorkAndReturnsBestContentOnce() async {
    let recorder = NotificationDeliveryRecorder()
    let delivery = notificationDelivery("best content", recorder: recorder)
    let work = Task<Void, Never> {
        await withTaskCancellationHandler {
            try? await Task.sleep(for: .seconds(5))
        } onCancel: {
            recorder.recordCancellation()
        }
    }
    delivery.attach(work)
    #expect(delivery.finish())
    await work.value

    delivery.update { $0.body = "late download" }
    #expect(!delivery.finish())
    #expect(recorder.cancellationCount == 1)
    #expect(recorder.bodies == ["best content"])
}

@Test func notificationWorkAttachedAfterExpiryIsCancelled() async {
    let recorder = NotificationDeliveryRecorder()
    let delivery = notificationDelivery("expired", recorder: recorder)
    #expect(delivery.finish())
    let work = Task<Void, Never> {
        await withTaskCancellationHandler {
            try? await Task.sleep(for: .seconds(5))
        } onCancel: {
            recorder.recordCancellation()
        }
    }
    delivery.attach(work)
    await work.value
    #expect(recorder.cancellationCount == 1)
    #expect(recorder.bodies == ["expired"])
}

@Test func notificationConcurrentFinishInvokesOriginalCallbackExactlyOnce() {
    let recorder = NotificationDeliveryRecorder()
    let delivery = notificationDelivery("original", recorder: recorder)
    DispatchQueue.concurrentPerform(iterations: 32) { _ in
        delivery.finish()
    }
    #expect(recorder.bodies == ["original"])
}

@Test func notificationExpiryDoesNotCancelAnotherDeliveryWork() async {
    let firstRecorder = NotificationDeliveryRecorder()
    let secondRecorder = NotificationDeliveryRecorder()
    let first = notificationDelivery("first", recorder: firstRecorder)
    let second = notificationDelivery("second", recorder: secondRecorder)
    let firstWork = Task<Void, Never> { try? await Task.sleep(for: .seconds(5)) }
    let secondWork = Task<Void, Never> { try? await Task.sleep(for: .seconds(5)) }
    first.attach(firstWork)
    second.attach(secondWork)

    #expect(first.finish())
    await firstWork.value
    #expect(firstWork.isCancelled)
    #expect(!secondWork.isCancelled)
    #expect(firstRecorder.bodies == ["first"])
    #expect(secondRecorder.bodies.isEmpty)

    #expect(second.finish())
    await secondWork.value
    #expect(secondWork.isCancelled)
    #expect(secondRecorder.bodies == ["second"])
}
