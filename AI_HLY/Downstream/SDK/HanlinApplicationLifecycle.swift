import Combine
import Foundation
import HanlinExpoRuntime
import HanlinHostContracts
import HanlinScriptExtensions
import HanlinScriptingApplicationRuntime
import os
import SwiftData
import SwiftUI

/// Static interval names only. Never include provider, account or conversation data.
enum HanlinOpeningMetrics {
    private static let signposter = OSSignposter(subsystem: "com.hanlin.ai", category: "AssistantOpening")

    struct Interval {
        let end: () -> Void
    }

    static func begin(_ name: StaticString) -> Interval {
        let state = signposter.beginInterval(name, id: signposter.makeSignpostID())
        return Interval { signposter.endInterval(name, state) }
    }
}

@MainActor
final class HanlinApplicationLifecycleState {
    var preparationTask: Task<Void, Never>?
    var systemIntegrationTask: Task<Void, Never>?
    var saveObserver: AnyCancellable?
    var agentTriggers: HanlinApplicationAgentTriggers?
    var lastAgentScenePhase: ScenePhase?
}

extension HanlinApplicationLifecycleState {
    func observeDuringPreparation(center: NotificationCenter = .default,
                                  onSave: @escaping @MainActor @Sendable () -> Void,
                                  prepare: @MainActor () async -> Void) async {
        saveObserver = Self.observeModelSaves(center: center, onSave)
        await prepare()
    }

    /// SwiftData posts `ModelContext.didSave` on the saving context's own thread, and hosts
    /// save from background actors. Hop to the main queue before running main-actor work;
    /// a closure formed inside a main-actor task would otherwise trap on its isolation check.
    nonisolated static func observeModelSaves(
        center: NotificationCenter = .default,
        _ onSave: @escaping @MainActor @Sendable () -> Void
    ) -> AnyCancellable {
        center.publisher(for: ModelContext.didSave)
            .receive(on: DispatchQueue.main)
            .sink { _ in MainActor.assumeIsolated { onSave() } }
    }
}

extension HanlinApplicationContext {
    /// Starts the existing runtimes once and prepares this context's original stores.
    /// Both an embedded view and the full Scene use this same bootstrap.
    public func prepareApplication() async {
        let interval = HanlinOpeningMetrics.begin("PrepareApplication")
        defer { interval.end() }
        if let task = applicationLifecycle.preparationTask {
            await task.value
            return
        }
        let task = Task { @MainActor [self] in
            if HanlinNativeA2UIAcceptanceProvider.isEnabled {
                dataManager.preloadDataIfNeeded()
                return
            }
            HanlinExpoSession.ensureAppDefinesLoaded()
            // The mounted workspace reads this store immediately. Prepare its
            // original data before waiting for independent system integrations.
            dataManager.preloadDataIfNeeded()
            HanlinNativeScriptProductionBootstrap.prepareEmbeddedProviders()
            HanlinScriptingPlatform.shared.configure(applicationServices:
                HanlinCommittedScriptingServices(modelContext: modelContainer.mainContext))
            // Optional system setup must not gate the local stores or runtimes.
            applicationLifecycle.systemIntegrationTask = Task { @MainActor in
                await ChavrusaSystemIntegrationBootstrap.configure()
            }
            await applicationLifecycle.observeDuringPreparation(onSave: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.agentTriggers.savedOriginalData()
                    await HanlinScriptingPlatform.shared.publishCompactAgentConfig()
                }
            }) {
                await HanlinScriptingPlatform.shared.publishCompactAgentConfig()
                await RuntimeLifecycleBridge.prepareApplication()
                do { try agentTriggers.prepare() }
                catch { print("Agent trigger recovery unavailable: " + AgentDiagnosticsRedactor.sanitize(error.localizedDescription)) }
            }
        }
        applicationLifecycle.preparationTask = task
        await task.value
    }

    /// For hosts managing their own lifecycle. Embedded SDK views call this automatically.
    public func handleScenePhase(_ phase: ScenePhase) async {
        let interval = HanlinOpeningMetrics.begin("HandleScenePhase")
        defer { interval.end() }
        guard !HanlinNativeA2UIAcceptanceProvider.isEnabled else { return }
        await prepareApplication()
        await RuntimeLifecycleBridge.handleScenePhase(phase)
        await agentTriggers.setForeground(phase == .active)
        if applicationLifecycle.lastAgentScenePhase != phase {
            applicationLifecycle.lastAgentScenePhase = phase
            let name = phase == .active ? "active" : phase == .background ? "background" : "inactive"
            _ = try? await receiveAgentTriggerEvent(.init(id: "lifecycle:" + UUID().uuidString,
                kind: .appLifecycle, sourceID: configuration.appIdentifier,
                payload: .object(["phase": .string(name)])))
        }
        if phase == .active {
            await HanlinScriptingPlatform.shared.resumePendingInvocations(recoverDeliveredNotifications: true)
            await HanlinScriptingPlatform.shared.publishCompactAgentConfig()
        }
    }
}

#if HANLIN_NATIVESCRIPT_POC
/// Keeps the existing dedicated NativeScript acceptance entry point available.
public struct HanlinNativeScriptAcceptanceView: View {
    public init() {}
    public var body: some View { HanlinNativeScriptPOCView() }
}
#endif

/// Keep assistant requests on the host context. Each synchronous publication reads a
/// new committed snapshot after the runtime has checked its service generation.
@MainActor
final class HanlinCommittedScriptingServices: HanlinScriptingApplicationServices {
    private let assistant: HanlinScriptingPlatformAIIntegration
    private let container: ModelContainer
    private let store: HanlinCompactAgentConfigStore?
    enum PublicationError: Error { case failed }

    init(modelContext: ModelContext, compactConfigStore: HanlinCompactAgentConfigStore? = nil) {
        assistant = HanlinScriptingPlatformAIIntegration(modelContext: modelContext)
        container = modelContext.container
        store = compactConfigStore
    }

    var assistantServiceFactory: HanlinMiniAppAssistantServiceFactory? {
        assistant.assistantServiceFactory
    }

    func loadAssistant(_ request: HanlinScriptingAssistantRequest) async throws
        -> AsyncThrowingStream<HanlinScriptingAssistantChunk, Error> {
        try await assistant.loadAssistant(request)
    }

    func publishCompactAgentConfig() throws {
        let interval = HanlinOpeningMetrics.begin("CompactPublication")
        defer { interval.end() }
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        do {
            try HanlinScriptingPlatformAIIntegration(modelContext: reader, compactConfigStore: store)
                .publishCompactAgentConfig()
        } catch {
            // The runtime logs the service error publicly. Never forward store or model details.
            throw PublicationError.failed
        }
    }
}
