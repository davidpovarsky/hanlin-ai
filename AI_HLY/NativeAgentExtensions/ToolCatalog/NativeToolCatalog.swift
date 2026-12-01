//
//  NativeToolCatalog.swift
//  AI_HLY
//
//  Unified registry for built-in and Native App assistant tools.
//

import Foundation
import Observation

@MainActor
@Observable
final class NativeToolCatalog {
    static let shared = NativeToolCatalog()

    private struct RegisteredTool {
        let tool: NativeTool
        let entry: NativeToolCatalogEntry
        let schema: [String: Any]
    }

    private var toolsByName: [String: RegisteredTool] = [:]
    private var didRegisterBuiltins = false
    private let enabledStore: NativeToolEnabledStore
    private let automaticallyRegistersBuiltins: Bool
    private let trace: @MainActor (String, [String: Any]) -> Void
    private(set) var preferenceRevision: UInt64 = 0

    init(
        defaults: UserDefaults = .standard,
        automaticallyRegistersBuiltins: Bool = true,
        trace: @escaping @MainActor (String, [String: Any]) -> Void = { NativeToolTraceLogger.shared.log($0, $1) }
    ) {
        enabledStore = NativeToolEnabledStore(defaults: defaults)
        self.automaticallyRegistersBuiltins = automaticallyRegistersBuiltins
        self.trace = trace
    }

    func ensureBuiltinsRegistered() {
        guard automaticallyRegistersBuiltins, !didRegisterBuiltins else { return }
        didRegisterBuiltins = true
        register(QuickCalculateTool())
        registerRuntimeTools()
        registerAppleTools()
        registerNativeAppTools()
    }

    @discardableResult
    func register(_ tool: NativeTool, sourceApp: NativeAppManifest? = nil) -> Bool {
        let name = tool.name
        guard Self.isValidCanonicalName(name) else {
            let message = "Invalid canonical assistant tool name '\(name)'. Names must match [a-z][a-z0-9_]* and must not use app_."
            trace(
                "tool_registration_invalid_name",
                ["toolName": name, "sourceAppID": sourceApp?.id as Any, "reason": message]
            )
            assertionFailure(message)
            return false
        }

        let schema = tool.openAIToolSchema()
        guard let function = schema["function"] as? [String: Any],
              let schemaName = function["name"] as? String,
              schemaName == name else {
            let message = "Assistant tool '\(name)' must expose the same canonical name in its schema."
            trace(
                "tool_registration_schema_name_mismatch",
                ["toolName": name, "sourceAppID": sourceApp?.id as Any, "reason": message]
            )
            assertionFailure(message)
            return false
        }

        guard let existing = toolsByName[name] else {
            var entry = tool.catalogEntry
            entry.name = name
            if let sourceApp {
                entry.sourceAppID = sourceApp.id
                entry.sourceAppTitle = sourceApp.title
                entry.requiredCapabilities = Array(Set(entry.requiredCapabilities + sourceApp.requiredCapabilities)).sorted()
                if entry.systemImage == "wrench.and.screwdriver" {
                    entry.systemImage = sourceApp.systemImage
                }
            }
            toolsByName[name] = RegisteredTool(tool: tool, entry: entry, schema: schema)
            trace(
                "assistant_tool_discovered",
                [
                    "toolName": name,
                    "sourceAppID": entry.sourceAppID as Any,
                    "individualEnabled": enabledStore.isEnabled(entry),
                    "groupEnabled": sourceApp.map {
                        enabledStore.isGroupEnabled(
                            $0.id,
                            defaultValue: $0.areAssistantToolsEnabledByDefault
                        )
                    } as Any
                ]
            )
            return true
        }

        let message = "Duplicate assistant tool '\(name)' from '\(sourceApp?.id ?? "Hanlin")'; already registered by '\(existing.entry.sourceAppID ?? "Hanlin")'."
        trace(
            "duplicate_tool_registration_failed",
            [
                "toolName": name,
                "sourceAppID": sourceApp?.id as Any,
                "existingSourceAppID": existing.entry.sourceAppID as Any
            ]
        )
        assertionFailure(message)
        return false
    }

    func tool(named name: String, enabledOnly: Bool = true) -> NativeTool? {
        ensureBuiltinsRegistered()
        guard let registered = toolsByName[name] else { return nil }
        guard !enabledOnly || isEffectivelyEnabled(registered.entry) else { return nil }
        return registered.tool
    }

