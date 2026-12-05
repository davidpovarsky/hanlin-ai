import SwiftUI
import HanlinHostContracts
import HanlinLocalization

@MainActor
struct HanlinAgentAppleOperationField: View {
    @Binding var profile: HanlinAgentProfile
    let operations: @MainActor () -> [HanlinAgentAuthoringInventory.AppleOperation]
    @State private var presenting = false
    @State private var rawGeneration = UUID()

    var body: some View {
        let ownerID = profile.id
        Button {
            presenting = true
        } label: {
            LabeledContent(HanlinAgentAppleOperationText.string("agent.apple.open"),
                value: (profile.appleOperationIDs?.count ?? 0).formatted())
        }
        .disabled(!profile.freeAPIAccess || profile.appleOperationIDs == nil)
        .accessibilityIdentifier("hanlin-agent-apple-operation-picker-open")

        DisclosureGroup(HanlinAgentAppleOperationText.string("agent.apple.advanced")) {
            HanlinAgentLineListField(title: HanlinAgentAppleOperationText.string("agent.apple.ids"),
                values: Binding(get: { profile.appleOperationIDs ?? [] }, set: { proposed in
                    guard profile.id == ownerID, profile.freeAPIAccess,
                          profile.appleOperationIDs != nil else { return }
                    profile.appleOperationIDs = proposed
                }))
                .id(ownerID.uuidString + ":" + rawGeneration.uuidString)
        }
        .sheet(isPresented: $presenting) {
            NavigationStack {
                HanlinAgentAppleOperationPicker(profile: $profile, operations: operations) {
                    rawGeneration = UUID()
                }
            }
        }
    }
}

