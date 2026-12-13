import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import CoreLocation
import UserNotifications
#endif

@Suite("Notification native and wire validation")
struct HanlinAppleNotificationValidationTests {
    @Test(arguments: [
        #"{"id":"x","title":"x","trigger":{"kind":"location"}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":null}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":{"identifier":"r","latitude":91,"longitude":0,"radiusMeters":100}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":{"identifier":"r","latitude":0,"longitude":181,"radiusMeters":100}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":0}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":100,"notifyOnEntry":false,"notifyOnExit":false}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":100,"extra":true}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"location","seconds":60,"region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":100}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"immediate","region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":100}}}"#,
        #"{"id":"x","title":"x","categoryIdentifier":" "}"#,
        #"{"id":"x","title":"x","soundName":"../other.wav"}"#,
        #"{"id":"x","title":"x","soundName":"sound.wav","silent":true}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"calendar","components":{}}}"#,
        #"{"id":"x","title":"x","trigger":{"kind":"calendar","components":{"month":2,"day":30}}}"#
    ])
    func invalidWireIsRejectedBeforeNativeAccess(json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleNotificationScheduleRequest.decode(json) }
    }

    @Test
    func directSwiftCalendarAndUserInfoHaveTheSameStrictValidation() {
        let invalid: [HanlinScriptLocalNotification] = [
            .init(id: "x", title: "x", trigger: .calendar(components: ["typo": 1], timeZoneIdentifier: nil, repeats: false)),
            .init(id: "x", title: "x", trigger: .calendar(components: [:], timeZoneIdentifier: nil, repeats: false)),
            .init(id: "x", title: "x", trigger: .calendar(components: ["hour": 25], timeZoneIdentifier: nil, repeats: false)),
            .init(id: "x", title: "x", trigger: .calendar(components: ["hour": 12], timeZoneIdentifier: "invalid-zone", repeats: false)),
            .init(id: "x", title: "x", userInfoJSON: Data("[]".utf8)),
            .init(id: "x", title: "x", userInfoJSON: Data("42".utf8)),
            .init(id: "x", title: "x", userInfoJSON: Data("broken".utf8)),
            .init(id: "x", title: "x", trigger: .location(region: .init(identifier: "r", latitude: .nan,
                                                                      longitude: 0, radiusMeters: 100), repeats: false))
        ]
        for input in invalid {
            #expect(throws: (any Error).self) { try HanlinAppleNotificationScheduleRequest(notification: input) }
        }
    }

    @Test
    func locationAndPresentationFieldsSurviveWireAndNativeRoundTrip() throws {
        let request = try HanlinAppleNotificationScheduleRequest.decode(
            #"{"id":"arrival","title":"הגעת ליעד","categoryIdentifier":"HOST_ACTIONS","soundName":"arrival.wav","trigger":{"kind":"location","repeats":true,"region":{"identifier":"destination","latitude":31.77,"longitude":35.21,"radiusMeters":200,"notifyOnEntry":false,"notifyOnExit":true}}}"#
        )
        #expect(request.notification.categoryIdentifier == "HOST_ACTIONS")
        #expect(request.notification.soundName == "arrival.wav")
        guard case let .location(region, repeats) = request.notification.trigger else {
            Issue.record("Expected a location trigger"); return
        }
        #expect(region.identifier == "destination" && region.radiusMeters == 200)
        #expect(region.latitude == 31.77 && region.longitude == 35.21)
        #expect(!region.notifyOnEntry && region.notifyOnExit && repeats)
        let bridge = HanlinAppleNotificationTrigger(nativeValue: request.notification.trigger)
        #expect(bridge.kind == .location && bridge.nativeValue == request.notification.trigger)
        let decoded = try JSONDecoder().decode(HanlinScriptLocalNotification.self,
                                              from: JSONEncoder().encode(request.notification))
        #expect(decoded == request.notification)
    }

    @Test
    func oldNativePayloadsRemainDecodableWithoutNewOptionalFields() throws {
        let original = HanlinScriptLocalNotification(id: "previous", title: "Previous",
                                                     trigger: .timeInterval(seconds: 60, repeats: true))
        var encoded = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        encoded.removeValue(forKey: "categoryIdentifier")
        encoded.removeValue(forKey: "soundName")
        let decoded = try JSONDecoder().decode(HanlinScriptLocalNotification.self,
                                              from: JSONSerialization.data(withJSONObject: encoded))
        #expect(decoded.id == original.id && decoded.trigger == original.trigger)
        #expect(decoded.categoryIdentifier == nil && decoded.soundName == nil)
    }

    @Test
    func locationDefaultsAndCatalogDescribeActualSupportedInputs() throws {
        let request = try HanlinAppleNotificationScheduleRequest.decode(
            #"{"id":"arrival","title":"Arrival","trigger":{"kind":"location","region":{"identifier":"r","latitude":0,"longitude":0,"radiusMeters":100}}}"#
        )
        guard case let .location(region, repeats) = request.notification.trigger else {
            Issue.record("Expected a location trigger"); return
        }
        #expect(region.notifyOnEntry && !region.notifyOnExit && !repeats)
        let entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "notifications.schedule"))
        let schema = try #require(try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(properties["categoryIdentifier"] != nil && properties["soundName"] != nil)
        let trigger = try #require(properties["trigger"] as? [String: Any])
        let triggerProperties = try #require(trigger["properties"] as? [String: Any])
        #expect(triggerProperties["region"] != nil)
        #expect(entry.schemaRevision == 2)
        #expect(entry.verification["device"] == "NOT_RUN")
    }

    #if os(iOS)
    @Test
    func nativeFactoryPreservesLocationConditionsAndContentWithoutScheduling() throws {
        let notification = HanlinScriptLocalNotification(
            id: "fixture", title: "מיקום", subtitle: "Subtitle", body: "Body", badge: 2,
            silent: true, interruptionLevel: "passive", threadIdentifier: "thread",
            userInfoJSON: Data(#"{"count":2,"nested":{"enabled":true}}"#.utf8),
            trigger: .location(region: .init(identifier: "region", latitude: 31.77, longitude: 35.21,
                                             radiusMeters: 200, notifyOnEntry: false, notifyOnExit: true), repeats: true),
            categoryIdentifier: "REGISTERED_BY_HOST"
        )
        let native = try HanlinAppleNotificationService.nativeRequest(notification)
        let trigger = try #require(native.trigger as? UNLocationNotificationTrigger)
        let region = try #require(trigger.region as? CLCircularRegion)
        #expect(native.identifier == notification.id)
        #expect(native.content.title == notification.title && native.content.body == notification.body)
        #expect(native.content.categoryIdentifier == "REGISTERED_BY_HOST" && native.content.sound == nil)
        #expect(native.content.interruptionLevel == .passive && native.content.threadIdentifier == "thread")
        #expect(native.content.userInfo["count"] as? Int == 2)
        #expect(region.identifier == "region" && region.radius == 200)
        #expect(region.center.latitude == 31.77 && region.center.longitude == 35.21)
        #expect(!region.notifyOnEntry && region.notifyOnExit && trigger.repeats)
    }

    @Test
    func nativeFactoryPreservesCalendarTimeZoneAndRejectsInvalidDirectInput() throws {
        let request = try HanlinAppleNotificationService.nativeRequest(.init(
            id: "calendar", title: "Calendar",
            trigger: .calendar(components: ["hour": 9, "minute": 30],
                               timeZoneIdentifier: "Asia/Jerusalem", repeats: true)
        ))
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.dateComponents.hour == 9 && trigger.dateComponents.minute == 30)
        #expect(trigger.dateComponents.timeZone?.identifier == "Asia/Jerusalem" && trigger.repeats)
        #expect(throws: (any Error).self) {
            try HanlinAppleNotificationService.nativeRequest(.init(id: "bad", title: "Bad",
                trigger: .calendar(components: ["ignored": 1], timeZoneIdentifier: nil, repeats: false)))
        }
    }

    @Test
    func customSoundRequiresARealSupportedShortResource() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-notification-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let valid = directory.appendingPathComponent("short.wav")
        try Self.wave(seconds: 1).write(to: valid)
        #expect(try HanlinAppleNotificationService.soundURL(named: "short.wav", soundsDirectory: directory) == valid)
        try Self.wave(seconds: 31).write(to: directory.appendingPathComponent("long.wav"))
        try Data("not audio".utf8).write(to: directory.appendingPathComponent("invalid.wav"))
        for name in ["missing.wav", "long.wav", "invalid.wav", "../outside.wav"] {
            #expect(throws: (any Error).self) {
                try HanlinAppleNotificationService.soundURL(named: name, soundsDirectory: directory)
            }
        }
    }

    private static func wave(seconds: Int) -> Data {
        let samples = seconds * 8_000
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func littleEndian(_ value: Int, count: Int) {
            data.append(contentsOf: (0..<count).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
        }
        text("RIFF"); littleEndian(36 + samples * 2, count: 4); text("WAVEfmt ")
        littleEndian(16, count: 4); littleEndian(1, count: 2); littleEndian(1, count: 2)
        littleEndian(8_000, count: 4); littleEndian(16_000, count: 4)
        littleEndian(2, count: 2); littleEndian(16, count: 2)
        text("data"); littleEndian(samples * 2, count: 4)
        data.append(Data(count: samples * 2))
        return data
    }

    @Test
    func cancelledSchedulingNeverRequestsPermissionOrSubmits() async throws {
        let service = HanlinAppleNotificationService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await service.schedule(.init(id: "cancelled-fixture", title: "Cancelled"))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    #endif
}
