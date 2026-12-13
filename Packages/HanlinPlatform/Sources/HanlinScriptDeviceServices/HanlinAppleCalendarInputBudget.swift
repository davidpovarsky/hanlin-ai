import Foundation

/// Trusted admission policy for the existing EventKit request paths.
/// This value is deliberately not Codable: a model request cannot grant itself
/// a larger budget. These are input bounds, not limits on EventKit result memory.
public struct HanlinAppleCalendarInputBudget: Sendable {
    public static let standard = Self()

    public let maximumRequestJSONBytes: Int
    public let maximumStringUTF8Bytes: Int
    public let maximumTotalStringUTF8Bytes: Int
    public let maximumCollectionElements: Int

    public init(
        maximumRequestJSONBytes: Int = 64 * 1_048_576,
        maximumStringUTF8Bytes: Int = 1_048_576,
        maximumTotalStringUTF8Bytes: Int = 8 * 1_048_576,
        maximumCollectionElements: Int = 65_536
    ) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumCollectionElements = maximumCollectionElements
    }

    /// Call before forming Data or parsing a known Calendar JSON request.
    public func validateWireByteCount(_ count: Int) throws {
        try validatePolicy()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinCalendarRequestError.invalidField("input_budget.request_json_bytes")
        }
    }

    func validatePolicy() throws {
        guard maximumRequestJSONBytes > 0, maximumStringUTF8Bytes > 0,
              maximumTotalStringUTF8Bytes > 0, maximumCollectionElements > 0 else {
            throw HanlinCalendarRequestError.invalidField("input_budget")
        }
    }

    func validateStrings(_ fields: [(String, String?)]) throws {
        var admission = try Admission(self)
        for (name, value) in fields { try admission.string(value, field: name) }
    }

    func validateSearch(_ request: HanlinCalendarSearchRequest) throws {
        try validateStrings([
            ("keyword", request.keyword), ("location", request.location),
            ("event_type", request.eventType)
        ])
    }

    func validateWrite(_ request: HanlinCalendarWriteRequest) throws {
        try validateStrings([
            ("type", request.type), ("title", request.title),
            ("location", request.location), ("notes", request.notes)
        ])
    }

    func validateIdentifier(_ identifier: String) throws {
        try validateStrings([("identifier", identifier)])
    }

    func validateCalendarIdentifiers(_ identifiers: [String]) throws {
        var admission = try Admission(self)
        try admission.strings(identifiers, field: "calendar_identifiers")
    }

    func validateReminder(
        identifier: String?, calendarIdentifier: String?, title: String,
        notes: String?, dueDateComponentValues: [String: Int]?,
        timeZoneIdentifier: String?
    ) throws {
        var admission = try Admission(self)
        for (name, value) in [
            ("identifier", identifier), ("calendar_identifier", calendarIdentifier),
            ("title", Optional(title)), ("notes", notes),
            ("time_zone", timeZoneIdentifier)
        ] { try admission.string(value, field: name) }
        try admission.components(dueDateComponentValues, field: "due_components")
    }

    /// The original JSONSerialization/JSONDecoder pair remains the decoder.
    /// After its bounded wire allocation, reject oversized collections before
    /// the original nested validation loops and typed array decoding.
    func validateRawCollections(_ object: [String: Any]) throws {
        var admission = try Admission(self)
        func count(_ value: Any?) -> Int { (value as? NSArray)?.count ?? 0 }
        try admission.collection(count(object["calendar_identifiers"]), field: "calendar_identifiers")
        guard let item = object["item"] as? [String: Any] else { return }
        try admission.collection(count(item["clear_fields"]), field: "clear_fields")
        try admission.collection(count(item["alarms"]), field: "alarms")
        for key in ["start_components", "due_components"] {
            if let values = item[key] as? NSDictionary {
                try admission.collection(values.count, field: key)
            }
        }
        guard let rules = item["recurrence_rules"] as? NSArray else { return }
        try admission.collection(rules.count, field: "recurrence_rules")
        for value in rules {
            guard let rule = value as? NSDictionary else { continue }
            for key in ["days_of_week", "days_of_month", "months_of_year",
                        "weeks_of_year", "days_of_year", "set_positions"] {
                try admission.collection(count(rule[key]), field: "recurrence." + key)
            }
        }
    }

    func validateOperation(_ request: HanlinCalendarOperationRequest) throws {
        var admission = try Admission(self)
        for (name, value) in [
            ("operation", Optional(request.operation.rawValue)),
            ("entity_type", request.entityType), ("identifier", request.identifier),
            ("external_identifier", request.externalIdentifier),
            ("occurrence_date", request.occurrenceDate),
            ("source_identifier", request.sourceIdentifier), ("keyword", request.keyword),
            ("start_date", request.startDate), ("end_date", request.endDate),
            ("access", request.access), ("span", request.span)
        ] { try admission.string(value, field: name) }
        try admission.strings(request.calendarIdentifiers, field: "calendar_identifiers")
        if let fields = request.calendar {
            for (name, value) in [
                ("calendar.title", fields.title), ("calendar.source_identifier", fields.sourceIdentifier),
                ("calendar.color", fields.color)
            ] { try admission.string(value, field: name) }
        }
        if let item = request.item { try admission.item(item) }
    }

    /// Subtraction-based accounting avoids overflow even with an Int.max policy.
    /// Arrays are counted with duplicates; no input is copied or deduplicated to
    /// make an oversized collection appear smaller.
    private struct Admission {
        let policy: HanlinAppleCalendarInputBudget
        var remainingStringBytes: Int
        var remainingElements: Int

        init(_ policy: HanlinAppleCalendarInputBudget) throws {
            try policy.validatePolicy()
            self.policy = policy
            remainingStringBytes = policy.maximumTotalStringUTF8Bytes
            remainingElements = policy.maximumCollectionElements
        }

        mutating func string(_ value: String?, field: String) throws {
            guard let value else { return }
            let count = value.utf8.count
            guard count <= policy.maximumStringUTF8Bytes, count <= remainingStringBytes else {
                throw HanlinCalendarRequestError.invalidField("input_budget." + field + ".utf8_bytes")
            }
            remainingStringBytes -= count
        }

        mutating func collection(_ count: Int, field: String) throws {
            guard count >= 0, count <= remainingElements else {
                throw HanlinCalendarRequestError.invalidField("input_budget." + field + ".collection_elements")
            }
            remainingElements -= count
        }

        mutating func strings(_ values: [String]?, field: String) throws {
            guard let values else { return }
            try collection(values.count, field: field)
            for value in values { try string(value, field: field) }
        }

        mutating func components(_ values: [String: Int]?, field: String) throws {
            guard let values else { return }
            try collection(values.count, field: field)
            // Every originally supported DateComponents field is named explicitly.
            // Reject impossible key counts before the original Set construction.
            guard values.count <= 14 else {
                throw HanlinCalendarRequestError.invalidField("input_budget." + field + ".component_count")
            }
            for key in values.keys { try string(key, field: field) }
        }

        mutating func location(_ value: HanlinCalendarLocationFields?) throws {
            try string(value?.title, field: "structured_location.title")
        }

        mutating func item(_ value: HanlinCalendarItemFields) throws {
            for (name, text) in [
                ("title", value.title), ("calendar_identifier", value.calendarIdentifier),
                ("notes", value.notes), ("location", value.location), ("url", value.url),
                ("time_zone", value.timeZone), ("start_date", value.startDate),
                ("end_date", value.endDate), ("due_date", value.dueDate),
                ("completion_date", value.completionDate), ("availability", value.availability)
            ] { try string(text, field: "item." + name) }
            try components(value.startComponents, field: "start_components")
            try components(value.dueComponents, field: "due_components")
            try location(value.structuredLocation)
            try strings(value.clearFields, field: "clear_fields")
            if let alarms = value.alarms {
                try collection(alarms.count, field: "alarms")
                for alarm in alarms {
                    try string(alarm.absoluteDate, field: "alarm.absolute_date")
                    try string(alarm.proximity, field: "alarm.proximity")
                    try location(alarm.structuredLocation)
                }
            }
            if let rules = value.recurrenceRules {
                try collection(rules.count, field: "recurrence_rules")
                for rule in rules {
                    try string(rule.frequency, field: "recurrence.frequency")
                    try string(rule.endDate, field: "recurrence.end_date")
                    try collection(rule.daysOfWeek?.count ?? 0, field: "recurrence.days_of_week")
                    try collection(rule.daysOfMonth?.count ?? 0, field: "recurrence.days_of_month")
                    try collection(rule.monthsOfYear?.count ?? 0, field: "recurrence.months_of_year")
                    try collection(rule.weeksOfYear?.count ?? 0, field: "recurrence.weeks_of_year")
                    try collection(rule.daysOfYear?.count ?? 0, field: "recurrence.days_of_year")
                    try collection(rule.setPositions?.count ?? 0, field: "recurrence.set_positions")
                }
            }
        }
    }
}
