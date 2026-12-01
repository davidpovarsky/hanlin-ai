import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// A route contains the requested operation, never a host owner or session.
enum HanlinAppleTranslationRoute {
    static let appID = "hanlin.apple.translation"
    static let screen = "translate"

    static func route(request: HanlinTranslationRequest? = nil) throws -> NativeAppRoute {
        guard let request else { return .init(appID: appID, screen: screen) }
        try request.validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(request), as: UTF8.self)
        return .init(appID: appID, screen: screen, payload: .dictionary(["request": json]))
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinTranslationRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen else { throw Failure.invalidRoute }
        guard !route.payload.values.isEmpty else { return nil }
        guard Set(route.payload.values.keys) == ["request"],
              let json = route.payload.string("request") else { throw Failure.invalidRoute }
        return try HanlinTranslationRequest.decode(json)
    }

    enum Failure: LocalizedError {
        case invalidRoute, invalidSession, endedSession, operationInProgress, invalidResponse
        var errorDescription: String? {
            let key: String
            switch self {
            case .invalidRoute: key = "invalidRoute"
            case .invalidSession, .endedSession: key = "sessionEnded"
            case .operationInProgress: key = "operationInProgress"
            case .invalidResponse: key = "invalidResponse"
            }
            return HanlinAppleTranslationText.value(key)
        }
    }
}

enum HanlinAppleTranslationText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue("translationNative." + key),
            table: "TranslationNativeTools", bundle: HanlinLocalization.bundle)
    }
}
