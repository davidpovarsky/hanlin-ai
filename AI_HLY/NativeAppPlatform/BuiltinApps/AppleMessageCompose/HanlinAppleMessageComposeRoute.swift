import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

enum HanlinAppleMessageComposeRoute {
    static let appID = "hanlin.apple.message-compose"
    static let screen = "compose"

    static func route(request: HanlinAppleMessageComposeRequest) throws -> NativeAppRoute {
        guard request.channel != nil else { throw Failure.invalidRoute }
        return .init(appID: appID, screen: screen,
                     payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinAppleMessageComposeRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do {
            let request = try HanlinAppleMessageComposeRequest.decode(json)
            guard request.channel != nil else { throw Failure.invalidRoute }
            return request
        } catch { throw Failure.invalidRoute }
    }

    enum Failure: LocalizedError, Equatable {
        case invalidRoute, invalidSession, unavailable, missingAttachment, invalidResponse

        var errorDescription: String? {
            switch self {
            case .invalidRoute: RuntimeL10n.appleNative("messageComposeNative.invalidRoute")
            case .invalidSession: RuntimeL10n.appleNative("messageComposeNative.sessionEnded")
            case .unavailable, .invalidResponse: RuntimeL10n.appleNative("messageComposeNative.operationFailed")
            case .missingAttachment: RuntimeL10n.appleNative("messageComposeNative.missingAttachment")
            }
        }
    }
}
