import Foundation
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import HanlinScriptDeviceServices
#endif

@MainActor
final class NativeCapabilityRegistry {
    static let shared = NativeCapabilityRegistry()

    private init() {}

    func status(for request: NativeCapabilityRequest) -> NativeCapabilityStatus {
        switch request.capability {
        case .network, .pasteboardRead, .pasteboardWrite, .translation:
            return .available
        case .alarms:
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
            switch HanlinAppleAlarmService.authorizationStatus {
            case "authorized": return .allowed
            case "denied": return .denied
            case "notDetermined": return .notRequested
            default: return .unavailable
            }
            #else
            return .unavailable
            #endif
        default:
            return .notRequested
        }
    }

    func userFacingStatus(for request: NativeCapabilityRequest) -> String {
        switch status(for: request) {
        case .available: return "Available"
        case .notRequested: return "Not requested"
        case .allowed: return "Allowed"
        case .denied: return "Denied"
        case .unavailable: return "Unavailable"
        }
    }
}
