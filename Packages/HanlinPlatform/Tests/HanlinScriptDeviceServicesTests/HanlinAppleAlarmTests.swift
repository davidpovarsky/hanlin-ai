import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import AlarmKit
#endif

@Suite("Apple Alarm operation contracts")
struct HanlinAppleAlarmTests {
    @Test(arguments: [
        #"{"operation":"start_timer","id":"broken","title":"Tea","durationSeconds":60}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":" ","durationSeconds":60}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":0}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":null}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":60,"snoozeSeconds":-1}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"relative","hour":24,"minute":0}}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"relative","hour":7,"minute":0,"weekdays":["monday","monday"]}}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"relative","hour":7,"minute":0,"zone":"Asia/Jerusalem"}}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"fixed","fixedDate":"2099-01-01T07:00:00"}}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"fixed","fixedDate":"2000-01-01T07:00:00Z"}}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Morning","schedule":{"kind":"relative","hour":7,"minute":0},"presentation":{"snoozeButtonTitle":"Again"}}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":60,"presentation":{"tint":{"red":2,"green":0,"blue":0,"opacity":1}}}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":60,"presentation":{"stopButtonTitle":"Fake"}}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"Tea","durationSeconds":60,"soundName":"../private.caf"}"#,
        #"{"operation":"cancel","id":"00000000-0000-0000-0000-000000000001","state":"paused"}"#,
        #"{"operation":"list","limit":0}"#,
        #"{"operation":"list","offset":-1}"#,
        #"{"operation":"list","state":null}"#
    ])
    func malformedRequestsFailBeforeNativeMutation(json: String) {
        #expect(throws: (any Error).self) { try HanlinAlarmOperationRequest.decode(json) }
    }

    @Test
    func durationsAndFutureSchedulesHaveNoProductCap() throws {
        let id = UUID()
        try HanlinAlarmOperationRequest(operation: .startTimer, id: id, title: "Long duration",
            durationSeconds: 31_536_000, snoozeSeconds: 0.25).validate()
        try HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: id, title: "Future",
            schedule: .init(fixedDate: Date().addingTimeInterval(10 * 365 * 86_400))).validate()
        try HanlinAlarmOperationRequest(operation: .list, limit: 1_000_000, offset: 10_000).validate()
        for seconds in [Double.infinity, -.infinity, .nan, -1, 0] {
            #expect(throws: (any Error).self) {
                try HanlinAlarmOperationRequest(operation: .startTimer, id: id, title: "Invalid",
                    durationSeconds: seconds).validate()
            }
        }
    }

    @Test
    func civilAndAbsoluteSchedulesStayDistinct() throws {
        let relative = try HanlinAlarmOperationRequest.decode(
            #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"בוקר","schedule":{"kind":"relative","hour":7,"minute":30,"weekdays":["sunday","thursday"]},"localeIdentifier":"he"}"#)
        #expect(relative.schedule?.kind == .relative)
        #expect(relative.schedule?.weekdays == [.sunday, .thursday])
        #expect(relative.title == "בוקר")
        let absolute = try HanlinAlarmOperationRequest.decode(
            #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"Future","schedule":{"kind":"fixed","fixedDate":"2099-01-01T07:00:00+02:00"}}"#)
        #expect(absolute.schedule?.fixedDate == ISO8601DateFormatter().date(from: "2099-01-01T05:00:00Z"))
        var mixed = HanlinAppleAlarmSchedule(hour: 7, minute: 0)
        mixed.fixedDate = Date().addingTimeInterval(100)
        #expect(throws: (any Error).self) { try mixed.validate() }
    }

    @Test
    func catalogMatchesNativePayloadAndRequiredWidget() throws {
        for operation in HanlinAlarmOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "alarms." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(descriptor.limitations.contains { $0.contains("ActivityConfiguration") })
            #expect(descriptor.verification["device"] == "NOT_RUN")
        }
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
    @Test @MainActor
    func nativeSchedulesPreserveAllSupportedWeekdaysAndTime() throws {
        let schedule = HanlinAppleAlarmSchedule(hour: 23, minute: 59, weekdays: HanlinAppleAlarmWeekday.allCases)
        try schedule.validate()
        let native = HanlinAppleAlarmService.nativeSchedule(schedule)
        #expect(HanlinAppleAlarmService.scheduleValue(native) == schedule)
        let date = Date(timeIntervalSince1970: 4_070_908_800)
        let fixed = HanlinAppleAlarmSchedule(fixedDate: date)
        #expect(HanlinAppleAlarmService.scheduleValue(HanlinAppleAlarmService.nativeSchedule(fixed)) == fixed)
        _ = try HanlinAppleAlarmService.configuration(.init(operation: .startTimer, id: UUID(),
            title: "תה", durationSeconds: 30, snoozeSeconds: 10, localeIdentifier: "he"))
    }

    @Test @MainActor
    func cancellationAndInvalidInputsPrecedeAuthorizationAndManagerAccess() async throws {
        let service = HanlinAppleAlarmService()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .requestAuthorization))
        }
        do {
            _ = try await task.value
            Issue.record("A cancelled request must not ask for AlarmKit authorization")
        } catch is CancellationError {}
        do {
            _ = try await service.execute(.init(operation: .startTimer, id: UUID(), title: "Invalid", durationSeconds: -1))
            Issue.record("Invalid duration must be rejected before permission or native execution")
        } catch is HanlinAppleDeviceServiceError {}
    }
    #endif
}
