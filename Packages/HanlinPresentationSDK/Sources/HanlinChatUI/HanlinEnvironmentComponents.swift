import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Unified editable draft shared by Runtime Environment and MCP Server Environment screens.
public struct HanlinEnvironmentEditorDraft: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var existingID: UUID?
    public var name: String
    public var value: String
    public var isEnabled: Bool
    public var isSecret: Bool
    public var note: String
    public var tags: [String]
    public var isEditingExistingSecret: Bool
    public var scopeID: String?

    public init(
        id: UUID = UUID(),
        existingID: UUID? = nil,
        name: String = "",
        value: String = "",
        isEnabled: Bool = true,
        isSecret: Bool = true,
        note: String = "",
        tags: [String] = [],
        isEditingExistingSecret: Bool = false,
        scopeID: String? = nil
    ) {
        self.id = id
        self.existingID = existingID
        self.name = name
        self.value = value
        self.isEnabled = isEnabled
        self.isSecret = isSecret
        self.note = note
        self.tags = tags
        self.isEditingExistingSecret = isEditingExistingSecret
        self.scopeID = scopeID
    }
}

public struct HanlinEnvironmentScopeOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// Shared clean list row for environment variables across Runtime and MCP settings.
public struct HanlinEnvironmentVariableRow: View {
    private let name: String
    private let valuePreview: String
    private let isSecret: Bool
    private let isEnabled: Bool
    private let note: String?
    private let tags: [String]
    private let onToggleEnabled: (Bool) -> Void
    private let onEdit: () -> Void

    public init(
        name: String,
        valuePreview: String,
        isSecret: Bool,
        isEnabled: Bool,
        note: String? = nil,
        tags: [String] = [],
        onToggleEnabled: @escaping (Bool) -> Void,
        onEdit: @escaping () -> Void
    ) {
        self.name = name
        self.valuePreview = valuePreview
        self.isSecret = isSecret
        self.isEnabled = isEnabled
        self.note = note
        self.tags = tags
        self.onToggleEnabled = onToggleEnabled
        self.onEdit = onEdit
    }

    public var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                HStack(alignment: .center, spacing: 12) {
                    HanlinLivelyIconBadge(
                        symbol: isSecret ? "lock.fill" : "terminal.fill",
                        palette: isSecret ? .amber : .emerald,
                        size: 32,
                        isDimmed: !isEnabled
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(HanlinTypography.body.monospaced().weight(.medium))
                            .foregroundStyle(isEnabled ? .primary : .secondary)
                            .lineLimit(1)

                        Text(isSecret ? "••••••••" : valuePreview)
                            .font(HanlinTypography.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if let note, !note.isEmpty {
                            Text(note)
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        if !tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(tags, id: \.self) { tag in
                                        HanlinTagChip(tag, tint: HanlinBadgePalette.oceanBlue.accentColor)
                                    }
                                }
                            }
                            .padding(.top, 2)
                        }
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle(
                "",
                isOn: Binding(get: { isEnabled }, set: onToggleEnabled)
            )
            .labelsHidden()
            .tint(HanlinBadgePalette.oceanBlue.accentColor)
        }
        .padding(.vertical, 2)
    }
}

/// Optional horizontal tag filter bar shown only when environment variables carry tags.
public struct HanlinEnvironmentTagFilterBar: View {
    private let tags: [String]
    @Binding private var selectedTag: String?

    public init(tags: [String], selectedTag: Binding<String?>) {
        self.tags = tags
        self._selectedTag = selectedTag
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    selectedTag = nil
                } label: {
                    HanlinTagChip(
                        String(localized: "All", bundle: HanlinLocalization.bundle),
                        isSelected: selectedTag == nil
                    )
                }
                .buttonStyle(.plain)

