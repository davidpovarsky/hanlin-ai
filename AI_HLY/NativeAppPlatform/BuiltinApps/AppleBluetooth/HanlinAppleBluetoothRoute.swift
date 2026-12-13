import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// A route contains only an immutable native request, never execution authority.
enum HanlinAppleBluetoothRoute {
    static let appID = "hanlin.apple.bluetooth"
    static let screen = "accessories"

    static func route(request: HanlinAppleBluetoothRequest) throws -> NativeAppRoute {
        guard request.operation != .capabilities else { throw Failure.invalidRoute }
        return .init(appID: appID, screen: screen,
            payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinAppleBluetoothRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do {
            let request = try HanlinAppleBluetoothRequest.decode(json)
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
            return RuntimeL10n.appleNative("bluetoothNative." + key)
        }
    }
}
