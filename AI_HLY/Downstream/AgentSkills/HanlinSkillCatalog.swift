import Foundation
import Observation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinSkillFormat

@MainActor
@Observable
public final class HanlinSkillCatalog {
    public static let shared = HanlinSkillCatalog(loadProductionSkills: true)

    public enum SkillPrecedenceTier: Int, Comparable, Sendable {
        case system = 0
        case compiledMiniApp = 1
        case installedPackage = 2
        case userCustom = 3
        case userOverride = 4

        public static func < (lhs: SkillPrecedenceTier, rhs: SkillPrecedenceTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public struct SkillDomainConfiguration: Sendable, Equatable {
        public var memoryEnabled: Bool
        public var mapEnabled: Bool
        public var calendarEnabled: Bool
        public var searchEnabled: Bool
        public var knowledgeEnabled: Bool
        public var codeEnabled: Bool
        public var healthEnabled: Bool
        public var weatherEnabled: Bool
        public var canvasEnabled: Bool

        public init(
            memoryEnabled: Bool = true,
            mapEnabled: Bool = true,
            calendarEnabled: Bool = true,
            searchEnabled: Bool = true,
            knowledgeEnabled: Bool = true,
            codeEnabled: Bool = true,
            healthEnabled: Bool = true,
            weatherEnabled: Bool = true,
            canvasEnabled: Bool = true
        ) {
            self.memoryEnabled = memoryEnabled
            self.mapEnabled = mapEnabled
            self.calendarEnabled = calendarEnabled
            self.searchEnabled = searchEnabled
            self.knowledgeEnabled = knowledgeEnabled
            self.codeEnabled = codeEnabled
            self.healthEnabled = healthEnabled
            self.weatherEnabled = weatherEnabled
            self.canvasEnabled = canvasEnabled
        }
    }

    public struct SkillSourceIdentity: Hashable, Sendable {
        public enum Kind: String, Sendable {
            case system
            case compiledMiniApp
            case installedPackage
            case userCustom
            case userOverride
        }
        public let kind: Kind
        public let identifier: String

        public init(kind: Kind, identifier: String) {
            self.kind = kind
            self.identifier = identifier
        }
    }

    private struct SkillEntry {
        let registrationID = UUID()
        let descriptor: HanlinSkillDescriptor
        let tier: SkillPrecedenceTier
        let isExplicitOverride: Bool
        let sourceIdentity: SkillSourceIdentity?
        let markdownDocument: SkillMarkdownDocument?
        let sourceDirectoryURL: URL?
        let loader: (@MainActor @Sendable () async -> String)?
        let instructionInspector: (@MainActor @Sendable () async -> String?)?
        let resourceResolver: (@MainActor @Sendable (String) -> URL?)?
    }

    private var skillEntries: [HanlinSkillID: SkillEntry] = [:]
    // A metadata projection of the same registered sources. Execution continues
    // to use skillEntries after source, store and domain filtering.
    private var installedSkillEntries: [HanlinSkillID: SkillEntry] = [:]
    var invocationPolicyCache = SkillInvocationPolicyCache()
    var invocationPolicyError: String?
    public private(set) var currentDomainConfiguration: SkillDomainConfiguration = SkillDomainConfiguration()

    private var installedSkillProvider: @MainActor () -> [HanlinInstalledSkillSource] = HanlinProductionSkillSources.current

    public func useInstalledSkillProvider(_ provider: @escaping @MainActor () -> [HanlinInstalledSkillSource]) {
        installedSkillProvider = provider
        refreshFromStore()
    }

    public init(loadProductionSkills: Bool = false) {
        if loadProductionSkills {
            synchronizeProductionSkills(configuration: currentDomainConfiguration)
        }
    }

    /// Registers a skill with tier and optional custom instruction loader and resource resolver.
    public func register(
        skill: HanlinSkillDescriptor,
        tier: SkillPrecedenceTier = .userCustom,
        isExplicitOverride: Bool = false,
        sourceIdentity: SkillSourceIdentity? = nil,
        markdownDocument: SkillMarkdownDocument? = nil,
        sourceDirectoryURL: URL? = nil,
        instructionLoader: (@MainActor @Sendable () async -> String)? = nil,
        resourceResolver: (@MainActor @Sendable (String) -> URL?)? = nil
    ) {
        register(skill: skill, sourceEnabled: true, tier: tier,
                 isExplicitOverride: isExplicitOverride, sourceIdentity: sourceIdentity,
                 markdownDocument: markdownDocument, sourceDirectoryURL: sourceDirectoryURL,
                 instructionLoader: instructionLoader, resourceResolver: resourceResolver)
    }

    private func register(
        skill: HanlinSkillDescriptor,
        sourceEnabled: Bool,
        tier: SkillPrecedenceTier,
        isExplicitOverride: Bool = false,
        sourceIdentity: SkillSourceIdentity? = nil,
        markdownDocument: SkillMarkdownDocument? = nil,
        sourceDirectoryURL: URL? = nil,
        instructionLoader: (@MainActor @Sendable () async -> String)? = nil,
        resourceResolver: (@MainActor @Sendable (String) -> URL?)? = nil,
        instructionInspector: (@MainActor @Sendable () async -> String?)? = nil
    ) {
        let entry = SkillEntry(
            descriptor: skill,
            tier: tier,
            isExplicitOverride: isExplicitOverride,
            sourceIdentity: sourceIdentity,
            markdownDocument: markdownDocument,
            sourceDirectoryURL: sourceDirectoryURL,
            loader: instructionLoader,
            instructionInspector: instructionInspector,
            resourceResolver: resourceResolver
        )
        if canRegister(entry, replacing: installedSkillEntries[skill.id]) {
            installedSkillEntries[skill.id] = entry
        }
        if sourceEnabled, canRegister(entry, replacing: skillEntries[skill.id]) {
            skillEntries[skill.id] = entry
        }
    }

    /// Both projections use the original precedence and same-source rules.
    private func canRegister(_ entry: SkillEntry, replacing existing: SkillEntry?) -> Bool {
        guard let existing else { return true }
        if entry.tier == .userCustom && existing.tier < .userCustom && !entry.isExplicitOverride {
            return false
        }
        if entry.tier < existing.tier { return false }
        if entry.tier == existing.tier && !entry.isExplicitOverride,
           let existingSource = existing.sourceIdentity,
           let newSource = entry.sourceIdentity, existingSource != newSource {
            return false
        }
        return true
    }

    /// Registers a skill descriptor (convenience alias).
    public func register(
        descriptor: HanlinSkillDescriptor,
        tier: SkillPrecedenceTier = .userCustom,
        isExplicitOverride: Bool = false,
        sourceIdentity: SkillSourceIdentity? = nil,
        markdownDocument: SkillMarkdownDocument? = nil,
        sourceDirectoryURL: URL? = nil,
        instructionLoader: (@MainActor @Sendable () async -> String)? = nil,
        resourceResolver: (@MainActor @Sendable (String) -> URL?)? = nil
    ) {
        register(
            skill: descriptor,
            tier: tier,
            isExplicitOverride: isExplicitOverride,
            sourceIdentity: sourceIdentity,
            markdownDocument: markdownDocument,
            sourceDirectoryURL: sourceDirectoryURL,
            instructionLoader: instructionLoader,
            resourceResolver: resourceResolver
        )
    }

    /// Registers all skills declared in an app descriptor.
    public func register(app: HanlinAppDescriptor, tier: SkillPrecedenceTier = .compiledMiniApp) {
        let sourceID = SkillSourceIdentity(kind: .compiledMiniApp, identifier: app.id.rawValue)
        for skill in app.skills {
            register(skill: skill, tier: tier, sourceIdentity: sourceID)
        }
    }

    /// Synchronizes skills with a given domain configuration.
    public func synchronizeProductionSkills(configuration: SkillDomainConfiguration) {
        synchronizeProductionSkills(configuration: configuration,
            installedSources: installedSkillProvider, skillStore: nil)
    }

    #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
    func synchronizeProductionSkills(configuration: SkillDomainConfiguration,
                                     scriptingPlatform: HanlinScriptingPlatform? = nil,
                                     skillStore: SkillStore? = nil) {
        synchronizeProductionSkills(configuration: configuration, installedSources: {
            if let scriptingPlatform {
                return HanlinProductionSkillSources.current(scriptingPlatform: scriptingPlatform)
            }
            return self.installedSkillProvider()
        }, skillStore: skillStore)
    }
    #endif

    private func synchronizeProductionSkills(configuration: SkillDomainConfiguration,
                                              installedSources: @MainActor () -> [HanlinInstalledSkillSource],
                                              skillStore: SkillStore?) {
        self.currentDomainConfiguration = configuration
        skillEntries.removeAll()
        installedSkillEntries.removeAll()

        // Include disabled legacy domains in metadata discovery. Enabled domains
        // below replace these descriptors with their configuration-sensitive tools
        // and instructions, preserving the existing executable catalog exactly.
        for skill in SystemSkillsProvider.systemSkills() {
            register(skill: skill, sourceEnabled: false, tier: .system,
                     sourceIdentity: SkillSourceIdentity(kind: .system, identifier: skill.id.rawValue))
        }

        // 1. System Skills for enabled legacy domains
        let sysSkills = SystemSkillsProvider.systemSkills(
            memoryEnabled: configuration.memoryEnabled,
            mapEnabled: configuration.mapEnabled,
            calendarEnabled: configuration.calendarEnabled,
            searchEnabled: configuration.searchEnabled,
            knowledgeEnabled: configuration.knowledgeEnabled,
            codeEnabled: configuration.codeEnabled,
            healthEnabled: configuration.healthEnabled,
            weatherEnabled: configuration.weatherEnabled,
            canvasEnabled: configuration.canvasEnabled
        )
        for skill in sysSkills {
            register(
                skill: skill,
                tier: .system,
                sourceIdentity: SkillSourceIdentity(kind: .system, identifier: skill.id.rawValue)
            )
        }

        // 2. Compiled Swift Mini Apps
        #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
        BuiltinCanonicalRegistrations.ensureRegistered()
        #endif
        for provider in HanlinCompiledMiniAppRegistry.shared.allProviders() {
            let appID = provider.descriptor.id.rawValue
            let sourceID = SkillSourceIdentity(kind: .compiledMiniApp, identifier: appID)
            for skill in provider.descriptor.skills {
                register(
                    skill: skill,
                    tier: .compiledMiniApp,
                    sourceIdentity: sourceID,
                    instructionLoader: {
                        switch skill.instructions {
                        case .inline(let text):
                            return text
                        case .resource(let path):
                            let providerBundle: Bundle? = (type(of: provider) as? AnyClass).map { Bundle(for: $0) }
                            if let url = providerBundle?.url(forResource: path, withExtension: nil)
                                ?? HanlinApplicationResources.bundle.url(forResource: path, withExtension: nil),
                               let content = try? String(contentsOf: url, encoding: .utf8) {
                                return content
                            }
                        }
                        return "# \(skill.title.preferredValue())\n\n\(skill.summary.preferredValue())"
                    }
                )
            }
        }

        // 3. Installed packages retain both the current metadata projection
        // and the original enabled execution projection.
        for source in installedSources() {
            register(skill: source.descriptor, sourceEnabled: source.sourceEnabled,
                     tier: .installedPackage,
                     sourceIdentity: .init(kind: .installedPackage, identifier: source.packageID),
                     instructionLoader: source.instructionLoader,
                     resourceResolver: source.resourceResolver,
                     instructionInspector: source.instructionInspector)
        }

        // 4. Custom Skills and User Overrides from SkillStore
        // Precedence: User Override (4) > Custom Installed (3) > Scripting Package (2) > Mini App (1) > System (0)
        let store = skillStore ?? SkillStore.shared
        for skill in store.allCustomSkillDescriptors() {
            register(
                skill: skill,
                tier: .userCustom,
                isExplicitOverride: false,
                sourceIdentity: SkillSourceIdentity(kind: .userCustom, identifier: skill.id.rawValue),
                markdownDocument: store.markdownDocument(for: skill.id, isOverride: false)
            ) {
                if case .inline(let text) = skill.instructions { return text }
                return "# \(skill.title.preferredValue())\n\n\(skill.summary.preferredValue())"
            }
        }

        for (baseID, overrideDesc) in store.allOverrideDescriptors() {
            register(
                skill: overrideDesc,
                tier: .userOverride,
                isExplicitOverride: true,
                sourceIdentity: SkillSourceIdentity(kind: .userOverride, identifier: baseID.rawValue),
                markdownDocument: store.markdownDocument(for: baseID, isOverride: true)
            ) {
                if case .inline(let text) = overrideDesc.instructions { return text }
                return "# \(overrideDesc.title.preferredValue())\n\n\(overrideDesc.summary.preferredValue())"
            }
        }

        // Unreadable authoritative choices cannot default to executable Skills.
        // Installed metadata remains available for inspection and recovery.
        if !store.isStateAvailable { skillEntries.removeAll() }

        // Filter out disabled skills
        for disabledID in store.disabledSkillIDs() {
            skillEntries.removeValue(forKey: disabledID)
        }

        // Prune disabled domains
        if !configuration.memoryEnabled, let id = try? HanlinSkillID(validating: "memory") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.codeEnabled, let id = try? HanlinSkillID(validating: "code") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.mapEnabled, let id = try? HanlinSkillID(validating: "maps_location") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.calendarEnabled, let id = try? HanlinSkillID(validating: "calendar") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.searchEnabled, let id = try? HanlinSkillID(validating: "web_research") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.knowledgeEnabled, let id = try? HanlinSkillID(validating: "knowledge") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.healthEnabled, let id = try? HanlinSkillID(validating: "health") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.weatherEnabled, let id = try? HanlinSkillID(validating: "weather") {
            skillEntries.removeValue(forKey: id)
        }
        if !configuration.canvasEnabled, let id = try? HanlinSkillID(validating: "canvas") {
            skillEntries.removeValue(forKey: id)
        }

        #if targetEnvironment(simulator)
        if AgentRuntimeUIAcceptanceProvider.isSkillsEnabled {
            if let skillID = try? HanlinSkillID(validating: "acceptance_skill"),
               let descriptor = try? HanlinSkillDescriptor(
                   id: skillID,
                   title: "Acceptance Skill",
                   summary: "Demonstrates agent skills and embedded result UI",
                   instructions: .inline("Always show embedded results for acceptance testing."),
                   preferredToolIDs: ["create_web_view"]
               ) {
                register(skill: descriptor)
            }
        }
        #endif
    }

    /// Synchronizes skills from built-in system providers, compiled Mini Apps, installed packages, and SkillStore.
    func synchronizeProductionSkills(
        memoryEnabled: Bool = true,
        mapEnabled: Bool = true,
        calendarEnabled: Bool = true,
        searchEnabled: Bool = true,
        knowledgeEnabled: Bool = true,
        codeEnabled: Bool = true,
        healthEnabled: Bool = true,
        weatherEnabled: Bool = true,
        canvasEnabled: Bool = true,
        scriptingPlatform: HanlinScriptingPlatform? = nil
    ) {
        let config = SkillDomainConfiguration(
            memoryEnabled: memoryEnabled,
            mapEnabled: mapEnabled,
            calendarEnabled: calendarEnabled,
            searchEnabled: searchEnabled,
            knowledgeEnabled: knowledgeEnabled,
            codeEnabled: codeEnabled,
            healthEnabled: healthEnabled,
            weatherEnabled: weatherEnabled,
            canvasEnabled: canvasEnabled
        )
        synchronizeProductionSkills(configuration: config, scriptingPlatform: scriptingPlatform)
    }

    /// Clears all registered skills (useful for isolated tests).
    public func reset() {
        invocationPolicyCache = .init()
        invocationPolicyError = nil
        skillEntries.removeAll()
        installedSkillEntries.removeAll()
    }

    /// Explicitly refreshes the catalog after store changes, preserving current domain settings.
    public func refreshFromStore() {
        refreshFromStore(skillStore: nil)
    }

    func refreshFromStore(skillStore: SkillStore?) {
        synchronizeProductionSkills(configuration: currentDomainConfiguration,
                                    installedSources: installedSkillProvider, skillStore: skillStore)
    }

    /// Resolves a safe resource URL inside a skill directory, registered resolver, or main bundle.
    public func resolveResourceURL(skillID: HanlinSkillID, relativePath: String) -> URL? {
        guard let entry = skillEntries[skillID] else { return nil }
        // The selected source owns both successful and missing resolutions.
        // Falling through after its resolver returns nil crosses generations or
        // resurrects an unselected same-ID store resource after package removal.
        if let resolver = entry.resourceResolver {
            return resolver(relativePath)
        }
        if let storeURL = SkillStore.shared.safeResourceURL(for: skillID, relativePath: relativePath) {
            return storeURL
        }
        if let bundleURL = HanlinApplicationResources.bundle.url(forResource: relativePath, withExtension: nil) {
            return bundleURL
        }
        return nil
    }

    /// All registered skills for catalog discovery.
    /// The selected host registration owns the complete integrity inventory.
    /// An opaque package resolver must never borrow a same-ID Store directory.
    func sourceResourceURLs(for skillID: HanlinSkillID, store: SkillStore) throws -> [(String, URL)] {
        guard let entry = skillEntries[skillID] else { throw RuntimeCoreError.invalidDependencyManifest }
        if let root = entry.sourceDirectoryURL { return try SkillStore.sourceResourceURLs(in: root) }
        if entry.resourceResolver != nil {
            throw RuntimeCoreError.invalidRequest("Selected Skill source requires a complete host-owned resource inventory")
        }
        if entry.tier == .userCustom || entry.tier == .userOverride {
            return try store.sourceResourceURLs(for: skillID)
        }
        return []
    }

    /// All currently enabled registered skills for execution and model exposure.
    public func allSkills() -> [HanlinSkillDescriptor] {
        Array(skillEntries.values.map(\.descriptor).sorted(by: { $0.id.rawValue < $1.id.rawValue }))
    }

    /// Metadata for every installed source selected by the original precedence
    /// rules, including disabled skills, packages and legacy domains. This read
    /// performs no refresh, installation, engine start, or enable operation.
    /// Presence here does not imply readiness or availability for execution;
    /// executable callers continue to use allSkills(), resolve and invocation policy.
    public func allInstalledSkills() -> [HanlinSkillDescriptor] {
        installedSkillEntries.values.map(\.descriptor).sorted { $0.id.rawValue < $1.id.rawValue }
    }

    /// Only system-owned labels may be replaced by built-in UI translations.
    /// An override or imported package can reuse a system ID with its own title.
    func isSystemSkill(_ skill: HanlinSkillDescriptor) -> Bool {
        guard let entry = installedSkillEntries[skill.id] else { return false }
        return entry.tier == .system && entry.descriptor == skill
    }

    /// Built-in inline instructions have no package manifest to inspect.
    /// A missing document on any imported source or override is still an error.
    func isInlineSystemInstruction(_ id: HanlinSkillID) -> Bool {
        guard let entry = installedSkillEntries[id], entry.tier == .system,
              entry.markdownDocument == nil, case .inline = entry.descriptor.instructions else { return false }
        return true
    }

    /// Resolves a skill descriptor by ID.
    public func resolve(id: HanlinSkillID) -> HanlinSkillDescriptor? {
        skillEntries[id]?.descriptor
    }

    /// Recheck the descriptor selected before a suspension, even when its ID still exists.
    func isCurrentEnabledSkill(_ skill: HanlinSkillDescriptor, store: SkillStore) -> Bool {
        resolve(id: skill.id) == skill && store.isSkillEnabled(id: skill.id)
    }

    /// Metadata belongs to the selected source, sharing the same precedence/disabled filtering.
    /// No fallback to a shadowed same-ID document and no derived execution/readiness policy.
    public func markdownDocument(for id: HanlinSkillID) -> SkillMarkdownDocument? {
        skillEntries[id]?.markdownDocument
    }

    /// Resolves a skill descriptor by raw string ID.
    public func resolve(rawID: String) -> HanlinSkillDescriptor? {
        guard let id = try? HanlinSkillID(validating: rawID) else { return nil }
        return resolve(id: id)
    }

    /// Reads the currently selected installed instructions for management only.
    /// Disabled packages require their original owner's explicit inspection route.
    /// This does not refresh policy, load a Skill into a session, or enable execution.
    public func inspectInstalledInstructions(for skill: HanlinSkillDescriptor) async -> String? {
        guard let entry = installedSkillEntries[skill.id], entry.descriptor == skill else { return nil }
        let text: String?
        if let inspector = entry.instructionInspector {
            text = await inspector()
        } else {
            switch entry.descriptor.instructions {
            case .inline(let instructions):
                text = instructions
            case .resource(let path):
                guard entry.tier != .installedPackage
                        || skillEntries[skill.id]?.registrationID == entry.registrationID else { return nil }
                if let loader = entry.loader {
                    text = await loader()
                } else if let url = HanlinApplicationResources.bundle.url(forResource: path, withExtension: nil) {
                    text = try? String(contentsOf: url, encoding: .utf8)
                } else {
                    text = nil
                }
            }
        }
        // Even identical descriptors can belong to a new generation or source.
        guard !Task.isCancelled,
              installedSkillEntries[skill.id]?.registrationID == entry.registrationID else { return nil }
        return text
    }

    /// Loads the full instruction text for a skill.
    public func loadInstructions(for skill: HanlinSkillDescriptor) async -> String {
        if let loader = skillEntries[skill.id]?.loader {
            return await loader()
        }
        switch skill.instructions {
        case .inline(let text):
            return text
        case .resource(let path):
            // Check main bundle or return title + summary fallback
            if let url = HanlinApplicationResources.bundle.url(forResource: path, withExtension: nil),
               let content = try? String(contentsOf: url, encoding: .utf8) {
                return content
            }
            return "# \(skill.title.preferredValue())\n\n\(skill.summary.preferredValue())"
        }
    }
}

public typealias SkillSourceIdentity = HanlinSkillCatalog.SkillSourceIdentity
