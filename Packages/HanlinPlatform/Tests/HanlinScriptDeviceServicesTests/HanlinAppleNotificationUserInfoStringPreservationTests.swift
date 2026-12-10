import Foundation
import CoreFoundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import UserNotifications
#endif

@Suite("Notification userInfo JSON string preservation")
struct HanlinAppleNotificationUserInfoStringPreservationTests {
    @Test(arguments: [false, true])
    func wirePreservesLeadingAndNestedStringScalars(escaped: Bool) throws {
        let info = try Self.userInfoWire(escaped: escaped)
        #expect(info.contains("\u{FEFF}") == !escaped)
        let request = try HanlinAppleNotificationScheduleRequest.decode(Self.scheduleWire(info))
        let bytes = try #require(request.notification.userInfoJSON)
        let decoded = try JSONDecoder().decode(StringPayload.self, from: bytes)
        #expect(Array(decoded.text.utf8) == Array(Self.strings.text.utf8))
        #expect(decoded.values.map { Array($0.utf8) } == Self.strings.values.map { Array($0.utf8) })
    }

    @Test
    func wireKeepsBOMPrefixedAndEmptyKeysDistinct() throws {
        let info = #"{"k":"plain","\uFEFFk":"prefixed","":"empty","\uFEFF":"bom"}"#
        let request = try HanlinAppleNotificationScheduleRequest.decode(Self.scheduleWire(info))
        let bytes = try #require(request.notification.userInfoJSON)
        let decoded = try JSONDecoder().decode([String: String].self, from: bytes)
        #expect(decoded.count == 4)
        #expect(decoded["k"] == "plain" && decoded["\u{FEFF}k"] == "prefixed")
        #expect(decoded[""] == "empty" && decoded["\u{FEFF}"] == "bom")
    }

