import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import Foundation
import Observation
import SwiftUI
import HanlinPlatformContracts

enum SkillFilterSegment: Int, CaseIterable, Identifiable {
    case all = 0
    case custom = 1
    case system = 2
    case overrides = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .all: return SkillL10n.string("All")
        case .custom: return SkillL10n.string("Custom")
        case .system: return SkillL10n.string("System")
        case .overrides: return SkillL10n.string("Overrides")
        }
    }
}

/// Presentation of the existing per-action runtime plans; this does not assess
/// compatibility, choose fallback engines, install packages, or authorize execution.
@MainActor
@Observable
final class SkillCenterCompatibilityPresentation {
    typealias C = SkillRuntimeContract

    struct Action: Hashable, Identifiable, Sendable {
        let path: String?
        let engine: C.EngineID?
        var id: String { (path ?? "instructions") + ":" + (engine?.rawValue ?? "") }
    }

    struct Entry: Identifiable, Sendable {
        let action: Action
        var plan: C.ExecutionPlan?
        var errorMessage: String?
        var id: String { action.id }

        var status: String {
            guard let plan else { return C.Readiness.unknown.rawValue }
            if plan.action.kind == .instructions, plan.readiness == .verified {
                return "PARSE_ONLY"
            }
            return plan.readiness.rawValue
        }

        var remediation: [C.RemediationHandle] { plan?.remediation ?? [] }
    }

    private(set) var entries: [Entry] = []
    private(set) var installHints: [SkillRuntimeOpenClaw.InstallHint] = []
    private(set) var isLoading = false
    private(set) var isRechecking = false
    private(set) var errorMessage: String?
    private var request: UUID?
    private var runtimeRefreshPending = false

    /// Counts preserve each original status instead of inventing a skill-wide
    /// readiness. Instruction parsing never counts as a verified script run.
    var statusSummary: String {
        let scripts = entries.filter { $0.action.path != nil }
        let displayed = scripts.isEmpty ? entries : scripts
        guard !displayed.isEmpty else { return C.Readiness.unknown.rawValue }
        let counts = Dictionary(grouping: displayed, by: \.status).mapValues(\.count)
        return counts.keys.sorted().map { status in
            let count = counts[status, default: 0]
            return displayed.count == 1 ? status : "\(status) × \(count)"
        }.joined(separator: " · ")
    }

    /// Runtime startup can emit several notifications during an explicit recheck.
    /// Coalesce them without cancelling startup, then reload once its owner ends.
    func runtimeAvailabilityDidChange() -> Bool {
        if isRechecking {
            runtimeRefreshPending = true
            return false
        }
        return true
    }

    func invalidate() {
        request = nil
        runtimeRefreshPending = false
        entries = []
        installHints = []
        isLoading = false
        isRechecking = false
        errorMessage = nil
    }

