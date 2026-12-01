import Foundation
import HanlinLocalization

enum HanlinApplePhotosRoute {
    static let appID = "hanlin.apple.photos"
    static let screen = "asset"

    static func route(assetID: String) -> NativeAppRoute {
        .init(appID: appID, screen: screen, payload: .dictionary(["identifier": assetID]))
    }

    static func assetID(from route: NativeAppRoute?) throws -> String? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys) == ["identifier"],
              let identifier = route.payload.string("identifier"),
              !identifier.isEmpty, !identifier.contains("\0") else { throw Failure.invalidRoute }
        return identifier
    }

    enum Failure: LocalizedError {
        case invalidRoute, invalidSession, staleSession, invalidArtifact
        var errorDescription: String? {
            switch self {
            case .invalidRoute: HanlinApplePhotosText.string("photosNative.invalidRoute")
            case .invalidSession, .staleSession: HanlinApplePhotosText.string("photosNative.sessionEnded")
            case .invalidArtifact: HanlinApplePhotosText.string("photosNative.invalidArtifact")
            }
        }
    }
}

enum HanlinApplePhotosText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "PhotosNativeTools", bundle: HanlinLocalization.bundle)
    }
}