    @Test(arguments: JSONEncoding.allCases, [false, true])
    func directUserInfoPreservesSupportedEncodings(encoding: JSONEncoding, withPreamble: Bool) throws {
        let text = try Self.userInfoWire(escaped: false)
        let body = try #require(text.data(using: encoding.foundation))
        var data = Data(withPreamble ? encoding.preamble : [])
        data.append(body)
        let request = try HanlinAppleNotificationScheduleRequest(notification: .init(
            id: "fixture", title: "Fixture", userInfoJSON: data))
        #expect(request.notification.userInfoJSON == data)
        // This is the production projection called by the native factory. The
        // cross-platform assertion does not request permission or schedule.
        let object = try #require(try HanlinAppleNotificationScheduleRequest
            .jsonObjectPreservingNotificationStrings(from: data) as? [String: Any])
        let textValue = try #require(object["text"] as? String)
        let values = try #require(object["values"] as? [String])
        #expect(Array(textValue.utf8) == Array(Self.strings.text.utf8))
        #expect(values.map { Array($0.utf8) } == Self.strings.values.map { Array($0.utf8) })
    }

    @Test
    func foundationNumbersBooleansNullAndContainersKeepTheirTypes() throws {
        let info = #"{"text":"\uFEFFpayload","integer":-9223372036854775808,"unsigned":18446744073709551615,"decimal":1.234567890123456789,"exponent":1e-100,"enabled":true,"disabled":false,"nothing":null,"nested":[{"value":"\uFEFFnested"},false,null]}"#
        let baseline = try JSONSerialization.jsonObject(with: Data(info.utf8))
        let baselineData = try JSONSerialization.data(withJSONObject: baseline, options: [.sortedKeys])
        let expected = try #require(try JSONSerialization.jsonObject(with: baselineData) as? [String: Any])
        let request = try HanlinAppleNotificationScheduleRequest.decode(Self.scheduleWire(info))
        let data = try #require(request.notification.userInfoJSON)
        let actual = try #require(try HanlinAppleNotificationScheduleRequest
            .jsonObjectPreservingNotificationStrings(from: data) as? [String: Any])
        for key in ["integer", "unsigned", "decimal", "exponent", "enabled", "disabled"] {
            let oldNumber = try #require(expected[key] as? NSNumber)
            let newNumber = try #require(actual[key] as? NSNumber)
            #expect(oldNumber == newNumber)
            #expect(String(cString: oldNumber.objCType) == String(cString: newNumber.objCType))
            #expect(CFGetTypeID(oldNumber) == CFGetTypeID(newNumber))
        }
        #expect(actual["nothing"] is NSNull)
        let nested = try #require(actual["nested"] as? [Any])
        #expect(nested.count == 3 && nested[2] is NSNull)
        let nestedObject = try #require(nested[0] as? [String: Any])
        let nestedText = try #require(nestedObject["value"] as? String)
        #expect(Array(nestedText.utf8) == Array("\u{FEFF}nested".utf8))
        let boolean = try #require(nested[1] as? NSNumber)
        #expect(CFGetTypeID(boolean) == CFBooleanGetTypeID() && !boolean.boolValue)
    }

    @Test(arguments: [
        #"{"s":"\q"}"#,
        #"{"s":"\uFEF"}"#,
        #"{"s":"unterminated}"#,
        "{\"s\":\"a\nb\"}"
    ])
    func protectingStringsDoesNotRepairMalformedJSON(info: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleNotificationScheduleRequest.decode(Self.scheduleWire(info))
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleNotificationScheduleRequest.jsonObjectPreservingNotificationStrings(from: Data(info.utf8))
        }
    }

    @Test
    func preservedUserInfoBytesStillObeyTheOriginalBudget() throws {
        let withoutBOM = Data(#"{"s":"payload"}"#.utf8).count
        let budget = HanlinAppleNotificationInputBudget(maximumUserInfoByteCount: withoutBOM)
        do {
            _ = try HanlinAppleNotificationScheduleRequest.decode(
                Self.scheduleWire(#"{"s":"\uFEFFpayload"}"#), inputBudget: budget)
            Issue.record("The preserved U+FEFF bytes must be charged to userInfo")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            #expect(reason == "notification_input_user_info")
        }
    }

    @Test
    func prefixedUnknownFieldDoesNotAliasAnAllowedField() {
        let wire = #"{"id":"fixture","title":"Fixture","\uFEFFuserInfo":{"s":"value"}}"#
        #expect(throws: (any Error).self) {
            try HanlinAppleNotificationScheduleRequest.decode(wire)
        }
    }

    #if os(iOS)
    @Test(arguments: [false, true])
    func nativeFactoryKeepsWireAndDirectUserInfoStrings(direct: Bool) throws {
        let info = try Self.userInfoWire(escaped: false)
        let notification: HanlinScriptLocalNotification
        if direct {
            notification = .init(id: "fixture", title: "Fixture", userInfoJSON: Data(info.utf8))
        } else {
            notification = try HanlinAppleNotificationScheduleRequest.decode(Self.scheduleWire(info)).notification
        }
        let request = try HanlinAppleNotificationService.nativeRequest(notification)
        let text = try #require(request.content.userInfo["text"] as? String)
        let values = try #require(request.content.userInfo["values"] as? [String])
        #expect(Array(text.utf8) == Array(Self.strings.text.utf8))
        #expect(values.map { Array($0.utf8) } == Self.strings.values.map { Array($0.utf8) })
    }
    #endif

    struct StringPayload: Codable, Sendable {
        let text: String
        let values: [String]
    }

    private static let strings = StringPayload(text: "\u{FEFF}payload", values: [
        "\u{FEFF}", "\u{FEFF}\u{FEFF}twice", "inside\u{FEFF}value", "",
        "\u{0301}combining", "\\\"quoted\u{FEFF}tail", "a\u{FEFF}existing-prefix"
    ])

    private static func userInfoWire(escaped: Bool) throws -> String {
        let text = String(decoding: try JSONEncoder().encode(strings), as: UTF8.self)
        return escaped ? text.replacingOccurrences(of: "\u{FEFF}", with: "\\uFEFF") : text
    }

    private static func scheduleWire(_ info: String) -> String {
        #"{"id":"fixture","title":"Fixture","userInfo":"# + info + "}"
    }

    enum JSONEncoding: CaseIterable, Sendable {
        case utf8, utf16LE, utf16BE, utf32LE, utf32BE

        var foundation: String.Encoding {
            switch self {
            case .utf8: .utf8
            case .utf16LE: .utf16LittleEndian
            case .utf16BE: .utf16BigEndian
            case .utf32LE: .utf32LittleEndian
            case .utf32BE: .utf32BigEndian
            }
        }

        var preamble: [UInt8] {
            switch self {
            case .utf8: [0xEF, 0xBB, 0xBF]
            case .utf16LE: [0xFF, 0xFE]
            case .utf16BE: [0xFE, 0xFF]
            case .utf32LE: [0xFF, 0xFE, 0x00, 0x00]
            case .utf32BE: [0x00, 0x00, 0xFE, 0xFF]
            }
        }
    }
}
