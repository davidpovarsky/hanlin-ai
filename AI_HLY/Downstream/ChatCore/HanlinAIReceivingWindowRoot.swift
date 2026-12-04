import Foundation
import SwiftUI

private struct HanlinAIReceivingWindowIDKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

private struct HanlinAIExecutionSceneIDKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

extension EnvironmentValues {
    /// Identity of this WindowGroup content instance, not a ChatView Session/scene identity.
    var hanlinAIReceivingWindowID: UUID? {
        get { self[HanlinAIReceivingWindowIDKey.self] }
        set { self[HanlinAIReceivingWindowIDKey.self] = newValue }
    }

    /// Stable execution scope for this window. The ID alone grants no session authority.
    var hanlinAIExecutionSceneID: UUID? {
        get { self[HanlinAIExecutionSceneIDKey.self] }
        set { self[HanlinAIExecutionSceneIDKey.self] = newValue }
    }
}

public extension View {
    /// Supplies an execution scope owned by an embedding host's real scene.
    ///
    /// Apply above HanlinConversationView and route content. Retain one UUID for
    /// the scene's lifetime, with a distinct UUID for each window. Changing the
    /// ID requires the original session owner to retire and rebind its scope.
    /// This supplies identity only; it does not grant session authority.
    func hanlinAIExecutionScene(_ sceneID: UUID) -> some View {
        environment(\.hanlinAIExecutionSceneID, sceneID)
    }
}

/// State belongs inside the scene's view hierarchy so every actual window gets its own token.
/// The initial UUID has no IO/authority; SwiftUI retains the State for that content's lifetime.
@MainActor
struct HanlinAIReceivingWindowRoot<Content: View>: View {
    @State private var receivingWindowID = UUID()
    @State private var freshExecutionSceneID = UUID()
    @SceneStorage("hanlin.ai.execution-scene-id.v1") private var storedExecutionSceneID = ""

    private let content: @MainActor (UUID) -> Content
    private let onWindowDisappears: @MainActor (UUID) -> Void

    init(onDisappear: @escaping @MainActor (UUID) -> Void = { _ in },
         @ViewBuilder content: @escaping @MainActor (UUID) -> Content) {
        self.onWindowDisappears = onDisappear; self.content = content
    }

    private var executionSceneID: UUID {
        UUID(uuidString: storedExecutionSceneID) ?? freshExecutionSceneID
    }

    var body: some View {
        content(receivingWindowID)
            .environment(\.hanlinAIReceivingWindowID, receivingWindowID)
            .environment(\.hanlinAIExecutionSceneID, executionSceneID)
            .onAppear {
                // A valid restored value keeps its scope; absent or invalid storage uses
                // the same window-owned fallback that was already supplied to content.
                if UUID(uuidString: storedExecutionSceneID) == nil {
                    storedExecutionSceneID = freshExecutionSceneID.uuidString
                }
            }
            .onDisappear { onWindowDisappears(receivingWindowID) }
    }
}
