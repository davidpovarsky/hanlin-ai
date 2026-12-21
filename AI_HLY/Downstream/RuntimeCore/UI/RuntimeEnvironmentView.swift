import HanlinChatUI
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

    func save(_ draft: HanlinEnvironmentEditorDraft) async -> Bool {
        let scope = RuntimeEditableScope.from(id: draft.scopeID)?.value ?? .shared
        do {
            _ = try await AppRuntimeCore.shared.environment.save(
                name: draft.name,
                value: draft.value,
                scope: scope,
                isEnabled: draft.isEnabled,
                isSecret: draft.isSecret,
                note: draft.note,
                tags: draft.tags,
                replacing: draft.existingID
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
        let draft = HanlinEnvironmentEditorDraft(
            existingID: item.id,
            name: item.name,
            value: item.isSecret ? "" : (item.value ?? ""),
            isEnabled: enabled,
            isSecret: item.isSecret,
            note: item.note ?? "",
            tags: item.tags,
            isEditingExistingSecret: item.isSecret,
            scopeID: item.scope.id
        )
        Task { _ = await save(draft) }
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

struct RuntimeEnvironmentView: View {
    @State private var model = RuntimeEnvironmentModel()
    @State private var editingDraft: HanlinEnvironmentEditorDraft?
    @State private var selectedTag: String?

    private var allTags: [String] {
        Array(Set(model.items.flatMap(\.tags))).sorted()
    }

    private var filteredItems: [RuntimeEnvironmentItem] {
        guard let selectedTag else { return model.items }
        return model.items.filter { $0.tags.contains(selectedTag) }
    }

    private var populatedScopes: [RuntimeEditableScope] {
        RuntimeEditableScope.allCases.filter { scope in
            filteredItems.contains { $0.scope == scope.value }
        }
    }

    private var scopeOptions: [HanlinEnvironmentScopeOption] {
        RuntimeEditableScope.allCases.map {
            HanlinEnvironmentScopeOption(id: $0.value.id, title: RuntimeL10n.string($0.title))
        }
    }

    var body: some View {
        Group {
            if model.items.isEmpty, model.message == nil {
                HanlinEmptyStateView(
                    title: RuntimeL10n.string("No environment variables"),
                    description: RuntimeL10n.string("Add API keys or shared variables for your on-device tools. Secret values are stored securely in Keychain."),
                    symbol: "key.fill",
                    palette: .amber
                ) {
                    Button {
                        editingDraft = HanlinEnvironmentEditorDraft(scopeID: RuntimeEnvironmentScope.shared.id)
                    } label: {
                        Label(RuntimeL10n.string("Add Variable"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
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

                    if !allTags.isEmpty {
                        Section {
                            HanlinEnvironmentTagFilterBar(tags: allTags, selectedTag: $selectedTag)
                        }
                    }

                    ForEach(populatedScopes) { scope in
                        let entries = filteredItems.filter { $0.scope == scope.value }
                        Section(RuntimeL10n.string(scope.title)) {
                            ForEach(entries) { item in
                                HanlinEnvironmentVariableRow(
                                    name: item.name,
                                    valuePreview: item.value ?? "",
                                    isSecret: item.isSecret,
                                    isEnabled: item.isEnabled,
                                    note: item.note,
                                    tags: item.tags,
                                    onToggleEnabled: { model.setEnabled($0, item: item) },
                                    onEdit: {
                                        editingDraft = HanlinEnvironmentEditorDraft(
                                            existingID: item.id,
                                            name: item.name,
                                            value: item.isSecret ? "" : (item.value ?? ""),
                                            isEnabled: item.isEnabled,
                                            isSecret: item.isSecret,
                                            note: item.note ?? "",
                                            tags: item.tags,
                                            isEditingExistingSecret: item.isSecret,
                                            scopeID: item.scope.id
                                        )
                                    }
                                )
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
                            RuntimeL10n.string("Secret values are encrypted automatically in your device Keychain."),
                            systemImage: "lock.shield.fill"
                        )
                        .font(HanlinTypography.caption)
                    }
                }
                .listStyle(.insetGrouped)
                .hanlinReadableSettingsLayout()
            }
        }
        .navigationTitle(RuntimeL10n.string("Environment"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingDraft = HanlinEnvironmentEditorDraft(scopeID: RuntimeEnvironmentScope.shared.id)
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(RuntimeL10n.string("Add"))
                }
            }
        }
        .sheet(item: $editingDraft) { value in
            HanlinEnvironmentVariableEditorSheet(
                draft: value,
                scopeOptions: scopeOptions
            ) { updated in
                await model.save(updated)
            }
            .presentationDetents([.large])
        }
        .task { await model.load() }
    }
}

private enum RuntimeEditableScope: CaseIterable, Identifiable {
    case shared, node, python, javaScriptCore, shell

    var id: RuntimeEnvironmentScope { value }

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
        case .node: "Node"
        case .python: "Python"
        case .javaScriptCore: "JavaScript"
        case .shell: "Shell"
        }
    }

    static func from(id: String?) -> RuntimeEditableScope? {
        allCases.first { $0.value.id == id }
    }
}
