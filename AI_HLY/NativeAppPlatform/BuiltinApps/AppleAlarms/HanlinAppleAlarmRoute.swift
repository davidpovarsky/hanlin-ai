import Foundation
import HanlinLocalization

enum HanlinAppleAlarmRoute {
    static let appID = "hanlin.apple.alarms"
    static let screen = "alarms"

    static func route(id: UUID? = nil) -> NativeAppRoute {
        .init(appID: appID, screen: screen,
            payload: id.map { .dictionary(["id": $0.uuidString]) } ?? .empty)
    }

    static func alarmID(from route: NativeAppRoute?) throws -> UUID? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys).isSubset(of: ["id"]) else { throw InvalidRoute() }
        guard let raw = route.payload.string("id") else { return nil }
        guard let id = UUID(uuidString: raw) else { throw InvalidRoute() }
        return id
    }

    struct InvalidRoute: LocalizedError {
        var errorDescription: String? { HanlinAppleAlarmText.string("This alarm could not be identified.") }
    }
}

enum HanlinAppleAlarmText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AlarmNativeTools", bundle: HanlinLocalization.bundle)
    }

    /// A sentence with the app's own name: that is what iOS Settings lists.
    static func naming(_ key: String) -> String {
        String(format: HanlinLocalization.bundle.localizedString(forKey: key, value: key, table: "AlarmNativeTools"),
               HanlinHostNames.current.application)
    }
}
