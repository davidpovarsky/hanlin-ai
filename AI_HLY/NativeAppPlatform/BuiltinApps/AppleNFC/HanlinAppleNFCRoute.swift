import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// Route values are only native request data. The original session owns authority.
enum HanlinAppleNFCRoute {
    static let appID = "hanlin.apple.nfc"
    static let screen = "ndef"

    static func route(request: HanlinAppleNFCRequest) throws -> NativeAppRoute {
        guard request.operation != .capabilities else { throw Failure.invalidRoute }
        return .init(appID: appID, screen: screen,
            payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinAppleNFCRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do {
            let request = try HanlinAppleNFCRequest.decode(json)
            guard request.operation != .capabilities else { throw Failure.invalidRoute }
            return request
        } catch { throw Failure.invalidRoute }
    }

    enum Failure: LocalizedError, Equatable {
        case invalidRoute, invalidSession, invalidResponse
        var errorDescription: String? {
            let key: String = switch self {
            case .invalidRoute: "invalidRequest"
            case .invalidSession: "sessionEnded"
            case .invalidResponse: "invalidResponse"
            }
            return RuntimeL10n.appleNative("nfcNative." + key)
        }
    }
}
