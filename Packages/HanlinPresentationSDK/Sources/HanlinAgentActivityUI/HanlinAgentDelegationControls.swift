import Foundation
import SwiftUI

/// Live host authority for the original activity subtree. Persisted snapshots
/// contain only receipts; they never carry a cancellation closure.
public struct HanlinAgentDelegationControls: Sendable {
    public let ownerRunID: UUID
    public let cancel: @MainActor @Sendable (UUID) async throws -> Void

    public init(ownerRunID: UUID,
                cancel: @escaping @MainActor @Sendable (UUID) async throws -> Void) {
        self.ownerRunID = ownerRunID
        self.cancel = cancel
    }
}

private struct HanlinAgentDelegationControlsKey: EnvironmentKey {
    static let defaultValue: HanlinAgentDelegationControls? = nil
}

public extension EnvironmentValues {
    var hanlinAgentDelegationControls: HanlinAgentDelegationControls? {
        get { self[HanlinAgentDelegationControlsKey.self] }
        set { self[HanlinAgentDelegationControlsKey.self] = newValue }
    }
}
