import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Apple Alarm snooze schema coherence")
struct HanlinAppleAlarmSnoozeSchemaTests {
    @Test(arguments: [HanlinAlarmOperation.scheduleAlarm, .startTimer])
    func customSnoozeTitleRequiresItsDuration(operation: HanlinAlarmOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "alarms." + operation.rawValue
        ))
        let schema = try descriptor.requestSchemaObject()
        let required = try #require(schema["required"] as? [String])
        let condition = try #require(schema["if"] as? [String: Any])
        let conditionProperties = try #require(condition["properties"] as? [String: Any])
        let presentationCondition = try #require(conditionProperties["presentation"] as? [String: Any])
        let consequence = try #require(schema["then"] as? [String: Any])
        #expect(Set(condition.keys) == ["required", "properties"])
        #expect(condition["required"] as? [String] == ["presentation"])
        #expect(Set(conditionProperties.keys) == ["presentation"])
        #expect(Set(presentationCondition.keys) == ["required"])
        #expect(presentationCondition["required"] as? [String] == ["snoozeButtonTitle"])
        #expect(Set(consequence.keys) == ["required"])
        #expect(consequence["required"] as? [String] == ["snoozeSeconds"])
        #expect(!required.contains("presentation"))
        #expect(!required.contains("snoozeSeconds"))

        var payload: [String: Any] = [
            "operation": operation.rawValue,
            "id": "00000000-0000-0000-0000-000000000001",
            "title": "Reminder",
            "presentation": ["snoozeButtonTitle": "Again"]
        ]
        if operation == .scheduleAlarm {
            payload["schedule"] = ["kind": "relative", "hour": 7, "minute": 30] as [String: Any]
            payload["preAlertSeconds"] = 60
        } else {
            payload["durationSeconds"] = 60
        }
        let missingDurationJSON = String(
            decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self
        )
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("alarm_snooze_button_requires_duration")) {
            try HanlinAlarmOperationRequest.decode(missingDurationJSON)
        }

        // Other countdown presentation stays valid without a snooze duration.
        payload["presentation"] = ["countdownTitle": "Remaining"]
        let absentTitleJSON = String(
            decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self
        )
        let admitted = try HanlinAlarmOperationRequest.decode(absentTitleJSON)
        #expect(admitted.operation == operation)
        #expect(admitted.presentation?.countdownTitle == "Remaining")
        #expect(admitted.presentation?.snoozeButtonTitle == nil)
        #expect(admitted.snoozeSeconds == nil)
    }
}
