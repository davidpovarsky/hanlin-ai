import Foundation

extension HanlinAppleCapabilityCatalog {
    static var calendarOperations: [HanlinAppleCapabilityDescriptor] {
        guard let function = HanlinCalendarOperationSchema.toolSchema()["function"] as? [String: Any],
              let shared = function["parameters"] as? [String: Any] else {
            preconditionFailure("The canonical EventKit schema has no parameters")
        }
        return HanlinCalendarOperation.allCases.map { operation in
            var request = shared
            var properties = request["properties"] as? [String: Any] ?? [:]
            properties["operation"] = ["type": "string", "const": operation.rawValue]
            if var entityTypeSchema = properties["entity_type"] as? [String: Any] {
                if let entityType = operation.authorizationEntityType {
                    entityTypeSchema["enum"] = [entityType]
                } else if [.getCalendar, .defaultCalendar, .createCalendar, .updateCalendar, .deleteCalendar].contains(operation) {
                    entityTypeSchema["enum"] = ["event", "reminder"]
                }
                properties["entity_type"] = entityTypeSchema
            }
            request["properties"] = properties
            var required = ["operation"]
            if operation.requiresIdentifier { required.append("identifier") }
            if operation == .listEvents { required += ["start_date", "end_date"] }
            if operation == .findByExternalIdentifier { required.append("external_identifier") }
            if [.getCalendar, .defaultCalendar, .createCalendar, .updateCalendar, .deleteCalendar].contains(operation) {
                required.append("entity_type")
            }
            if [.createEvent, .updateEvent, .createReminder, .updateReminder].contains(operation) { required.append("item") }
            if [.createCalendar, .updateCalendar].contains(operation) { required.append("calendar") }
            request["required"] = required
            let names = calendarNames(operation)
            var result = descriptor(
                operationID: "calendar." + operation.rawValue, family: "calendar", framework: "EventKit",
                english: names.0, hebrew: names.1, request: request,
                response: object([
                    "status": ["type": "string", "const": "succeeded"],
                    "operation": ["type": "string", "const": operation.rawValue],
                    "committed": boolean, "verification": string, "data": calendarDataSchema(operation)
                ], required: ["status", "operation", "committed", "verification", "data"]),
                swiftSymbol: "HanlinAppleCalendarService.execute(_: HanlinCalendarOperationRequest)",
                sourceFile: "HanlinAppleCalendarOperations.swift",
                sideEffect: operation.changesData ? (operation.rawValue.hasPrefix("delete") ? "delete" : "write") :
                    (operation == .requestAccess ? "requestPermission" : "read"),
                usageDescriptions: operation == .authorizationStatus ? [] :
                    ["NSCalendarsFullAccessUsageDescription", "NSRemindersFullAccessUsageDescription"],
                requiresPermission: operation != .authorizationStatus, toolIDs: ["manage_calendar"],
                limitations: [
                    "EventKit owns OS authorization and account availability; an empty result does not prove permission.",
                    "Local IDs can change after account resynchronization. Re-read IDs before updates.",
                    "Only fields exposed by the public EventKit API are writable.",
                    "Schemas document wire values; native validation additionally enforces operation-specific field combinations."
                ]
            )
            result.presentation = ["activity": "calendar", "result": "existing calendar/reminder cards",
                                   "composer": "operation-dependent", "open": "EventKitUI for exact events; native details for reminders"]
            result.examples = [.init(
                consumer: "swift", language: "swift",
                code: """
                import HanlinScriptDeviceServices
                @MainActor func example() async throws {
                    let request = try HanlinCalendarOperationRequest.decode(\(swiftRawJSONString(calendarExample(operation))))
                    let receipt = try await HanlinAppleCalendarService().execute(request)
                    print(receipt.modelText)
                }
                """,
                verification: "NOT_RUN; replace synthetic IDs with IDs returned by a read"
            )]
            return result
        }
    }

    private static func swiftRawJSONString(_ value: String) -> String {
        "#" + "\"" + value + "\"" + "#"
    }

