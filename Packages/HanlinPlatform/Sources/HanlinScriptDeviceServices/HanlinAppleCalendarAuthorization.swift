import Foundation

public struct HanlinAppleCalendarAuthorization: Codable, Hashable, Sendable {
    public let event: String
    public let reminder: String
}

#if os(iOS)
import EventKit

extension HanlinAppleCalendarService {
    /// The same nonprompt EventKit status used by calendar.authorization_status.
    public nonisolated static func authorizationStatus() -> HanlinAppleCalendarAuthorization {
        func value(_ entity: EKEntityType) -> String {
            switch EKEventStore.authorizationStatus(for: entity) {
            case .notDetermined: "not_determined"
            case .restricted: "restricted"
            case .denied: "denied"
            case .fullAccess: "full"
            case .writeOnly: "write_only"
            @unknown default: "unknown"
            }
        }
        return .init(event: value(.event), reminder: value(.reminder))
    }
}
#endif
