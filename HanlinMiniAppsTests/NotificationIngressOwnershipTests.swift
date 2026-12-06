import Foundation
import HanlinHostContracts
import UIKit
import UserNotifications
import XCTest
@testable import HanlinMiniApps

@MainActor
final class NotificationIngressOwnershipTests: XCTestCase {
    func testStandalonePushReportsNoAgentOwner() async {
        let result = await fetchResult(HanlinScriptingNotificationApplicationDelegate())
        XCTAssertEqual(result, .noData)
    }

    func testEmptyOriginalOwnerReportsNoNewData() async {
        let delegate = OriginalOwnerProbe(result: .success([]))
        let result = await fetchResult(delegate)
        XCTAssertEqual(result, .noData)
        XCTAssertEqual(delegate.events.count, 1)
    }

    func testOriginalOwnerAcknowledgementReportsNewData() async {
        let delegate = OriginalOwnerProbe(result: .success([UUID()]))
        let result = await fetchResult(delegate)
        XCTAssertEqual(result, .newData)
        XCTAssertEqual(delegate.events.count, 1)
    }

    func testOriginalOwnerFailureRemainsFailed() async {
        let delegate = OriginalOwnerProbe(result: .failure(ProbeFailure.originalOwner))
        let result = await fetchResult(delegate)
        XCTAssertEqual(result, .failed)
        XCTAssertEqual(delegate.events.count, 1)
    }

    func testOriginalRegistrationIsSynchronousAfterDelegateInstallation() {
        let center = UNUserNotificationCenter.current()
        let previous = center.delegate
        defer { center.delegate = previous }
        let delegate = OriginalOwnerProbe(result: .success(nil))
        XCTAssertTrue(delegate.application(UIApplication.shared, didFinishLaunchingWithOptions: nil))
        XCTAssertEqual(delegate.registrations, 1)
        XCTAssertNotNil(delegate.delegateAtRegistration)
        XCTAssertTrue(delegate.delegateAtRegistration === center.delegate)
        XCTAssertFalse(delegate.delegateAtRegistration === previous)
    }

    private func fetchResult(_ delegate: HanlinScriptingNotificationApplicationDelegate) async -> UIBackgroundFetchResult {
        await withCheckedContinuation { continuation in
            delegate.application(UIApplication.shared,
                didReceiveRemoteNotification: ["hanlinEventID": "original-owner-acceptance"]) { result in
                continuation.resume(returning: result)
            }
        }
    }
}

private enum ProbeFailure: Error { case originalOwner }

@MainActor
private final class OriginalOwnerProbe: HanlinScriptingNotificationApplicationDelegate {
    let result: Result<[UUID]?, Error>
    var events: [HanlinAgentTriggerEvent] = []
    var registrations = 0
    var delegateAtRegistration: (any UNUserNotificationCenterDelegate)?

    init(result: Result<[UUID]?, Error>) {
        self.result = result
        super.init()
    }

    override func receiveAgentTriggerEvent(_ event: HanlinAgentTriggerEvent) async throws -> [UUID]? {
        events.append(event)
        return try result.get()
    }

    override func registerAgentTriggerBackgroundTaskFromHost() -> Bool {
        registrations += 1
        delegateAtRegistration = UNUserNotificationCenter.current().delegate
        return false
    }
}
