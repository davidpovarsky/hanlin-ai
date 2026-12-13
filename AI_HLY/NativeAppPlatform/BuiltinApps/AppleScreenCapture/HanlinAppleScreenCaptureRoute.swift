import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// An original navigation route configures a new visible native application's
/// session. It cannot adopt an agent owner, workspace grant or active capture.
enum HanlinAppleScreenCaptureRoute {
    static let appID = "hanlin.apple.screen-capture"
    static let screen = "capture"

    static func route(request: HanlinScreenCaptureRequest? = nil) throws -> NativeAppRoute {
        guard let request else { return .init(appID: appID, screen: screen) }
        try validate(request)
        return .init(appID: appID, screen: screen,
            payload: .dictionary(["request": try HanlinSystemServicesBroker.screenCaptureJSON(request)]))
    }

    static func request(from route: NativeAppRoute?) throws -> HanlinScreenCaptureRequest? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen else { throw Failure.invalidRoute }
        guard !route.payload.values.isEmpty else { return nil }
        guard Set(route.payload.values.keys) == ["request"], let json = route.payload.string("request") else {
            throw Failure.invalidRoute
        }
        let request = try HanlinScreenCaptureRequest.decode(json); try validate(request); return request
    }

    private static func validate(_ request: HanlinScreenCaptureRequest) throws {
        try request.validate()
        guard [.requestSelection, .capabilities].contains(request.operation), request.sessionID == nil else {
            throw Failure.invalidRoute
        }
    }

    enum Failure: LocalizedError {
        case invalidRoute, invalidSession, busy, invalidResponse, outputNotOwned
        var errorDescription: String? {
            switch self {
            case .invalidRoute: RuntimeL10n.appleNative("This screen capture route is invalid or tries to carry another session.")
            case .invalidSession: RuntimeL10n.appleNative("The original screen capture application session is no longer active.")
            case .busy: RuntimeL10n.appleNative("Wait for the current native operation or cancel it.")
            case .invalidResponse: RuntimeL10n.appleNative("The native screen capture response could not be read.")
            case .outputNotOwned: RuntimeL10n.appleNative("This file does not belong to the original screen capture session.")
            }
        }
    }
}
