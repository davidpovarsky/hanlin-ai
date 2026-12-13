import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(CoreHaptics) && !os(watchOS)
import CoreHaptics

@MainActor
@Suite("Original native Core Haptics contracts and patterns")
struct HanlinAppleHapticsTests {
    private static let tap = HanlinAppleHapticEvent(type: .transient, intensity: 0.6, sharpness: 0.4)
    private static let continuous = HanlinAppleHapticEvent(type: .continuous, relativeTimeSeconds: 0.125,
        durationSeconds: 0.25, intensity: 0.75, sharpness: 0.25)

    @Test(arguments: [
        #"{"events":[{"type":"haptic_transient","intensity":0,"sharpness":1}]}"#,
        #"{"events":[{"type":"haptic_continuous","durationSeconds":0.001,"intensity":1,"sharpness":0}],"timeoutSeconds":0.125}"#,
        #"{"events":[{"type":"haptic_continuous","relativeTimeSeconds":9,"durationSeconds":1,"intensity":0.5,"sharpness":0.5}],"timeoutSeconds":30}"#
    ])
    func strictRequestRoundTripsWithoutAuthorityOrNativeObjects(_ json: String) throws {
        let request = try HanlinAppleHapticPatternRequest.decode(json)
        let data = try JSONEncoder().encode(request)
        let decoded = try HanlinAppleHapticPatternRequest.decode(String(decoding: data, as: UTF8.self))
        #expect(decoded == request)
        #expect(!String(decoding: data, as: UTF8.self).contains("permission"))
    }