    func entry(named name: String) -> NativeToolCatalogEntry? {
        ensureBuiltinsRegistered()
        return toolsByName[name]?.entry
    }

    func presentationProfile(named name: String) -> ToolPresentationProfile? {
        ensureBuiltinsRegistered()
        return toolsByName[name]?.entry.presentationProfile
    }

    func allEntries() -> [NativeToolCatalogEntry] {
        ensureBuiltinsRegistered()
        return toolsByName.values.map(\.entry).sorted { $0.name < $1.name }
    }

    func settingsGroups() -> [NativeAssistantToolGroup] {
        ensureBuiltinsRegistered()
        let ownedEntries = toolsByName.values.compactMap { registration in
            registration.entry.sourceAppID.map { ($0, registration.entry) }
        }
        let entriesByAppID = Dictionary(grouping: ownedEntries) { $0.0 }

        let groups = NativeAppRegistry.shared.allModules().compactMap { module -> NativeAssistantToolGroup? in
            let manifest = module.manifest
            let entries = (entriesByAppID[manifest.id] ?? []).map { $0.1 }
                .filter(\.isVisibleInSettings)
                .sorted {
                    let titleOrder = $0.title.localizedStandardCompare($1.title)
                    return titleOrder == .orderedSame ? $0.name < $1.name : titleOrder == .orderedAscending
                }
            guard !entries.isEmpty else { return nil }

            return NativeAssistantToolGroup(
                id: manifest.id,
                title: manifest.title,
                subtitle: manifest.subtitle.isEmpty ? nil : manifest.subtitle,
                summary: manifest.description,
                systemImage: manifest.systemImage,
                category: manifest.category,
                isExperimental: manifest.isExperimental,
                isEnabledByDefault: manifest.areAssistantToolsEnabledByDefault,
                toolEntries: entries
            )
        }
        .sorted {
            if $0.category.rawValue != $1.category.rawValue {
                return $0.category.rawValue < $1.category.rawValue
            }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }

        trace(
            "native_assistant_tool_groups_discovered",
            [
                "groupCount": groups.count,
                "groupIDs": groups.map(\.id),
                "toolsByGroup": groups.map { "\($0.id):\($0.toolEntries.map(\.name).joined(separator: ","))" }
            ]
        )
        return groups
    }

    func schemasForEnabledTools() -> [[String: Any]] {
        ensureBuiltinsRegistered()
        let registrations = toolsByName.values.sorted { $0.entry.name < $1.entry.name }
        let enabled = registrations.filter { isEffectivelyEnabled($0.entry) }
        let disabled = registrations.filter { !isEffectivelyEnabled($0.entry) }
        let schemas = enabled.map { registration in
            ToolSchemaDecorator.decorate(
                schema: registration.schema,
                profile: registration.entry.presentationProfile,
                progressSummaryRequired: false
            )
        }

        trace(
            "schemas_for_request_completed",
            [
                "schemaCount": schemas.count,
                "enabledToolNames": enabled.map(\.entry.name),
                "disabledToolNames": disabled.map(\.entry.name),
                "includedToolNames": enabled.map(\.entry.name),
                "resultPresentationSchemaToolCount": enabled.filter {
                    $0.entry.presentationProfile.result?.supportsCard == true
                }.count,
                "groupDisabledToolNames": disabled.filter {
                    isGroupDisabled(for: $0.entry)
                }.map(\.entry.name),
                "functionDisabledToolNames": disabled.filter {
                    !enabledStore.isEnabled($0.entry)
                }.map(\.entry.name)
            ]
        )
        return schemas
    }

    func isEnabled(_ entry: NativeToolCatalogEntry) -> Bool {
        _ = preferenceRevision
        return enabledStore.isEnabled(entry)
    }

    func isEffectivelyEnabled(_ entry: NativeToolCatalogEntry) -> Bool {
        _ = preferenceRevision
        return enabledStore.isEnabled(entry) && !isGroupDisabled(for: entry)
    }

    func isGroupEnabled(_ group: NativeAssistantToolGroup) -> Bool {
        _ = preferenceRevision
        return enabledStore.isGroupEnabled(group.id, defaultValue: group.isEnabledByDefault)
    }

