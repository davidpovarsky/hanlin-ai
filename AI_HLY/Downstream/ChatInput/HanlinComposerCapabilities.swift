import CryptoKit
import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import Observation
#if !HANLIN_ASSISTANT_CAPABILITIES_SDK
import SwiftData
#endif

#if !HANLIN_ASSISTANT_CAPABILITIES_SDK
/// A value computed from observable state and kept until that state, or the
/// key, changes. Reading it in a view body subscribes the view to the change.
@MainActor
@Observable
final class HanlinObservedValue<Key: Equatable, Value> {
    private var revision = 0
    @ObservationIgnored private var stored: (key: Key, value: Value)?

    func value(for key: Key, _ make: () -> Value) -> Value {
        _ = revision
        if let stored, stored.key == key { return stored.value }
        let value = withObservationTracking(make) { [weak self] in
            // Registries change on the main actor. Forget the value before the
            // change lands, so that nothing drawn after it can read the old one.
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.invalidate() }
            } else {
                Task { @MainActor in self?.invalidate() }
            }
        }
        stored = (key, value)
        return value
    }

    private func invalidate() {
        stored = nil
        revision &+= 1
    }
}
#endif

/// Projects existing registries into one picker. Reading this catalog does not
/// start a MiniApp, connect an MCP server, run a Skill, or change preferences.
@MainActor
enum HanlinComposerCapabilities {
    #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
    static func messageText(for row: ChatMessages) -> String {
        let text = row.text ?? ""
        guard row.role == "user", let data = row.capabilityAttachmentsData,
              let attachments = try? JSONDecoder().decode([HanlinCapabilityAttachment].self, from: data),
              !attachments.isEmpty else { return text }
        // Keep the durable typed codec in storage, and project ordinary JSON
        // for the model just as the active request's selection instruction does.
        let selections = HanlinJSONValue.array(attachments.map { attachment in
            .object([
                "attachmentID": .string(attachment.id.uuidString),
                "kind": .string(attachment.reference.kind.rawValue),
                "sourceID": .string(attachment.reference.sourceID),
                "capabilityID": .string(attachment.reference.capabilityID),
                "revision": attachment.reference.revision.map(HanlinJSONValue.string) ?? .null,
                "title": .string(attachment.title),
                "actionID": attachment.actionID.map(HanlinJSONValue.string) ?? .null,
                "configuration": attachment.configuration
            ])
        })
        guard let projection = try? selections.canonicalJSONData() else { return text }
        return text + "\n\n[Capabilities explicitly attached to this message; selection metadata, not execution results]\n"
            + String(decoding: projection, as: UTF8.self)
    }

    static func toolCatalog() -> [HanlinComposerCapabilityDescriptor] {
        let entries = NativeToolCatalog.shared.allEntries().filter(\.isVisibleInSettings)
        var result = entries.compactMap { entry -> HanlinComposerCapabilityDescriptor? in
            guard let provider = try? NativeToolCanonicalShadowAdapter.providerInstanceID(for: entry) else { return nil }
            return .init(reference: .init(kind: .tool, sourceID: provider.rawValue, capabilityID: entry.name),
                title: entry.title, summary: entry.summary, systemImage: entry.systemImage,
                configuration: entry.composerConfiguration)
        }
        for source in LegacyToolCanonicalAdapter.sources() {
            let name = source.toolName
            let declared = source.descriptor.presentation.executionPresentation?.systemImage?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback: String = switch LegacyToolCanonicalAdapter.category(for: name) {
            case "memory": "brain"
            case "calendar": "calendar"
            case "map": "map"
            case "weather": "cloud.sun.fill"
            case "search": "magnifyingglass"
            case "knowledge": "backpack"
            case "canvas": "pencil.and.outline"
            case "code": "terminal"
            case "health": "heart"
            default: "wrench.and.screwdriver"
            }
            result.append(.init(reference: .init(kind: .tool,
                sourceID: LegacyToolCanonicalAdapter.providerInstanceIDString, capabilityID: name),
                title: source.descriptor.title.preferredValue(), summary: source.descriptor.summary.preferredValue(),
                systemImage: HanlinToolIdentityKey.displaySymbol(for: HanlinToolIdentityKey.tool(name),
                    declared: declared.flatMap { $0.isEmpty || $0 == "wrench.and.screwdriver" ? nil : $0 } ?? fallback),
                configuration: name == "search_nearby_locations" ? .init(panels: [
                    .init(id: "region", title: RuntimeL10n.string("Nearby search area"), fields: [
                        .init(key: "location", title: RuntimeL10n.string("Nearby search area"), kind: .location, required: true)
                    ])
                ]) : nil))
        }
        return result
    }

