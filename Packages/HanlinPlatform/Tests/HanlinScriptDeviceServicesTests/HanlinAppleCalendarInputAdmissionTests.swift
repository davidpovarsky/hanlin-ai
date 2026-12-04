import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import EventKit
#endif

@Suite("Original Calendar input admission")
struct HanlinAppleCalendarInputAdmissionTests {
    private func budget(
        wire: Int = 4_096, string: Int = 128, total: Int = 4_096, elements: Int = 64
    ) -> HanlinAppleCalendarInputBudget {
        .init(maximumRequestJSONBytes: wire, maximumStringUTF8Bytes: string,
              maximumTotalStringUTF8Bytes: total, maximumCollectionElements: elements)
    }

    private func json(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }

    private func rejection(_ body: () throws -> Void) -> String {
        do {
            try body()
            Issue.record("Expected an input admission failure.")
        } catch HanlinCalendarRequestError.invalidField(let field) {
            return field
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        return ""
    }

    @Test func exactWireBoundaryAndPreParserFailureUseOriginalDecoder() throws {
        let wire = #"{"operation":"authorization_status"}"#
        let exact = budget(wire: wire.utf8.count)
        let value = try HanlinCalendarOperationRequest.decode(wire, inputBudget: exact)
        #expect(value.operation == .authorizationStatus)
        #expect(rejection {
            _ = try HanlinCalendarOperationRequest.decode(wire, inputBudget: budget(wire: wire.utf8.count - 1))
        } == "input_budget.request_json_bytes")
        // This is invalid JSON. Admission must win before Data/JSON parsing.
        #expect(rejection {
            _ = try HanlinCalendarOperationRequest.decode("xxxx", inputBudget: budget(wire: 3))
        } == "input_budget.request_json_bytes")
    }

    @Test(arguments: ["wire_zero", "wire_negative", "string_zero", "string_negative",
                      "total_zero", "total_negative", "elements_zero", "elements_negative"])
    func invalidTrustedPoliciesAreRejectedEvenForEmptyWire(kind: String) {
        let value = kind.hasSuffix("zero") ? 0 : -1
        let policy = budget(
            wire: kind.hasPrefix("wire") ? value : 4_096,
            string: kind.hasPrefix("string") ? value : 128,
            total: kind.hasPrefix("total") ? value : 4_096,
            elements: kind.hasPrefix("elements") ? value : 64)
        #expect(rejection { try policy.validateWireByteCount(0) } == "input_budget")
    }

    @Test(arguments: [-1, 9, Int.max])
    func publicWireAdmissionRejectsNegativeAndExcessWithoutAllocation(count: Int) {
        #expect(rejection { try budget(wire: 8).validateWireByteCount(count) }
                == "input_budget.request_json_bytes")
    }

    @Test func extremePositivePolicyDoesNotOverflowAccounting() throws {
        let policy = budget(wire: .max, string: .max, total: .max, elements: .max)
        try policy.validateWireByteCount(.max)
        let value = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"list_reminders","keyword":"אב","calendar_identifiers":["same","same"]}"#,
            inputBudget: policy)
        #expect(value.keyword == "אב")
        #expect(value.calendarIdentifiers == ["same", "same"])
    }

    @Test(arguments: ["א", "🙂", "é"])
    func stringLimitsMeasureOriginalUTF8NotCharacterCount(scalar: String) throws {
        let text = String(repeating: scalar, count: 64)
        let wire = try json(["operation": "list_calendars", "keyword": text])
        #expect(text.utf8.count > text.count)
        let value = try HanlinCalendarOperationRequest.decode(
            wire, inputBudget: budget(string: text.utf8.count))
        #expect(value.keyword == text)
        let field = rejection {
            _ = try HanlinCalendarOperationRequest.decode(
                wire, inputBudget: budget(string: text.utf8.count - 1))
        }
        #expect(field == "input_budget.keyword.utf8_bytes")
    }

    @Test func cumulativeStringsChargeEveryRepeatedIdentifier() throws {
        let operation = "list_reminders"
        let wire = try json(["operation": operation, "keyword": "אב",
                             "calendar_identifiers": ["same", "same"]])
        let count = operation.utf8.count + "אב".utf8.count + 2 * "same".utf8.count
        let value = try HanlinCalendarOperationRequest.decode(
            wire, inputBudget: budget(total: count))
        #expect(value.calendarIdentifiers?.count == 2)
        #expect(rejection {
            _ = try HanlinCalendarOperationRequest.decode(wire, inputBudget: budget(total: count - 1))
        }.hasPrefix("input_budget."))
    }

    private func collectionFixture(_ path: String) -> (object: [String: Any], count: Int) {
        if path == "calendar_identifiers" {
            return (["operation": "list_reminders", "calendar_identifiers": ["same", "same"]], 2)
        }
        var item: [String: Any] = [:]
        var count = 2
        switch path {
        case "alarms":
            item[path] = [["relative_offset": -60], ["relative_offset": -60]]
        case "clear_fields":
            item[path] = ["notes", "notes"]
        case "recurrence_rules":
            item[path] = [["frequency": "daily"], ["frequency": "daily"]]
        case "start_components", "due_components":
            item[path] = ["year": 2026, "month": 12, "day": 4]
            count = 3
        default:
            let entries: Any = path == "days_of_week"
                ? [["day": 1], ["day": 2]] : [1, 2]
            item["recurrence_rules"] = [["frequency": "yearly", path: entries]]
            count = 3 // The native rule and its two entries are all real work.
        }
        let isReminder = path == "start_components" || path == "due_components"
        return (["operation": isReminder ? "update_reminder" : "update_event",
                 "identifier": "original-id", "item": item], count)
    }

    @Test(arguments: ["calendar_identifiers", "alarms", "clear_fields", "recurrence_rules",
                      "days_of_week", "days_of_month", "months_of_year", "weeks_of_year",
                      "days_of_year", "set_positions", "start_components", "due_components"])
    func eachOriginalCollectionIsAdmittedBeforeSemanticTraversal(path: String) throws {
        let fixture = collectionFixture(path)
        let wire = try json(fixture.object)
        _ = try HanlinCalendarOperationRequest.decode(
            wire, inputBudget: budget(elements: fixture.count))
        #expect(rejection {
            _ = try HanlinCalendarOperationRequest.decode(
                wire, inputBudget: budget(elements: fixture.count - 1))
        }.contains(".collection_elements"))
    }

    @Test func nestedCollectionsShareOneCumulativeBudget() throws {
        let wire = try json([
            "operation": "update_event", "identifier": "saved",
            "calendar_identifiers": ["same", "same"],
            "item": [
                "alarms": [["relative_offset": -10], ["relative_offset": -10]],
                "recurrence_rules": [["frequency": "weekly", "days_of_week": [["day": 1], ["day": 2]]]]
            ]
        ])
        // 2 IDs + 2 alarms + 1 rule + 2 recurrence days. Duplicates still count.
        _ = try HanlinCalendarOperationRequest.decode(wire, inputBudget: budget(elements: 7))
        #expect(rejection {
            _ = try HanlinCalendarOperationRequest.decode(wire, inputBudget: budget(elements: 6))
        }.contains(".collection_elements"))
    }

    @Test(arguments: ["identifier", "keyword", "calendar_identifiers", "alarm_location", "calendar_title"])
    func mutableTypedValuesCannotBypassNativeRequestAdmission(path: String) throws {
        let oversized = String(repeating: "x", count: 129)
        var value: HanlinCalendarOperationRequest
        switch path {
        case "identifier":
            value = try .decode(#"{"operation":"get_reminder","identifier":"saved"}"#)
            value.identifier = oversized
        case "keyword":
            value = try .decode(#"{"operation":"list_reminders","keyword":"ok"}"#)
            value.keyword = oversized
        case "calendar_identifiers":
            value = try .decode(#"{"operation":"list_reminders","calendar_identifiers":["ok"]}"#)
            value.calendarIdentifiers = ["same", "same"]
        case "alarm_location":
            value = try .decode(#"{"operation":"update_event","identifier":"saved","item":{"alarms":[{"structured_location":{"title":"Place","latitude":1,"longitude":1},"proximity":"enter"}]}}"#)
            value.item?.alarms?[0].structuredLocation?.title = oversized
        default:
            value = try .decode(#"{"operation":"create_calendar","entity_type":"event","calendar":{"title":"Name","source_identifier":"source"}}"#)
            value.calendar?.title = oversized
        }
        #expect(rejection {
            try value.validate(inputBudget: budget(elements: path == "calendar_identifiers" ? 1 : 64))
        }.hasPrefix("input_budget."))
    }

    @Test func dateComponentKeysAreBoundedBeforeSetAndFoundationConversion() throws {
        var value = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"update_reminder","identifier":"saved","item":{"due_components":{"year":2026,"month":12,"day":4}}}"#)
        value.item?.dueComponents = [String(repeating: "x", count: 129): 1]
        #expect(rejection { try value.validate(inputBudget: budget()) }
                == "input_budget.due_components.utf8_bytes")
        value.item?.dueComponents = Dictionary(uniqueKeysWithValues: (0..<15).map { ("field\($0)", 1) })
        #expect(rejection { try value.validate(inputBudget: budget()) }
                == "input_budget.due_components.component_count")
    }

    @Test func modelJSONCannotSupplyItsOwnAdmissionPolicy() throws {
        let field = rejection {
            _ = try HanlinCalendarOperationRequest.decode(
                #"{"operation":"authorization_status","input_budget":{"maximumRequestJSONBytes":9223372036854775807}}"#)
        }
        #expect(field == "unknown calendar argument")
    }

    @Test(arguments: ["day", "timestamp", "integer"])
    func originalLegacyParserEntrypointsRejectBeforeWhitespaceNormalization(parser: String) {
        let value = String(repeating: " ", count: HanlinAppleCalendarInputBudget.standard.maximumStringUTF8Bytes + 1)
        let field = rejection {
            switch parser {
            case "day": _ = try HanlinCalendarDateParser.day(value, field: "source")
            case "timestamp": _ = try HanlinCalendarDateParser.timestamp(value, field: "source")
            default: _ = try HanlinCalendarDateParser.integer(value, field: "source")
            }
        }
        #expect(field == "input_budget.source.utf8_bytes")
    }

    @Test(arguments: ["keyword", "location", "event_type"])
    func legacySearchConstructorsAdmitUnnormalizedInput(field: String) {
        let oversized = String(repeating: " ", count: 129)
        #expect(rejection {
            _ = try HanlinCalendarSearchRequest(
                keyword: field == "keyword" ? oversized : nil,
                location: field == "location" ? oversized : nil,
                eventType: field == "event_type" ? oversized : "reminder",
                inputBudget: budget())
        }.hasPrefix("input_budget."))
    }

    @Test(arguments: ["type", "title", "location", "notes"])
    func legacyWriteConstructorsAdmitEveryOriginalString(field: String) {
        let oversized = String(repeating: " ", count: 129)
        #expect(rejection {
            _ = try HanlinCalendarWriteRequest(
                type: field == "type" ? oversized : "reminder",
                title: field == "title" ? oversized : "Task",
                location: field == "location" ? oversized : nil,
                notes: field == "notes" ? oversized : nil,
                inputBudget: budget())
        }.hasPrefix("input_budget."))
    }

    @Test func admittedLegacyValuesKeepOriginalNilEmptyAndNormalization() throws {
        let value = try HanlinCalendarSearchRequest(
            keyword: "  ", location: nil, eventType: " REMINDER ", inputBudget: budget())
        #expect(value.keyword == nil)
        #expect(value.location == nil)
        #expect(value.eventType == "reminder")
        let day = try HanlinCalendarDateParser.day(nil, field: "day", inputBudget: budget())
        let time = try HanlinCalendarDateParser.timestamp(" ", field: "time", inputBudget: budget())
        let integer = try HanlinCalendarDateParser.integer(" 42 ", field: "integer", inputBudget: budget())
        #expect(day == nil)
        #expect(time == nil)
        #expect(integer == 42)
        let write = try HanlinCalendarWriteRequest(
            type: " REMINDER ", title: " Task ", location: "", notes: nil, inputBudget: budget())
        #expect(write.type == "reminder")
        #expect(write.title == " Task ")
        #expect(write.location == "")
        #expect(write.notes == nil)
    }

    @Test func directQueryBoundsAdmitMutableDateTextBeforeParsing() throws {
        var request = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"list_events","start_date":"2026-12-04","end_date":"2026-12-04"}"#)
        request.startDate = String(repeating: " ", count: 129)
        #expect(rejection { _ = try request.queryBounds(inputBudget: budget()) }
                == "input_budget.start_date.utf8_bytes")
    }

    @Test(arguments: ["title", "notes"])
    func largerInputPolicyDoesNotWeakenExistingItemSemantics(field: String) throws {
        let text = String(repeating: "x", count: field == "title" ? 4_097 : 65_537)
        let wire = try json(["operation": "update_reminder", "identifier": "saved", "item": [field: text]])
        let policy = budget(wire: 131_072, string: 131_072, total: 262_144)
        do {
            _ = try HanlinCalendarOperationRequest.decode(wire, inputBudget: policy)
            Issue.record("Original item semantic limit must remain authoritative.")
        } catch let error as HanlinCalendarRequestError {
            #expect(error == (field == "title" ? .invalidTitle : .invalidField("item")))
        }
    }

    #if os(iOS)
    @MainActor private func asyncRejection(_ body: () async throws -> Void) async -> String {
        do {
            try await body()
            Issue.record("Expected admission before the native authorization path.")
        } catch HanlinCalendarRequestError.invalidField(let field) {
            return field
        } catch {
            Issue.record("Unexpected native-boundary error: \(error)")
        }
        return ""
    }

    @MainActor @Test(arguments: ["execute", "automatic"])
    func nativeOperationDispatchRechecksTypedInputBeforeAuthorization(path: String) async throws {
        var request = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"list_reminders","keyword":"ok"}"#)
        request.keyword = String(repeating: "x", count: 129)
        let service = HanlinAppleCalendarService()
        let field = await asyncRejection {
            if path == "execute" {
                _ = try await service.execute(request, inputBudget: budget())
            } else {
                let prepared = try HanlinAppleCalendarReadRequest(request: request)
                _ = try await service.executeAutomaticRead(prepared, inputBudget: budget())
            }
        }
        #expect(field == "input_budget.keyword.utf8_bytes")
    }

    @MainActor @Test(arguments: ["search", "write"])
    func legacyNativeEntryRechecksPayloadUnderItsOwnPolicy(path: String) async throws {
        let text = String(repeating: "x", count: 129)
        let service = HanlinAppleCalendarService()
        let field = await asyncRejection {
            if path == "search" {
                let request = try HanlinCalendarSearchRequest(keyword: text, eventType: "reminder")
                _ = try await service.search(request, inputBudget: budget())
            } else {
                let request = try HanlinCalendarWriteRequest(type: "reminder", title: "Task", notes: text)
                _ = try await service.write(request, inputBudget: budget())
            }
        }
        #expect(field.hasPrefix("input_budget."))
    }

    @MainActor @Test(arguments: ["save_identifier", "save_components", "get", "remove", "fetch"])
    func sdkReminderEntryAdmitsBeforeNativeLookupOrPermission(path: String) async {
        let service = HanlinAppleCalendarService()
        let oversized = String(repeating: "x", count: 129)
        let field = await asyncRejection {
            switch path {
            case "get":
                _ = try await service.reminder(identifier: oversized, inputBudget: budget())
            case "remove":
                try await service.removeReminder(identifier: oversized, inputBudget: budget())
            case "fetch":
                _ = try await service.reminders(completed: nil, startDate: nil, endDate: nil,
                    calendarIdentifiers: ["same", "same"], inputBudget: budget(elements: 1))
            default:
                let components = path == "save_components"
                    ? Dictionary(uniqueKeysWithValues: (0..<15).map { ("field\($0)", 1) }) : nil
                _ = try await service.saveReminder(
                    identifier: path == "save_identifier" ? oversized : nil,
                    calendarIdentifier: nil, title: "Task", notes: nil, priority: 0,
                    isCompleted: false, completionDate: nil, dueDateComponentValues: components,
                    timeZoneIdentifier: nil, inputBudget: budget())
            }
        }
        #expect(field.hasPrefix("input_budget."))
    }

    @MainActor @Test(arguments: ["search", "write", "execute"])
    func cancelledNewEntrypointsPreserveOriginalCancellation(path: String) async throws {
        let service = HanlinAppleCalendarService()
        let search = try HanlinCalendarSearchRequest()
        let write = try HanlinCalendarWriteRequest(type: "reminder", title: "Task")
        let operation = try HanlinCalendarOperationRequest.decode(#"{"operation":"authorization_status"}"#)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                switch path {
                case "search": _ = try await service.search(search, inputBudget: budget())
                case "write": _ = try await service.write(write, inputBudget: budget())
                default: _ = try await service.execute(operation, inputBudget: budget())
                }
                return false
            } catch is CancellationError { return true }
            catch { return false }
        }
        let cancelled = await task.value
        #expect(cancelled)
    }

    @MainActor @Test func admittedNoCriteriaSearchRetainsOriginalNoPromptResult() async throws {
        let service = HanlinAppleCalendarService()
        let request = try HanlinCalendarSearchRequest()
        let original = try await service.search(request)
        let constrained = try await service.search(request, inputBudget: budget())
        #expect(original.isEmpty)
        #expect(constrained.isEmpty)
    }
    #endif
}
