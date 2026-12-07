import Foundation
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinScriptExtensions

/// Only adapts the existing plain JSON and original OpenUI state contracts.
/// The original NativePresentation store owns durable session state and output.
enum HanlinMiniAppOpenUIValues {
    /// The lower executor supplies either its first initialized state or the
    /// already persisted state. Never re-seed input while mounting a resumed UI.
    static func presentationState(
        _ values: [String: HanlinValue],
        limits: HanlinValueLimits = .canonical
    ) throws -> [String: PresentationValue] {
        let members = try HanlinObject<HanlinValue>(
            uniqueMembers: values.map { (key: $0.key, value: $0.value) }
        )
        let json = try HanlinValue.object(members).jsonValue()
        let converted = try PresentationValue(platformJSONValue: json, limits: limits)
        guard let object = converted.object else {
            throw HanlinNativePresentationError.invalidState
        }
        return object
    }

    /// Uses the existing Codable projection and the original bounded parser.
    /// This is plain JSON; no tagged-value envelope is counted as form state.
    static func platformValue(
        _ value: PresentationValue,
        limits: HanlinValueLimits = .canonical
    ) throws -> HanlinValue {
        let encoded = try JSONEncoder().encode(value)
        let json = try HanlinJSONValue.decodeCanonicalJSON(encoded, limits: limits)
        return try HanlinValue(jsonValue: json)
    }

    static func platformState(
        _ values: [String: PresentationValue],
        limits: HanlinValueLimits = .canonical
    ) throws -> [String: HanlinValue] {
        guard case .object(let members) = try platformValue(.object(values), limits: limits) else {
            throw HanlinNativePresentationError.invalidState
        }
        return Dictionary(uniqueKeysWithValues: members.map { ($0.key, $0.value) })
    }

    /// A declared variable retains its original raw key, including its '$'.
    /// Swift String equality normalizes canonical-equivalent spellings; the
    /// installed declaration instead selects only the exact UTF-8 key.
    static func output(
        from values: [String: PresentationValue],
        resultStateKey: String,
        limits: HanlinValueLimits = .canonical
    ) throws -> HanlinValue {
        guard let value = values.first(where: {
            $0.key.utf8.elementsEqual(resultStateKey.utf8)
        })?.value else {
            throw HanlinNativePresentationError.outputUnavailable
        }
        return try platformValue(value, limits: limits)
    }
}
