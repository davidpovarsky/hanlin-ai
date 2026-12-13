import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HanlinLocalization
import HanlinHostContracts
import HanlinPlatformContracts

enum HanlinAgentEditorText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AgentProfiles", bundle: HanlinLocalization.bundle)
    }

    static func exposure(_ value: HanlinAgentToolExposure) -> String {
        switch value {
        case .direct: string("Direct")
        case .deferred: string("Discover when needed")
        case .disabled: string("Disabled")
        }
    }

    static func memory(_ value: HanlinAgentMemoryScope) -> String {
        switch value {
        case .conversation: string("This conversation")
        case .agent: string("This agent")
        case .shared: string("Shared workspace")
        case .off: string("Off")
        }
    }

    static func home(_ value: HanlinAgentHomeConfiguration.Kind) -> String {
        switch value {
        case .standard: string("Standard")
        case .starterPrompts: string("Conversation starters")
        case .openUI: string("Interactive page")
        case .miniApp: string("MiniApp")
        }
    }
}

/// A review keeps the exact original profile/history/draft it displayed.
struct HanlinAgentEditorHistorySelection: Equatable {
    let profileID: UUID
    let profileRevision: Int
    let historyRevision: UInt64
    let draftID: UUID?
    let draftRevision: UInt64?

    init(current: HanlinAgentProfile, history: HanlinAgentProfileHistory) {
        profileID = current.id
        profileRevision = current.revision
        historyRevision = history.revision
        draftID = history.draft?.id
        draftRevision = history.draft?.revision
    }
}

@MainActor
struct HanlinAgentEditorHistoryActions {
    let prepare: (HanlinAgentEditorHistorySelection) throws -> HanlinAgentProfileHistory
    let didSave: (HanlinAgentProfile, HanlinAgentProfileHistory) -> Void
    let persistDraft: () throws -> Void
}

/// The picker uses row IDs; profiles retain the original provider/model reference.
@MainActor
enum HanlinAgentEditorFallbackModelSelection {
    static func binding(reference: Binding<HanlinModelReference?>, models: [AllModels]) -> Binding<UUID?> {
        Binding(
            get: {
                guard let selected = reference.wrappedValue else { return nil }
                return models.first {
                    $0.identity == "model" && $0.company == selected.provider
                        && restoreBaseModelName(from: $0.name ?? "")
                            == restoreBaseModelName(from: selected.modelID)
                }?.id
            },
            set: { id in
                reference.wrappedValue = models.first { $0.id == id }.map {
                    HanlinModelReference(provider: $0.company ?? "",
                        modelID: restoreBaseModelName(from: $0.name ?? ""))
                }
            })
    }
}