    func setGroupEnabled(_ enabled: Bool, for group: NativeAssistantToolGroup) {
        let previous = enabledStore.isGroupEnabled(group.id, defaultValue: group.isEnabledByDefault)
        enabledStore.setGroupEnabled(enabled, groupID: group.id)
        if previous != enabledStore.isGroupEnabled(group.id, defaultValue: group.isEnabledByDefault) {
            preferenceRevision &+= 1
        }
        trace(
            "tool_group_enabled_state_changed",
            [
                "groupID": group.id,
                "groupEnabled": enabled,
                "individualStates": group.toolEntries.map {
                    "\($0.name):\(enabledStore.isEnabled($0))"
                },
                "effectiveEnabledToolNames": group.toolEntries.filter {
                    isEffectivelyEnabled($0)
                }.map(\.name)
            ]
        )
    }

    func setEnabled(_ enabled: Bool, for entry: NativeToolCatalogEntry) {
        let previous = enabledStore.isEnabled(entry)
        enabledStore.setEnabled(enabled, for: entry)
        if previous != enabledStore.isEnabled(entry) { preferenceRevision &+= 1 }
        trace(
            "tool_enabled_state_changed",
            [
                "toolName": entry.name,
                "sourceAppID": entry.sourceAppID as Any,
                "individualEnabled": enabled,
                "groupEnabled": !isGroupDisabled(for: entry),
                "effectiveEnabled": isEffectivelyEnabled(entry)
            ]
        )
    }

    private static func isValidCanonicalName(_ name: String) -> Bool {
        guard !name.isEmpty, !name.hasPrefix("app_") else { return false }
        return name.range(of: "^[a-z][a-z0-9_]*$", options: .regularExpression) != nil
    }

    private func isGroupDisabled(for entry: NativeToolCatalogEntry) -> Bool {
        guard let sourceAppID = entry.sourceAppID,
              let manifest = NativeAppRegistry.shared.module(id: sourceAppID)?.manifest else {
            return false
        }
        return !enabledStore.isGroupEnabled(
            sourceAppID,
            defaultValue: manifest.areAssistantToolsEnabledByDefault
        )
    }
}

private final class NativeToolEnabledStore {
    private let defaults: UserDefaults
    private let migrationKey = "assistantTools.canonicalNameMigration.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        migrateLegacyNamesIfNeeded()
    }

    func isEnabled(_ entry: NativeToolCatalogEntry) -> Bool {
        let key = preferenceKey(entry.name)
        guard defaults.object(forKey: key) != nil else { return entry.isEnabledByDefault }
        return defaults.bool(forKey: key)
    }

    func setEnabled(_ enabled: Bool, for entry: NativeToolCatalogEntry) {
        defaults.set(enabled, forKey: preferenceKey(entry.name))
    }

    func isGroupEnabled(_ groupID: String, defaultValue: Bool) -> Bool {
        let key = groupPreferenceKey(groupID)
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.bool(forKey: key)
    }

    func setGroupEnabled(_ enabled: Bool, groupID: String) {
        defaults.set(enabled, forKey: groupPreferenceKey(groupID))
    }

    private func preferenceKey(_ name: String) -> String {
        "toolEnabled.\(name)"
    }

    private func groupPreferenceKey(_ groupID: String) -> String {
        "toolGroupEnabled.\(groupID)"
    }

    private func migrateLegacyNamesIfNeeded() {
        guard !defaults.bool(forKey: migrationKey) else { return }
        let migrations = [
            "app_sefaria_search": "sefaria_search",
            "app_sefaria_get_source": "sefaria_get_source",
            "app_wikipedia_search": "wikipedia_search",
            "app_wikipedia_summary": "wikipedia_get_summary",
            "app_text_analyze": "text_analyze",
            "app_text_transform": "text_transform"
        ]

        for (oldName, newName) in migrations {
            let oldKey = preferenceKey(oldName)
            let newKey = preferenceKey(newName)
            if defaults.object(forKey: newKey) == nil, let oldValue = defaults.object(forKey: oldKey) {
                defaults.set(oldValue, forKey: newKey)
            }
            defaults.removeObject(forKey: oldKey)
        }
        defaults.set(true, forKey: migrationKey)
    }
}
