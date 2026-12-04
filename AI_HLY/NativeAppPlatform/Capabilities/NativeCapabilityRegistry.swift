import Foundation
import HanlinScriptDeviceServices
#if canImport(MusicKit)
import MusicKit
#endif

@MainActor
final class NativeCapabilityRegistry {
    static let shared = NativeCapabilityRegistry()

    private init() {}

    func status(for request: NativeCapabilityRequest) -> NativeCapabilityStatus {
        switch request.capability {
        case .network, .pasteboardRead, .pasteboardWrite, .translation:
            return .available
        case .screenCapture:
            // Screen selection grants belong to the original capture session.
            // No previous picker or type availability establishes a new grant.
            return .notRequested
        case .music:
            #if canImport(MusicKit)
            // Passive discovery only. The visible native Music app owns the
            // explicit user action that may request system authorization.
            switch MusicAuthorization.currentStatus {
            case .authorized: return .allowed
            case .denied, .restricted: return .denied
            case .notDetermined: return .notRequested
            @unknown default: return .unavailable
            }
            #else
            return .unavailable
            #endif
        case .photos:
            #if canImport(Photos)
            switch HanlinApplePhotosService.authorizationStatus() {
            case "authorized", "limited": return .allowed
            case "denied", "restricted": return .denied
            case "notDetermined": return .notRequested
            default: return .unavailable
            }
            #else
            return .unavailable
            #endif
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