struct HanlinAgentProfileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    @MainActor
    init(profile: HanlinAgentProfile) throws {
        // The original codec also persists profiles. Enforce credential-free
        // sharing at this boundary without rewriting stored configuration.
        try Self.requireShareable(profile)
        data = try profile.exportedData()
    }

    @MainActor
    private static func requireShareable(_ profile: HanlinAgentProfile) throws {
        if let finding = try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).first(where: \.blocksSave) {
            throw HanlinAgentProfileError.invalid(finding.explanation)
        }
        // Team profiles carry the same editable instructions as their parent.
        for team in profile.teams {
            for member in team.members {
                if let child = member.dynamicProfile { try requireShareable(child) }
            }
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        _ = try HanlinAgentProfile.imported(from: data)
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Keep the actual edit, including a trailing newline, while publishing only
/// durable references. Echoing the array must not erase the next empty line.
struct HanlinAgentLineListField: View {
    let title: String
    @Binding var values: [String]
    @State private var text: String

    init(title: String, values: Binding<[String]>) {
        self.title = title
        _values = values
        _text = State(initialValue: values.wrappedValue.joined(separator: "\n"))
    }
    private static func lines(_ text: String) -> [String] {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    var body: some View {
        TextEditor(text: $text)
            .frame(minHeight: 100)
            .accessibilityLabel(title)
            .onChange(of: text) { _, newValue in values = Self.lines(newValue) }
            .onChange(of: values) { _, newValue in
                if Self.lines(text) != newValue { text = newValue.joined(separator: "\n") }
            }
    }
}

/// Invalid native text is visibly retained. It never turns into an unbounded
/// execution setting or silently changes the previously selected value.
struct HanlinAgentOptionalNumberField: View {
    let title: String
    let key: String
    let integer: Bool
    let positive: Bool
    let placeholder: String?
    @Binding var value: Double?
    let validity: (String, Bool) -> Void
    @State private var text: String
    @State private var invalid = false
    @Environment(\.locale) private var locale

    init(_ title: String, key: String, value: Binding<Double?>, integer: Bool = false,
         positive: Bool = true, placeholder: String? = nil, validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self.integer = integer; self.positive = positive; self.placeholder = placeholder
        self._value = value; self.validity = validity
        _text = State(initialValue: value.wrappedValue.map { $0.formatted(.number.grouping(.never).precision(.significantDigits(1...17))) } ?? "")
    }

    private func edit(_ raw: String) {
        text = raw
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            value = nil; invalid = false; validity(key, true); return
        }
        guard let number = try? Double(raw, format: .number.locale(locale), lenient: false),
              number.isFinite, !positive || number > 0,
              !integer || (number.rounded(.towardZero) == number && Int(exactly: number) != nil) else {
            invalid = true; validity(key, false); return
        }
        invalid = false; validity(key, true); value = number
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) {
                TextField(placeholder ?? HanlinAgentEditorText.string("No user limit"), text: Binding(get: { text }, set: edit))
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numbersAndPunctuation)
                    .accessibilityIdentifier("hanlin-agent-number-" + key)
            }
            if invalid {
                Text(HanlinAgentEditorText.string(integer ? (positive ? "Enter a positive whole number or leave empty." : "Enter a whole number or leave empty.") : "Enter a valid number or leave empty."))
                    .font(.caption).foregroundStyle(.red)
            }
        }
        .onChange(of: value) { _, newValue in
            guard !invalid else { return }
            let parsed = try? Double(text, format: .number.locale(locale), lenient: false)
            if parsed != newValue {
                text = newValue.map { $0.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale)) } ?? ""
            }
        }
    }
}

struct HanlinAgentJSONField: View {
    let title: String
    let key: String
    @Binding var value: HanlinJSONValue?
    let requiredObject: Bool
    let validity: (String, Bool) -> Void
    @State private var text: String
    @State private var invalid = false

    init(_ title: String, key: String, value: Binding<HanlinJSONValue?>,
         requiredObject: Bool = false, validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self._value = value
        self.requiredObject = requiredObject; self.validity = validity
        _text = State(initialValue: Self.display(value.wrappedValue))
    }
    private static func display(_ value: HanlinJSONValue?) -> String {
        guard let value, let data = try? value.canonicalJSONData() else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    private func edit(_ raw: String) {
        text = raw
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !requiredObject {
            value = nil; invalid = false; validity(key, true); return
        }
        do {
            let parsed = try HanlinJSONValue.decodeCanonicalJSON(Data(raw.utf8))
            if requiredObject {
                guard case .object = parsed else { throw CocoaError(.propertyListReadCorrupt) }
            }
            value = parsed; invalid = false; validity(key, true)
        } catch { invalid = true; validity(key, false) }
    }
    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.subheadline)
            TextEditor(text: Binding(get: { text }, set: edit))
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 100)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel(title)
                .accessibilityIdentifier("hanlin-agent-json-" + key)
            if invalid {
                Text(HanlinAgentEditorText.string("Enter valid JSON.")).font(.caption).foregroundStyle(.red)
            }
        }
        .onChange(of: value) { _, updated in
            guard !invalid, (try? HanlinJSONValue.decodeCanonicalJSON(Data(text.utf8))) != updated else { return }
            text = Self.display(updated)
        }
    }
}

