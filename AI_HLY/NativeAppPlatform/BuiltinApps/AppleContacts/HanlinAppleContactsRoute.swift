import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

enum HanlinAppleContactsRoute {
    static let appID = "hanlin.apple.contacts"
    static let screen = "contact"
    static let accessScreen = "access"

    static func route(identifier: String) throws -> NativeAppRoute {
        let request = try HanlinAppleContactPresentationRequest(identifier: identifier)
        return .init(appID: appID, screen: screen, payload: .dictionary(["identifier": request.identifier]))
    }

    static func accessRoute() -> NativeAppRoute {
        .init(appID: appID, screen: accessScreen)
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinAppleContactPresentationRequest? {
        guard let route else { return nil }
        guard route.appID == appID else { throw Failure.invalidRoute }
        if route.screen == accessScreen {
            guard route.payload.values.isEmpty else { throw Failure.invalidRoute }
            return nil
        }
        guard route.screen == screen, Set(route.payload.values.keys) == ["identifier"],
              let identifier = route.payload.string("identifier") else { throw Failure.invalidRoute }
        do { return try .init(identifier: identifier) }
        catch { throw Failure.invalidRoute }
    }

    enum Failure: LocalizedError, Equatable {
        case invalidRoute, invalidSession, invalidResponse, contactUnavailable, unavailable
        var errorDescription: String? {
            switch self {
            case .invalidRoute: RuntimeL10n.appleNative("contactsNative.invalidRoute")
            case .invalidSession: RuntimeL10n.appleNative("contactsNative.sessionEnded")
            case .invalidResponse, .unavailable: RuntimeL10n.appleNative("contactsNative.unavailable")
            case .contactUnavailable: HanlinHostNames.current.naming(RuntimeL10n.appleNative("contactsNative.contactUnavailable"))
            }
        }
    }
}
