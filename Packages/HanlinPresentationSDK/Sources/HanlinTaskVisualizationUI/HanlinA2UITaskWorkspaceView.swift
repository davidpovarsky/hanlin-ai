import A2UICore
import HanlinLocalization
import HanlinPresentationKit
import Observation
import OrderedJSON
import SwiftUI
import TaskVisualizationKit

/// Reads the original resolved Node and writes only its original mode binding.
/// Task snapshots and commands remain typed values owned by the host.
@MainActor
struct HanlinA2UITaskWorkspaceContent {
    let nodeIdentity: ObjectIdentifier
    let workspaceID: String
    let presentationPath: String
    let presentation: TaskWorkspacePresentation

    init?(node: Node) {
        guard node.state == .resolved, node.type == "TaskWorkspace",
              let workspaceID = ResolvedDictionary(node.properties).string(for: "workspaceID"),
              !workspaceID.isEmpty, workspaceID.count <= 128,
              workspaceID == workspaceID.trimmingCharacters(in: .whitespacesAndNewlines),
              let binding = node.dataBinding(for: "presentation") as DataBinding<JSONValue>?,
              case let .path(path) = binding.identity,
              case let .string(value)? = binding.value,
              let presentation = TaskWorkspacePresentation(rawValue: value) else { return nil }
        nodeIdentity = node.identity
        self.workspaceID = workspaceID
        presentationPath = path
        self.presentation = presentation
    }

    func presentationBinding(
        node: Node,
        source: HanlinTaskWorkspaceSource,
        resolveWorkspace: @escaping HanlinTaskWorkspaceCatalog.WorkspaceResolver,
        canInteract: @escaping @MainActor () -> Bool
    ) -> Binding<TaskWorkspacePresentation> {
        Binding(
            get: {
                guard node.identity == nodeIdentity,
                      let current = Self(node: node),
                      current.workspaceID == workspaceID,
                      current.presentationPath == presentationPath else { return presentation }
                return current.presentation
            },
            set: { value in
                guard canInteract(),
                      currentSource(in: node, source: source, resolveWorkspace: resolveWorkspace) != nil,
                      let binding = node.dataBinding(for: "presentation") as DataBinding<JSONValue>?
                else { return }
                guard binding.value != .string(value.rawValue) else { return }
                binding.set(.string(value.rawValue))
            })
    }

    func presentationStateBinding(
        node: Node,
        source: HanlinTaskWorkspaceSource,
        resolveWorkspace: @escaping HanlinTaskWorkspaceCatalog.WorkspaceResolver,
        canInteract: @escaping @MainActor () -> Bool
    ) -> Binding<TaskWorkspacePresentationState>? {
        guard let original = source.presentationState else { return nil }
        let displayedState = original.wrappedValue
        return Binding(
            get: {
                guard canInteract(),
                      let current = currentSource(in: node, source: source, resolveWorkspace: resolveWorkspace),
                      let binding = current.presentationState else { return displayedState }
                return binding.wrappedValue
            },
            set: { value in
                guard canInteract(),
                      let current = currentSource(in: node, source: source, resolveWorkspace: resolveWorkspace),
                      let binding = current.presentationState else { return }
                binding.wrappedValue = value
            })
    }

    func perform(
        _ action: TaskWorkspaceAction,
        node: Node,
        source: HanlinTaskWorkspaceSource,
        resolveWorkspace: HanlinTaskWorkspaceCatalog.WorkspaceResolver,
        canInteract: @MainActor () -> Bool
    ) async throws {
        try Task.checkCancellation()
        guard canInteract(),
              let current = currentSource(in: node, source: source, resolveWorkspace: resolveWorkspace),
              current.snapshot == source.snapshot else { throw HanlinTaskWorkspaceError.unavailable }
        // No original A2UI void action trigger is used as an async acknowledgment.
        try await current.perform(action)
    }

    private func currentSource(
        in node: Node,
        source: HanlinTaskWorkspaceSource,
        resolveWorkspace: HanlinTaskWorkspaceCatalog.WorkspaceResolver
    ) -> HanlinTaskWorkspaceSource? {
        guard node.identity == nodeIdentity,
              let current = Self(node: node),
              current.workspaceID == workspaceID,
              current.presentationPath == presentationPath,
              source.isActive,
              let resolved = resolveWorkspace(workspaceID), resolved.isActive,
              resolved.identity == source.identity else { return nil }
        return resolved
    }
}

/// A lease is local to one mounted/enabled interval. Retaining a callback cannot
/// revive it when SwiftUI later reuses this same view and mount object.
@MainActor @Observable
final class HanlinTaskWorkspaceMount {
    @MainActor final class Lease { }

    private(set) var lease: Lease?
    private var isMounted = false
    private var isEnabled = false

    func appear(enabled: Bool) {
        isMounted = true
        isEnabled = enabled
        lease = enabled ? Lease() : nil
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        lease = isMounted && enabled ? Lease() : nil
    }

    func disappear() {
        isMounted = false
        lease = nil
    }

    func canInteract(_ captured: Lease?) -> Bool {
        guard isMounted, isEnabled, let captured else { return false }
        return lease === captured
    }
}

@MainActor
struct HanlinA2UITaskWorkspaceView: View {
    let node: Node
    let resolveWorkspace: HanlinTaskWorkspaceCatalog.WorkspaceResolver
    @Environment(\.isEnabled) private var isEnabled
    @State private var mount = HanlinTaskWorkspaceMount()

    private struct WorkspaceIdentity: Hashable {
        let owner: PresentationMessageIdentity
        let workspaceID: String
    }

    var body: some View {
        let lease = mount.lease
        Group {
            if let content = HanlinA2UITaskWorkspaceContent(node: node),
               let source = resolveWorkspace(content.workspaceID) {
                TaskWorkspaceView(
                    snapshot: source.snapshot,
                    presentation: content.presentationBinding(
                        node: node, source: source, resolveWorkspace: resolveWorkspace,
                        canInteract: { mount.canInteract(lease) }),
                    presentationState: content.presentationStateBinding(
                        node: node, source: source, resolveWorkspace: resolveWorkspace,
                        canInteract: { mount.canInteract(lease) }),
                    graphBottomOverlayExclusionFrame: source.graphBottomOverlayExclusionFrame
                ) { action in
                    try await content.perform(
                        action, node: node, source: source, resolveWorkspace: resolveWorkspace,
                        canInteract: { mount.canInteract(lease) })
                }
                .id(WorkspaceIdentity(owner: source.identity, workspaceID: content.workspaceID))
                .disabled(!source.isActive)
            } else {
                Text("Preview unavailable", tableName: "AgentPresentation",
                     bundle: HanlinLocalization.bundle)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-a2ui-task-workspace-unavailable")
            }
        }
        .onAppear { mount.appear(enabled: isEnabled) }
        .onChange(of: isEnabled) { _, enabled in mount.setEnabled(enabled) }
        .onDisappear { mount.disappear() }
    }
}