extension HanlinAgentEditorText {
    static func versionState(_ state: HanlinAgentVersionState?) -> String {
        switch state {
        case .draft: string("Draft version")
        case .published: string("Published version")
        case .archived: string("Archived version")
        case nil: string("State not recorded")
        }
    }

    static func versionField(_ field: String) -> String {
        let labels = [
            "name": "Name", "icon": "Icon", "summary": "Summary", "roles": "Roles",
            "suggestedStarters": "Conversation starters", "instructions": "Instructions",
            "model": "Model", "tools": "Tools", "defaultToolExposure": "Default tool exposure",
            "runtime": "Execution", "freeAPIAccess": "Free Apple API access",
            "appleOperationIDs": "Apple API operations", "knowledgeReferences": "Knowledge",
            "memoryScope": "Memory", "presentationProfileID": "Conversation appearance",
            "presentationProfileVersion": "Presentation version", "home": "Agent Home",
            "children": "Subagents", "teams": "Teams", "workflows": "Workflows",
            "triggers": "Triggers", "toolExports": "Agent as tool"
        ]
        return labels[field].map(string) ?? field
    }

    static func versionValue(_ value: HanlinJSONValue?) -> String {
        guard let value else { return string("Not set") }
        if case let .string(text) = value { return text }
        guard let data = try? value.canonicalJSONData() else { return string("Could not display this value.") }
        return String(decoding: data, as: UTF8.self)
    }
}

private struct HanlinAgentEditorHistorySnapshot {
    let current: HanlinAgentProfile
    let history: HanlinAgentProfileHistory
    let versions: [HanlinAgentProfileVersion]
    var selection: HanlinAgentEditorHistorySelection { .init(current: current, history: history) }
}

private struct HanlinAgentEditorVersionReview: Identifiable {
    let id = UUID()
    let version: HanlinAgentProfileVersion
    let selection: HanlinAgentEditorHistorySelection
    let diff: HanlinAgentProfileDiff
}

