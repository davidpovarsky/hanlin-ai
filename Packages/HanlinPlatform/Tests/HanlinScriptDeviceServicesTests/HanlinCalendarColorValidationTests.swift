import Foundation
import HanlinScriptDeviceServices
import Testing

@Suite("Calendar color whole-input validation")
struct HanlinCalendarColorValidationTests {
    @Test(arguments: ["LF", "CR", "CRLF", "VT", "FF", "NEL", "LS", "PS"])
    func finalLineTerminatorsAreRejected(ending: String) throws {
        let terminators = [
            "LF": "\n", "CR": "\r", "CRLF": "\r\n", "VT": "\u{000B}",
            "FF": "\u{000C}", "NEL": "\u{0085}", "LS": "\u{2028}", "PS": "\u{2029}"
        ]
        let suffix = try #require(terminators[ending])
        for operation in [HanlinCalendarOperation.createCalendar, .updateCalendar] {
            let json = try Self.requestJSON(operation: operation, color: "#A1B2C3" + suffix)
            #expect(throws: HanlinCalendarRequestError.invalidField("calendar.color must be #RRGGBB")) {
                try HanlinCalendarOperationRequest.decode(json)
            }
        }
    }

    @Test(arguments: [false, true])
    func validColorsRetainExactInputForCreateAndUpdate(update: Bool) throws {
        let operation: HanlinCalendarOperation = update ? .updateCalendar : .createCalendar
        for color in ["#000000", "#FFFFFF", "#a1B2c3"] {
            let request = try HanlinCalendarOperationRequest.decode(
                Self.requestJSON(operation: operation, color: color)
            )
            #expect(request.operation == operation)
            let actual = try #require(request.calendar?.color)
            #expect(Array(actual.utf8) == Array(color.utf8))
            #expect(UInt32(actual.dropFirst(), radix: 16) != nil)
            if update {
                #expect(request.identifier == "saved-calendar")
                #expect(request.calendar?.title == nil)
                #expect(request.calendar?.sourceIdentifier == nil)
            } else {
                #expect(request.calendar?.title == "Color calendar")
                #expect(request.calendar?.sourceIdentifier == "writable-source")
            }
        }
    }

    @Test
    func typedValidationRejectsChangedColorWithoutNormalizingIt() throws {
        for operation in [HanlinCalendarOperation.createCalendar, .updateCalendar] {
            var request = try HanlinCalendarOperationRequest.decode(
                Self.requestJSON(operation: operation, color: "#A1B2C3")
            )
            var fields = try #require(request.calendar)
            fields.color = "#A1B2C3\r\n"
            request.calendar = fields
            #expect(throws: HanlinCalendarRequestError.invalidField("calendar.color must be #RRGGBB")) {
                try request.validate()
            }
            let retained = try #require(request.calendar?.color)
            #expect(Array(retained.utf8) == Array("#A1B2C3\r\n".utf8))
        }
    }

    @Test
    func titleOnlyUpdateKeepsColorOmitted() throws {
        let request = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"update_calendar","entity_type":"event","identifier":"saved-calendar","calendar":{"title":"Renamed"}}"#
        )
        #expect(request.operation == .updateCalendar)
        #expect(request.identifier == "saved-calendar")
        #expect(request.calendar?.title == "Renamed")
        #expect(request.calendar?.color == nil)
        try request.validate()
    }

    @Test
    func ordinaryMalformedColorsKeepTheFieldError() throws {
        for color in [
            "", "#12345", "#1234567", "#12GG56", " #A1B2C3", "#A1B2C3 ",
            "\n#A1B2C3", "#A1B\n2C3", "#A1B2C3\nsuffix", "#１２３４５６"
        ] {
            for operation in [HanlinCalendarOperation.createCalendar, .updateCalendar] {
                let json = try Self.requestJSON(operation: operation, color: color)
                #expect(throws: HanlinCalendarRequestError.invalidField("calendar.color must be #RRGGBB")) {
                    try HanlinCalendarOperationRequest.decode(json)
                }
            }
        }
    }

    private static func requestJSON(operation: HanlinCalendarOperation, color: String) throws -> String {
        var fields: [String: Any] = ["color": color]
        var object: [String: Any] = ["operation": operation.rawValue, "entity_type": "event"]
        if operation == .createCalendar {
            fields["title"] = "Color calendar"
            fields["source_identifier"] = "writable-source"
        } else {
            object["identifier"] = "saved-calendar"
        }
        object["calendar"] = fields
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}
