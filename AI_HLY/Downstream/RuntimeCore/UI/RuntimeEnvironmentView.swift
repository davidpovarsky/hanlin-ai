import HanlinPresentationKit
import Observation
import SwiftUI

@MainActor
@Observable
private final class RuntimeEnvironmentModel {
    var items: [RuntimeEnvironmentItem] = []
    var message: String?

    func load() async {
        do { items = try await AppRuntimeCore.shared.environment.items() }
        catch { message = error.localizedDescription }
    }

    func save(_ draft: RuntimeEnvironmentDraft) async -> Bool {
        do {
            _ = try await AppRuntimeCore.shared.environment.save(
                name: draft.name,
                value: draft.value,
                scope: draft.scope,
                isEnabled: draft.isEnabled,
                isSecret: true,
                replacing: draft.id
            )
            message = nil
            await load()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func setEnabled(_ enabled: Bool, item: RuntimeEnvironmentItem) {
        Task {
            _ = await save(RuntimeEnvironmentDraft(item: item, isEnabled: enabled))
        }
    }

    func delete(_ item: RuntimeEnvironmentItem) {
        Task {
            do {
                try await AppRuntimeCore.shared.environment.delete(id: item.id)
                message = nil
                await load()
            } catch {
                message = error.localizedDescription
            }
        }
    }
}

private struct RuntimeEnvironmentDraft: Identifiable {
    var id: UUID?
    var name = ""
    var value = ""
    var scope: RuntimeEnvironmentScope = .shared
    var isEnabled = true
    var isEditingExistingSecret = false

    init() {}
    init(item: RuntimeEnvironmentItem, isEnabled: Bool? = nil) {
        id = item.id
        name = item.name
        value = item.isSecret ? "" : (item.value ?? "")
        scope = item.scope
        self.isEnabled = isEnabled ?? item.isEnabled
        isEditingExistingSecret = item.isSecret
    }
}

struct RuntimeEnvironmentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var model = RuntimeEnvironmentModel()
    @State private var draft: RuntimeEnvironmentDraft?

    private var populatedScopes: [RuntimeEditableScope] {
        RuntimeEditableScope.allCases.filter { scope in
            model.items.contains { $0.scope == scope.value }
        }
    }

    var body: some View {
        Group {
            if model.items.isEmpty, model.message == nil {
                ContentUnavailableView {
                    VStack(spacing: 14) {
                        RuntimeBrandIconBadge(kind: .environment, size: 54)
                        Text(RuntimeL10n.string("No environment variables"))
                    }
                } description: {
                    Text(RuntimeL10n.string("Add API keys or shared variables for your on-device tools. All values are stored securely in Keychain."))
                } actions: {
                    Button {
                        draft = RuntimeEnvironmentDraft()
                    } label: {
                        Label(RuntimeL10n.string("Add Variable"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    if let message = model.message {
                        Section {
                            Label(message, systemImage: "exclamationmark.circle.fill")
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.red)
                        }
                    }

                    ForEach(populatedScopes) { scope in
                        let entries = model.items.filter { $0.scope == scope.value }
                        Section(RuntimeL10n.string(scope.title)) {
                            ForEach(entries) { item in
                                Toggle(isOn: Binding(get: { item.isEnabled }, set: { model.setEnabled($0, item: item) })) {
                                    HStack(spacing: 12) {
                                        RuntimeBrandIconBadge(kind: scope.iconKind, size: 30)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(HanlinTypography.body.monospaced().weight(.medium))
                                            Text(item.isSecret ? RuntimeL10n.string("Secured in Keychain") : (item.value ?? ""))
                                                .font(HanlinTypography.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture { draft = RuntimeEnvironmentDraft(item: item) }
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        model.delete(item)
                                    } label: {
                                        Label(RuntimeL10n.string("Delete"), systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        EmptyView()
                    } footer: {
                        Label(
                            RuntimeL10n.string("All environment values are encrypted automatically in your device Keychain."),
                            systemImage: "lock.shield.fill"
                        )
                        .font(HanlinTypography.caption)
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
            }
        }
        .navigationTitle(RuntimeL10n.string("Environment"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    draft = RuntimeEnvironmentDraft()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(RuntimeL10n.string("Add"))
                }
            }
        }
        .sheet(item: $draft) { value in
            RuntimeEnvironmentEditor(draft: value) { await model.save($0) }
                .presentationDetents([.medium])
        }
        .task { await model.load() }
    }
}

private struct RuntimeEnvironmentEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: RuntimeEnvironmentDraft
    @State private var revealValue = false
    let save: (RuntimeEnvironmentDraft) async -> Bool

    private var canSave: Bool {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if draft.isEditingExistingSecret { return true }
        return !draft.value.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(RuntimeL10n.string("Name"), text: $draft.name)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    HStack(spacing: 8) {
                        Group {
                            if revealValue {
                                TextField(valuePlaceholder, text: $draft.value)
                            } else {
                                SecureField(valuePlaceholder, text: $draft.value)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        Button {
                            revealValue.toggle()
                        } label: {
                            Image(systemName: revealValue ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(RuntimeL10n.string(revealValue ? "Hide value" : "Show value"))
                    }

                    Picker(RuntimeL10n.string("Scope"), selection: $draft.scope) {
                        ForEach(RuntimeEditableScope.allCases) { scope in
                            Text(RuntimeL10n.string(scope.title)).tag(scope.value)
                        }
                    }
                } footer: {
                    Label(
                        RuntimeL10n.string("Saved automatically in your device Keychain."),
                        systemImage: "lock.shield.fill"
                    )
                }
            }
            .navigationTitle(draft.id == nil ? RuntimeL10n.string("Add Variable") : RuntimeL10n.string("Edit Variable"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(RuntimeL10n.string("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(RuntimeL10n.string("Save")) {
                        Task { if await save(draft) { dismiss() } }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var valuePlaceholder: String {
        draft.isEditingExistingSecret
            ? RuntimeL10n.string("New value (leave blank to keep saved secret)")
            : RuntimeL10n.string("Secret value")
    }
}

private enum RuntimeEditableScope: String, CaseIterable, Identifiable {
    case shared, node, python, javaScriptCore, shell
    var id: String { rawValue }
    var value: RuntimeEnvironmentScope {
        switch self {
        case .shared: .shared
        case .node: .node
        case .python: .python
        case .javaScriptCore: .javaScriptCore
        case .shell: .shell
        }
    }
    var title: String {
        switch self {
        case .shared: "Shared"
        case .node: "Node.js"
        case .python: "Local Python"
        case .javaScriptCore: "JavaScript"
        case .shell: "Shell"
        }
    }
    var iconKind: RuntimeBrandIconKind {
        switch self {
        case .shared: .sharedScope
        case .node: .nodePackages
        case .python: .python
        case .javaScriptCore: .javaScript
        case .shell: .shell
        }
    }
}