@MainActor
struct HanlinAgentVersionHistoryView: View {
    let model: AllModels
    let editorRevision: Int
    let actions: HanlinAgentEditorHistoryActions?
    let onOpenDraft: (HanlinAgentProfile) -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var snapshot: HanlinAgentEditorHistorySnapshot?
    @State private var review: HanlinAgentEditorVersionReview?
    @State private var loadError: String?
    @State private var error: String?

    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }

    var body: some View {
        List {
            if let snapshot {
                Section {
                    ForEach(snapshot.versions) { version in
                        versionRow(version, current: snapshot.current, selection: snapshot.selection)
                    }
                } footer: {
                    Text(text("Version status is a local label. Changing it does not change the active configuration or confirm a test result."))
                }
            } else if let loadError {
                ContentUnavailableView(text("Version history"), systemImage: "clock.arrow.circlepath",
                    description: Text(loadError))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(text("Version history"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-agent-version-history-list")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { refresh() } label: { Label(text("Refresh"), systemImage: "arrow.clockwise") }
                    .accessibilityIdentifier("hanlin-agent-version-history-refresh")
            }
        }
        .task(id: model.agentProfileHistoryJSON) { refresh() }
        .sheet(item: $review) { review in
            NavigationStack {
                HanlinAgentVersionReviewView(review: review,
                    canMutate: actions != nil,
                    canOpenDraft: editorRevision == review.selection.profileRevision,
                    onOpenDraft: { try openDraft(review) },
                    onRestore: { try restore(review) })
            }
        }
        .alert(text("Version history"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func versionRow(_ version: HanlinAgentProfileVersion, current: HanlinAgentProfile,
                            selection: HanlinAgentEditorHistorySelection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text("Revision") + " \(version.profile.revision)").font(.headline)
                    Text(version.profile.name)
                    if version.isCurrent { Text(text("Current saved version")).font(.caption) }
                    Text(HanlinAgentEditorText.versionState(version.metadata?.state))
                        .font(.caption).foregroundStyle(.secondary)
                    if let origin = version.metadata?.restoredFromRevision {
                        Text(text("Restored from revision") + " \(origin)").font(.caption)
                    }
                    if let note = version.metadata?.note, !note.isEmpty {
                        Text(note).font(.caption).textSelection(.enabled)
                    }
                }
                Spacer()
                Menu {
                    ForEach(HanlinAgentVersionState.allCases, id: \.self) { state in
                        Button(HanlinAgentEditorText.versionState(state)) {
                            changeState(state, version: version, current: current, selection: selection)
                        }
                        .disabled(state == version.metadata?.state)
                        .accessibilityIdentifier("hanlin-agent-version-state-\(version.id)-\(state.rawValue)")
                    }
                } label: { Label(text("Change version status"), systemImage: "tag") }
                .disabled(actions == nil)
            }
            Button(text("Compare with current version")) { showReview(version, selection: selection) }
                .accessibilityIdentifier("hanlin-agent-version-compare-\(version.id)")
        }
        .padding(.vertical, 4)
    }

    private func application() throws -> HanlinApplicationContext {
        guard !model.isDeleted, model.modelContext === modelContext,
              let application = HanlinApplicationContextRegistry.context(for: modelContext.container),
              application.modelContainer.mainContext === modelContext else {
            throw HanlinAgentProfileError.invalid(text("Version history is unavailable in this workspace."))
        }
        return application
    }

    private func refresh() {
        do {
            let application = try application()
            let versions = try application.agentVersions(model.id)
            let history = try application.agentVersionHistory(model.id)
            guard let current = versions.first(where: { $0.isCurrent })?.profile,
                  versions.allSatisfy({ $0.historyRevision == history.revision }) else {
                throw HanlinAgentProfileError.revisionConflict
            }
            snapshot = .init(current: current, history: history, versions: versions)
            loadError = nil
        } catch {
            snapshot = nil
            loadError = error.localizedDescription
            self.error = error.localizedDescription
        }
    }

    private func showReview(_ version: HanlinAgentProfileVersion,
                            selection: HanlinAgentEditorHistorySelection) {
        do {
            let application = try application()
            guard try application.agentVersionHistory(model.id).revision == selection.historyRevision else {
                throw HanlinAgentProfileError.revisionConflict
            }
            let diff = try application.compareAgentVersions(model.id,
                from: selection.profileRevision, to: version.profile.revision)
            review = .init(version: version, selection: selection, diff: diff)
        } catch { self.error = error.localizedDescription }
    }

    private func changeState(_ state: HanlinAgentVersionState, version: HanlinAgentProfileVersion,
                             current: HanlinAgentProfile, selection: HanlinAgentEditorHistorySelection) {
        do {
            guard let actions else { throw HanlinHostError.staleContext }
            let application = try application()
            let staged = try actions.prepare(selection)
            let history = try application.setAgentVersionState(state, profileID: model.id,
                revision: version.profile.revision, expectedHistoryRevision: staged.revision,
                note: version.metadata?.note ?? "")
            actions.didSave(current, history)
            refresh()
        } catch { self.error = error.localizedDescription }
    }

    private func openDraft(_ review: HanlinAgentEditorVersionReview) throws {
        guard editorRevision == review.selection.profileRevision else {
            throw HanlinAgentProfileError.revisionConflict
        }
        guard let actions else { throw HanlinHostError.staleContext }
        _ = try application()
        _ = try actions.prepare(review.selection)
        onOpenDraft(review.version.profile)
        try actions.persistDraft()
    }

    private func restore(_ review: HanlinAgentEditorVersionReview) throws {
        guard review.version.profile.revision < review.selection.profileRevision,
              let actions else { throw HanlinAgentProfileError.revisionConflict }
        let application = try application()
        let staged = try actions.prepare(review.selection)
        let current = try application.restoreAgentVersion(profileID: model.id,
            revision: review.version.profile.revision,
            expectedProfileRevision: review.selection.profileRevision,
            expectedHistoryRevision: staged.revision)
        let history = try application.agentVersionHistory(model.id)
        actions.didSave(current, history)
        refresh()
    }
}

