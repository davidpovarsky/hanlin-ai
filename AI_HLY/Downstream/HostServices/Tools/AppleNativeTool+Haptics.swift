import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static let hapticsOperationIDs = ["system.haptics_capabilities", "system.play_haptic_pattern"]

    /// Projection of the original typed service result. This creates no engine,
    /// permission, task owner, playback control or automatic retry action.
    static func hapticsResultBlocks(operationID: String, json: String) throws -> [NativeUIBlock] {
        if operationID == "system.haptics_capabilities" {
            let result = try HanlinAppleJSONValueTransport.decodedDTOData(
                HanlinAppleHapticsCapabilities.self, from: Data(json.utf8))
            let parameters = result.parameters.enumerated().map { offset, value in
                var fields: [NativeUIKeyValue] = []
                if let range = value.range {
                    fields.append(.init(key: RuntimeL10n.appleNative("hapticsNative.minimum"),
                                        value: String(range.minimum)))
                    fields.append(.init(key: RuntimeL10n.appleNative("hapticsNative.maximum"),
                                        value: String(range.maximum)))
                    fields.append(.init(key: RuntimeL10n.appleNative("hapticsNative.defaultValue"),
                                        value: String(range.defaultValue)))
                }
                let errors = value.error.map { [hapticsFailureBlock("hapticsNative.parameterError", $0)] } ?? []
                return NativeUIBlock(id: "haptics.parameter.\(offset)", type: .card,
                    title: RuntimeL10n.appleNative("hapticsNative.event." + value.eventType.rawValue),
                    body: RuntimeL10n.appleNative("hapticsNative.parameter." + value.parameter),
                    keyValues: fields, children: errors, allowsExpansion: true)
            }
            return [.init(type: .card, title: RuntimeL10n.appleNative("hapticsNative.capabilitiesTitle"),
                body: RuntimeL10n.appleNative(result.supportsHaptics
                    ? "hapticsNative.supported" : "hapticsNative.unsupported"),
                footnote: RuntimeL10n.appleNative("hapticsNative.capabilityMeaning"),
                systemImage: "waveform.path",
                keyValues: [
                    .init(key: RuntimeL10n.appleNative("hapticsNative.observedAt"),
                          value: try hapticsDate(result.observedAt)),
                    hapticsBoolean("hapticsNative.supportsHaptics", result.supportsHaptics),
                    hapticsBoolean("hapticsNative.supportsAudio", result.supportsAudio)
                ], actions: [hapticsCopy(json)], children: parameters, allowsExpansion: true)]
        }
        guard operationID == "system.play_haptic_pattern" else {
            throw HanlinHostServiceError.invalidRequest("Select an implemented native haptic operation.")
        }
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleHapticsPlayResult.self, from: Data(json.utf8))
        var fields: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.appleNative("hapticsNative.submission"),
                  value: RuntimeL10n.appleNative("hapticsNative.submission." + result.submission.rawValue)),
            hapticsBoolean("hapticsNative.nativeCompletion", result.nativeCompletionReceived),
            .init(key: RuntimeL10n.appleNative("hapticsNative.eventCount"), value: String(result.eventCount)),
            .init(key: RuntimeL10n.appleNative("hapticsNative.duration"),
                  value: String(result.durationSeconds) + " " + RuntimeL10n.appleNative("hapticsNative.seconds")),
            .init(key: RuntimeL10n.appleNative("hapticsNative.finishedAt"), value: try hapticsDate(result.finishedAt)),
            .init(key: RuntimeL10n.appleNative("hapticsNative.engineStop"),
                  value: RuntimeL10n.appleNative("hapticsNative.stop." + result.engineStopOutcome.rawValue))
        ]
        if let acceptedAt = result.acceptedAt {
            fields.append(.init(key: RuntimeL10n.appleNative("hapticsNative.acceptedAt"),
                                value: try hapticsDate(acceptedAt)))
        }
        if let reason = result.stoppedReasonRawValue {
            fields.append(.init(key: RuntimeL10n.appleNative("hapticsNative.stoppedReason"), value: String(reason)))
        }
        let errors: [(String, HanlinAppleHapticsFailure?)] = [
            ("hapticsNative.nativeError", result.error),
            ("hapticsNative.contextError", result.contextError),
            ("hapticsNative.cancellationError", result.playerCancellationError),
            ("hapticsNative.stopError", result.engineStopError)
        ]
        return [.init(type: .card, title: RuntimeL10n.appleNative("hapticsNative.title"),
            body: RuntimeL10n.appleNative("hapticsNative.outcome." + result.outcome.rawValue),
            footnote: RuntimeL10n.appleNative("hapticsNative.receiptMeaning"),
            systemImage: "waveform.path", keyValues: fields,
            actions: [hapticsCopy(json)], children: errors.compactMap { key, value in
                value.map { hapticsFailureBlock(key, $0) }
            }, allowsExpansion: true)]
    }

    static func hapticsResultIsIncomplete(_ json: String) -> Bool {
        guard let result = try? HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleHapticsPlayResult.self, from: Data(json.utf8)) else { return true }
        return result.outcome != .completed || result.submission != .accepted
            || !result.nativeCompletionReceived || result.error != nil || result.contextError != nil
            || result.playerCancellationError != nil || result.engineStopOutcome != .completed
            || result.engineStopError != nil || result.automaticRetryAllowed
    }

    private static func hapticsFailureBlock(_ key: String, _ error: HanlinAppleHapticsFailure) -> NativeUIBlock {
        .init(type: .error, title: RuntimeL10n.appleNative(key), body: error.message,
            keyValues: [
                .init(key: RuntimeL10n.appleNative("hapticsNative.errorDomain"), value: error.domain),
                .init(key: RuntimeL10n.appleNative("hapticsNative.errorCode"), value: String(error.code))
            ], allowsExpansion: true)
    }

    private static func hapticsBoolean(_ key: String, _ value: Bool) -> NativeUIKeyValue {
        .init(key: RuntimeL10n.appleNative(key), value: RuntimeL10n.string(value ? "Yes" : "No"))
    }

    private static func hapticsDate(_ value: Date) throws -> String {
        try JSONDecoder().decode(String.self, from: HanlinAppleJSONValueTransport.encodedDTOData(value))
    }

    private static func hapticsCopy(_ json: String) -> NativeUIAction {
        .init(type: .copyText, title: RuntimeL10n.string("Copy response"), systemImage: "doc.on.doc", text: json)
    }
}
