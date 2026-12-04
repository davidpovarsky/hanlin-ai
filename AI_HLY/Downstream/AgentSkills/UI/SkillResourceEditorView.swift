import SwiftUI
import HanlinLocalization

enum SkillResourceEditingText {
    static func string(_ key: String) -> String {
        HanlinLocalization.bundle.localizedString(forKey: key, value: nil, table: "SkillResourceEditing")
    }

    static func message(_ error: Error) -> String {
        switch error {
        case SkillResourceDraft.Failure.invalidPath:
            string("Enter a valid resource path inside this Skill.")
        case SkillResourceDraft.Failure.unavailableSource:
            string("The resource could not be read. Your draft is kept.")
        case SkillResourceDraft.Failure.invalidUTF8:
            string("This file is not valid UTF-8 text. Its original bytes have not been changed.")
        case SkillResourceDraft.Failure.changedSource:
            string("The Skill or resource changed. Your draft is kept. Reload the resource, or cancel and reopen the Skill if it was replaced.")
        case SkillResourceDraft.Failure.existingResource:
            string("A resource already exists at this path. Choose another path or edit it from the resource list.")
        case SkillResourceDraft.Failure.packageMetadata:
            string("SKILL.md and hanlin.json are package metadata. Use Edit Skill for instructions and settings.")
        default:
            error.localizedDescription
        }
    }
}

/// A single presentation for the existing Add/Edit actions. The supplied
/// callbacks keep all path resolution and mutations in the original SkillStore.
@MainActor
struct SkillResourceEditorView: View {
    let request: SkillResourceDraft.Request
    let presentedSkillID: String
    private let load: @MainActor (SkillResourceDraft.Request) async throws -> SkillResourceDraft.Loaded
    private let save: @MainActor (SkillResourceDraft.Request, SkillResourceDraft.Loaded?, String, String) throws -> Void
    private let onSaved: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var opening: SkillResourceDraft.Request
    @State private var loaded: SkillResourceDraft.Loaded?
    @State private var relativePath: String
    @State private var content = ""
    @State private var loadID: UUID?
    @State private var errorMessage: String?
    @State private var requiresReload = false

    init(request: SkillResourceDraft.Request, presentedSkillID: String,
         load: @escaping @MainActor (SkillResourceDraft.Request) async throws -> SkillResourceDraft.Loaded,
         save: @escaping @MainActor (SkillResourceDraft.Request, SkillResourceDraft.Loaded?, String, String) throws -> Void,
         onSaved: @escaping @MainActor () -> Void) {
        self.request = request
        self.presentedSkillID = presentedSkillID
        self.load = load
        self.save = save
        self.onSaved = onSaved
        _opening = State(initialValue: request)
        _relativePath = State(initialValue: request.path ?? "")
        _loadID = State(initialValue: request.path == nil ? nil : UUID())
    }

    private var isCreating: Bool { opening.path == nil }
    private var isLoading: Bool { loadID != nil }
    private var isCurrentPresentation: Bool {
        request.id == opening.id && presentedSkillID.utf8.elementsEqual(opening.source.skillID.utf8)
    }
    private var canSave: Bool {
        isCurrentPresentation && !isLoading && !requiresReload
            && (isCreating ? !relativePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : loaded != nil)
    }
    private func text(_ key: String) -> String { SkillResourceEditingText.string(key) }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                            .accessibilityIdentifier("hanlin-skill-resource-editor-error")
                        if !isCreating, isCurrentPresentation {
                            if loaded != nil {
                                Text(text("Reloading replaces this draft with the latest resource text."))
                                    .font(.footnote)
                            }
                            Button(text(loaded == nil ? "Retry loading" : "Reload and replace draft")) {
                                loadID = UUID()
                            }
                            .disabled(isLoading)
                            .accessibilityIdentifier("hanlin-skill-resource-reload")
                        }
                    }
                }
                Section(text("Resource Relative Path")) {
                    if isCreating {
                        TextField("references/guide.md", text: $relativePath)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityIdentifier("hanlin-skill-resource-path-input")
                    } else {
                        Text(verbatim: relativePath).font(.body.monospaced())
                            .textSelection(.enabled)
                    }
                }
                if isLoading {
                    Section {
                        ProgressView(text("Loading resource…"))
                            .accessibilityIdentifier("hanlin-skill-resource-loading")
                    }
                } else if isCreating || loaded != nil {
                    Section(text("Content")) {
                        TextEditor(text: $content)
                            .font(.body.monospaced())
                            .frame(minHeight: 220)
                            .accessibilityIdentifier(isCreating
                                ? "hanlin-skill-resource-content-input"
                                : "hanlin-skill-resource-edit-content-input")
                    }
                    if let loaded {
                        Section {
                            LabeledContent(text("Loaded size"),
                                value: ByteCountFormatter.string(fromByteCount: Int64(loaded.bytes.count), countStyle: .file))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(text(isCreating ? "Add Resource" : "Edit Resource"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("Cancel")) {
                        loadID = nil
                        dismiss()
                    }
                    .accessibilityIdentifier(isCreating
                        ? "hanlin-skill-resource-cancel"
                        : "hanlin-skill-detail-edit-resource-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Save")) { saveDraft() }
                        .bold().disabled(!canSave)
                        .accessibilityIdentifier(isCreating
                            ? "hanlin-skill-resource-save-button"
                            : "hanlin-skill-detail-save-edit-resource-button")
                }
            }
        }
        .task(id: loadID) {
            guard let currentLoad = loadID, !isCreating, isCurrentPresentation else { return }
            errorMessage = nil
            defer { if loadID == currentLoad { loadID = nil } }
            do {
                let result = try await load(opening)
                try Task.checkCancellation()
                guard loadID == currentLoad, isCurrentPresentation else { return }
                try SkillResourceDraft.requireLoaded(result, for: opening)
                // Source bytes and visible text advance together, only after a
                // successful read. Retrying an error never manufactures a file.
                loaded = result
                content = result.text
                requiresReload = false
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled, loadID == currentLoad, isCurrentPresentation else { return }
                errorMessage = SkillResourceEditingText.message(error)
                requiresReload = true
            }
        }
        .onChange(of: request.id) { _, _ in invalidateChangedPresentation() }
        .onChange(of: presentedSkillID) { _, _ in invalidateChangedPresentation() }
        .onChange(of: relativePath) { _, _ in
            if isCreating && !requiresReload { errorMessage = nil }
        }
        .onDisappear { loadID = nil }
    }

    private func invalidateChangedPresentation() {
        guard !isCurrentPresentation else { return }
        loadID = nil
        requiresReload = true
        errorMessage = SkillResourceEditingText.message(SkillResourceDraft.Failure.changedSource)
    }

    private func saveDraft() {
        guard canSave else { return }
        do {
            // The callback rechecks current source/bytes and calls the original
            // synchronous mutation without an intervening await.
            try save(opening, loaded, relativePath, content)
            onSaved()
            dismiss()
        } catch {
            errorMessage = SkillResourceEditingText.message(error)
            if !isCreating, let failure = error as? SkillResourceDraft.Failure,
               failure == .changedSource || failure == .unavailableSource {
                requiresReload = true
            }
        }
    }
}
