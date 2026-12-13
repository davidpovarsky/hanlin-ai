import SwiftUI
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts

@MainActor
struct HanlinAgentTeamLibraryView: View {
    @Binding var profile: HanlinAgentProfile
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let models: [AllModels]
    @State private var editing: Edit?
    @State private var importing = false
    @State private var exporting = false
    @State private var document: HanlinTeamDocument?
    @State private var exportName = "team.json"
    @State private var error: String?
    private struct Edit: Identifiable {
        let id = UUID()
        let draft: HanlinAgentTeamDefinition
        let original: HanlinAgentTeamDefinition?
    }
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }

    var body: some View {
        List {
            Section {
                if profile.teams.isEmpty {
                    ContentUnavailableView(text("empty"), systemImage: "person.3",
                        description: Text(text("emptyDetail")))
                }
                ForEach(profile.teams) { team in
                    Button { editing = .init(draft: team, original: team) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(team.title).font(.headline).foregroundStyle(.primary)
                            Text(team.goal).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                            HStack {
                                Text(text("revision") + " " + team.revision.formatted())
                                Text("·")
                                Text(text("scheduling." + team.scheduling.rawValue))
                                Text("·")
                                Text(team.members.count.formatted() + " " + text("members"))
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("hanlin-team-edit-" + team.id.uuidString)
                    .contextMenu {
                        Button {
                            editing = .init(draft: team.duplicated(title: team.title + " · " + text("copy")), original: nil)
                        } label: { Label(text("duplicate"), systemImage: "plus.square.on.square") }
                        Button { export(team) } label: { Label(text("export"), systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { remove(team.id) } label: { Label(text("delete"), systemImage: "trash") }
                    }
                    .swipeActions { Button(text("delete"), role: .destructive) { remove(team.id) } }
                }
                .onMove { profile.teams.move(fromOffsets: $0, toOffset: $1) }
            } footer: { Text(text("savedWithAgent")) }
            Section {
                Button { editing = .init(draft: .init(title: text("newTeam"), goal: ""), original: nil) } label: {
                    Label(text("create"), systemImage: "plus.circle")
                }
                .accessibilityIdentifier("hanlin-team-create")
                Button { importing = true } label: { Label(text("import"), systemImage: "square.and.arrow.down") }
                Toggle(text("allowDynamic"), isOn: $profile.runtime.allowsDynamicChildren)
            } footer: { Text(text("dynamicFooter")) }
        }
        .navigationTitle(text("library"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(item: $editing) { selection in
            NavigationStack {
                HanlinTeamDefinitionEditor(initial: selection.draft, owner: $profile,
                    capabilities: capabilities, models: models) { candidate in
                        profile.teams = try HanlinTeamEditing.upserting(candidate,
                            replacing: selection.original, in: profile.teams, ownerID: profile.id)
                        editing = nil
                    }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let imported = try HanlinTeamEditing.definition(Data(contentsOf: url), ownerID: profile.id).duplicated()
                editing = .init(draft: imported, original: nil)
            } catch { self.error = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: exportName) { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
        .alert(text("editFailed"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(text("ok"), role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func remove(_ id: UUID) { profile.teams.removeAll { $0.id == id } }
    private func export(_ team: HanlinAgentTeamDefinition) {
        do {
            document = try HanlinTeamDocument(team, ownerID: profile.id)
            exportName = "team-" + team.id.uuidString + ".json"
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
private struct HanlinTeamDefinitionEditor: View {
    @Binding var owner: HanlinAgentProfile
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let models: [AllModels]
    let save: (HanlinAgentTeamDefinition) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HanlinAgentTeamDefinition
    @State private var invalidFields: Set<String> = []
    @State private var error: String?

    init(initial: HanlinAgentTeamDefinition, owner: Binding<HanlinAgentProfile>,
         capabilities: [HanlinComposerCapabilityDescriptor], models: [AllModels],
         save: @escaping (HanlinAgentTeamDefinition) throws -> Void) {
        _draft = State(initialValue: initial); self._owner = owner
        self.capabilities = capabilities; self.models = models; self.save = save
    }
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private func validity(_ key: String, _ valid: Bool) {
        if valid, key.hasSuffix("/") { invalidFields = invalidFields.filter { !$0.hasPrefix(key) } }
        else if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
    }

    private var inputSchemaContext: [String]? {
        try? HanlinTeamSchemaEditing.inputContext(owner: owner, definition: draft)
    }

    var body: some View {
        Form {
            Section {
                TextField(text("title"), text: $draft.title)
                TextField(text("goal"), text: $draft.goal, axis: .vertical)
                Picker(text("scheduling"), selection: $draft.scheduling) {
                    ForEach(HanlinAgentTeamDefinition.Scheduling.allCases, id: \.self) { mode in
                        Text(text("scheduling." + mode.rawValue)).tag(mode)
                    }
                }
            } footer: { Text(text("schedulingFooter")) }
            Section {
                NavigationLink {
                    HanlinTeamMembersEditor(definition: $draft, owner: $owner,
                        capabilities: capabilities, models: models, validity: validity)
                } label: { LabeledContent(text("members"), value: draft.members.count.formatted()) }
                if draft.members.contains(where: { $0.dynamicProfile != nil }), !owner.runtime.allowsDynamicChildren {
                    Label(text("dynamicDisabled"), systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                }
            }
            Section(text("inputSchema")) {
                HanlinAgentSchemaField(text("inputSchema"), key: "team-input-schema",
                    value: Binding(get: { draft.inputSchema }, set: { if let value = $0 { draft.inputSchema = value } }),
                    requiredObject: true, context: { inputSchemaContext ?? [] },
                    isAvailable: { inputSchemaContext != nil },
                    validate: { schema in
                        _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                    }, validity: validity)
            }
            Section {
                Toggle(text("automaticOutputs"), isOn: Binding(
                    get: { draft.outputMemberIDs.isEmpty },
                    set: { automatic in
                        draft.outputMemberIDs = automatic ? [] : draft.effectiveOutputMemberIDs
                    }))
                ForEach(draft.members) { member in
                    Toggle(member.title, isOn: Binding(
                        get: { draft.effectiveOutputMemberIDs.contains(member.id) },
                        set: { selected in
                            var ids = draft.outputMemberIDs.isEmpty ? draft.effectiveOutputMemberIDs : draft.outputMemberIDs
                            if selected, !ids.contains(member.id) { ids.append(member.id) }
                            if !selected { ids.removeAll { $0 == member.id } }
                            draft.outputMemberIDs = ids
                        }))
                    .disabled(draft.outputMemberIDs.isEmpty)
                }
            } header: { Text(text("outputs")) }
            footer: { Text(text("outputsFooter")) }
            DisclosureGroup(text("definitionJSON")) {
                Text((try? HanlinWorkflowJSON.display(draft)) ?? "")
                    .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(draft.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("done")) {
                    do { try save(draft) }
                    catch { self.error = error.localizedDescription }
                }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-team-save")
            }
        }
    }
}