    func refresh(
        isEnabled: Bool,
        discover: @MainActor () throws -> [Action],
        recheck actionToRecheck: Action? = nil,
        performRecheck: @MainActor (Action) async throws -> Void,
        loadPlan: @MainActor (Action) async throws -> C.ExecutionPlan,
        loadPolicy: @MainActor () async -> SkillRuntimeOpenClaw.Report?,
        isCurrent: @MainActor () -> Bool,
        requestPassiveRefresh: @MainActor () -> Void = {}
    ) async {
        guard !Task.isCancelled else { return }
        let token = UUID()
        request = token
        runtimeRefreshPending = false
        entries = []
        installHints = []
        errorMessage = nil
        isLoading = false
        isRechecking = false
        guard isEnabled, isCurrent() else { return }
        isLoading = true
        isRechecking = actionToRecheck != nil
        defer {
            if request == token {
                let needsRefresh = runtimeRefreshPending && actionToRecheck != nil
                    && !Task.isCancelled && isCurrent()
                runtimeRefreshPending = false
                isLoading = false
                isRechecking = false
                if needsRefresh { requestPassiveRefresh() }
            }
        }
        func acceptsResult() -> Bool { !Task.isCancelled && request == token && isCurrent() }
        do {
            let actions = try discover()
            var loadedEntries = actions.map { Entry(action: $0) }
            entries = loadedEntries
            if let actionToRecheck {
                // A menu opened before a source edit cannot recheck a removed action.
                guard actions.contains(actionToRecheck), acceptsResult() else { return }
                try await performRecheck(actionToRecheck)
                guard acceptsResult() else { return }
            }
            for (index, action) in actions.enumerated() {
                guard acceptsResult() else { return }
                do {
                    let plan = try await loadPlan(action)
                    guard acceptsResult() else { return }
                    loadedEntries[index].plan = plan
                } catch {
                    guard acceptsResult() else { return }
                    loadedEntries[index].errorMessage = error.localizedDescription
                }
            }
            let policy = await loadPolicy()
            guard acceptsResult() else { return }
            entries = loadedEntries
            installHints = policy?.installHints ?? []
        } catch {
            guard acceptsResult() else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// OpenClaw's node suggestion names the existing npm manager. Other upstream
    /// installers (brew/go/uv/download) are not aliases for an iOS package manager.
    static func manager(for hint: SkillRuntimeOpenClaw.InstallHint) -> C.RemediationHandle.Manager? {
        guard hint.kind == "node", hint.package?.isEmpty == false else { return nil }
        return .nodePackages
    }
}

@MainActor
struct SkillCenterView: View {
    @State private var filterSegment: SkillFilterSegment = .all
    @State private var searchQuery: String = ""
    @State private var customRecords: [StoredSkillRecord] = []
    @State private var allSkills: [HanlinSkillDescriptor] = []
    @State private var loadedStoreRevision: UInt64?
    @State private var compatibilityRefreshID = UUID()

    @State private var showImporter: Bool = false
    @State private var showCreator: Bool = false
    @State private var importInitialTab: Int = 0
    @State private var persistenceError: SkillStore.PersistenceFailure?

    var body: some View {
        List {
            filterPickerSection

            if filteredCustomSkills.isEmpty && filteredSystemSkills.isEmpty {
                Section {
                    HanlinEmptyStateView(
                        title: SkillL10n.string("No skills found"),
                        symbol: "sparkles",
                        palette: .royalPurple
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } else {
                if !filteredCustomSkills.isEmpty && (filterSegment == .all || filterSegment == .custom) {
                    Section(header: Text(SkillL10n.string("Custom & Imported Skills"))) {
                        ForEach(filteredCustomSkills) { record in
                            skillRow(descriptor: record.descriptor, isStored: true)
                        }
                    }
                }

                if !filteredSystemSkills.isEmpty && (filterSegment == .all || filterSegment == .system || filterSegment == .overrides) {
                    Section(header: Text(SkillL10n.string("System & Mini App Skills"))) {
                        ForEach(filteredSystemSkills) { skill in
                            skillRow(descriptor: skill, isStored: false)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .accessibilityIdentifier("hanlin-skill-center-list")
        .navigationTitle(SkillL10n.string("Skill Center"))
        .searchable(text: $searchQuery, prompt: SkillL10n.string("Search skills..."))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    Button {
                        importInitialTab = 0
                        showImporter = true
                    } label: {
                        Label(SkillL10n.string("Import"), systemImage: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("hanlin-skill-center-import-button")

                    Menu {
                        Button {
                            showCreator = true
                        } label: {
                            Label(SkillL10n.string("New Skill"), systemImage: "plus")
                        }
                        .accessibilityIdentifier("hanlin-skill-center-menu-new-skill")

                        Button {
                            importInitialTab = 0
                            showImporter = true
                        } label: {
                            Label(SkillL10n.string("Import Skill"), systemImage: "doc.zipper")
                        }
                        .accessibilityIdentifier("hanlin-skill-center-menu-import-skill")

                        Button {
                            importInitialTab = 1
                            showImporter = true
                        } label: {
                            Label(SkillL10n.string("Install from URL"), systemImage: "link")
                        }
                        .accessibilityIdentifier("hanlin-skill-center-menu-install-url")
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("hanlin-skill-center-create-button")
                }
            }
        }
        .sheet(isPresented: $showImporter) {
            SkillImportView(initialTab: importInitialTab) {
                reloadData()
            }
        }
        .sheet(isPresented: $showCreator) {
            SkillEditorView(mode: .create) {
                reloadData()
            }
        }
        .onAppear {
            reloadData()
            persistenceError = SkillStore.shared.persistenceFailure
        }
        .onChange(of: SkillStore.shared.revision) { _, current in
            guard loadedStoreRevision != current else { return }
            reloadData()
        }
        .refreshable {
            reloadSavedSettings()
        }
        .alert(SkillL10n.string("Error"), isPresented: Binding(
            get: { persistenceError != nil },
            set: { if !$0 { persistenceError = nil } }
        )) {
            Button(SkillL10n.string("Reload saved settings")) { reloadSavedSettings() }
            Button(SkillL10n.string("Close"), role: .cancel) { persistenceError = nil }
        } message: {
            Text(SkillL10n.string(persistenceError?.messageKey ?? "Error"))
        }
    }

    private func reloadSavedSettings() {
        do {
            try SkillStore.shared.retryStateRecovery()
            persistenceError = nil
            reloadData()
            compatibilityRefreshID = UUID()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure
        }
    }

    private var filterPickerSection: some View {
        Section {
            Picker(hanlin: "", selection: $filterSegment) {
                ForEach(SkillFilterSegment.allCases) { seg in
                    Text(seg.title).tag(seg)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("hanlin-skill-center-filter-picker")
        }
    }

    private func skillRow(descriptor: HanlinSkillDescriptor, isStored: Bool) -> some View {
        let skillID = descriptor.id
        return SkillCenterSkillRow(
            descriptor: descriptor,
            isEnabled: SkillStore.shared.isSkillEnabled(id: skillID),
            isOverride: SkillStore.shared.hasOverride(for: skillID),
            iconName: HanlinComposerCapabilities.skillSymbol(skillID.rawValue),
            refreshID: compatibilityRefreshID
        ) { newValue in
            do {
                try SkillStore.shared.setSkillEnabledPersisting(id: skillID, enabled: newValue)
            } catch {
                persistenceError = SkillStore.shared.persistenceFailure
            }
            reloadData()
        }
    }

    private var filteredCustomSkills: [StoredSkillRecord] {
        customRecords.filter { rec in
            let desc = rec.descriptor
            let matchesQuery = searchQuery.isEmpty
                || desc.composerDisplayTitle.localizedCaseInsensitiveContains(searchQuery)
                || desc.id.rawValue.localizedCaseInsensitiveContains(searchQuery)
                || desc.summary.preferredValue().localizedCaseInsensitiveContains(searchQuery)
                || desc.preferredToolIDs.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })
                || desc.triggerHints.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })
                || desc.keywords.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })

            switch filterSegment {
            case .all, .custom:
                return matchesQuery
            case .overrides:
                return matchesQuery && rec.isOverride
            case .system:
                return false
            }
        }
    }

    private var filteredSystemSkills: [HanlinSkillDescriptor] {
        let store = SkillStore.shared
        let customIDs = Set(customRecords.map { $0.descriptor.id.rawValue })

        return allSkills.filter { skill in
            guard !customIDs.contains(skill.id.rawValue) else { return false }
            let isOverride = store.hasOverride(for: skill.id)

            let matchesQuery = searchQuery.isEmpty
                || skill.composerDisplayTitle.localizedCaseInsensitiveContains(searchQuery)
                || skill.id.rawValue.localizedCaseInsensitiveContains(searchQuery)
                || skill.summary.preferredValue().localizedCaseInsensitiveContains(searchQuery)
                || skill.preferredToolIDs.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })
                || skill.triggerHints.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })
                || skill.keywords.contains(where: { $0.localizedCaseInsensitiveContains(searchQuery) })

            guard matchesQuery else { return false }

            switch filterSegment {
            case .all, .system:
                return true
            case .overrides:
                return isOverride
            case .custom:
                return false
            }
        }
    }

    private func reloadData() {
        let store = SkillStore.shared
        customRecords = store.allStoredRecords()
        // Installed metadata includes disabled entries; execution still uses the catalog's executable view.
        allSkills = HanlinSkillCatalog.shared.allInstalledSkills()
        loadedStoreRevision = store.revision
    }
}

@MainActor
private struct SkillCenterSkillRow: View {
    let descriptor: HanlinSkillDescriptor
    let isEnabled: Bool
    let isOverride: Bool
    let iconName: String
    let refreshID: UUID
    let setEnabled: (Bool) -> Void

