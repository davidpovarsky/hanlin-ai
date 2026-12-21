import HanlinChatUI
import HanlinPresentationKit
import SwiftUI

struct MCPServerEnvironmentView: View {
    @Binding var variables: [MCPEnvironmentDraft]
    var onCommit: (([MCPEnvironmentDraft]) async -> Void)?

    @State private var editingDraft: HanlinEnvironmentEditorDraft?
    @State private var selectedTag: String?

    private var savedVariables: [MCPEnvironmentDraft] {
        variables.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var allTags: [String] {
        Array(Set(savedVariables.flatMap(\.tags))).sorted()
    }

    private var filteredVariables: [MCPEnvironmentDraft] {
        guard let selectedTag else { return savedVariables }
        return savedVariables.filter { $0.tags.contains(selectedTag) }
    }

    var body: some View {
        Group {
            if savedVariables.isEmpty {
                HanlinEmptyStateView(
                    title: MCPL10n.string("No environment variables"),
                    description: MCPL10n.string("Add API keys or configuration variables for this server. Secret values are stored securely in Keychain."),
                    symbol: "key.fill",
                    palette: .amber
                ) {
                    Button {
                        editingDraft = HanlinEnvironmentEditorDraft()
                    } label: {
                        Label(MCPL10n.string("Add variable"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                }
            } else {
                List {
                    if !allTags.isEmpty {
                        Section {
                            HanlinEnvironmentTagFilterBar(tags: allTags, selectedTag: $selectedTag)
                        }
                    }

                    Section {
                        ForEach(filteredVariables) { variable in
                            HanlinEnvironmentVariableRow(
                                name: variable.name,
                                valuePreview: variable.value,
                                isSecret: variable.isSecret,
                                isEnabled: variable.isEnabled,
                                note: variable.note.isEmpty ? nil : variable.note,
                                tags: variable.tags,
                                onToggleEnabled: { enabled in
                                    toggleEnabled(id: variable.id, isEnabled: enabled)
                                },
                                onEdit: {
                                    editingDraft = HanlinEnvironmentEditorDraft(
                                        existingID: variable.id,
                                        name: variable.name,
                                        value: variable.isSecret ? "" : variable.value,
                                        isEnabled: variable.isEnabled,
                                        isSecret: variable.isSecret,
                                        note: variable.note,
                                        tags: variable.tags,
                                        isEditingExistingSecret: variable.isSecret
                                    )
                                }
                            )
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteVariable(id: variable.id)
                                } label: {
                                    Label(MCPL10n.string("Delete"), systemImage: "trash")
                                }
                            }
                        }
                    } footer: {
                        Label(
                            MCPL10n.string("Secret values are encrypted automatically in your device Keychain."),
                            systemImage: "lock.shield.fill"
                        )
                        .font(HanlinTypography.caption)
                    }
                }
                .listStyle(.insetGrouped)
                .hanlinReadableSettingsLayout()
            }
        }
        .navigationTitle(MCPL10n.string("Environment"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingDraft = HanlinEnvironmentEditorDraft()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(MCPL10n.string("Add variable"))
                }
            }
        }
        .sheet(item: $editingDraft) { item in
            HanlinEnvironmentVariableEditorSheet(
                draft: item,
                existingNames: Set(savedVariables.filter { $0.id != item.existingID }.map(\.name))
            ) { updated in
                saveVariable(updated)
                return true
            }
            .presentationDetents([.large])
        }
    }

    private func saveVariable(_ draft: HanlinEnvironmentEditorDraft) {
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = savedVariables
        let next = MCPEnvironmentDraft(
            id: draft.existingID ?? UUID(),
            name: trimmedName,
            value: draft.value,
            isSecret: draft.isSecret,
            isEnabled: draft.isEnabled,
            note: draft.note,
            tags: draft.tags
        )
        if let existingID = draft.existingID, let index = updated.firstIndex(where: { $0.id == existingID }) {
            updated[index] = next
        } else {
            updated.append(next)
        }
        variables = updated
        commit(updated)
    }

    private func toggleEnabled(id: UUID, isEnabled: Bool) {
        var updated = savedVariables
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        updated[index].isEnabled = isEnabled
        variables = updated
        commit(updated)
    }

    private func deleteVariable(id: UUID) {
        let updated = savedVariables.filter { $0.id != id }
        variables = updated
        commit(updated)
    }

    private func commit(_ updated: [MCPEnvironmentDraft]) {
        guard let onCommit else { return }
        Task { await onCommit(updated) }
    }
}
