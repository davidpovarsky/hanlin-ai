import HanlinPresentationKit
import SwiftUI

struct MCPServerEnvironmentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var variables: [MCPEnvironmentDraft]
    var onCommit: (([MCPEnvironmentDraft]) async -> Void)?

    @State private var editingDraft: MCPEnvironmentEditorItem?

    private var savedVariables: [MCPEnvironmentDraft] {
        variables.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        Group {
            if savedVariables.isEmpty {
                ContentUnavailableView {
                    VStack(spacing: 14) {
                        MCPLivelySettingsIcon(
                            symbol: "key.fill",
                            topColor: Color(red: 0.99, green: 0.69, blue: 0.16),
                            bottomColor: Color(red: 0.86, green: 0.46, blue: 0.05),
                            size: 54
                        )
                        Text(MCPL10n.string("No environment variables"))
                    }
                } description: {
                    Text(MCPL10n.string("Add API keys or configuration variables for this server. All values are stored securely in Keychain."))
                } actions: {
                    Button {
                        editingDraft = MCPEnvironmentEditorItem()
                    } label: {
                        Label(MCPL10n.string("Add variable"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    Section {
                        ForEach(savedVariables) { variable in
                            Button {
                                editingDraft = MCPEnvironmentEditorItem(existing: variable)
                            } label: {
                                HStack(spacing: 12) {
                                    MCPLivelySettingsIcon(
                                        symbol: "lock.fill",
                                        topColor: Color(red: 0.99, green: 0.69, blue: 0.16),
                                        bottomColor: Color(red: 0.86, green: 0.46, blue: 0.05),
                                        size: 32
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(variable.name)
                                            .font(HanlinTypography.body.monospaced().weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(MCPL10n.string("Secured in Keychain"))
                                            .font(HanlinTypography.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("••••••••")
                                        .font(HanlinTypography.caption.monospaced())
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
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
                            MCPL10n.string("All environment values are encrypted automatically in your device Keychain."),
                            systemImage: "lock.shield.fill"
                        )
                        .font(HanlinTypography.caption)
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
            }
        }
        .navigationTitle(MCPL10n.string("Environment"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingDraft = MCPEnvironmentEditorItem()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(MCPL10n.string("Add variable"))
                }
            }
        }
        .sheet(item: $editingDraft) { item in
            MCPEnvironmentEditorSheet(
                item: item,
                existingNames: Set(savedVariables.filter { $0.id != item.existingID }.map(\.name))
            ) { name, value in
                saveVariable(existingID: item.existingID, name: name, value: value)
            }
            .presentationDetents([.medium])
        }
    }

    private func saveVariable(existingID: UUID?, name: String, value: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = savedVariables
        if let existingID, let index = updated.firstIndex(where: { $0.id == existingID }) {
            updated[index] = MCPEnvironmentDraft(
                id: existingID,
                name: trimmedName,
                value: value,
                isSecret: true
            )
        } else {
            updated.append(MCPEnvironmentDraft(name: trimmedName, value: value, isSecret: true))
        }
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

private struct MCPEnvironmentEditorItem: Identifiable {
    let id = UUID()
    let existingID: UUID?
    let initialName: String
    let isEditingSavedSecret: Bool

    init() {
        existingID = nil
        initialName = ""
        isEditingSavedSecret = false
    }

    init(existing: MCPEnvironmentDraft) {
        existingID = existing.id
        initialName = existing.name
        isEditingSavedSecret = existing.isSecret
    }
}

private struct MCPEnvironmentEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: MCPEnvironmentEditorItem
    let existingNames: Set<String>
    let onSave: (String, String) -> Void

    @State private var name: String
    @State private var value = ""
    @State private var revealValue = false

    init(
        item: MCPEnvironmentEditorItem,
        existingNames: Set<String>,
        onSave: @escaping (String, String) -> Void
    ) {
        self.item = item
        self.existingNames = existingNames
        self.onSave = onSave
        _name = State(initialValue: item.initialName)
    }

    private var normalizedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValidName: Bool {
        normalizedName.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
    }

    private var isDuplicateName: Bool {
        existingNames.contains(normalizedName)
    }

    private var canSave: Bool {
        guard isValidName, !isDuplicateName else { return false }
        if item.isEditingSavedSecret { return true }
        return !value.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(MCPL10n.string("Variable name"), text: $name)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    HStack(spacing: 8) {
                        Group {
                            if revealValue {
                                TextField(valuePlaceholder, text: $value)
                            } else {
                                SecureField(valuePlaceholder, text: $value)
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
                        .accessibilityLabel(MCPL10n.string(revealValue ? "Hide value" : "Show value"))
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if !normalizedName.isEmpty, !isValidName {
                            Text(MCPL10n.string("Use letters, numbers, and underscores only (starting with a letter or underscore)."))
                                .foregroundStyle(.red)
                        } else if isDuplicateName {
                            Text(MCPL10n.string("A variable with this name already exists."))
                                .foregroundStyle(.red)
                        }
                        Label(
                            MCPL10n.string("Saved automatically in your device Keychain."),
                            systemImage: "lock.shield.fill"
                        )
                    }
                }
            }
            .navigationTitle(item.existingID == nil ? MCPL10n.string("Add variable") : MCPL10n.string("Edit variable"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(MCPL10n.string("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(MCPL10n.string("Save")) {
                        onSave(normalizedName, value)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var valuePlaceholder: String {
        item.isEditingSavedSecret
            ? MCPL10n.string("New value (leave blank to keep current)")
            : MCPL10n.string("Secret value")
    }
}