    @State private var compatibility = SkillCenterCompatibilityPresentation()
    @State private var localRefreshID = UUID()
    @State private var operation: Task<Void, Never>?
    @State private var remediation: RemediationDestination?
    @Environment(\.scenePhase) private var scenePhase

    private var skillID: HanlinSkillID { descriptor.id }
    private var loadID: String {
        skillID.rawValue + ":" + String(isEnabled) + ":" + String(SkillStore.shared.revision)
            + ":" + refreshID.uuidString + ":" + localRefreshID.uuidString
    }

    var body: some View {
        HStack(spacing: 12) {
            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.skill(skillID.rawValue),
                                   symbol: iconName, size: 26)
                .frame(width: 32)

            NavigationLink(destination: SkillDetailView(skillID: skillID)) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(descriptor.composerDisplayTitle)
                            .font(HanlinTypography.headline)
                        if isOverride {
                            Text(SkillL10n.string("Overrides"))
                                .font(HanlinTypography.caption2)
                                .bold()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.15))
                                .foregroundColor(.orange)
                                .cornerRadius(4)
                        }
                    }
                    Label(SkillL10n.string("Compatibility") + " · " + compatibility.statusSummary,
                          systemImage: compatibility.entries.isEmpty ? "questionmark.circle" : "list.bullet")
                        .font(HanlinTypography.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(SkillL10n.string("Compatibility"))
                        .accessibilityValue(compatibility.statusSummary)
                        .accessibilityIdentifier("hanlin-skill-center-compatibility-\(skillID.rawValue)")
                    if let error = compatibility.errorMessage {
                        Text(error)
                            .font(HanlinTypography.caption2)
                            .foregroundStyle(.red)
                            .lineLimit(2)
                            .accessibilityIdentifier("hanlin-skill-center-compatibility-error-\(skillID.rawValue)")
                    }
                }
            }
            .accessibilityIdentifier("hanlin-skill-center-skill-row-\(skillID.rawValue)")
            .accessibilityValue(compatibility.statusSummary)

            if compatibility.isRechecking {
                Button {
                    operation?.cancel()
                    compatibility.invalidate()
                    localRefreshID = UUID()
                } label: {
                    Label(SkillL10n.string("Cancel"), systemImage: "xmark.circle")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .accessibilityIdentifier("hanlin-skill-center-cancel-recheck-\(skillID.rawValue)")
            } else {
                compatibilityMenu
            }
            if compatibility.isLoading {
                ProgressView().controlSize(.mini)
                    .accessibilityLabel(SkillL10n.string("Check compatibility"))
            }
            Toggle(hanlin: "", isOn: Binding(get: { isEnabled }, set: { newValue in
                setEnabled(newValue)
            }))
                .labelsHidden()
                .accessibilityLabel(SkillL10n.string("Enabled") + " · " + descriptor.composerDisplayTitle)
                .accessibilityIdentifier("hanlin-skill-center-toggle-\(skillID.rawValue)")
        }
        .padding(.vertical, 2)
        .task(id: loadID) {
            guard !Task.isCancelled else { return }
            operation?.cancel()
            await refreshCompatibility()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { localRefreshID = UUID() }
        }
        .onReceive(NotificationCenter.default.publisher(for: RuntimeAvailabilityStore.didChangeNotification)
            .receive(on: DispatchQueue.main)) { _ in
            if compatibility.runtimeAvailabilityDidChange() { localRefreshID = UUID() }
        }
        .onDisappear {
            operation?.cancel()
            compatibility.invalidate()
        }
        .sheet(item: $remediation, onDismiss: { localRefreshID = UUID() }) { destination in
            NavigationStack {
                manager(for: destination.manager)
                    .safeAreaInset(edge: .top) {
                        LabeledContent(SkillL10n.string("Skill requirements"), value: destination.target)
                            .textSelection(.enabled)
                            .padding()
                            .accessibilityValue(destination.target)
                            .accessibilityIdentifier("hanlin-skill-remediation-target")
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(SkillL10n.string("Close")) { remediation = nil }
                        }
                    }
            }
        }
    }

    private var compatibilityMenu: some View {
        Menu {
            if let error = compatibility.errorMessage { Text(error) }
            ForEach(compatibility.entries) { entry in
                Menu {
                    Text(SkillL10n.string("Status") + " · " + entry.status)
                    if let engine = entry.action.engine {
                        Text(SkillRuntimeRequirements.kind(engine)?.rawValue ?? engine.rawValue)
                    }
                    if let plan = entry.plan {
                        Text(SkillL10n.string("Source") + " · " + String(plan.action.sourceFingerprint.prefix(12)))
                    }
                    let lastTest = entry.plan?.lastTest?.evidence.observedAt
                    Text(SkillL10n.string("Last tested") + " · "
                         + (lastTest?.formatted(date: .abbreviated, time: .shortened) ?? SkillL10n.string("Not recorded")))
                    if let error = entry.errorMessage { Text(error) }
                    ForEach(entry.plan?.missingRequirements ?? [], id: \.id) { requirement in
                        Text(requirement.key.name)
                    }
                    Button(SkillL10n.string(entry.action.path == nil ? "Check compatibility" : "Start engine and recheck")) {
                        operation?.cancel()
                        operation = Task { @MainActor in await refreshCompatibility(recheck: entry.action) }
                    }
                    .accessibilityIdentifier("hanlin-skill-center-recheck-\(skillID.rawValue)-\(entry.action.path ?? "instructions")")
                    ForEach(entry.remediation, id: \.self) { handle in
                        Button {
                            remediation = RemediationDestination(manager: handle.manager, target: handle.target)
                        } label: {
                            Label(managerTitle(handle.manager) + " · " + handle.target, systemImage: "shippingbox")
                        }
                        .accessibilityIdentifier("hanlin-skill-center-remediation-\(skillID.rawValue)-\(handle.requirementID)")
                    }
                } label: {
                    Text(entry.action.path ?? SkillL10n.string("Instructions"))
                }
            }
            if !compatibility.installHints.isEmpty {
                Section(SkillL10n.string("Suggested installation")) {
                    ForEach(Array(compatibility.installHints.enumerated()), id: \.offset) { index, hint in
                        if let manager = SkillCenterCompatibilityPresentation.manager(for: hint) {
                            Button {
                                remediation = RemediationDestination(manager: manager, target: hint.target)
                            } label: {
                                Label(managerTitle(manager) + " · " + hint.target, systemImage: "shippingbox")
                            }
                            .accessibilityIdentifier("hanlin-skill-center-install-suggestion-\(skillID.rawValue)-\(hint.kind)-\(index)")
                        } else {
                            Text((hint.label ?? hint.kind) + " · " + hint.target)
                        }
                    }
                }
            }
        } label: {
            Label(SkillL10n.string("Check compatibility"), systemImage: "ellipsis.circle")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .disabled(!isEnabled || compatibility.entries.isEmpty)
        .accessibilityLabel(SkillL10n.string("Check compatibility") + " · " + descriptor.composerDisplayTitle)
        .accessibilityIdentifier("hanlin-skill-center-compatibility-actions-\(skillID.rawValue)")
    }

    private func refreshCompatibility(recheck action: SkillCenterCompatibilityPresentation.Action? = nil) async {
        let identity = loadID
        let selectedSkillID = skillID
        guard !HanlinSkillCatalog.shared.isInlineSystemInstruction(selectedSkillID) else {
            compatibility.invalidate()
            return
        }
        await compatibility.refresh(
            isEnabled: isEnabled,
            discover: {
                let resources = try HanlinSkillCatalog.shared.sourceResourceURLs(for: selectedSkillID, store: .shared)
                let scripts = resources.compactMap { path, _ -> SkillCenterCompatibilityPresentation.Action? in
                    guard let engine = SkillRuntimeRequirements.suggestedEngine(path: path) else { return nil }
                    return .init(path: path, engine: engine)
                }
                return [.init(path: nil, engine: nil)] + scripts
            },
            recheck: action,
            performRecheck: { action in
                _ = try await SkillRuntimeService.shared.recheck(skillID: selectedSkillID, path: action.path, engine: action.engine)
            },
            loadPlan: { action in
                try await SkillRuntimeService.shared.plan(skillID: selectedSkillID, path: action.path, engine: action.engine)
            },
            loadPolicy: {
                await SkillRuntimeService.shared.policyReport(skillID: selectedSkillID)
            },
            isCurrent: {
                loadID == identity && SkillStore.shared.isSkillEnabled(id: selectedSkillID)
            },
            requestPassiveRefresh: { localRefreshID = UUID() }
        )
    }

    private struct RemediationDestination: Identifiable {
        let manager: SkillRuntimeContract.RemediationHandle.Manager
        let target: String
        var id: String { manager.rawValue + ":" + target }
    }

    private func managerTitle(_ manager: SkillRuntimeContract.RemediationHandle.Manager) -> String {
        switch manager {
        case .nodePackages: RuntimeL10n.string("Node.js packages")
        case .pythonPackages: RuntimeL10n.string("Python packages")
        case .runtimeManager: RuntimeL10n.string("Runtime diagnostics")
        }
    }

    @ViewBuilder
    private func manager(for manager: SkillRuntimeContract.RemediationHandle.Manager) -> some View {
        switch manager {
        case .nodePackages: NodePackagesView()
        case .pythonPackages: PythonPackagesView()
        case .runtimeManager: RuntimeCenterView()
        }
    }
}
