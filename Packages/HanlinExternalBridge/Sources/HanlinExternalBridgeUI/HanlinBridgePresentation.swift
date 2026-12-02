import Foundation
import HanlinExternalBridge

/// A derived presentation of the host snapshot, with no independent grant or connection state.
struct BridgePresentation: Equatable {
    enum Status: Equatable {
        case disabled, disconnected, connecting, connected, busy, reconnecting, expired, failed

        var copy: BridgeCopy {
            switch self {
            case .disabled: .disabled
            case .disconnected: .disconnected
            case .connecting: .connecting
            case .connected: .connected
            case .busy: .busy
            case .reconnecting: .reconnecting
            case .expired: .expired
            case .failed: .failed
            }
        }

        var symbol: String {
            switch self {
            case .connected: "link"
            case .busy: "sparkles"
            case .connecting, .reconnecting: "arrow.triangle.2.circlepath"
            case .failed: "exclamationmark.circle"
            case .disabled, .disconnected, .expired: "link"
            }
        }
    }

    let status: Status
    let showsStrip: Bool
    let isBusy: Bool
    let mayDisconnect: Bool
    let mayRequestPermissions: Bool

    init(snapshot: HanlinBridgeConnectionSnapshot, now: Date) {
        let isLive = snapshot.hasLiveLease(at: now)
        showsStrip = isLive
        isBusy = isLive && snapshot.phase == .busy
        mayRequestPermissions = isLive
        switch snapshot.phase {
        case .disabled: status = .disabled
        case .disconnected: status = .disconnected
        case .connecting: status = .connecting
        case .reconnecting: status = .reconnecting
        case .failed: status = .failed
        case .connected, .busy:
            status = isLive
                ? (snapshot.phase == .busy ? .busy : .connected)
                : (snapshot.leaseExpiresAt == nil ? .disconnected : .expired)
        }
        mayDisconnect = snapshot.phase != .disabled && snapshot.phase != .disconnected
    }

    func animates(reduceMotion: Bool) -> Bool {
        isBusy && !reduceMotion
    }

    var mayConnect: Bool {
        switch status {
        case .disabled, .disconnected, .expired, .failed: true
        default: false
        }
    }

    var prefersRetry: Bool {
        status == .expired || status == .failed
    }

    /// Raw errors are deliberately never displayed, even if a host supplies an unknown value.
    static func errorCopy(for rawCode: String?) -> BridgeCopy? {
        guard let rawCode else { return nil }
        switch HanlinExternalBridgeError(rawValue: rawCode) {
        case .unauthenticated: return .authenticationRequired
        case .denied: return .permissionRequired
        case .offline, .staleRoute, .expiredLease, .transportFailure: return .connectionUnavailable
        case .deadlineExceeded: return .requestTimedOut
        case .cancelled: return .requestCancelled
        case .unresolvedWrite: return .writeNeedsReview
        case .idempotencyConflict: return .requestConflict
        case .unsupportedVersion: return .updateRequired
        default: return .actionFailed
        }
    }

    /// The audit renders an allowlisted outcome, never a server message or tool argument.
    static func auditCopy(for outcome: String) -> BridgeCopy {
        switch outcome {
        case "success", "succeeded", "completed": .completed
        case "denied": .denied
        case "cancelled": .cancelled
        case "deadlineExceeded", "timedOut", "timeout": .timedOut
        case "unresolvedWrite", "uncertain": .needsReview
        case "failed", "error": .failed
        default: .recorded
        }
    }
}