    @Test(arguments: [
        "[]", "null", "{}", #"{"events":[]}"#,
        #"{"events":null}"#,
        #"{"events":[{"type":"audio_continuous","intensity":1,"sharpness":0}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":true,"sharpness":0}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":null}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0,"durationSeconds":0}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0,"durationSeconds":null}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0,"relativeTimeSeconds":null}]}"#,
        #"{"events":[{"type":"haptic_continuous","intensity":1,"sharpness":0}]}"#,
        #"{"events":[{"type":"haptic_continuous","intensity":1,"sharpness":0,"durationSeconds":0}]}"#,
        #"{"events":[{"type":"haptic_continuous","relativeTimeSeconds":9.9,"durationSeconds":0.2,"intensity":1,"sharpness":0}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0,"filePath":"/tmp/feedback.ahap"}]}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"loop":true}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"timeoutSeconds":null}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"timeoutSeconds":0}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"timeoutSeconds":30.01}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"budget":{"maximumEvents":999}}"#,
        #"{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"context":{"canPresentUI":true}}"#
    ])
    func invalidOrUnboundedJSONNeverReachesNativePatternConstruction(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleHapticPatternRequest.decode(json) }
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity, -0.001, 10.001])
    func nonfiniteOrOutOfBoundsNativeTimesAreRejected(_ value: Double) {
        let event = HanlinAppleHapticEvent(type: .transient, relativeTimeSeconds: value,
                                         intensity: 1, sharpness: 0.5)
        #expect(throws: (any Error).self) {
            try HanlinAppleSystemService.hapticPattern(.init(events: [event]))
        }
    }

    @Test(arguments: [Float.nan, Float.infinity, -Float.infinity, -0.001, 1.001])
    func nativeParameterInputsAreNotClampedOrGuessed(_ value: Float) {
        for event in [
            HanlinAppleHapticEvent(type: .transient, intensity: value, sharpness: 0.5),
            HanlinAppleHapticEvent(type: .transient, intensity: 0.5, sharpness: value)
        ] {
            #expect(throws: (any Error).self) { try event.validate() }
        }
    }

    @Test func trustedBudgetCanOnlyTightenAndRejectsBeforeNativeConstruction() throws {
        let request = HanlinAppleHapticPatternRequest(events: [Self.tap, Self.continuous])
        #expect(throws: (any Error).self) { try request.validate(budget: .init(maximumEvents: 1)) }
        #expect(throws: (any Error).self) { try request.validate(budget: .init(maximumTimelineSeconds: 0.2)) }
        #expect(throws: (any Error).self) { try request.validate(budget: .init(maximumTimeoutSeconds: 1)) }
        for policy in [
            HanlinAppleHapticsBudget(maximumRequestBytes: 0),
            .init(maximumRequestBytes: 65_537), .init(maximumEvents: 129),
            .init(maximumTimelineSeconds: .infinity), .init(maximumTimeoutSeconds: 31)
        ] {
            #expect(throws: (any Error).self) { try policy.validate() }
        }
        try request.validate(budget: .init(maximumEvents: 2, maximumTimelineSeconds: 0.375))
    }

    @Test func wireAdmissionCountsUTF8BeforeMalformedJSON() {
        let value = String(repeating: "😀", count: 16_385)
        #expect(value.count < 65_536 && value.utf8.count > 65_536)
        #expect(throws: HanlinAppleHapticsError.invalidRequest("request_byte_limit")) {
            try HanlinAppleHapticPatternRequest.decode(value)
        }
        #expect(throws: HanlinAppleHapticsError.invalidRequest("request_byte_limit")) {
            try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON(value)
        }
    }

    @Test func nativeEventCountBoundaryDoesNotTruncate() throws {
        let admitted = HanlinAppleHapticPatternRequest(events: Array(repeating: Self.tap, count: 128))
        let exported = try Self.exportPattern(admitted)
        #expect((exported["Pattern"] as? [Any])?.count == 128)
        #expect(throws: HanlinAppleHapticsError.invalidRequest("event_count")) {
            try HanlinAppleSystemService.hapticPattern(.init(events: Array(repeating: Self.tap, count: 129)))
        }
    }

    @Test(arguments: [HanlinAppleHapticEventType.transient, .continuous])
    func actualNativePatternExportPreservesEventTypeTimeAndParameters(_ type: HanlinAppleHapticEventType) throws {
        let value = type == .transient ? Self.tap : Self.continuous
        let pattern = try HanlinAppleSystemService.hapticPattern(.init(events: [value]))
        let object = try Self.exportPattern(.init(events: [value]))
        let values = try #require(object["Pattern"] as? [[String: Any]])
        #expect(values.count == 1)
        let event = try #require(values[0]["Event"] as? [String: Any])
        #expect(event["EventType"] as? String == (type == .transient ? "HapticTransient" : "HapticContinuous"))
        #expect((event["Time"] as? NSNumber)?.doubleValue == value.relativeTimeSeconds)
        if let duration = value.durationSeconds {
            #expect((event["EventDuration"] as? NSNumber)?.doubleValue == duration)
        }
        let parameters = try #require(event["EventParameters"] as? [[String: Any]])
        let actual = Dictionary(uniqueKeysWithValues: try parameters.map { item in
            (try #require(item["ParameterID"] as? String), try #require(item["ParameterValue"] as? NSNumber).floatValue)
        })
        #expect(actual["HapticIntensity"] == value.intensity)
        #expect(actual["HapticSharpness"] == value.sharpness)
        #expect(pattern.duration == value.relativeTimeSeconds + (value.durationSeconds ?? 0))
        #expect(!String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self).contains("Audio"))
    }

    @Test func actualPatternDurationUsesTheNativeTimelineWithoutReorderingInput() throws {
        let request = HanlinAppleHapticPatternRequest(events: [
            .init(type: .continuous, relativeTimeSeconds: 0.5, durationSeconds: 0.25, intensity: 1, sharpness: 1),
            .init(type: .transient, relativeTimeSeconds: 0.125, intensity: 0, sharpness: 0)
        ])
        let pattern = try HanlinAppleSystemService.hapticPattern(request)
        #expect(pattern.duration == 0.75)
        let exported = try Self.exportPattern(request)
        #expect((exported["Pattern"] as? [Any])?.count == 2)
        let reparsed = try CHHapticPattern(dictionary: try pattern.exportDictionary())
        #expect(reparsed.duration == pattern.duration)
    }

    @Test func passiveCapabilitiesMatchTheActualHardwareAndNativeParameterQueries() throws {
        let start = Date()
        let result = try HanlinAppleSystemService.hapticsCapabilities()
        let hardware = CHHapticEngine.capabilitiesForHardware()
        #expect(result.observedAt >= start && result.observedAt <= Date())
        #expect(result.supportsHaptics == hardware.supportsHaptics)
        #expect(result.supportsAudio == hardware.supportsAudio)
        #expect(result.parameters.count == 4)
        for value in result.parameters {
            let parameter: CHHapticEvent.ParameterID = value.parameter == "intensity" ? .hapticIntensity : .hapticSharpness
            let type: CHHapticEvent.EventType = value.eventType == .transient ? .hapticTransient : .hapticContinuous
            do {
                let actual = try hardware.attributes(forEventParameter: parameter, eventType: type)
                #expect(value.error == nil)
                #expect(value.range == .init(minimum: actual.minValue, maximum: actual.maxValue,
                                            defaultValue: actual.defaultValue))
            } catch {
                let actual = error as NSError
                #expect(value.range == nil)
                #expect(value.error?.domain == actual.domain && value.error?.code == actual.code)
            }
        }
    }

    @Test func concurrentPassiveCallsAndNativePatternsHaveNoSharedPlaybackState() async throws {
        let expected = try HanlinAppleSystemService.hapticsCapabilities().supportsHaptics
        let values = try await withThrowingTaskGroup(of: (Bool, Double).self) { group in
            for _ in 0..<8 {
                group.addTask {
                    let request = HanlinAppleHapticPatternRequest(events: [
                        .init(type: .continuous, durationSeconds: 0.125, intensity: 0.5, sharpness: 0.5)
                    ])
                    let duration = try HanlinAppleSystemService.hapticPattern(request).duration
                    return (try HanlinAppleSystemService.hapticsCapabilities().supportsHaptics, duration)
                }
            }
            var values: [(Bool, Double)] = []
            for try await value in group { values.append(value) }
            return values
        }
        #expect(values.count == 8 && values.allSatisfy { $0.0 == expected && $0.1 == 0.125 })
    }

    @Test(arguments: ["null", "[]", #"{"events":[]}"#, #"{"requestAccess":true}"#,
                      #"{"canPresentUI":true}"#, #"{"operation":"play_haptic_pattern"}"#])
    func passiveOperationRejectsPlaybackAndAuthority(_ json: String) throws {
        try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON("{}")
        #expect(throws: (any Error).self) { try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON(json) }
    }

    @Test func invalidPlaybackIsRejectedBeforeTrustedHostCheck() async {
        let called = HapticTestFlag()
        do {
            _ = try await HanlinAppleSystemService.playHapticPattern(.init(events: [])) { called.value = true }
            Issue.record("Empty playback was admitted.")
        } catch {
            #expect(error as? HanlinAppleHapticsError == .invalidRequest("event_count"))
        }
        #expect(!called.value)
    }

    @Test func originalHostLifetimeDenialOccursBeforeHardwareOrPlayback() async {
        do {
            _ = try await HanlinAppleSystemService.playHapticPattern(.init(events: [Self.tap])) {
                throw HapticTestContextError.revoked
            }
            Issue.record("A revoked host lifetime was admitted.")
        } catch {
            #expect(error as? HapticTestContextError == .revoked)
        }
    }

    @Test func alreadyCancelledExplicitCallCannotCreateAnEngine() async {
        let task = Task { @MainActor in
            try await HanlinAppleSystemService.playHapticPattern(.init(events: [Self.tap]))
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("An already cancelled operation reached native playback.")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test(arguments: HanlinAppleHapticsOutcome.allCases)
    func receiptContractRetainsEffectsAndDoesNotAuthorizeReplay(_ outcome: HanlinAppleHapticsOutcome) throws {
        let native = HanlinAppleHapticsFailure(NSError(domain: "native.fixture", code: -12))
        let context = HanlinAppleHapticsFailure(NSError(domain: "context.fixture", code: 7))
        let result = Self.receipt(outcome: outcome, error: native, contextError: context)
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleHapticsPlayResult.self, from: data)
        #expect(decoded == result)
        #expect(decoded.error == native && decoded.contextError == context)
        #expect(decoded.submission == .accepted && decoded.nativeCompletionReceived)
        #expect(!decoded.automaticRetryAllowed)
    }

    @Test(arguments: HanlinAppleHapticsOutcome.allCases)
    func lateOriginalHostFailureCannotReplaceTheFirstTerminalCause(_ outcome: HanlinAppleHapticsOutcome) {
        let nativeError = outcome == .failed
            ? HanlinAppleHapticsFailure(NSError(domain: "native.fixture", code: -12)) : nil
        let original = Self.receipt(outcome: outcome, error: nativeError)
        // The actual finalization path uses this same immutable receipt
        // projection. No native engine, replacement provider or playback occurs.
        let retained = original.checkingCurrentHapticsContext {
            throw HapticTestContextError.revoked
        }
        let contextError = HanlinAppleHapticsFailure(HapticTestContextError.revoked)
        #expect(retained == Self.receipt(outcome: outcome, error: nativeError, contextError: contextError))
        #expect(retained.outcome == outcome)
        #expect(retained.error == nativeError)
        #expect(retained.nativeCompletionReceived && retained.submission == .accepted)
        #expect(!retained.automaticRetryAllowed)
        #expect(original.checkingCurrentHapticsContext({}) == original)
    }

    @Test func descriptorsSeparateReadOnlyDiscoveryFromExplicitForegroundEffect() throws {
        let descriptors = HanlinAppleCapabilityCatalog.hapticsDescriptors
        #expect(descriptors.map(\.operationID) == ["system.haptics_capabilities", "system.play_haptic_pattern"])
        #expect(descriptors[0].sideEffect == "read" && !descriptors[0].requiresForeground)
        #expect(descriptors[1].sideEffect != "read" && descriptors[1].requiresForeground)
        #expect(descriptors[1].allowedContexts == ["mainApplication"])
        #expect(descriptors.allSatisfy { !$0.mayRequestSystemPermission && $0.family == "system" })
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: descriptors)
        #expect(declarations.contains("system.haptics_capabilities"))
        #expect(declarations.contains("system.play_haptic_pattern"))
    }

    @Test func exportOriginalNativePatternsCapabilitiesSchemasAndTypeScript() throws {
        guard let output = ProcessInfo.processInfo.environment["HANLIN_HAPTICS_OUTPUT"] else { return }
        let root = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = HanlinAppleCapabilityCatalog.hapticsDescriptors
        let capabilities = try Self.object(HanlinAppleSystemService.hapticsCapabilities())
        let playRequest = try Self.object(HanlinAppleHapticPatternRequest(events: [Self.tap, Self.continuous]))
        let completed = try Self.object(Self.receipt(outcome: .completed))
        let attempted = try Self.object(Self.receipt(outcome: .cancelled, submission: .attempted,
                                                   nativeCompletion: false))
        let noSubmission = try Self.object(Self.receipt(outcome: .failed, submission: .notSubmitted,
                                                      nativeCompletion: false))
        let schemas: [String: Any] = [
            "capabilitiesRequest": try entries[0].requestSchemaObject(),
            "capabilitiesResponse": try JSONSerialization.jsonObject(with: Data(entries[0].responseSchemaJSON.utf8)),
            "playRequest": try entries[1].requestSchemaObject(),
            "playResponse": try JSONSerialization.jsonObject(with: Data(entries[1].responseSchemaJSON.utf8))
        ]
        let valid: [[String: Any]] = [
            ["schema": "capabilitiesRequest", "kind": "requestContract", "value": [:]],
            ["schema": "capabilitiesResponse", "kind": "actualNativeCapabilities", "value": capabilities],
            ["schema": "playRequest", "kind": "nativePatternInput", "value": playRequest],
            ["schema": "playResponse", "kind": "receiptContractFixture", "value": completed],
            ["schema": "playResponse", "kind": "receiptContractFixture", "value": attempted],
            ["schema": "playResponse", "kind": "receiptContractFixture", "value": noSubmission]
        ]
        var invalid: [[String: Any]] = []
        func bad(_ schema: String, _ value: [String: Any]) { invalid.append(["schema": schema, "value": value]) }
        bad("capabilitiesRequest", ["canPresentUI": true])
        var wrong = capabilities; wrong["supportsHaptics"] = "true"; bad("capabilitiesResponse", wrong)
        wrong = capabilities; wrong["parameters"] = []; bad("capabilitiesResponse", wrong)
        var event: [String: Any] = ["type": "haptic_transient", "intensity": 1, "sharpness": 0]
        func badEvent(_ event: [String: Any]) { bad("playRequest", ["events": [event]]) }
        bad("playRequest", ["events": []])
        bad("playRequest", ["events": Array(repeating: event, count: 129)])
        event["type"] = "audio_custom"; badEvent(event); event["type"] = "haptic_transient"
        event["durationSeconds"] = 0; badEvent(event); event.removeValue(forKey: "durationSeconds")
        event["type"] = "haptic_continuous"; badEvent(event)
        event["durationSeconds"] = 0; badEvent(event)
        event["durationSeconds"] = 11; badEvent(event)
        event = ["type": "haptic_transient", "intensity": 1, "sharpness": 0, "relativeTimeSeconds": -0.1]; badEvent(event)
        event["relativeTimeSeconds"] = 10.1; badEvent(event); event.removeValue(forKey: "relativeTimeSeconds")
        event["intensity"] = 1.01; badEvent(event); event["intensity"] = 1
        event["sharpness"] = true; badEvent(event); event["sharpness"] = 0
        event["filePath"] = "/tmp/feedback.ahap"; badEvent(event); event.removeValue(forKey: "filePath")
        bad("playRequest", ["events": [event], "timeoutSeconds": 0])
        bad("playRequest", ["events": [event], "timeoutSeconds": 30.1])
        bad("playRequest", ["events": [event], "canPresentUI": true])
        wrong = completed; wrong["automaticRetryAllowed"] = true; bad("playResponse", wrong)
        wrong = completed; wrong["nativeCompletionReceived"] = false; bad("playResponse", wrong)
        wrong = completed; wrong.removeValue(forKey: "acceptedAt"); bad("playResponse", wrong)
        wrong = attempted; wrong["acceptedAt"] = completed["acceptedAt"]; bad("playResponse", wrong)
        wrong = attempted; wrong["outcome"] = "completed"; bad("playResponse", wrong)
        wrong = completed; wrong["engineStopOutcome"] = "failed"; bad("playResponse", wrong)
        wrong = completed; wrong["engineStopError"] = ["domain": "fixture", "code": 1, "message": "fixture"]; bad("playResponse", wrong)
        let fixtures: [String: Any] = [
            "operationIDs": entries.map(\.operationID), "schemas": schemas,
            "valid": valid, "invalid": invalid, "nativeCapabilities": capabilities,
            "nativePattern": try Self.exportPattern(.init(events: [Self.tap, Self.continuous])),
            "physicalPlaybackExecuted": false, "negativeTypeScriptAssertions": 8
        ]
        try JSONSerialization.data(withJSONObject: fixtures, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("haptics-fixtures.json"))
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
        try declarations.write(to: root.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try Self.typeScript.write(to: root.appendingPathComponent("haptics-acceptance.ts"), atomically: true, encoding: .utf8)
    }

    private static func exportPattern(_ request: HanlinAppleHapticPatternRequest) throws -> [String: Any] {
        let native = try HanlinAppleSystemService.hapticPattern(request).exportDictionary()
        let bytes = try JSONSerialization.data(withJSONObject: native)
        return try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }

    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: HanlinAppleJSONValueTransport.encodedDTOData(value)) as? [String: Any])
    }

    private static func receipt(outcome: HanlinAppleHapticsOutcome,
                                submission: HanlinAppleHapticsSubmission = .accepted,
                                nativeCompletion: Bool = true,
                                error: HanlinAppleHapticsFailure? = nil,
                                contextError: HanlinAppleHapticsFailure? = nil) -> HanlinAppleHapticsPlayResult {
        .init(outcome: outcome, submission: submission, nativeCompletionReceived: nativeCompletion,
            eventCount: 2, durationSeconds: 0.375,
            acceptedAt: submission == .accepted ? Date(timeIntervalSince1970: 1_796_390_000.125) : nil,
            finishedAt: Date(timeIntervalSince1970: 1_796_390_000.625),
            stoppedReasonRawValue: nil, error: error, contextError: contextError,
            playerCancellationError: nil, engineStopOutcome: .completed, engineStopError: nil)
    }

    private static let typeScript = """
    import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';
    const passive: HanlinAppleParameters<'system.haptics_capabilities'> = {};
    const play: HanlinAppleParameters<'system.play_haptic_pattern'> = {
      events: [{ type: 'haptic_transient', intensity: 0.6, sharpness: 0.4 }], timeoutSeconds: 15
    };
    declare const capabilities: HanlinAppleResult<'system.haptics_capabilities'>;
    const supported: boolean = capabilities.supportsHaptics;
    declare const result: HanlinAppleResult<'system.play_haptic_pattern'>;
    const retry: false = result.automaticRetryAllowed;
    const stopped: number | undefined = result.stoppedReasonRawValue;
    // @ts-expect-error: request fields cannot convey authority
    const authority: HanlinAppleParameters<'system.play_haptic_pattern'> = { events: [], canPresentUI: true };
    // @ts-expect-error: only native haptic event kinds are admitted
    const audio: HanlinAppleParameters<'system.play_haptic_pattern'> = { events: [{ type: 'audio_custom', intensity: 1, sharpness: 0 }] };
    // @ts-expect-error: typed native parameters are numeric
    const intensity: HanlinAppleParameters<'system.play_haptic_pattern'> = { events: [{ type: 'haptic_transient', intensity: '1', sharpness: 0 }] };
    // @ts-expect-error: null is not a default timeout
    const timeout: HanlinAppleParameters<'system.play_haptic_pattern'> = { events: [], timeoutSeconds: null };
    // @ts-expect-error: capability facts do not become strings
    const falseSupport: string = capabilities.supportsHaptics;
    // @ts-expect-error: the native receipt never permits automatic retries
    const replay: true = result.automaticRetryAllowed;
    // @ts-expect-error: an optional native stop reason is not always present
    const requiredStop: number = result.stoppedReasonRawValue;
    // @ts-expect-error: explicit undefined is not an omitted optional field
    const absent: HanlinAppleParameters<'system.play_haptic_pattern'> = { events: [], timeoutSeconds: undefined };
    void [passive, play, supported, retry, stopped, authority, audio, intensity, timeout, falseSupport, replay, requiredStop, absent];
    """
}

@MainActor private final class HapticTestFlag { var value = false }
private enum HapticTestContextError: Error { case revoked }
#endif