    static func catalog() -> [HanlinComposerCapabilityDescriptor] {
        var result = toolCatalog()
        for group in NativeToolCatalog.shared.settingsGroups() {
            result.append(.init(reference: .init(kind: .miniApp, sourceID: group.id, capabilityID: "assistantTools"),
                title: group.title, summary: group.summary, systemImage: group.systemImage,
                actions: group.toolEntries.map { .init(id: $0.name, title: $0.title, summary: $0.summary) },
                configuration: group.toolEntries.compactMap(\.composerConfiguration).first))
        }
        result += HanlinMiniAppAssistantToolExports.descriptors()
        result += assistantCatalog()
        #if DEBUG || HANLIN_TESTING
        if ProcessInfo.processInfo.environment["HANLIN_COMPOSER_CAPABILITY_UI_FIXTURES"] == "1" {
            // UI-only data for real control gestures. No executor, network call,
            // runtime-success marker or replacement product behavior is installed.
            result.append(.init(reference: .init(kind: .tool, sourceID: "hanlin.ui.acceptance", capabilityID: "library-region"),
                title: "Composer Catalog & Map", systemImage: "map",
                configuration: .init(panels: [
                    .init(id: "catalog", title: "Catalog", fields: [
                        .init(key: "collections", title: "Collections", kind: .catalog,
                              defaultValue: .array([.string("tanakh")]), options: [
                                .init(id: "tanakh", title: "Tanakh"), .init(id: "talmud", title: "Talmud")])
                    ]),
                    .init(id: "region", title: "Region", fields: [
                        .init(key: "location", title: "Search area", kind: .location, required: true,
                              defaultValue: .object(["latitude": .number(31.78), "longitude": .number(35.23), "radiusMeters": .integer(1000)]),
                              minimum: 100, maximum: 20000)
                    ])
                ])))
        }
        #endif
        return result.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    /// The mounted composer reads the original live host rows. Agent and
    /// workflow exports keep the same provider identity and request authority
    /// used by AssistantToolBridge; catalog projection executes nothing.
    static func catalog(agentModels: [AllModels],
                        toolPreparation: HanlinApplicationToolPreparation? = nil) -> [HanlinComposerCapabilityDescriptor] {
        let profiles = agentModels.filter {
            $0.identity == "agent" && !$0.isDeleted && $0.modelContext != nil
        }.compactMap { try? $0.agentProfileSnapshot() }
        let original = AssistantToolBridge.capabilityCatalog(toolPreparation: toolPreparation)
        return (original + HanlinAgentAssistantToolExports.descriptors(profiles: profiles)).sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    /// Resolve admission from this application's live store, using the same
    /// original projection as its mounted picker. No host-global authority is added.
    static func catalog(in context: ModelContext,
                        toolPreparation: HanlinApplicationToolPreparation? = nil) throws -> [HanlinComposerCapabilityDescriptor] {
        catalog(agentModels: try context.fetch(FetchDescriptor<AllModels>()), toolPreparation: toolPreparation)
    }

    private static let mountedCatalogValue = HanlinObservedValue<MountedCatalogKey, [HanlinComposerCapabilityDescriptor]>()
    private static let eligibilityValue = HanlinObservedValue<Bool, Eligibility>()

    private struct MountedCatalogKey: Equatable {
        let models: [PersistentIdentifier]
        let locale: String
    }

    /// The picker's rows for a view body. A body runs on every frame of the
    /// composer's animations, so the registries are read again only when one of
    /// them changed. Sending keeps resolving a fresh `catalog(in:)`.
    static func mountedCatalog(agentModels: [AllModels]) -> [HanlinComposerCapabilityDescriptor] {
        let key = MountedCatalogKey(models: agentModels.map(\.persistentModelID), locale: Locale.current.identifier)
        return mountedCatalogValue.value(for: key) { catalog(agentModels: agentModels) }
    }

    /// Which detached capability buttons have anything behind them.
    struct Eligibility: Equatable {
        var tools = false
        var runtimes = false
        var skills = false
    }

    static func eligibility(toolCatalogReady: Bool) -> Eligibility {
        eligibilityValue.value(for: toolCatalogReady) {
            let catalog = NativeToolCatalog.shared
            let tools = toolCatalogReady ? catalog.allEntries().filter { catalog.isEffectivelyEnabled($0) } : []
            return Eligibility(
                tools: !tools.isEmpty,
                runtimes: tools.contains { $0.categories.contains("runtime") && $0.categories.contains("code") },
                skills: HanlinSkillCatalog.shared.allSkills().contains { SkillStore.shared.isSkillEnabled(id: $0.id) })
        }
    }

    #else
    static func catalog() -> [HanlinComposerCapabilityDescriptor] { assistantCatalog() }
    #endif

    /// Request-local declaration projection. Existing global registration and
    /// the zero-argument picker catalog remain unchanged.
    static func catalog(replacingToolIDs: Set<HanlinLogicalToolID>,
                        adding declarations: [HanlinComposerCapabilityDescriptor]) -> [HanlinComposerCapabilityDescriptor] {
        let original = catalog().filter { descriptor in
            !replacingToolIDs.contains {
                descriptor.reference.kind == .tool
                    && descriptor.reference.sourceID == $0.providerInstanceID.rawValue
                    && descriptor.reference.capabilityID == $0.localToolID.rawValue
            }
        }
        return original + declarations
    }

    nonisolated static func skillSymbol(_ id: String) -> String {
        switch id {
        case "code": "apple.terminal"
        case "memory": "archivebox"
        case "calendar": "calendar"
        case "maps_location": "map"
        case "web_research": "magnifyingglass"
        case "knowledge": "backpack"
        case "canvas": "pencil.and.outline"
        case "weather": "cloud.sun"
        case "health": "heart"
        case "mcp_servers": "server.rack"
        default: "sparkles.rectangle.stack"
        }
    }

    /// Original Skills and MCP metadata; no runtime or tool is started here.
    static func assistantCatalog() -> [HanlinComposerCapabilityDescriptor] {
        var result: [HanlinComposerCapabilityDescriptor] = []
        let skills = HanlinSkillCatalog.shared
        for skill in skills.allSkills() where SkillStore.shared.isSkillEnabled(id: skill.id) {
            // A changed installed skill must be reselected instead of silently
            // replacing the instructions the user chose for an unsent draft.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            var bytes = (try? encoder.encode(skill)) ?? Data(skill.id.rawValue.utf8)
            if let document = skills.markdownDocument(for: skill.id) { bytes.append(document.originalSource) }
            let revision = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            result.append(.init(reference: .init(kind: .skill, sourceID: "hanlin.skills",
                capabilityID: skill.id.rawValue, revision: revision), title: skill.composerDisplayTitle,
                summary: skill.summary.preferredValue(), systemImage: skillSymbol(skill.id.rawValue)))
        }
        let mcp = MCPRuntimeProvider.shared
        if mcp.configuration.isEnabled {
            for server in mcp.servers where server.isGloballyEnabled {
                result.append(.init(reference: .init(kind: .mcp, sourceID: server.id.uuidString.lowercased(),
                    capabilityID: "*"), title: server.displayName, summary: server.packageName,
                    systemImage: server.remoteConfiguration == nil ? "server.rack" : "network",
                    presentationIcons: mcp.presentationIcons(for: server.id)))
            }
        }
        return result.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    /// Validate the value snapshot against current declarations, before admitting
    /// any provider work. Also used by SDK callers without mounting the composer.
    static func validate(_ attachments: [HanlinCapabilityAttachment],
                         catalog: [HanlinComposerCapabilityDescriptor]? = nil) throws {
        guard !attachments.isEmpty else { return }
        let available = catalog ?? self.catalog()
        var identities = Set<String>()
        var ids = Set<UUID>()
        for attachment in attachments {
            guard ids.insert(attachment.id).inserted,
                  identities.insert(attachment.selectionKey).inserted else {
                throw HanlinComposerCapabilityError.invalid(String(localized:
                    "The same capability is attached more than once.",
                    table: "ComposerCapabilityErrors", bundle: HanlinLocalization.bundle))
            }
            guard let descriptor = available.first(where: { $0.id == attachment.reference.id }) else {
                throw HanlinComposerCapabilityError.unavailable(attachment.title)
            }
            let issues = descriptor.validationIssues(for: attachment)
            guard issues.isEmpty else {
                throw HanlinComposerCapabilityError.invalid(issues.map(\.message).joined(separator: " "))
            }
        }
    }

    static func scope(_ original: AssistantToolRequestScope,
                      attachments: [HanlinCapabilityAttachment],
                      catalog: [HanlinComposerCapabilityDescriptor]? = nil) throws -> AssistantToolRequestScope {
        try validate(attachments, catalog: catalog)
        if let restriction = original.capabilityRestriction {
            try validate(restriction, catalog: catalog)
        }
        var scope = original
        scope.capabilityAttachments = attachments
        for attachment in attachments where attachment.reference.kind == .mcp {
            guard scope.mcpGloballyEnabled,
                  let id = UUID(uuidString: attachment.reference.sourceID) else {
                throw HanlinComposerCapabilityError.unavailable(attachment.title)
            }
            // Selection for this message only: never mutate the per-chat or
            // new-conversation MCP selection store.
            scope.mcpServerIDs.insert(id)
        }
        return scope
    }

    /// Resolve a request's upper bound through the same capability identities,
    /// Skill invocation policy and provider aliases used by explicit selections.
    /// A missing selection never becomes the unrestricted catalog.
    static func resolveRestriction(_ attachments: [HanlinCapabilityAttachment],
                                   availableAliases: Set<String>,
                                   resolveAliases: @MainActor (HanlinCapabilityAttachment) throws -> [String],
                                   catalog: HanlinSkillCatalog = .shared,
                                   store: SkillStore = .shared,
                                   capabilityCatalog: [HanlinComposerCapabilityDescriptor]? = nil) async throws
        -> (aliases: Set<String>, skills: Set<HanlinSkillID>) {
        try validate(attachments, catalog: capabilityCatalog)
        var aliases = Set<String>()
        var skills = Set<HanlinSkillID>()
        for attachment in attachments {
            if attachment.reference.kind == .skill {
                guard let skill = catalog.resolve(rawID: attachment.reference.capabilityID),
                      try await catalog.permitsInvocation(skill.id, source: .user, store: store) else {
                    throw HanlinComposerCapabilityError.unavailable(attachment.title)
                }
                try Task.checkCancellation()
                skills.insert(skill.id)
                aliases.formUnion(skill.preferredToolIDs.filter(availableAliases.contains))
            } else {
                let resolved = try resolveAliases(attachment).filter(availableAliases.contains)
                guard !resolved.isEmpty else {
                    throw HanlinComposerCapabilityError.unavailable(attachment.title)
                }
                aliases.formUnion(resolved)
            }
        }
        return (aliases, skills)
    }

    #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
    static func explicitNativeNames(in attachments: [HanlinCapabilityAttachment]) -> Set<String> {
        let catalog = NativeToolCatalog.shared
        var names = Set<String>()
        for attachment in attachments {
            switch attachment.reference.kind {
            case .tool:
                if let entry = catalog.entry(named: attachment.reference.capabilityID),
                   let provider = try? NativeToolCanonicalShadowAdapter.providerInstanceID(for: entry),
                   provider.rawValue == attachment.reference.sourceID {
                    names.insert(entry.name)
                }
            case .miniApp where attachment.reference.capabilityID == "assistantTools":
                for entry in catalog.allEntries() where entry.sourceAppID == attachment.reference.sourceID {
                    if attachment.actionID == nil || attachment.actionID == entry.name { names.insert(entry.name) }
                }
            default: break
            }
        }
        return names
    }

    static func explicitLegacySources(in attachments: [HanlinCapabilityAttachment]) -> [HanlinCanonicalToolAuthority.LegacySource] {
        let names = Set(attachments.filter {
            $0.reference.kind == .tool && $0.reference.sourceID == LegacyToolCanonicalAdapter.providerInstanceIDString
        }.map { $0.reference.capabilityID })
        guard !names.isEmpty else { return [] }
        return LegacyToolCanonicalAdapter.sources().filter { names.contains($0.toolName) }
    }
    #endif
}

extension HanlinSkillDescriptor {
    @MainActor var composerDisplayTitle: String {
        let language = HanlinLocalization.bundle.preferredLocalizations.first ?? "en"
        let supplied = title.preferredValue(forLocale: language)
        guard HanlinSkillCatalog.shared.isSystemSkill(self) else { return supplied }
        return ComposerTemplateCopy.text("skill." + id.rawValue, fallback: supplied, language: language)
    }
}
