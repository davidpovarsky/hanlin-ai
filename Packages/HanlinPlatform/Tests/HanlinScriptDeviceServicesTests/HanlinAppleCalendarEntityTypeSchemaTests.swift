import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Calendar entity-type schema admission")
struct HanlinAppleCalendarEntityTypeSchemaTests {
    private func entitySchema(_ operation: HanlinCalendarOperation) throws -> ([String], [String]) {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "calendar." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let entity = try #require(properties["entity_type"] as? [String: Any])
        #expect(entity["type"] as? String == "string")
        return (try #require(entity["enum"] as? [String]), try #require(schema["required"] as? [String]))
    }

    private func json(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }

    @Test(arguments: [HanlinCalendarOperation.getEvent, .getReminder, .getCalendar])
    func entityTypeSchemaMatchesPublicAdmission(_ representative: HanlinCalendarOperation) throws {
        let operations: [HanlinCalendarOperation]
        let admitted: [String]
        switch representative {
        case .getEvent:
            operations = [.listEvents, .getEvent, .createEvent, .updateEvent, .deleteEvent]
            admitted = ["event"]
        case .getReminder:
            operations = [.listReminders, .getReminder, .createReminder, .updateReminder,
                          .deleteReminder, .completeReminder, .reopenReminder]
            admitted = ["reminder"]
        case .getCalendar:
            operations = [.getCalendar, .defaultCalendar, .createCalendar, .updateCalendar, .deleteCalendar]
            admitted = ["event", "reminder"]
        default:
            Issue.record("Unexpected representative operation")
            return
        }
        for operation in operations {
            let (values, required) = try entitySchema(operation)
            #expect(values == admitted)
            #expect(required.contains("entity_type") == (representative == .getCalendar))
        }

        var object: [String: Any] = ["operation": representative.rawValue,
                                     "identifier": "synthetic-id", "entity_type": "both"]
        let rejected = try json(object)
        let error: HanlinCalendarRequestError = representative == .getCalendar
            ? .invalidField("entity_type must identify events or reminders")
            : .invalidField("entity_type conflicts with operation")
        #expect(throws: error) {
            try HanlinCalendarOperationRequest.decode(rejected)
        }
        for entity in admitted {
            object["entity_type"] = entity
            let decoded = try HanlinCalendarOperationRequest.decode(try json(object))
            #expect(decoded.operation == representative)
            #expect(decoded.entityType == entity)
            #expect(decoded.identifier == "synthetic-id")
        }
        if representative != .getCalendar {
            object.removeValue(forKey: "entity_type")
            let omitted = try HanlinCalendarOperationRequest.decode(try json(object))
            #expect(omitted.entityType == nil)
        } else {
            for operation in [HanlinCalendarOperation.authorizationStatus, .requestAccess,
                              .listSources, .getSource, .listCalendars, .findByExternalIdentifier, .refresh] {
                let (values, required) = try entitySchema(operation)
                #expect(values == ["event", "reminder", "both"])
                #expect(!required.contains("entity_type"))
            }
            let both = try HanlinCalendarOperationRequest.decode(
                #"{"operation":"list_calendars","entity_type":"both"}"#)
            #expect(both.entityType == "both")
        }
    }
}
