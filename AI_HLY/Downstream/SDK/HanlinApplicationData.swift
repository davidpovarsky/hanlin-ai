import Foundation
import SwiftData
import SwiftUI

// MARK: - 安全数组访问扩展
extension Collection {
    /// 安全下标访问，越界时返回 nil 而非崩溃
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

extension MutableCollection {
    /// 安全下标访问（可变集合），越界时返回 nil
    subscript(safe index: Index) -> Element? {
        get {
            return indices.contains(index) ? self[index] : nil
        }
        set {
            if indices.contains(index), let newValue = newValue {
                self[index] = newValue
            }
        }
    }
}

class AppDataManager: ObservableObject {
    let modelContainer: ModelContainer
    private var didAttemptRuntimeAcceptanceBootstrap = false
    private var preloadedNativeID: PersistentIdentifier?
    
    /// Canonical model identities stay in the AI_Hanlin module so existing stores migrate unchanged.
    static var modelTypes: [any PersistentModel.Type] {
        [ChatMessages.self, ChatSavedExcerpt.self, APIKeys.self, SearchKeys.self,
         AllModels.self, ChatRecords.self, UserInfo.self, PromptRepo.self,
         KnowledgeRecords.self, KnowledgeChunk.self, MemoryArchive.self,
         TranslationDic.self, ToolKeys.self]
    }

    static var schema: Schema { Schema(modelTypes) }

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    convenience init() {
        do { self.init(modelContainer: try Self.makeDefaultModelContainer()) }
        catch { fatalError("无法初始化 ModelContainer: \(error)") }
    }

    /// Retains Hanlin's original CloudKit and isolated native-test storage policy.
    static func makeDefaultModelContainer() throws -> ModelContainer {
    let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || NSClassFromString("XCTestCase") != nil
        || ProcessInfo.processInfo.environment["HANLIN_EXPO_E2E"] != nil
        || ProcessInfo.processInfo.environment["HANLIN_NATIVESCRIPT_E2E"] != nil
        || ProcessInfo.processInfo.environment["HANLIN_SCRIPTUI_E2E"] != nil
    let nativeAcceptance = HanlinNativeA2UIAcceptanceProvider.isEnabled
    let config: ModelConfiguration
    let nativeFixtureID = HanlinNativeA2UIAcceptanceProvider.persistentStoreID
    if let fixtureID = nativeFixtureID ?? AgentRuntimeUIAcceptanceProvider.phase2StoreID {
        let fixtureDirectory = nativeFixtureID == nil ? "Phase2Acceptance/" : "NativeA2UIAcceptance/"
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: fixtureDirectory + fixtureID.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        config = ModelConfiguration(url: root.appending(path: "Chat.store"), cloudKitDatabase: .none)
    } else {
        config = ModelConfiguration(isStoredInMemoryOnly: nativeAcceptance, cloudKitDatabase: (isTesting || nativeAcceptance) ? .none : .automatic)
    }
        return try ModelContainer(for: schema, configurations: [config])
    }

    // An erase can leave the same container alive. Check the committed catalog
    // marker and a provider without materializing either table or saving drafts.
    @MainActor private func hasPreloadedCatalogs() -> Bool {
        guard let preloadedNativeID else { return false }
        let reader = ModelContext(modelContainer)
        reader.autosaveEnabled = false
        let nativeID = HanlinAppleModelCatalogAdapter.catalogID
        var models = FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == nativeID })
        models.fetchLimit = 1
        var keys = FetchDescriptor<APIKeys>()
        keys.fetchLimit = 1
        do {
            guard try reader.fetchIdentifiers(models).first == preloadedNativeID else { return false }
            return try !reader.fetchIdentifiers(keys).isEmpty
        } catch {
            return false
        }
    }

    @MainActor func preloadDataIfNeeded() {
        if AgentRuntimeUIAcceptanceProvider.isEnabled {
            guard !didAttemptRuntimeAcceptanceBootstrap else { return }
            // Claim this context's fixture bootstrap before any reentrant work.
            // Later SDK/lifecycle callers must not reset rows already in use.
            didAttemptRuntimeAcceptanceBootstrap = true
        }
        guard !hasPreloadedCatalogs() else { return }
        preloadedNativeID = nil
        let interval = HanlinOpeningMetrics.begin("PreloadData")
        defer { interval.end() }
        let context = modelContainer.mainContext
        if HanlinNativeA2UIAcceptanceProvider.isEnabled {
            do { try HanlinNativeA2UIAcceptanceProvider.configureIfRequested(context: context) }
            catch { fatalError("Native A2UI isolated fixture bootstrap failed") }
            return
        }
        if AgentRuntimeUIAcceptanceProvider.phase2StoreID != nil {
            AgentRuntimeUIAcceptanceProvider.configureIfRequested(context: context)
            return
        }
        // Run every stage in order even after a failure. Only a complete pass
        // can be shared by conversation creation and application preparation.
        let nativeID = preloadModelDataIfNeeded(context: context)
        let results = [
            preloadAPIKeysIfNeeded(context: context),
            preloadSearchKeysIfNeeded(context: context),
            preloadToolKeysIfNeeded(context: context),
            preloadUserInfoIfNeeded(context: context),
            preloadPromptIfNeeded(context: context),
            clearOrphanData(context: context)
        ]
        AgentRuntimeUIAcceptanceProvider.configureIfRequested(context: context)
        if !results.contains(false) { preloadedNativeID = nativeID }
    }
}

