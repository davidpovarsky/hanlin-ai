import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import CoreLocation
import UserNotifications
#endif

@Suite("Notification schedule input admission")
struct HanlinAppleNotificationInputAdmissionTests {
    @Test
    func standardPolicyAndPublicWireBoundaryAreFinite() throws {
        let policy = HanlinAppleNotificationInputBudget.standard
        #expect(policy.maximumWireByteCount == 64 * 1_024 * 1_024)
        #expect(policy.maximumStringByteCount == 1_024 * 1_024)
        #expect(policy.maximumTotalStringByteCount == 8 * 1_024 * 1_024)
        #expect(policy.maximumUserInfoByteCount == 8 * 1_024 * 1_024)
        try policy.validateWireByteCount(0)
        try policy.validateWireByteCount(policy.maximumWireByteCount)
        #expect(Self.failureCode {
            try policy.validateWireByteCount(policy.maximumWireByteCount + 1)
        } == "notification_input_wire")
        #expect(Self.failureCode { try policy.validateWireByteCount(-1) } == "notification_input_wire")
    }

    @Test(arguments: ["wire", "string", "total", "userInfo"], [0, -1])
    func invalidTrustedPolicyFailsBeforeAnyParser(field: String, value: Int) {
        let policy = Self.policy(
            wire: field == "wire" ? value : 1_024,
            string: field == "string" ? value : 128,
            total: field == "total" ? value : 512,
            userInfo: field == "userInfo" ? value : 1_024
        )
        #expect(Self.failureCode {
            try policy.validateWireByteCount(0)
        } == "notification_input_policy")
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest.decode("broken", inputBudget: policy)
        } == "notification_input_policy")
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest(
                notification: .init(id: "n", title: "x"), inputBudget: policy)
        } == "notification_input_policy")
        #expect(Self.failureCode {
            try HanlinAppleNotificationTrigger().validate(inputBudget: policy)
        } == "notification_input_policy")
        #expect(Self.failureCode {
            try HanlinAppleNotificationRegion(identifier: "r", latitude: 0, longitude: 0,
                                               radiusMeters: 1).validate(inputBudget: policy)
        } == "notification_input_policy")
    }

    @Test(arguments: ["ASCII", "שלום", "🙂"])
    func actualUTF8WireBoundaryPrecedesTheOriginalDecoder(title: String) throws {
        let json = #"{"id":"n","title":"\#(title)"}"#
        let exact = Self.policy(wire: json.utf8.count)
        let request = try HanlinAppleNotificationScheduleRequest.decode(json, inputBudget: exact)
        #expect(request.notification.title == title)
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest.decode(
                json, inputBudget: Self.policy(wire: json.utf8.count - 1))
        } == "notification_input_wire")
    }

    @Test(arguments: ["{", "x"])
    func oversizedMalformedWireIsRejectedBeforeJSON(prefix: String) {
        let json = prefix + String(repeating: " ", count: 32)
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest.decode(json, inputBudget: Self.policy(wire: 32))
        } == "notification_input_wire")
    }

    @Test(arguments: ["id", "title", "subtitle", "body", "interruptionLevel",
                      "threadIdentifier", "categoryIdentifier", "soundName"])
    func eachStructuredStringUsesActualUTF8Bytes(field: String) throws {
        let value = field == "interruptionLevel" ? "passive" : field == "soundName" ? "tone.wav" : "א🙂"
        let input = HanlinScriptLocalNotification(
            id: field == "id" ? value : "n",
            title: field == "title" ? value : "x",
            subtitle: field == "subtitle" ? value : "",
            body: field == "body" ? value : "",
            interruptionLevel: field == "interruptionLevel" ? value : nil,
            threadIdentifier: field == "threadIdentifier" ? value : "",
            categoryIdentifier: field == "categoryIdentifier" ? value : nil,
            soundName: field == "soundName" ? value : nil
        )
        let accepted = try HanlinAppleNotificationScheduleRequest(
            notification: input, inputBudget: Self.policy(string: value.utf8.count))
        #expect(accepted.notification == input)
        #expect(Self.failureCode {
            try HanlinAppleNotificationScheduleRequest.validate(
                input, inputBudget: Self.policy(string: value.utf8.count - 1))
        } == "notification_input_string")
    }

    @Test
    func cumulativeStringsAreChargedOncePerLogicalInput() throws {
        let policy = Self.policy(string: 8, total: 4)
        let exact = HanlinScriptLocalNotification(id: "א", title: "ב")
        let accepted = try HanlinAppleNotificationScheduleRequest(notification: exact, inputBudget: policy)
        #expect(accepted.notification == exact)
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest(
                notification: .init(id: "א", title: "ב", subtitle: "x"), inputBudget: policy)
        } == "notification_input_total_strings")
    }

    @Test(arguments: ["calendar", "location"])
    func triggerStringsParticipateInTheWholeNotificationTotal(kind: String) throws {
        let trigger: HanlinScriptLocalNotificationTrigger
        let expected: Int
        if kind == "calendar" {
            trigger = .calendar(components: ["hour": 9], timeZoneIdentifier: "UTC", repeats: true)
            expected = 2 + "hour".utf8.count + "UTC".utf8.count
        } else {
            trigger = .location(region: .init(identifier: "א🙂", latitude: 0, longitude: 0,
                                               radiusMeters: 1), repeats: false)
            expected = 2 + "א🙂".utf8.count
        }
        let input = HanlinScriptLocalNotification(id: "n", title: "x", trigger: trigger)
        let accepted = try HanlinAppleNotificationScheduleRequest(
            notification: input, inputBudget: Self.policy(total: expected))
        #expect(accepted.notification.trigger == trigger)
        #expect(Self.failureCode {
            try HanlinAppleNotificationScheduleRequest.validate(
                input, inputBudget: Self.policy(total: expected - 1))
        } == "notification_input_total_strings")
    }

    @Test(arguments: ["zone", "component", "region"])
    func publicTriggerAndRegionValidatorsKeepTheSuppliedPolicy(field: String) throws {
        let policy = Self.policy(string: field == "zone" ? 2 : 3)
        if field == "region" {
            let region = HanlinAppleNotificationRegion(identifier: "🙂", latitude: 0, longitude: 0,
                                                       radiusMeters: 1)
            try region.validate(inputBudget: Self.policy(string: 4))
            #expect(Self.failureCode { try region.validate(inputBudget: policy) } == "notification_input_string")
        } else {
            let trigger = HanlinAppleNotificationTrigger(kind: .calendar, repeats: true,
                components: ["hour": 9], timeZoneIdentifier: field == "zone" ? "UTC" : nil)
            try trigger.validate(inputBudget: Self.policy(string: 4))
            #expect(Self.failureCode { try trigger.validate(inputBudget: policy) } == "notification_input_string")
        }
    }

    @Test(arguments: [15, 20])
    func excessiveComponentCountsFailBeforeOriginalSetValidation(count: Int) {
        let components = Dictionary(uniqueKeysWithValues: (0..<count).map { ("key\($0)", 1) })
        let trigger = HanlinAppleNotificationTrigger(kind: .calendar, components: components)
        #expect(Self.failureCode {
            try trigger.validate(inputBudget: Self.policy())
        } == "notification_input_calendar_components")
        #expect(Self.failureCode {
            try HanlinAppleNotificationScheduleRequest.validate(
                .init(id: "n", title: "x", trigger: trigger.nativeValue), inputBudget: Self.policy())
        } == "notification_input_calendar_components")
    }

    @Test
    func opaqueUserInfoHasItsOwnActualDataBoundary() throws {
        let bytes = Data(#"{"long":"a string larger than the structural string budget","nested":{"n":null},"list":[1,true,"שלום"]}"#.utf8)
        let input = HanlinScriptLocalNotification(id: "n", title: "x", userInfoJSON: bytes)
        let policy = Self.policy(string: 1, total: 2, userInfo: bytes.count)
        let accepted = try HanlinAppleNotificationScheduleRequest(notification: input, inputBudget: policy)
        #expect(accepted.notification.userInfoJSON == bytes)
        #expect(Self.failureCode {
            try HanlinAppleNotificationScheduleRequest.validate(
                input, inputBudget: Self.policy(string: 1, total: 2, userInfo: bytes.count - 1))
        } == "notification_input_user_info")
    }

    @Test(arguments: [Data("not JSON".utf8), Data(repeating: 0xff, count: 17)])
    func oversizedInvalidUserInfoFailsBeforeFoundationParsing(bytes: Data) {
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest(
                notification: .init(id: "n", title: "x", userInfoJSON: bytes),
                inputBudget: Self.policy(userInfo: bytes.count - 1))
        } == "notification_input_user_info")
    }

    @Test
    func wireUserInfoKeepsTheOriginalCanonicalSerialization() throws {
        let json = #"{"id":"n","title":"x","userInfo":{"slash":"////","nested":{"n":null},"list":[true,42,"שלום"]}}"#
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let userInfo = try #require(object["userInfo"] as? [String: Any])
        let canonical = try JSONSerialization.data(withJSONObject: userInfo, options: [.sortedKeys])
        let policy = Self.policy(string: 1, total: 2, userInfo: canonical.count)
        let request = try HanlinAppleNotificationScheduleRequest.decode(json, inputBudget: policy)
        #expect(request.notification.userInfoJSON == canonical)
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest.decode(json,
                inputBudget: Self.policy(string: 1, total: 2, userInfo: canonical.count - 1))
        } == "notification_input_user_info")
    }

    @Test(arguments: ["inputBudget", "maximumWireByteCount", "maximumUserInfoByteCount"])
    func requestJSONCannotGrantASeparateBudget(field: String) {
        let json = #"{"id":"n","title":"x","\#(field)":999999}"#
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationScheduleRequest.decode(json, inputBudget: Self.policy())
        } == "unknown_notification_field")
    }

    @Test
    func cumulativeOverflowCannotWrapOrMutateTheAcceptedCount() throws {
        let policy = Self.policy(string: Int.max, total: Int.max)
        var strings = HanlinAppleNotificationStringAdmission(budget: policy)
        try strings.admit(byteCount: Int.max - 1)
        #expect(Self.failureCode { try strings.admit(byteCount: 2) } == "notification_input_total_strings")
        #expect(strings.totalByteCount == Int.max - 1)
        #expect(Self.failureCode { try strings.admit(byteCount: -1) } == "notification_input_string")
        #expect(strings.totalByteCount == Int.max - 1)
    }

    @Test
    func originalPublicSignaturesForwardToTheSameValidation() throws {
        let decode: (String) throws -> HanlinAppleNotificationScheduleRequest =
            HanlinAppleNotificationScheduleRequest.decode
        let validate: (HanlinScriptLocalNotification) throws -> Void =
            HanlinAppleNotificationScheduleRequest.validate
        let json = #"{"id":"n","title":"שלום","silent":true,"trigger":{"kind":"timeInterval","seconds":60,"repeats":true}}"#
        let old = try decode(json)
        let explicit = try HanlinAppleNotificationScheduleRequest.decode(json, inputBudget: .standard)
        let constructed = try HanlinAppleNotificationScheduleRequest(notification: old.notification)
        try validate(old.notification)
        try HanlinAppleNotificationTrigger(nativeValue: old.notification.trigger).validate()
        try HanlinAppleNotificationRegion(identifier: "r", latitude: 0, longitude: 0, radiusMeters: 1).validate()
        #expect(old.notification == explicit.notification && old.notification == constructed.notification)
    }

    #if os(iOS)
    @Test(arguments: ["immediate", "interval", "calendar", "location"])
    func nativeConstructionUsesTheAdmittedOriginalRequest(kind: String) throws {
        let trigger: HanlinScriptLocalNotificationTrigger = switch kind {
        case "interval": .timeInterval(seconds: 60, repeats: true)
        case "calendar": .calendar(components: ["hour": 9], timeZoneIdentifier: "UTC", repeats: true)
        case "location": .location(region: .init(identifier: "region", latitude: 31.77, longitude: 35.21,
                                                 radiusMeters: 25, notifyOnEntry: false, notifyOnExit: true),
                                     repeats: false)
        default: .immediate
        }
        let bytes = Data(#"{"nested":{"n":null},"count":42,"enabled":true}"#.utf8)
        let input = HanlinScriptLocalNotification(id: "n", title: "שלום", body: "body", silent: true,
            interruptionLevel: "passive", threadIdentifier: "thread", userInfoJSON: bytes,
            trigger: trigger, categoryIdentifier: "HOST")
        let policy = Self.policy(userInfo: bytes.count)
        let native = try HanlinAppleNotificationService.nativeRequest(input, inputBudget: policy)
        #expect(native.identifier == input.id && native.content.title == input.title)
        #expect(native.content.body == "body" && native.content.threadIdentifier == "thread")
        #expect(native.content.categoryIdentifier == "HOST" && native.content.sound == nil)
        #expect(native.content.interruptionLevel == .passive)
        #expect(native.content.userInfo["count"] as? Int == 42)
        #expect(native.content.userInfo["enabled"] as? Bool == true)
        let nested = try #require(native.content.userInfo["nested"] as? [String: Any])
        #expect(nested["n"] is NSNull)
        switch kind {
        case "interval":
            let value = try #require(native.trigger as? UNTimeIntervalNotificationTrigger)
            #expect(value.timeInterval == 60 && value.repeats)
        case "calendar":
            let value = try #require(native.trigger as? UNCalendarNotificationTrigger)
            let expectedTimeZone = try #require(TimeZone(identifier: "UTC"))
            #expect(value.dateComponents.hour == 9)
            #expect(value.dateComponents.timeZone == expectedTimeZone)
            #expect(value.repeats)
        case "location":
            let value = try #require(native.trigger as? UNLocationNotificationTrigger)
            let region = try #require(value.region as? CLCircularRegion)
            #expect(region.identifier == "region" && region.radius == 25)
            #expect(!region.notifyOnEntry && region.notifyOnExit && !value.repeats)
        default: #expect(native.trigger == nil)
        }
        #expect(Self.failureCode {
            _ = try HanlinAppleNotificationService.nativeRequest(
                input, inputBudget: Self.policy(userInfo: bytes.count - 1))
        } == "notification_input_user_info")
    }

    @Test(arguments: [false, true])
    func invalidSchedulingNeverReachesTheLazyNotificationCenter(receipt: Bool) async {
        let service = HanlinAppleNotificationService()
        let input = HanlinScriptLocalNotification(id: "n", title: "xx")
        do {
            if receipt {
                _ = try await service.scheduleWithReceipt(input, inputBudget: Self.policy(string: 1))
            } else {
                try await service.schedule(input, inputBudget: Self.policy(string: 1))
            }
            Issue.record("Expected admission rejection before native center access")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let code) {
            #expect(code == "notification_input_string")
        } catch {
            Issue.record("Unexpected admission error: \(error)")
        }
    }

    @Test(arguments: [false, true])
    func cancellationStillWinsBeforePolicyOrNativeAccess(receipt: Bool) async {
        let service = HanlinAppleNotificationService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            let input = HanlinScriptLocalNotification(id: "", title: "")
            if receipt {
                _ = try await service.scheduleWithReceipt(input, inputBudget: Self.policy(wire: 0))
            } else {
                try await service.schedule(input, inputBudget: Self.policy(wire: 0))
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    #endif

    private static func policy(wire: Int = 1_024, string: Int = 128,
                               total: Int = 512, userInfo: Int = 1_024) -> HanlinAppleNotificationInputBudget {
        .init(maximumWireByteCount: wire, maximumStringByteCount: string,
              maximumTotalStringByteCount: total, maximumUserInfoByteCount: userInfo)
    }

    private static func failureCode(_ body: () throws -> Void) -> String? {
        do { try body(); return nil }
        catch HanlinAppleDeviceServiceError.invalidRequest(let code) { return code }
        catch { return "unexpected: \(error)" }
    }
}
