import Foundation
import HanlinPlatformContracts
import SwiftUI

/// Hosts supply their semantic colors. No application's palette is embedded here.
public struct HanlinBridgeAppearance {
    public var tint: Color
    public var secondaryTint: Color
    /// Background, row, text and separator colours. Empty keeps the system's look.
    public var colors: HanlinHostColors

    public init(tint: Color? = nil, secondaryTint: Color? = nil, colors: HanlinHostColors = .original) {
        self.tint = tint ?? colors.accent ?? .accentColor
        self.secondaryTint = secondaryTint ?? self.tint.opacity(0.35)
        self.colors = colors
    }

    /// Fills what the caller left out from the host colours already in the environment.
    func inheriting(_ inherited: HanlinHostColors) -> Self {
        var copy = self
        copy.colors = colors.fillingMissing(with: inherited)
        // A tint the caller chose stays; only the default follows the inherited accent.
        if tint == .accentColor, let accent = copy.colors.accent {
            copy.tint = accent
            if secondaryTint == Color.accentColor.opacity(0.35) { copy.secondaryTint = accent.opacity(0.35) }
        }
        return copy
    }
}

/// Display names from the original host's current scope, never authorization identifiers.
public struct HanlinBridgeScopeDisplay: Equatable, Sendable {
    public var account: String?
    public var workspace: String?
    public var document: String?

    public init(account: String? = nil, workspace: String? = nil, document: String? = nil) {
        self.account = account
        self.workspace = workspace
        self.document = document
    }

    var hasContent: Bool {
        [account, workspace, document].contains { $0?.isEmpty == false }
    }
}

/// These callbacks request work from the original host authority.
/// Completion does not grant permission; only a new host snapshot changes the displayed state.
@MainActor
public struct HanlinBridgeSettingsActions {
    public var connect: (() async throws -> Void)?
    public var disconnect: (() async throws -> Void)?
    public var retry: (() async throws -> Void)?
    public var revoke: (() async throws -> Void)?
    public var requestSelectionAccess: ((Bool) async throws -> Void)?
    public var requestWriteAccess: ((Bool) async throws -> Void)?

    public init(
        connect: (() async throws -> Void)? = nil,
        disconnect: (() async throws -> Void)? = nil,
        retry: (() async throws -> Void)? = nil,
        revoke: (() async throws -> Void)? = nil,
        requestSelectionAccess: ((Bool) async throws -> Void)? = nil,
        requestWriteAccess: ((Bool) async throws -> Void)? = nil
    ) {
        self.connect = connect
        self.disconnect = disconnect
        self.retry = retry
        self.revoke = revoke
        self.requestSelectionAccess = requestSelectionAccess
        self.requestWriteAccess = requestWriteAccess
    }

    func supports(_ request: BridgeSettingsRequest) -> Bool {
        switch request {
        case .connect: connect != nil
        case .disconnect: disconnect != nil
        case .retry: retry != nil
        case .revoke: revoke != nil
        case .selection: requestSelectionAccess != nil
        case .writes: requestWriteAccess != nil
        }
    }

    func perform(_ request: BridgeSettingsRequest) async throws {
        try Task.checkCancellation()
        switch request {
        case .connect:
            guard let connect else { throw BridgeUIActionError.unavailable }
            try await connect()
        case .disconnect:
            guard let disconnect else { throw BridgeUIActionError.unavailable }
            try await disconnect()
        case .retry:
            guard let retry else { throw BridgeUIActionError.unavailable }
            try await retry()
        case .revoke:
            guard let revoke else { throw BridgeUIActionError.unavailable }
            try await revoke()
        case let .selection(value):
            guard let requestSelectionAccess else { throw BridgeUIActionError.unavailable }
            try await requestSelectionAccess(value)
        case let .writes(value):
            guard let requestWriteAccess else { throw BridgeUIActionError.unavailable }
            try await requestWriteAccess(value)
        }
    }
}

enum BridgeSettingsRequest: Equatable, Sendable {
    case connect, disconnect, retry, revoke
    case selection(Bool), writes(Bool)

    var interruptsPending: Bool {
        switch self {
        case .disconnect, .revoke, .selection(false), .writes(false): true
        default: false
        }
    }

    func canBegin(while pending: Self?) -> Bool {
        self != pending && (pending == nil || interruptsPending)
    }

    var requiresLiveConnection: Bool {
        switch self {
        case let .selection(enabled), let .writes(enabled): enabled
        default: false
        }
    }
}

enum BridgeUIActionError: Error {
    case unavailable
}