                ForEach(tags, id: \.self) { tag in
                    Button {
                        selectedTag = (selectedTag == tag) ? nil : tag
                    } label: {
                        HanlinTagChip(
                            tag,
                            symbol: "tag.fill",
                            isSelected: selectedTag == tag
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Unified Scripting-inspired editor sheet for creating/editing environment variables
/// with multiline values, secret/plain mode, enabled state, description, and tags.
public struct HanlinEnvironmentVariableEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: HanlinEnvironmentEditorDraft
    @State private var revealValue = false
    @State private var newTagText = ""
    @State private var copiedFeedback = false
    @State private var isSaving = false

    private let existingNames: Set<String>
    private let scopeOptions: [HanlinEnvironmentScopeOption]
    private let onSave: (HanlinEnvironmentEditorDraft) async -> Bool

    private static let suggestedTags = ["API", "Auth", "Production", "Development", "MCP"]

    public init(
        draft: HanlinEnvironmentEditorDraft,
        existingNames: Set<String> = [],
        scopeOptions: [HanlinEnvironmentScopeOption] = [],
        onSave: @escaping (HanlinEnvironmentEditorDraft) async -> Bool
    ) {
        self._draft = State(initialValue: draft)
        self.existingNames = existingNames
        self.scopeOptions = scopeOptions
        self.onSave = onSave
    }

    private var normalizedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValidName: Bool {
        normalizedName.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
    }

    private var isDuplicateName: Bool {
        existingNames.contains(normalizedName)
    }

    private var canSave: Bool {
        guard !isSaving, isValidName, !isDuplicateName else { return false }
        if draft.isEditingExistingSecret { return true }
        return !draft.value.isEmpty
    }

    private var valuePlaceholder: String {
        if draft.isEditingExistingSecret && draft.isSecret {
            return String(localized: "Leave blank to keep saved secret", bundle: HanlinLocalization.bundle)
        }
        return String(localized: "Value", bundle: HanlinLocalization.bundle)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Name", bundle: HanlinLocalization.bundle), text: $draft.name)
                        .font(HanlinTypography.body.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    HStack(alignment: .top, spacing: 8) {
                        if draft.isSecret && !revealValue {
                            SecureField(valuePlaceholder, text: $draft.value)
                                .font(HanlinTypography.body.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            TextField(valuePlaceholder, text: $draft.value, axis: .vertical)
                                .font(HanlinTypography.body.monospaced())
                                .lineLimit(1...6)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        if draft.isSecret {
                            Button {
                                revealValue.toggle()
                            } label: {
                                Image(systemName: revealValue ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        #if canImport(UIKit)
                        if !draft.value.isEmpty && (!draft.isSecret || revealValue) {
                            Button {
                                UIPasteboard.general.string = draft.value
                                copiedFeedback = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    copiedFeedback = false
                                }
                            } label: {
                                Image(systemName: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                                    .foregroundStyle(copiedFeedback ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        #endif
                    }

                    Toggle(String(localized: "Enabled", bundle: HanlinLocalization.bundle), isOn: $draft.isEnabled)
                        .tint(HanlinBadgePalette.oceanBlue.accentColor)

                    Toggle(String(localized: "Treat as Secret", bundle: HanlinLocalization.bundle), isOn: $draft.isSecret)
                        .tint(HanlinBadgePalette.amber.accentColor)

                    if !scopeOptions.isEmpty, let currentScope = draft.scopeID {
                        Picker(
                            String(localized: "Scope", bundle: HanlinLocalization.bundle),
                            selection: Binding(
                                get: { currentScope },
                                set: { draft.scopeID = $0 }
                            )
                        ) {
                            ForEach(scopeOptions) { option in
                                Text(option.title).tag(option.id)
                            }
                        }
                    }
                } header: {
                    Text(String(localized: "Variable", bundle: HanlinLocalization.bundle))
                } footer: {
                    if !normalizedName.isEmpty && !isValidName {
                        Text(String(localized: "Variable names use the shell format [A-Z_][A-Z0-9_]*.", bundle: HanlinLocalization.bundle))
                            .foregroundStyle(.red)
                    } else if isDuplicateName {
                        Text(String(localized: "A variable with this name already exists.", bundle: HanlinLocalization.bundle))
                            .foregroundStyle(.red)
                    } else {
                        Text(String(localized: "Variable names use the shell format [A-Z_][A-Z0-9_]*. Secret values are encrypted in Keychain.", bundle: HanlinLocalization.bundle))
                    }
                }

                Section {
                    TextField(
                        String(localized: "Description (optional)", bundle: HanlinLocalization.bundle),
                        text: $draft.note,
                        axis: .vertical
                    )
                    .lineLimit(1...3)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            TextField(
                                String(localized: "Add tag...", bundle: HanlinLocalization.bundle),
                                text: $newTagText
                            )
                            .autocorrectionDisabled()
                            .onSubmit(addTypedTag)

                            Button {
                                addTypedTag()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(HanlinBadgePalette.oceanBlue.accentColor)
                            }
                            .buttonStyle(.plain)
                            .disabled(newTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if !draft.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(draft.tags, id: \.self) { tag in
                                        Button {
                                            draft.tags.removeAll { $0 == tag }
                                        } label: {
                                            HanlinTagChip(tag, symbol: "xmark", isSelected: true)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Self.suggestedTags.filter { !draft.tags.contains($0) }, id: \.self) { suggestion in
                                    Button {
                                        draft.tags.append(suggestion)
                                    } label: {
                                        HanlinTagChip(suggestion, symbol: "plus")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text(String(localized: "Details & Tags", bundle: HanlinLocalization.bundle))
                }
            }
            .formStyle(.grouped)
            .navigationTitle(
                draft.existingID == nil
                    ? String(localized: "New Variable", bundle: HanlinLocalization.bundle)
                    : String(localized: "Edit Variable", bundle: HanlinLocalization.bundle)
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(String(localized: "Cancel", bundle: HanlinLocalization.bundle))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        isSaving = true
                        var prepared = draft
                        prepared.name = normalizedName
                        Task {
                            let ok = await onSave(prepared)
                            isSaving = false
                            if ok { dismiss() }
                        }
                    } label: {
                        if isSaving {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(!canSave)
                    .accessibilityLabel(String(localized: "Save", bundle: HanlinLocalization.bundle))
                }
            }
        }
    }

    private func addTypedTag() {
        let cleaned = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        if !draft.tags.contains(cleaned) {
            draft.tags.append(cleaned)
        }
        newTagText = ""
    }
}
