import Foundation
import HanlinScriptingApplicationRuntime
import Testing

@Suite("Unavailable scripting services")
struct HanlinScriptingUnavailableServicesTests {
    @Test("System and presentation fallbacks preserve their public error codes")
    func system() async throws {
        try await expectUnavailable("service_unavailable") {
            _ = try await HanlinScriptingUnavailableSystemLoader.load(operation: "pasteboard.read", payloadJSON: "{}")
        }
        try await expectUnavailable("system_ui_unavailable") {
            _ = try await HanlinScriptingUnavailableSystemUILoader.load(.previewText("שלום"))
        }
        try await expectUnavailable("image_codec_unavailable") {
            _ = try HanlinScriptingUnavailableImageJPEGEncoder.encode(Data(), compressionQuality: 1)
        }
    }

    @Test("Health fallbacks share the same error across request types")
    func health() async throws {
        let start = Date(timeIntervalSince1970: 0)
        let end = start.addingTimeInterval(3600)
        try await expectUnavailable("health_unavailable") {
            _ = try await HanlinScriptingUnavailableHealthStatisticsLoader.load(
                .init(metric: .stepCount, startDate: start, endDate: end, options: [.cumulativeSum])
            )
        }
        try await expectUnavailable("health_unavailable") {
            _ = try await HanlinScriptingUnavailableHealthActivitySummariesLoader.load(
                .init(startComponents: ["year": 2026], endComponents: ["year": 2026])
            )
        }
        try await expectUnavailable("health_unavailable") {
            _ = try await HanlinScriptingUnavailableHealthWorkoutsLoader.load(
                .init(startDate: start, endDate: end, limit: 1, reversed: false)
            )
        }
    }

    @Test("Device and assistant fallbacks distinguish unavailable services from empty results")
    func services() async throws {
        try await expectUnavailable("location_unavailable") {
            _ = try await HanlinScriptingUnavailableLocationLoader.load(.init(action: .requestCurrent))
        }
        try await expectUnavailable("notifications_unavailable") {
            _ = try await HanlinScriptingUnavailableNotificationLoader.load(
                .init(action: .removeAllPendingsOfCurrentScript)
            )
        }
        try await expectUnavailable("reminders_unavailable") {
            _ = try await HanlinScriptingUnavailableReminderLoader.load(.calendars)
        }
        try await expectUnavailable("live_activity_unavailable") {
            _ = try await HanlinScriptingUnavailableLiveActivityLoader.load(.init(action: .areActivitiesEnabled))
        }
        try await expectUnavailable("assistant_unavailable") {
            _ = try await HanlinScriptingUnavailableAssistantLoader.load(.init(kind: .streaming, prompt: "שלום"))
        }
    }

    private func expectUnavailable(_ code: String, operation: () async throws -> Void) async throws {
        do {
            try await operation()
            Issue.record("Expected a native error with code \(code)")
        } catch let error as HanlinScriptingNativeError {
            #expect(error.name == "Error")
            #expect(error.code == code)
            #expect(!error.message.isEmpty)
        }
    }
}
