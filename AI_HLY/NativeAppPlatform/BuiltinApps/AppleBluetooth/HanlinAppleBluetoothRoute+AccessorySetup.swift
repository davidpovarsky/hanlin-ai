import Foundation
import HanlinScriptDeviceServices

extension HanlinAppleBluetoothRoute {
    static let accessorySetupScreen = "accessory_setup"

    /// This route carries request data only, never a product configuration or a
    /// live permission. An empty payload opens the passive overview.
    static var accessorySetupOverviewRoute: NativeAppRoute {
        .init(appID: appID, screen: accessorySetupScreen, payload: .empty)
    }

    static func accessorySetupRoute(
        request: HanlinAppleAccessorySetupRequest? = nil
    ) throws -> NativeAppRoute {
        guard let request else { return accessorySetupOverviewRoute }
        guard request.operation != .capabilities else { throw Failure.invalidRoute }
        return .init(appID: appID, screen: accessorySetupScreen,
                     payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    static func isAccessorySetupRoute(_ route: NativeAppRoute?) -> Bool {
        route?.appID == appID && route?.screen == accessorySetupScreen
    }

    static func accessorySetupRequest(
        from route: NativeAppRoute
    ) throws -> HanlinAppleAccessorySetupRequest? {
        guard isAccessorySetupRoute(route) else { throw Failure.invalidRoute }
        if route.payload.values.isEmpty { return nil }
        guard Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do {
            let request = try HanlinAppleAccessorySetupRequest.decode(json)
            guard request.operation != .capabilities else { throw Failure.invalidRoute }
            return request
        } catch { throw Failure.invalidRoute }
    }
}
