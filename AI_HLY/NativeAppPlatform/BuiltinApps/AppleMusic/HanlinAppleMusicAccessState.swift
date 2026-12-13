import Foundation
import HanlinScriptDeviceServices
#if canImport(MusicKit)
import MusicKit

/// A presentation snapshot of original MusicKit receipts, never an authorization
/// authority. Every native operation still goes through the current host session.
struct HanlinAppleMusicAccessState: Sendable {
    enum Authorization: Equatable, Sendable {
        case notDetermined, authorized, denied, restricted, unknown
    }

    enum Failure: Error, Equatable {
        case unexpectedOperation, unexpectedPayload, missingAuthorization
        case missingAcknowledgement, missingSubscription, accessNotGranted
    }

    private(set) var authorizationStatus: String?
    private(set) var subscription: HanlinAppleMusicSubscription?
    private(set) var authorizationRequestReceipt: HanlinMusicResult?
    private(set) var warnings: [String] = []

    var authorization: Authorization {
        switch authorizationStatus {
        case MusicAuthorization.Status.notDetermined.rawValue: .notDetermined
        case MusicAuthorization.Status.authorized.rawValue: .authorized
        case MusicAuthorization.Status.denied.rawValue: .denied
        case MusicAuthorization.Status.restricted.rawValue: .restricted
        default: .unknown
        }
    }

    var canReadSubscription: Bool { authorization == .authorized }
    var canRequestAuthorization: Bool { authorization == .notDetermined }
    var shouldReviewSettings: Bool { authorization == .denied || authorization == .restricted }

    mutating func apply(_ result: HanlinMusicResult, for operation: HanlinMusicOperation) throws {
        guard result.operation == operation,
              [.authorizationStatus, .requestAuthorization, .subscriptionStatus].contains(operation) else {
            throw Failure.unexpectedOperation
        }
        guard result.pages.isEmpty, result.item == nil, result.playback == nil else {
            throw Failure.unexpectedPayload
        }
        switch operation {
        case .authorizationStatus, .requestAuthorization:
            guard result.subscription == nil else { throw Failure.unexpectedPayload }
            guard let status = result.authorizationStatus,
                  !status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Failure.missingAuthorization
            }
            if operation == .requestAuthorization {
                guard result.acknowledged else { throw Failure.missingAcknowledgement }
            } else if result.acknowledged {
                throw Failure.unexpectedPayload
            }
            authorizationStatus = status
            // An authorization refresh invalidates previously read account data.
            subscription = nil
            if operation == .requestAuthorization { authorizationRequestReceipt = result }
        case .subscriptionStatus:
            guard canReadSubscription else { throw Failure.accessNotGranted }
            guard !result.acknowledged, result.authorizationStatus == nil else { throw Failure.unexpectedPayload }
            guard let subscription = result.subscription else { throw Failure.missingSubscription }
            self.subscription = subscription
        default: throw Failure.unexpectedOperation
        }
        warnings = result.warnings
    }

    /// A native acknowledgement remains a receipt even when presentation ends.
    /// It does not establish current authorization for a later operation.
    mutating func invalidateCurrentSnapshot() {
        authorizationStatus = nil
        subscription = nil
        warnings = []
    }

    mutating func clearSubscription() { subscription = nil }
}
#endif
