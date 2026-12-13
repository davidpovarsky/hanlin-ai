import Foundation
import Testing
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

/// Original Tool admission and projection fixtures. These tests never create a
/// haptic engine, issue a Host grant or claim physical feedback.
@MainActor
@Suite("Original system Haptics Tool")
struct HanlinAppleHapticsToolTests {
    @Test(arguments: [
        #"{"operationID":"system.haptics_capabilities"}"#,
        #"{"operationID":"system.haptics_capabilities","parameters":{}}"#
    ])
    func passiveHapticSelectionKeepsTheOriginalEmptyRequest(_ json: String) throws {
        let invocation = try AppleNativeTool.systemToolInvocation(json)
        #expect(invocation.operationID == "system.haptics_capabilities")
        #expect(invocation.parametersJSON == "{}")
        try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON(invocation.parametersJSON)
    }

    @Test(arguments: [
        #"{"events":[{"type":"haptic_transient","intensity":0.6,"sharpness":0.4}]}"#,
        #"{"events":[{"type":"haptic_continuous","durationSeconds":0.25,"intensity":1,"sharpness":0}],"timeoutSeconds":0.5}"#
    ])
    func playUsesTheOriginalTypedRequestWithoutInjectedAuthority(_ parameters: String) throws {
        let invocation = try AppleNativeTool.systemToolInvocation(
            #"{"operationID":"system.play_haptic_pattern","parameters":"# + parameters + "}")
        #expect(invocation.operationID == "system.play_haptic_pattern")
        #expect(try HanlinAppleHapticPatternRequest.decode(invocation.parametersJSON)
            == HanlinAppleHapticPatternRequest.decode(parameters))
        #expect(!invocation.parametersJSON.contains("operation"))
    }

    @Test(arguments: [
        #"{"operationID":"system.haptics_capabilities","parameters":{"events":[]}}"#,
        #"{"operationID":"system.haptics_capabilities","parameters":{"timeoutSeconds":1}}"#,
        #"{"operationID":"system.play_haptic_pattern"}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[]}}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":null}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[{"type":"audio_custom","intensity":1,"sharpness":0}]}}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0,"durationSeconds":null}]}}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"timeoutSeconds":31}}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"canPresentUI":true}}"#,
        #"{"operationID":"system.play_haptic_pattern","parameters":{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}],"budget":{"maximumEvents":999}}}"#,
        #"{"operationID":"system.play_haptic_pattern","inputAttachments":["unissued"],"parameters":{}}"#,
        #"{"operationID":"system.network_information","parameters":{"events":[{"type":"haptic_transient","intensity":1,"sharpness":0}]}}"#
    ])
    func nativeOperationBoundariesRejectCrossFamilyAndForgedInputs(_ json: String) {
        #expect(throws: (any Error).self) { try AppleNativeTool.systemToolInvocation(json) }
    }

