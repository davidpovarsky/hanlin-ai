import Foundation
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import TaskVisualizationKit

/// A value supplied by the existing host, never by model JSON. This adapter
/// owns no tasks, persistence, event queue or permission broker.
@MainActor
public struct HanlinTaskWorkspaceSource {
    public let identity: PresentationMessageIdentity
    public let snapshot: TaskWorkspaceSnapshot
    public let presentationState: Binding<TaskWorkspacePresentationState>?
    public let graphBottomOverlayExclusionFrame: CGRect?
    private let active: @MainActor () -> Bool
    private let action: @MainActor (TaskWorkspaceAction) async throws -> Void

    /// isActive must read the original session/host authority on every call,
    /// including sealing, cancellation, account replacement and disposal.
    /// onAction must revalidate against current canonical data and return only
    /// after its original commit acknowledgment. A queued event is not success.
    public init(
        identity: PresentationMessageIdentity,
        snapshot: TaskWorkspaceSnapshot,
        presentationState: Binding<TaskWorkspacePresentationState>? = nil,
        graphBottomOverlayExclusionFrame: CGRect? = nil,
        isActive: @escaping @MainActor () -> Bool,
        onAction: @escaping @MainActor (TaskWorkspaceAction) async throws -> Void
    ) {
        self.identity = identity
        self.snapshot = snapshot
        self.presentationState = presentationState
        self.graphBottomOverlayExclusionFrame = graphBottomOverlayExclusionFrame
        active = isActive
        action = onAction
    }

    var isActive: Bool { active() }

    func perform(_ value: TaskWorkspaceAction) async throws {
        try Task.checkCancellation()
        guard isActive else { throw HanlinTaskWorkspaceError.unavailable }
        try await action(value)
        // The original handler's successful durable outcome wins. A late
        // retirement/cancellation must not turn that committed result into failure.
    }
}

enum HanlinTaskWorkspaceError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        String(localized: "Content unavailable", table: "AgentPresentation",
               bundle: HanlinLocalization.bundle)
    }
}
