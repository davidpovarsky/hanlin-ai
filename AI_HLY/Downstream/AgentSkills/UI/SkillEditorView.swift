import Foundation
import HanlinLocalization
import HanlinSkillFormat
import SwiftUI
import HanlinPlatformContracts

private enum SkillEditorSaveGuardL10n {
    static func string(_ key: String) -> String {
        HanlinLocalization.bundle.localizedString(forKey: key, value: nil, table: "SkillEditorSaveGuard")
    }
}

enum SkillEditorMode: Identifiable {
    case create
    case editCustom(StoredSkillRecord)
    case editOverride(baseSkill: HanlinSkillDescriptor, existingOverride: StoredSkillRecord?)

    var id: String {
        switch self {
        case .create: return "create"
        case .editCustom(let record): return "editCustom:\(record.descriptor.id.rawValue)"
        case .editOverride(let base, _): return "editOverride:\(base.id.rawValue)"
        }
    }
}

@MainActor
struct SkillEditorView: View {
    let mode: SkillEditorMode
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.hanlinSkillTools) private var availableTools

    @State private var rawID: String = ""
    @State private var title: String = ""
    @State private var summary: String = ""
    @State private var instructions: String = ""
    @State private var selectedTools: Set<String> = []
    @State private var preferredToolsText: String = ""
    @State private var triggerHintsText: String = ""
    @State private var keywordsText: String = ""
    @State private var errorMessage: String? = nil
    @State private var openingSnapshot: SkillEditorSaveGuard.Snapshot?
    @State private var hasSaveConflict = false

    init(mode: SkillEditorMode, onSaved: @escaping () -> Void = {}) {
        self.mode = mode
        self.onSaved = onSaved
        let initial = Self.openingContent(for: mode)
        // Both the visible draft and its source comparison are retained State.
        // SwiftUI reinitialization must not pair new source bytes with old fields.
        _openingSnapshot = State(initialValue: initial.snapshot)
        _rawID = State(initialValue: initial.descriptor?.id.rawValue ?? "")
        _title = State(initialValue: initial.descriptor?.title.preferredValue() ?? "")
        _summary = State(initialValue: initial.descriptor?.summary.preferredValue() ?? "")
        let bodyText: String
        if let descriptor = initial.descriptor, case .inline(let text) = descriptor.instructions { bodyText = text }
        else { bodyText = "" }
        _instructions = State(initialValue: bodyText)
        _selectedTools = State(initialValue: Set(initial.descriptor?.preferredToolIDs ?? []))
        _preferredToolsText = State(initialValue: initial.descriptor?.preferredToolIDs.joined(separator: ", ") ?? "")
        _triggerHintsText = State(initialValue: initial.descriptor?.triggerHints.joined(separator: ", ") ?? "")
        _keywordsText = State(initialValue: initial.descriptor?.keywords.joined(separator: ", ") ?? "")
    }

    private static func openingContent(for mode: SkillEditorMode) -> (descriptor: HanlinSkillDescriptor?, snapshot: SkillEditorSaveGuard.Snapshot?) {
        switch mode {
        case .create:
            return (nil, nil)
        case .editCustom(let record):
            return (record.descriptor, snapshot(id: record.id, kind: .custom,
                document: record.isOverride ? nil : record.markdownDocument,
                descriptor: record.descriptor, exists: true))
        case .editOverride(let baseSkill, let existing):
            // A same-ID custom record is not an override source. The detail
            // screen can supply that record while the original override wins.
            if let existing, existing.isOverride, existing.id == baseSkill.id {
                return (existing.descriptor, snapshot(id: baseSkill.id, kind: .userOverride,
                    document: existing.markdownDocument, descriptor: existing.descriptor, exists: true))
            }
            let current = currentContent(id: baseSkill.id, kind: .userOverride)
            return (current.descriptor ?? baseSkill, current.snapshot)
        }
    }

    private static func snapshot(id: HanlinSkillID, kind: SkillEditorSaveGuard.SourceKind,
                                 document: SkillMarkdownDocument?, descriptor: HanlinSkillDescriptor?,
                                 exists: Bool) -> SkillEditorSaveGuard.Snapshot {
        let identity = SkillEditorSaveGuard.SourceIdentity(skillID: id.rawValue, kind: kind)
        guard exists else { return .init(identity: identity, content: .absent) }
        guard let document, let descriptor, descriptor.id == id,
              case .inline(let body) = descriptor.instructions,
              Data(document.name.utf8) == Data(id.rawValue.utf8),
              Data(document.displayTitle.utf8) == Data(descriptor.title.preferredValue().utf8),
              Data(document.description.utf8) == Data(descriptor.summary.preferredValue().utf8),
              Data(document.instructionBody.utf8) == Data(body.utf8),
              let descriptorBytes = try? SkillEditorSaveGuard.descriptorBytes(descriptor) else {
            return .init(identity: identity, content: .unavailable)
        }
        return .init(identity: identity, content: .present(document: document.originalSource, descriptor: descriptorBytes))
    }

    private static func currentContent(id: HanlinSkillID, kind: SkillEditorSaveGuard.SourceKind)
        -> (descriptor: HanlinSkillDescriptor?, snapshot: SkillEditorSaveGuard.Snapshot) {
        let store = SkillStore.shared
        let descriptor: HanlinSkillDescriptor?
        let exists: Bool
        switch kind {
        case .custom:
            descriptor = store.allCustomSkillDescriptors().first { $0.id == id }
            exists = store.directoryURL(for: id) != nil
        case .userOverride:
            descriptor = store.overrideDescriptor(for: id)
            exists = store.hasOverride(for: id)
        }
        let document = store.markdownDocument(for: id, isOverride: kind == .userOverride)
        return (descriptor, snapshot(id: id, kind: kind, document: document, descriptor: descriptor,
                                     exists: exists || descriptor != nil || document != nil))
    }

    private func identifierIsOccupied(_ rawID: String) -> Bool {
        guard let id = try? HanlinSkillID(validating: rawID) else { return false }
        return SkillEditorSaveGuard.identifierIsOccupied(rawID,
            installedIDs: HanlinSkillCatalog.shared.allInstalledSkills().map { $0.id.rawValue },
            hasStoredSource: SkillStore.shared.directoryURL(for: id) != nil)
    }

    private func reloadLatestSkill() {
        let id: HanlinSkillID
        let kind: SkillEditorSaveGuard.SourceKind
        switch mode {
        case .create: return
        case .editCustom(let record): id = record.id; kind = .custom
        case .editOverride(let baseSkill, _): id = baseSkill.id; kind = .userOverride
        }
        let current = Self.currentContent(id: id, kind: kind)
        guard case .present = current.snapshot.content, let descriptor = current.descriptor else {
            errorMessage = SkillEditorSaveGuardL10n.string(current.snapshot.content == .absent
                ? "This Skill is no longer available. Your draft is still in this editor."
                : "The Skill source could not be read. Your draft is still in this editor.")
            return
        }
        rawID = descriptor.id.rawValue
        title = descriptor.title.preferredValue()
        summary = descriptor.summary.preferredValue()
        if case .inline(let text) = descriptor.instructions { instructions = text }
        selectedTools = Set(descriptor.preferredToolIDs)
        preferredToolsText = descriptor.preferredToolIDs.joined(separator: ", ")
        triggerHintsText = descriptor.triggerHints.joined(separator: ", ")
        keywordsText = descriptor.keywords.joined(separator: ", ")
        openingSnapshot = current.snapshot
        hasSaveConflict = false
        errorMessage = nil
    }

    private var availableCanonicalTools: [HanlinSkillToolReference] {
        availableTools().sorted(by: { $0.name < $1.name })
    }

    private var idValidationError: String? {
        let trimmed = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return SkillL10n.string("Identifier is required.") }
        guard (try? HanlinSkillID(validating: trimmed)) != nil else {
            return SkillL10n.string("Invalid Skill ID: use lowercase letters, numbers, hyphens, and underscores.")
        }
        if case .create = mode {
            if identifierIsOccupied(trimmed) {
                return SkillL10n.format("Skill '%@' already exists. Edit or override it instead.", trimmed)
            }
        }
        return nil
    }

    private var titleValidationError: String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return SkillL10n.string("Title is required.")
        }
        return nil
    }

    static let knownSystemToolNames: Set<String> = [
        "save_memory", "retrieve_memory", "update_memory",
        "search_calendar_and_reminders", "write_system_event", "manage_calendar",
        "query_location", "get_current_location", "search_nearby_locations", "get_route",
        "query_weather",
        "search_online", "read_web_page", "search_arxiv_papers", "extract_remote_file_content",
        "search_knowledge_bag", "create_knowledge_document",
        "create_canvas", "edit_canvas",
        "create_web_view", "execute_remote_python_code", "execute_python_code",
        "fetch_step_details", "fetch_energy_details", "fetch_nutrition_details", "make_nutrition_data"
    ]

    private var allAvailableToolNames: Set<String> {
        var names = Set(availableCanonicalTools.map(\.name))
#if !HANLIN_ASSISTANT_CAPABILITIES_SDK
        names.formUnion(Self.knownSystemToolNames)
#endif
        return names
    }

    static func validatePreferredToolAliases(_ aliasesString: String, against availableAliases: Set<String>) -> [String] {
        let tools = aliasesString
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return tools.filter { !availableAliases.contains($0) }
    }

    private var unknownToolAliases: [String] {
        Self.validatePreferredToolAliases(preferredToolsText, against: allAvailableToolNames)
    }

    private var toolValidationError: String? {
        let unknown = unknownToolAliases
        if !unknown.isEmpty {
            return SkillL10n.format("Unknown canonical tool(s): %@. Please select or enter valid canonical tools.", unknown.joined(separator: ", "))
        }
        return nil
    }

    private var isFormValid: Bool {
        idValidationError == nil && titleValidationError == nil && toolValidationError == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error = errorMessage {
                    Section {
                        Text(error)
                            .foregroundColor(.red)
                            .font(HanlinTypography.footnote)
                            .accessibilityIdentifier("hanlin-skill-editor-save-error")
                        if hasSaveConflict {
                            Text(SkillEditorSaveGuardL10n.string("Reloading replaces this draft with the latest saved Skill."))
                                .font(HanlinTypography.footnote)
                            Button(SkillEditorSaveGuardL10n.string("Reload and replace draft")) {
                                reloadLatestSkill()
                            }
                            .accessibilityIdentifier("hanlin-skill-editor-reload-latest")
                        }
                    }
                }

                Section(header: Text(SkillL10n.string("Identifier"))) {
                    if case .create = mode {
                        TextField(hanlin: "my-skill-id", text: $rawID)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .accessibilityIdentifier("hanlin-skill-editor-id-input")
                        if let err = idValidationError {
                            Text(err)
                                .foregroundColor(.red)
                                .font(HanlinTypography.caption)
                                .accessibilityIdentifier("hanlin-skill-editor-id-error")
                        }
                    } else {
                        Text(rawID)
                            .foregroundColor(.secondary)
                            .accessibilityIdentifier("hanlin-skill-editor-id-value")
                    }
                }

                Section(header: Text(SkillL10n.string("Title"))) {
                    TextField(SkillL10n.string("Title"), text: $title)
                        .accessibilityIdentifier("hanlin-skill-editor-name-input")
                    if let err = titleValidationError {
                        Text(err)
                            .foregroundColor(.red)
                            .font(HanlinTypography.caption)
                            .accessibilityIdentifier("hanlin-skill-editor-name-error")
                    }
                }

                Section(header: Text(SkillL10n.string("Description"))) {
                    TextField(SkillL10n.string("Description"), text: $summary, axis: .vertical)
                        .lineLimit(2...4)
                        .accessibilityIdentifier("hanlin-skill-editor-desc-input")
                }

                Section(header: Text(SkillL10n.string("Instructions"))) {
                    TextEditor(text: $instructions)
                        .frame(minHeight: 180)
                        .font(HanlinTypography.body)
                        .accessibilityIdentifier("hanlin-skill-editor-instructions-input")
                }

                Section(header: Text(SkillL10n.string("Preferred Canonical Tools"))) {
                    let entries = availableCanonicalTools
                    if entries.isEmpty {
                        Text(SkillL10n.string("No canonical tools registered."))
                            .font(HanlinTypography.footnote)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(entries) { entry in
                            Button {
                                toggleTool(entry.name)
                            } label: {
                                HStack {
                                    SkillToolLabel(tool: entry.presentation)
                                    Spacer()
                                    if selectedTools.contains(entry.name) {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.accentColor)
                                            .bold()
                                    }
                                }
                            }
                            .accessibilityIdentifier("hanlin-skill-editor-tool-\(entry.name)")
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(SkillL10n.string("Tool Aliases (comma-separated)"))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.secondary)
                        TextField(hanlin: "tool_a, tool_b", text: $preferredToolsText)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .accessibilityIdentifier("hanlin-skill-editor-tools-input")
                            .onChange(of: preferredToolsText) { _, newText in
                                syncToolsFromText(newText)
                            }
                        if let err = toolValidationError {
                            Text(err)
                                .foregroundColor(.red)
                                .font(HanlinTypography.caption)
                                .accessibilityIdentifier("hanlin-skill-editor-tools-error")
                        }
                    }
                }

                Section(header: Text(SkillL10n.string("Trigger Hints (comma-separated)"))) {
                    TextField(hanlin: "hint1, hint2", text: $triggerHintsText)
                }

                Section(header: Text(SkillL10n.string("Keywords (comma-separated)"))) {
                    TextField(hanlin: "keyword1, keyword2", text: $keywordsText)
                }
            }
            .accessibilityIdentifier("hanlin-skill-editor-form")
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(SkillL10n.string("Cancel")) {
                        dismiss()
                    }
                    .accessibilityIdentifier("hanlin-skill-editor-cancel-button")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(SkillL10n.string("Save")) {
                        save()
                    }
                    .bold()
                    .disabled(!isFormValid || hasSaveConflict)
                    .accessibilityIdentifier("hanlin-skill-editor-save-button")
                }
            }
        }
    }

    private var navTitle: String {
        switch mode {
        case .create: return SkillL10n.string("Create Skill")
        case .editCustom: return SkillL10n.string("Edit Skill")
        case .editOverride: return SkillL10n.string("Customize (Override)")
        }
    }

    private func toggleTool(_ name: String) {
        if selectedTools.contains(name) {
            selectedTools.remove(name)
        } else {
            selectedTools.insert(name)
        }
        preferredToolsText = selectedTools.sorted().joined(separator: ", ")
    }

    private func syncToolsFromText(_ text: String) {
        let tools = text
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        selectedTools = Set(tools)
    }

    private func save() {
        errorMessage = nil
        if let err = toolValidationError {
            errorMessage = err
            return
        }
        let trimmedID = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let skillID = try? HanlinSkillID(validating: trimmedID) else {
            errorMessage = SkillL10n.format("Invalid Skill ID '%@'. Use lowercase alphanumeric, dashes or underscores.", trimmedID)
            return
        }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty {
            errorMessage = SkillL10n.string("Title cannot be empty.")
            return
        }

        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveSummary = trimmedSummary.isEmpty ? trimmedTitle : trimmedSummary
        let trimmedInstructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)

        let tools = Array(selectedTools).sorted()

        let hints = triggerHintsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let keywords = keywordsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        do {
            switch mode {
            case .create:
                try SkillEditorSaveGuard.requireAvailableIdentifier(trimmedID,
                    installedIDs: HanlinSkillCatalog.shared.allInstalledSkills().map { $0.id.rawValue },
                    hasStoredSource: SkillStore.shared.directoryURL(for: skillID) != nil)
                try SkillStore.shared.saveCustomSkill(
                    id: skillID, title: trimmedTitle, description: effectiveSummary,
                    instructions: trimmedInstructions, preferredToolIDs: tools,
                    triggerHints: hints, keywords: keywords)
            case .editCustom:
                guard let openingSnapshot else { throw SkillEditorSaveGuard.Conflict.unavailableSource }
                try SkillEditorSaveGuard.save(expected: openingSnapshot,
                    current: Self.currentContent(id: skillID, kind: .custom).snapshot) {
                    try SkillStore.shared.saveCustomSkill(
                        id: skillID, title: trimmedTitle, description: effectiveSummary,
                        instructions: trimmedInstructions, preferredToolIDs: tools,
                        triggerHints: hints, keywords: keywords)
                }
            case .editOverride(let baseSkill, _):
                guard let openingSnapshot else { throw SkillEditorSaveGuard.Conflict.unavailableSource }
                try SkillEditorSaveGuard.save(expected: openingSnapshot,
                    current: Self.currentContent(id: skillID, kind: .userOverride).snapshot) {
                    try SkillStore.shared.createOrUpdateOverride(
                        for: baseSkill, newTitle: trimmedTitle, newDescription: effectiveSummary,
                        newInstructions: trimmedInstructions, preferredToolIDs: tools,
                        triggerHints: hints, keywords: keywords)
                }
            }
            onSaved()
            dismiss()
        } catch let conflict as SkillEditorSaveGuard.Conflict {
            switch conflict {
            case .identifierCollision:
                errorMessage = SkillL10n.format("Skill '%@' already exists. Edit or override it instead.", trimmedID)
            case .changedSource:
                hasSaveConflict = true
                errorMessage = SkillEditorSaveGuardL10n.string("This Skill changed since editing began. Your draft is still in this editor.")
            case .unavailableSource:
                hasSaveConflict = true
                errorMessage = SkillEditorSaveGuardL10n.string("The Skill source could not be read. Your draft is still in this editor.")
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