@MainActor
private struct HanlinAgentVersionReviewView: View {
    let review: HanlinAgentEditorVersionReview
    let canMutate: Bool
    let canOpenDraft: Bool
    let onOpenDraft: () throws -> Void
    let onRestore: () throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRestore = false
    @State private var confirmsDraft = false
    @State private var error: String?

    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }

    var body: some View {
        List {
            Section {
                LabeledContent(text("Current saved version"), value: review.selection.profileRevision.formatted())
                LabeledContent(text("Selected version"), value: review.version.profile.revision.formatted())
                LabeledContent(text("Version status"),
                    value: HanlinAgentEditorText.versionState(review.version.metadata?.state))
                if let date = review.version.metadata?.recordedAt {
                    LabeledContent(text("Recorded")) { Text(date, style: .date) }
                }
                if let origin = review.version.metadata?.restoredFromRevision {
                    LabeledContent(text("Restored from revision"), value: origin.formatted())
                }
                if let note = review.version.metadata?.note, !note.isEmpty { Text(note).textSelection(.enabled) }
            }
            if review.diff.changes.isEmpty {
                Section { Text(text("No configuration differences.")) }
            }
            ForEach(review.diff.changes, id: \.field) { change in
                Section(HanlinAgentEditorText.versionField(change.field)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(text("Current value")).font(.caption).foregroundStyle(.secondary)
                        Text(HanlinAgentEditorText.versionValue(change.before)).textSelection(.enabled)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(text("Selected version value")).font(.caption).foregroundStyle(.secondary)
                        Text(HanlinAgentEditorText.versionValue(change.after)).textSelection(.enabled)
                    }
                }
            }
            Section {
                Button(text("Restore this version")) { confirmsRestore = true }
                    .disabled(!canMutate || review.version.isCurrent)
                    .accessibilityIdentifier("hanlin-agent-restore-\(review.version.profile.revision)")
            } footer: {
                Text(text("Restore creates a new active version with its original revision recorded. Your saved editor draft is preserved."))
            }
            Section {
                Button(text("Open as draft")) { confirmsDraft = true }
                    .disabled(!canMutate || !canOpenDraft)
                    .accessibilityIdentifier("hanlin-agent-version-open-draft-\(review.version.profile.revision)")
            } footer: {
                Text(text(canOpenDraft
                    ? "Opening a version replaces the editor draft. Further edits are saved as an ordinary version, without restore lineage."
                    : "Your draft is based on an older active version. Discard it in the editor before opening another version as a draft."))
            }
        }
        .navigationTitle(text("Compare versions"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-agent-version-comparison")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Close")) { dismiss() }
            }
        }
        .confirmationDialog(text("agent_profiles_restore_confirmation_title"), isPresented: $confirmsRestore, titleVisibility: .visible) {
            Button(text("Restore revision") + " \(review.version.profile.revision)") { perform(onRestore) }
            Button(text("Cancel"), role: .cancel) {}
        } message: {
            Text(text("This changes the active configuration immediately. Existing saved versions and your editor draft are preserved."))
        }
        .confirmationDialog(text("Replace the editor draft?"), isPresented: $confirmsDraft, titleVisibility: .visible) {
            Button(text("Open as draft")) { perform(onOpenDraft) }
            Button(text("Cancel"), role: .cancel) {}
        } message: {
            Text(text("The selected version replaces the values in the editor. The active configuration changes only when you save the agent."))
        }
        .alert(text("Version history"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
