import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension HanlinAppleVisionKitRoute {
    static let roomPlanScreen = "roomCapture"

    static func isRoomPlanRoute(_ route: NativeAppRoute?) -> Bool {
        route?.appID == appID && route?.screen == roomPlanScreen
    }

    static func roomPlanRoute(request: HanlinAppleRoomPlanRequest) throws -> NativeAppRoute {
        guard request.operation == .captureRoom else { throw Failure.invalidRoute }
        return .init(appID: appID, screen: roomPlanScreen,
                     payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    /// The original NativeAppSession remains the only authority. This route
    /// carries validated native options, never output paths, grants or budgets.
    static func roomPlanRequest(from route: NativeAppRoute?) throws -> HanlinAppleRoomPlanRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == roomPlanScreen,
              Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do {
            try HanlinAppleRoomPlanBudget.standard.validateWireByteCount(json.utf8.count)
            let value = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded)
            let canonical = try value.canonicalJSONData(limits: .unbounded)
            let request = try HanlinAppleRoomPlanRequest.decode(String(decoding: canonical, as: UTF8.self))
            guard request.operation == .captureRoom else { throw Failure.invalidRoute }
            return request
        } catch { throw Failure.invalidRoute }
    }
}