    @Test func schemaContainsBothExactOriginalHapticContracts() throws {
        let schema = AppleNativeTool.systemToolSchema()
        let properties = try #require(schema["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        #expect(operation["enum"] as? [String] == [
            "system.information", "system.network_information",
            "system.haptics_capabilities", "system.play_haptic_pattern"
        ])
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let alternatives = try #require(parameters["anyOf"] as? [[String: Any]])
        #expect(alternatives.count == 3)
        for (offset, descriptor) in HanlinAppleCapabilityCatalog.hapticsDescriptors.enumerated() {
            #expect(try JSONSerialization.data(withJSONObject: alternatives[offset + 1], options: [.sortedKeys])
                == JSONSerialization.data(withJSONObject: descriptor.requestSchemaObject(), options: [.sortedKeys]))
        }
        #expect((schema["required"] as? [String] ?? []).isEmpty)
    }

    @Test(arguments: [false, true])
    func passiveProjectionPreservesActualSupportRangesAndNativeOrder(_ supported: Bool) throws {
        let json = try Self.capabilities(supported: supported)
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.haptics_capabilities", json: json).first)
        #expect(root.body == RuntimeL10n.appleNative(supported ? "hapticsNative.supported" : "hapticsNative.unsupported"))
        #expect(root.children.count == 4 && Set(root.children.map(\.id)).count == 4)
        #expect(root.children.map(\.title) == [
            RuntimeL10n.appleNative("hapticsNative.event.haptic_transient"),
            RuntimeL10n.appleNative("hapticsNative.event.haptic_transient"),
            RuntimeL10n.appleNative("hapticsNative.event.haptic_continuous"),
            RuntimeL10n.appleNative("hapticsNative.event.haptic_continuous")
        ].map(Optional.some))
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("hapticsNative.supportsHaptics")
                && $0.value == RuntimeL10n.string(supported ? "Yes" : "No")
        })
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("hapticsNative.supportsAudio") && $0.value == RuntimeL10n.string("No")
        })
        #expect(root.children[0].keyValues.map(\.value) == ["0.0", "1.0", "0.5"])
        #expect(root.children[3].keyValues.isEmpty)
        let failure = try #require(root.children[3].children.first)
        #expect(failure.body == "native parameter fixture")
        #expect(failure.keyValues.map(\.value) == ["native.parameter", "-41"])
        #expect(root.actions.count == 1 && root.actions.first?.type == .copyText)
        #expect(root.actions.first?.text == json && root.children.allSatisfy { $0.actions.isEmpty })
        #expect(root.footnote == RuntimeL10n.appleNative("hapticsNative.capabilityMeaning"))
    }

    @Test(arguments: HanlinAppleHapticsOutcome.allCases)
    func everyOriginalOutcomeRemainsVisibleWithoutPerceptionOrReplayClaims(_ outcome: HanlinAppleHapticsOutcome) throws {
        let json = try Self.receipt(extra: ["outcome": outcome.rawValue])
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.play_haptic_pattern", json: json).first)
        #expect(root.body == RuntimeL10n.appleNative("hapticsNative.outcome." + outcome.rawValue))
        #expect(root.footnote == RuntimeL10n.appleNative("hapticsNative.receiptMeaning"))
        #expect(root.actions.count == 1 && root.actions.first?.type == .copyText && root.actions.first?.text == json)
        #expect(AppleNativeTool.hapticsResultIsIncomplete(json) == (outcome != .completed))
    }

    @Test func nativeAndLateContextErrorsStaySeparateFromTheFirstOutcome() throws {
        let json = try Self.receipt(extra: [
            "outcome": "timed_out", "nativeCompletionReceived": false, "stoppedReasonRawValue": -999,
            "error": Self.failure("native", -1), "contextError": Self.failure("context", -2),
            "playerCancellationError": Self.failure("player", -3),
            "engineStopOutcome": "failed", "engineStopError": Self.failure("stop", -4)
        ])
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.play_haptic_pattern", json: json).first)
        #expect(root.body == RuntimeL10n.appleNative("hapticsNative.outcome.timed_out"))
        #expect(root.children.map(\.body) == ["native fixture", "context fixture", "player fixture", "stop fixture"].map(Optional.some))
        #expect(root.children.map { $0.keyValues.map(\.value) } == [
            ["native", "-1"], ["context", "-2"], ["player", "-3"], ["stop", "-4"]
        ])
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("hapticsNative.stoppedReason") && $0.value == "-999"
        })
        #expect(AppleNativeTool.hapticsResultIsIncomplete(json))
    }

    @Test(arguments: ["native", "context", "player", "stop", "completion", "retry"])
    func completedPlaybackDoesNotHideContextOrCleanupFailure(_ changed: String) throws {
        var extra: [String: Any] = [:]
        switch changed {
        case "native": extra["error"] = Self.failure("native", 1)
        case "context": extra["contextError"] = Self.failure("context", 2)
        case "player": extra["playerCancellationError"] = Self.failure("player", 3)
        case "stop":
            extra["engineStopOutcome"] = "failed"; extra["engineStopError"] = Self.failure("stop", 4)
        case "completion": extra["nativeCompletionReceived"] = false
        default: extra["automaticRetryAllowed"] = true
        }
        let json = try Self.receipt(extra: extra)
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.play_haptic_pattern", json: json).first)
        #expect(root.body == RuntimeL10n.appleNative("hapticsNative.outcome.completed"))
        #expect(AppleNativeTool.hapticsResultIsIncomplete(json))
    }

    @Test(arguments: HanlinAppleHapticsSubmission.allCases)
    func submissionUncertaintyAndAbsentAcceptanceStayDistinct(_ submission: HanlinAppleHapticsSubmission) throws {
        let json = try Self.receipt(submission: submission, extra: ["outcome": "cancelled", "nativeCompletionReceived": false])
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.play_haptic_pattern", json: json).first)
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("hapticsNative.submission")
                && $0.value == RuntimeL10n.appleNative("hapticsNative.submission." + submission.rawValue)
        })
        #expect(root.keyValues.contains { $0.key == RuntimeL10n.appleNative("hapticsNative.acceptedAt") } == (submission == .accepted))
        #expect(!root.keyValues.contains { $0.key == RuntimeL10n.appleNative("hapticsNative.stoppedReason") })
        #expect(AppleNativeTool.hapticsResultIsIncomplete(json))
    }

    @Test func nativeFractionalDatesAndDurationRemainUnroundedInTheProjection() throws {
        let json = try Self.receipt()
        let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleHapticsPlayResult.self, from: Data(json.utf8))
        let root = try #require(AppleNativeTool.hapticsResultBlocks(
            operationID: "system.play_haptic_pattern", json: json).first)
        let date = try JSONDecoder().decode(String.self, from: HanlinAppleJSONValueTransport.encodedDTOData(decoded.finishedAt))
        #expect(date.contains("."))
        #expect(root.keyValues.contains { $0.key == RuntimeL10n.appleNative("hapticsNative.finishedAt") && $0.value == date })
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("hapticsNative.duration")
                && $0.value == "0.375 " + RuntimeL10n.appleNative("hapticsNative.seconds")
        })
    }

    @Test func unknownOperationAndMalformedResultNeverBecomeASuccessCard() {
        #expect(throws: (any Error).self) {
            try AppleNativeTool.hapticsResultBlocks(operationID: "system.information", json: "{}")
        }
        #expect(throws: (any Error).self) {
            try AppleNativeTool.hapticsResultBlocks(operationID: "system.play_haptic_pattern", json: "{}")
        }
        #expect(AppleNativeTool.hapticsResultIsIncomplete("{}"))
    }

    private static func failure(_ domain: String, _ code: Int) -> [String: Any] {
        ["domain": domain, "code": code, "message": domain + " fixture"]
    }

    private static func capabilities(supported: Bool) throws -> String {
        let range: [String: Any] = ["minimum": 0, "maximum": 1, "defaultValue": 0.5]
        let parameters: [[String: Any]] = [
            ["eventType": "haptic_transient", "parameter": "intensity", "range": range],
            ["eventType": "haptic_transient", "parameter": "sharpness", "range": range],
            ["eventType": "haptic_continuous", "parameter": "intensity", "range": range],
            ["eventType": "haptic_continuous", "parameter": "sharpness",
             "error": ["domain": "native.parameter", "code": -41, "message": "native parameter fixture"]]
        ]
        return try json(["observedAt": "2026-12-04T12:00:00.125Z", "supportsHaptics": supported,
                         "supportsAudio": false, "parameters": parameters])
    }

    private static func receipt(submission: HanlinAppleHapticsSubmission = .accepted,
                                extra: [String: Any] = [:]) throws -> String {
        var value: [String: Any] = [
            "outcome": "completed", "submission": submission.rawValue, "nativeCompletionReceived": true,
            "eventCount": 2, "durationSeconds": 0.375, "finishedAt": "2026-12-04T12:00:00.625Z",
            "engineStopOutcome": "completed", "automaticRetryAllowed": false
        ]
        if submission == .accepted { value["acceptedAt"] = "2026-12-04T12:00:00.125Z" }
        value.merge(extra) { _, new in new }
        return try json(value)
    }

    private static func json(_ value: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }
}