@MainActor
struct HanlinAgentAppleOperationPicker: View {
    private typealias Editing = HanlinAgentAppleOperationEditing
    @Binding var profile: HanlinAgentProfile
    let operations: @MainActor () -> [HanlinAgentAuthoringInventory.AppleOperation]
    let didApply: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var opening: Editing.Snapshot?
    @State private var selected: [String] = []
    @State private var query = ""
    @State private var attemptedLoad = false
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinAgentAppleOperationText.string(key) }

    var body: some View {
        List {
            if let error {
                Section {
                    Text(verbatim: error).foregroundStyle(.red)
                        .accessibilityIdentifier("hanlin-agent-apple-operation-error")
                }
            }
            if let opening {
                selectedSection(opening)
                catalogSection(opening)
            } else if attemptedLoad {
                Section {
                    Text(text("agent.apple.cannotRead"))
                }
            } else {
                ProgressView(text("agent.apple.loading"))
            }
        }
        .navigationTitle(text("agent.apple.title"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: text("agent.apple.search"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("agent.apple.cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("agent.apple.apply"), action: apply)
                    .disabled(opening == nil)
                    .accessibilityIdentifier("hanlin-agent-apple-operation-apply")
            }
        }
        .task { loadOnce() }
    }

    private func selectedSection(_ snapshot: Editing.Snapshot) -> some View {
        Section {
            if selected.isEmpty {
                Text(text("agent.apple.none")).foregroundStyle(.secondary)
            }
            ForEach(Array(selected.enumerated()), id: \.offset) { index, id in
                let found = Editing.matches(id, in: snapshot.operations)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        if found.count == 1, let operation = found.first {
                            Text(verbatim: operation.title)
                        }
                        Text(verbatim: id).font(.caption.monospaced()).textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                        if found.isEmpty {
                            Text(text("agent.apple.missing")).font(.caption).foregroundStyle(.secondary)
                        } else if found.count != 1 {
                            Text(text("agent.apple.ambiguous")).font(.caption).foregroundStyle(.secondary)
                        } else if found.first?.implementationStatus != "implemented" {
                            Text(text("agent.apple.notImplemented")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    Button(role: .destructive) {
                        do { selected = try Editing.removing(at: index, expectedID: id, from: selected) }
                        catch { self.error = HanlinAgentAppleOperationText.message(error) }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(text("agent.apple.remove"))
                    .accessibilityValue(Text(verbatim: id))
                }
            }
        } header: {
            Text(text("agent.apple.selected"))
        } footer: {
            Text(text("agent.apple.selectedFooter"))
        }
    }

    private func catalogSection(_ snapshot: Editing.Snapshot) -> some View {
        let counts = Editing.counts(snapshot.operations.map(\.operationID))
        let indices = snapshot.operations.indices.filter { index in
            let operation = snapshot.operations[index]
            let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !needle.isEmpty else { return true }
            let searchable = ([operation.operationID, operation.title] + operation.frameworks).joined(separator: " ")
            return searchable.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return Section {
            if snapshot.operations.isEmpty {
                Text(text("agent.apple.emptyCatalog")).foregroundStyle(.secondary)
            } else if indices.isEmpty {
                Text(text("agent.apple.noMatches")).foregroundStyle(.secondary)
            }
            ForEach(indices, id: \.self) { index in
                let operation = snapshot.operations[index]
                let selectedNow = Editing.contains(operation.operationID, in: selected)
                let unique = counts[Data(operation.operationID.utf8)] == 1
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: Binding(get: {
                        Editing.contains(operation.operationID, in: selected)
                    }, set: { proposed in
                        do {
                            selected = try Editing.settingSelected(proposed, id: operation.operationID,
                                in: selected, operations: snapshot.operations)
                            error = nil
                        } catch { self.error = HanlinAgentAppleOperationText.message(error) }
                    })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: operation.title)
                            Text(verbatim: operation.operationID).font(.caption.monospaced())
                                .foregroundStyle(.secondary).environment(\.layoutDirection, .leftToRight)
                            Text(verbatim: operation.frameworks.joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!selectedNow && (!unique || operation.implementationStatus != "implemented"))
                    if !unique {
                        Text(text("agent.apple.ambiguous")).font(.caption).foregroundStyle(.secondary)
                    } else if operation.implementationStatus != "implemented" {
                        Text(text("agent.apple.notImplemented")).font(.caption).foregroundStyle(.secondary)
                    }
                    NavigationLink(text("agent.apple.details")) {
                        HanlinAgentAppleOperationDetail(operation: operation)
                    }
                    .font(.caption)
                }
            }
        } header: {
            Text(text("agent.apple.catalog"))
        } footer: {
            Text(text("agent.apple.runtimeFooter"))
        }
    }

    private func loadOnce() {
        guard !attemptedLoad, !Task.isCancelled else { return }
        attemptedLoad = true
        do {
            // The original catalog closure is evaluated only on presentation.
            let snapshot = try Editing.opening(profile: profile, operations: operations())
            guard !Task.isCancelled else { return }
            guard let ids = snapshot.profile.appleOperationIDs else {
                throw Editing.Failure.unavailableSelection
            }
            opening = snapshot
            selected = ids
        } catch {
            self.error = HanlinAgentAppleOperationText.message(error)
        }
    }

    private func apply() {
        guard let opening else { return }
        do {
            let current = try Editing.opening(profile: profile, operations: operations())
            let candidate = try Editing.committing(selected, expected: opening, current: current)
            // The original live binding is reread above, with no intervening await.
            profile.appleOperationIDs = candidate.appleOperationIDs
            guard try Editing.equal(profile, candidate) else { throw Editing.Failure.changedContext }
            didApply()
            dismiss()
        } catch {
            // Keep the exact visible selection draft after any failed commit.
            self.error = HanlinAgentAppleOperationText.message(error)
        }
    }
}

@MainActor
private struct HanlinAgentAppleOperationDetail: View {
    let operation: HanlinAgentAuthoringInventory.AppleOperation
    private func text(_ key: String) -> String { HanlinAgentAppleOperationText.string(key) }

    var body: some View {
        Form {
            Section {
                Text(verbatim: operation.title).font(.headline)
                Text(verbatim: operation.operationID).font(.caption.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                Text(verbatim: operation.frameworks.joined(separator: ", "))
            }
            Section {
                LabeledContent(text("agent.apple.implementation")) {
                    Text(verbatim: operation.implementationStatus)
                }
                LabeledContent(text("agent.apple.availability")) {
                    Text(verbatim: operation.runtimeAvailability)
                }
            } footer: { Text(text("agent.apple.runtimeFooter")) }
            Section(text("agent.apple.source")) {
                Text(verbatim: operation.sourcePath).font(.caption.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                ForEach(Array(operation.documentationURLs.enumerated()), id: \.offset) { _, value in
                    if let url = URL(string: value), let scheme = url.scheme?.lowercased(),
                       ["https", "http"].contains(scheme) {
                        Link(destination: url) { Text(verbatim: value) }
                    } else {
                        Text(verbatim: value).textSelection(.enabled)
                    }
                }
            }
            DisclosureGroup(text("agent.apple.requestSchema")) {
                Text(verbatim: operation.requestSchemaJSON).font(.caption.monospaced())
                    .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
            }
        }
        .navigationTitle(text("agent.apple.details"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum HanlinAgentAppleOperationText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "AgentAppleOperations",
            bundle: HanlinLocalization.bundle, comment: "")
    }

    static func message(_ error: Error) -> String {
        switch error {
        case HanlinAgentAppleOperationEditing.Failure.changedContext:
            string("agent.apple.changed")
        case HanlinAgentAppleOperationEditing.Failure.unavailableSelection:
            string("agent.apple.policyChanged")
        case HanlinAgentAppleOperationEditing.Failure.ambiguousOperation:
            string("agent.apple.ambiguous")
        case HanlinAgentAppleOperationEditing.Failure.unavailableOperation:
            string("agent.apple.notSelectable")
        case HanlinAgentAppleOperationEditing.Failure.additionalDuplicate:
            string("agent.apple.extraDuplicate")
        default:
            string("agent.apple.cannotRead")
        }
    }
}
