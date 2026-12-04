import Foundation
import HanlinLocalization

/// This route opens an access screen. It cannot carry an operation, an owner,
/// permission, or a request to replay the agent's previous operation.
enum HanlinAppleMusicRoute {
    static let appID = "hanlin.apple.music"
    static let screen = "authorization"

    static func route() -> NativeAppRoute { .init(appID: appID, screen: screen) }

    static func validate(_ route: NativeAppRoute?) throws {
        guard let route else { return }
        guard route.appID == appID, route.screen == screen,
              route.payload.values.isEmpty else { throw Failure.invalidRoute }
    }

    enum Failure: LocalizedError {
        case invalidRoute, invalidSession, endedSession, operationInProgress, invalidResponse, accessNotNeeded
        var errorDescription: String? {
            let key: String
            switch self {
            case .invalidRoute: key = "invalidRoute"
            case .invalidSession, .endedSession: key = "sessionEnded"
            case .operationInProgress: key = "operationInProgress"
            case .invalidResponse: key = "invalidResponse"
            case .accessNotNeeded: key = "accessNotNeeded"
            }
            return RuntimeL10n.appleNative("musicNative." + key)
        }
    }
}
