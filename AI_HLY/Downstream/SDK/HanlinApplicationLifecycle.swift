import Foundation

struct HanlinSaveChange: Sendable {
    let storeID: String?
    let entity: String

    // An empty or undecodable notification cannot rule out a deletion.
    static func isRelevant(_ changes: [Self], storeIDs: Set<String>) -> Bool {
        guard !changes.isEmpty, !storeIDs.isEmpty else { return true }
        return changes.contains { change in
            guard let storeID = change.storeID, !storeID.isEmpty, !change.entity.isEmpty else { return true }
            guard storeIDs.contains(storeID) else { return false }
            // AllModels also stores order, visibility, prompt policy, agent profiles and queues.
            switch change.entity {
            case "APIKeys", "AllModels", "PromptRepo": return true
            default: return false
            }
        }
    }
}

#if canImport(SwiftData)
import Combine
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
                                  container: ModelContainer? = nil,
                                  onSave: @escaping @MainActor @Sendable () -> Void,
                                  prepare: @MainActor () async -> Void) async {
        saveObserver = Self.observeModelSaves(center: center, container: container, onSave)
        await prepare()
    }

    /// SwiftData posts `ModelContext.didSave` on the saving context's own thread, and hosts
    /// save from background actors. Hop to the main queue before running main-actor work;
    /// a closure formed inside a main-actor task would otherwise trap on its isolation check.
    nonisolated static func observeModelSaves(
        center: NotificationCenter = .default,
        container: ModelContainer? = nil,
        _ onSave: @escaping @MainActor @Sendable () -> Void
    ) -> AnyCancellable {
        center.publisher(for: ModelContext.didSave)
            .filter { notification in
                guard let container else { return true }
                return isRelevantSave(notification, in: container)
            }
            .map { _ in () }
            .receive(on: DispatchQueue.main)
            .sink { _ in MainActor.assumeIsolated { onSave() } }
    }

    // Inspect persistent IDs on the posting thread. Never move a writer context
    // across queues or resolve a row that may have just been deleted.
    nonisolated static func isRelevantSave(_ notification: Notification, in container: ModelContainer) -> Bool {
        guard let info = notification.userInfo else { return true }
        typealias Key = ModelContext.NotificationKey
        let invalidation = Key.invalidatedAllIdentifiers
        for field in [AnyHashable(invalidation), AnyHashable(invalidation.rawValue)] {
            guard let value = info[field] else { continue }
            if let flag = value as? Bool {
                if flag { return true }
            } else if (value as? [PersistentIdentifier])?.isEmpty != true,
                      (value as? Set<PersistentIdentifier>)?.isEmpty != true {
                return true
            }
        }

        // SwiftData may omit empty groups. Accept both enum and raw keys,
        // and never discard an unreadable group alongside a known one.
        var changes: [HanlinSaveChange] = []
        for key in [Key.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers] {
            for field in [AnyHashable(key), AnyHashable(key.rawValue)] {
                guard let value = info[field] else { continue }
                guard let ids = value as? [PersistentIdentifier]
                    ?? (value as? Set<PersistentIdentifier>).map(Array.init) else { return true }
                for id in ids {
                    changes.append(.init(storeID: id.storeIdentifier, entity: id.entityName))
                }
            }
        }

        var storeIDs = Set<String>()
        if #available(iOS 27, macOS 27, *) {
            for configuration in container.configurations {
                guard let id = container.storeIdentifier(forConfigurationNamed: configuration.name),
                      !id.isEmpty else { return true }
                storeIDs.insert(id)
            }
        }
        return HanlinSaveChange.isRelevant(changes, storeIDs: storeIDs)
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
            // The runtime task outlives a store erase or an unsuccessful seed.
            if !HanlinNativeA2UIAcceptanceProvider.isEnabled {
                dataManager.preloadDataIfNeeded()
            }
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
            await applicationLifecycle.observeDuringPreparation(container: modelContainer, onSave: { [weak self] in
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
#endif