    private static func calendarExample(_ operation: HanlinCalendarOperation) -> String {
        var values: [String: Any] = ["operation": operation.rawValue]
        if operation.requiresIdentifier { values["identifier"] = "SYNTHETIC_ID_REPLACE_FROM_READ" }
        if [.getCalendar, .defaultCalendar, .createCalendar, .updateCalendar, .deleteCalendar, .requestAccess].contains(operation) {
            values["entity_type"] = "event"
        }
        if operation == .listEvents {
            values["start_date"] = "2026-12-01"; values["end_date"] = "2026-12-02"
        }
        if operation == .findByExternalIdentifier { values["external_identifier"] = "SYNTHETIC_EXTERNAL_ID" }
        if operation == .createEvent {
            values["item"] = ["title": "Example", "start_date": "2026-12-01T10:00:00Z", "end_date": "2026-12-01T10:30:00Z"]
        } else if operation == .createReminder { values["item"] = ["title": "Example"] }
        else if [.updateEvent, .updateReminder].contains(operation) { values["item"] = ["notes": "Example update"] }
        if operation == .createCalendar {
            values["calendar"] = ["title": "Example", "source_identifier": "SYNTHETIC_SOURCE_ID"]
        } else if operation == .updateCalendar { values["calendar"] = ["title": "Example renamed"] }
        do {
            let bytes = try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys])
            return String(decoding: bytes, as: UTF8.self)
        } catch { preconditionFailure("Invalid static EventKit example") }
    }

    private static func calendarNames(_ operation: HanlinCalendarOperation) -> (String, String) {
        switch operation {
        case .authorizationStatus: ("Read calendar and reminders authorization", "בדיקת הרשאות יומן ותזכורות")
        case .requestAccess: ("Request EventKit access", "בקשת גישה ליומן ולתזכורות")
        case .listSources: ("List calendar accounts", "רשימת חשבונות יומן")
        case .getSource: ("Read calendar account", "פרטי חשבון יומן")
        case .listCalendars: ("List calendars and reminder lists", "רשימת יומנים ורשימות תזכורות")
        case .getCalendar: ("Read calendar or reminders list", "פרטי יומן או רשימת תזכורות")
        case .defaultCalendar: ("Read default calendar or reminders list", "יומן או רשימת תזכורות ברירת מחדל")
        case .createCalendar: ("Create calendar or reminders list", "יצירת יומן או רשימת תזכורות")
        case .updateCalendar: ("Update calendar or reminders list", "עדכון יומן או רשימת תזכורות")
        case .deleteCalendar: ("Delete calendar or reminders list", "מחיקת יומן או רשימת תזכורות")
        case .listEvents: ("Search calendar events", "חיפוש אירועי יומן")
        case .getEvent: ("Read exact calendar event", "קריאת אירוע יומן לפי מזהה")
        case .createEvent: ("Create calendar event", "יצירת אירוע יומן")
        case .updateEvent: ("Update calendar event", "עדכון אירוע יומן")
        case .deleteEvent: ("Delete calendar event", "מחיקת אירוע יומן")
        case .listReminders: ("Search reminders", "חיפוש תזכורות")
        case .getReminder: ("Read exact reminder", "קריאת תזכורת לפי מזהה")
        case .createReminder: ("Create reminder", "יצירת תזכורת")
        case .updateReminder: ("Update reminder", "עדכון תזכורת")
        case .deleteReminder: ("Delete reminder", "מחיקת תזכורת")
        case .completeReminder: ("Complete reminder", "סימון תזכורת כהושלמה")
        case .reopenReminder: ("Reopen reminder", "פתיחת תזכורת מחדש")
        case .findByExternalIdentifier: ("Find calendar items by external ID", "חיפוש פריטי יומן לפי מזהה חיצוני")
        case .refresh: ("Refresh EventKit sources", "רענון מקורות היומן")
        }
    }

    private static func calendarDataSchema(_ operation: HanlinCalendarOperation) -> [String: Any] {
        let source = object(["identifier": string, "title": string, "type": integer, "is_delegate": boolean],
                            required: ["identifier", "title", "type", "is_delegate"])
        let calendar = object([
            "identifier": string, "title": string, "type": integer,
            "allows_content_modifications": boolean, "is_subscribed": boolean, "is_immutable": boolean,
            "allowed_entity_types": integer, "supported_event_availabilities": integer,
            "source": ["anyOf": [source, ["type": "null"]]], "color": string
        ], required: ["identifier", "title", "type", "allows_content_modifications", "is_subscribed",
                      "is_immutable", "allowed_entity_types", "supported_event_availabilities", "source"])
        let nullableString: [String: Any] = ["type": ["string", "null"]]
        let item: [String: Any] = [
            "type": "object",
            "properties": [
                "identifier": string, "external_identifier": nullableString,
                "calendar_identifier": nullableString, "title": string, "type": ["enum": ["calendar", "reminder"]],
                "notes": nullableString, "location": nullableString, "url": nullableString, "time_zone": nullableString,
                "start_date": nullableString, "end_date": nullableString, "due_date": nullableString,
                "created_at": nullableString, "modified_at": nullableString, "occurrence_date": nullableString,
                "is_all_day": boolean, "is_completed": boolean, "priority": integer,
                "availability": integer, "status": integer,
                "alarms": ["type": "array", "items": ["type": "object"]],
                "recurrence_rules": ["type": "array", "items": ["type": "object"]],
                "attendees": ["type": "array", "items": ["type": "object"]]
            ],
            "required": ["identifier", "title", "type"],
            "description": "The precise EventKit snapshot also includes public read-only participant, recurrence, component and source fields."
        ]
        switch operation {
        case .authorizationStatus:
            return object(["event": string, "reminder": string], required: ["event", "reminder"])
        case .requestAccess:
            return object(["granted": boolean, "authorization": object(["event": string, "reminder": string])],
                          required: ["granted", "authorization"])
        case .listSources: return ["type": "array", "items": source]
        case .getSource: return source
        case .listCalendars: return ["type": "array", "items": calendar]
        case .getCalendar, .createCalendar, .updateCalendar: return calendar
        case .defaultCalendar: return ["anyOf": [calendar, ["type": "null"]]]
        case .deleteCalendar: return object(["deleted_calendar": calendar], required: ["deleted_calendar"])
        case .listEvents, .listReminders:
            return object(["items": ["type": "array", "items": item], "total_count": integer, "truncated": boolean],
                          required: ["items", "total_count", "truncated"])
        case .getEvent, .getReminder, .createEvent, .updateEvent, .createReminder, .updateReminder, .completeReminder, .reopenReminder:
            return item
        case .deleteEvent: return object(["deleted_item": item, "span": string], required: ["deleted_item", "span"])
        case .deleteReminder: return object(["deleted_item": item], required: ["deleted_item"])
        case .findByExternalIdentifier: return ["type": "array", "items": item]
        case .refresh: return object(["refresh_requested": boolean], required: ["refresh_requested"])
        }
    }
}
