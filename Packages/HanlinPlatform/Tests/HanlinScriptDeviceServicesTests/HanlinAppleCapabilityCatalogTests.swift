import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Unified Apple capability contracts")
struct HanlinAppleCapabilityCatalogTests {
    @Test
    func calendarCatalogUsesExactNativeOperationSet() throws {
        let records = HanlinAppleCapabilityCatalog.search(.init(family: "calendar"))
        #expect(Set(records.map(\.operationID)) == Set(HanlinCalendarOperation.allCases.map { "calendar." + $0.rawValue }))
        #expect(Set(HanlinAppleCapabilityCatalog.operations.map(\.operationID)).count == HanlinAppleCapabilityCatalog.operations.count)
        for record in records {
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(record.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            let operation = try #require(properties["operation"] as? [String: String])
            #expect("calendar." + (operation["const"] ?? "") == record.operationID)
            #expect(record.toolIDs == ["manage_calendar"])
        }
    }

    @Test
    func discoveryPreservesUnknownAvailabilityAndUnwiredConsumers() throws {
        let records = HanlinAppleCapabilityCatalog.search(.init(text: "התראות"))
        #expect(!records.isEmpty)
        #expect(records.allSatisfy { $0.runtimeAvailability == "unknown" })
        #expect(HanlinAppleCapabilityCatalog.search(.init(consumer: "expo")).isEmpty)
        #expect(HanlinAppleCapabilityCatalog.descriptor(for: "calendar.made_up") == nil)
        let query = try JSONDecoder().decode(HanlinAppleCapabilityQuery.self, from: Data("{}".utf8))
        #expect(query.implementedOnly)
    }

    @Test
    func generatedArtifactsAreMachineReadableAndDoNotClaimUnrunPasses() throws {
        let decoded = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: HanlinAppleCapabilityCatalog.json())
        #expect(decoded.map(\.operationID) == HanlinAppleCapabilityCatalog.operations.map(\.operationID))
        #expect(decoded.allSatisfy { $0.verification["device"] == "NOT_RUN" })
        for entry in decoded {
            #expect(JSONSerialization.isValidJSONObject(
                try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))
            ))
        }
        let types = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(types.contains("\"calendar.get_event\""))
        #expect(types.contains("\"identifier\": string"))
        #expect(!types.contains(": any"))
        #expect(HanlinAppleCapabilityCatalog.markdown().contains("notifications.pending"))
    }

    @Test
    func callerChoosesCalendarPageSizeWithoutArtificialMaximum() throws {
        let request = try HanlinCalendarOperationRequest.decode(#"{"operation":"list_events","start_date":"2026-12-01","end_date":"2026-12-02","limit":2001}"#)
        #expect(request.limit == 2001)
        let record = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "calendar.list_events"))
        let schema = try #require(try JSONSerialization.jsonObject(with: Data(record.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let limit = try #require(properties["limit"] as? [String: Any])
        #expect(limit["maximum"] == nil)
    }

    @Test
    func notificationWirePreservesUnicodeAndTypedData() throws {
        let request = try HanlinAppleNotificationScheduleRequest.decode(
            #"{"id":"test.hebrew","title":"תזכורת","body":"שלום","badge":0,"userInfo":{"count":2,"nested":{"enabled":true}},"trigger":{"kind":"calendar","components":{"hour":9,"minute":30},"timeZoneIdentifier":"Asia/Jerusalem","repeats":true}}"#
        )
        #expect(request.notification.title == "תזכורת")
        #expect(request.notification.badge == 0)
        guard case let .calendar(components, zone, repeats) = request.notification.trigger else {
            Issue.record("Expected calendar trigger"); return
        }
        #expect(components == ["hour": 9, "minute": 30])
        #expect(zone == "Asia/Jerusalem" && repeats)
        let info = try #require(request.notification.userInfoJSON)
        let values = try #require(try JSONSerialization.jsonObject(with: info) as? [String: Any])
        #expect(values["count"] as? Int == 2)
    }

    @Test(arguments: [
        #"{"id":"x","title":"x","trigger":{"kind":"timeInterval","seconds":0}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"timeInterval","seconds":59,"repeats":true}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"immediate","repeats":true}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"calendar","components":{"hour":25}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"calendar","components":{"wrong":1}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"timeInterval","seconds":60,"extra":true}}"#,
        #"{"id":"x","title":"x","userInfo":"not-an-object"}"#,
        #"{"id":"x","title":"x","extra":"ignored-fields-are-not-allowed"}"#,
        #"{"id":" ","title":"x"}"#
    ])
    func malformedNotificationsFailBeforePermissionOrScheduling(json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleNotificationScheduleRequest.decode(json) }
    }

    @Test
    func notificationSystemMinimumAndLargeCallerIntervalsAreAccepted() throws {
        for seconds in [60.0, 86_400.0, 31_536_000.0] {
            try HanlinAppleNotificationTrigger(kind: .timeInterval, seconds: seconds, repeats: true).validate()
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleNotificationTrigger(kind: .timeInterval, seconds: .infinity).validate()
        }
    }
}
