import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinRichUI
import HanlinMiniAppCore
import HanlinScriptDeviceServices

/// Edits the same profile used by the SDK and AllModels. Catalog selection and
/// configuration reuse the existing composer controls and original providers.
@MainActor
struct HanlinAgentConfigurationView: View {
    @Binding var profile: HanlinAgentProfile
    var existingModel: AllModels?
    var historyActions: HanlinAgentEditorHistoryActions? = nil
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var models: [AllModels]
    @Query private var knowledge: [KnowledgeRecords]
    @State private var capabilities: [HanlinComposerCapabilityDescriptor] = []
    @State private var presentation: HostPresentationDescriptor?
    @State private var catalogSession = NativeAppsLaunchSession()
    @State private var invalidFields: Set<String> = []
    @State private var editGeneration = UUID()
    @State private var previewPrompt = ""
    @State private var showsAgentTesting = false
    @State private var importing = false
    @State private var exporting = false
    @State private var document: HanlinAgentProfileDocument?
    @State private var error: String?

    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private func validity(_ key: String, _ valid: Bool) {
        if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
    }
    private var templates: [AllModels] {
        models.filter { $0.identity == "agent" && $0.id != profile.id && $0.agentProfile != nil }
            .sorted { $0.presentationName.localizedStandardCompare($1.presentationName) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                TextField(text("Summary"), text: $profile.summary, axis: .vertical)
                HanlinAgentLineListField(title: HanlinTeamText.value("roles"), values: $profile.roles)
                HanlinToolIdentityEditor(key: HanlinToolIdentityKey.agent(profile.id.uuidString.lowercased()),
                                         symbol: profile.icon.isEmpty ? "person.crop.circle" : profile.icon,
                                         onSymbolChange: { profile.icon = $0 })
                NavigationLink {
                    HanlinAgentTemplateBrowserView(destination: profile, load: {
                        let rows = models.filter {
                            !$0.isDeleted && $0.identity == "agent" && $0.id != profile.id
                        }.sorted {
                            $0.presentationName.localizedStandardCompare($1.presentationName) == .orderedAscending
                        }
                        return try await HanlinAgentTemplateSelection.readTemplates(rows) { row in
                            guard !row.isDeleted, row.modelContext === modelContext else { return nil }
                            return try row.agentProfileSnapshot()
                        }
                    }) { selected, openingDraft in
                        let row = models.first {
                            !$0.isDeleted && $0.identity == "agent"
                                && $0.id == selected.profile.id && $0.modelContext === modelContext
                        }
                        let current = try row?.agentProfileSnapshot()
                        try HanlinAgentTemplateSelection.apply(template: selected, destination: openingDraft,
                            currentTemplate: current, currentDestination: profile) { source in
                                replaceDraft(with: source)
                            }
                    }
                } label: {
                    Label(HanlinAgentTemplateText.string("Agent templates"), systemImage: "square.on.square")
                }
                .disabled(!models.contains {
                    !$0.isDeleted && $0.identity == "agent" && $0.id != profile.id
                })
                .accessibilityIdentifier("hanlin-agent-template-browser-open")
            }

            toolSection
            memorySection
            presentationSection
            homeSection
            childSection
            Section {
                NavigationLink {
                    HanlinAgentTeamLibraryView(profile: $profile, capabilities: capabilities, models: models)
                } label: {
                    LabeledContent(HanlinTeamText.value("library"), value: profile.teams.count.formatted())
                }
            } footer: { Text(HanlinTeamText.value("savedWithAgent")) }
            Section {
                NavigationLink {
                    HanlinAgentWorkflowLibraryView(workflows: $profile.workflows,
                        capabilities: capabilities, agents: templates)
                } label: {
                    LabeledContent(text("Workflows"), value: profile.workflows.count.formatted())
                }
                .accessibilityIdentifier("hanlin-agent-workflow-library")
            } footer: {
                Text(text("Create, edit and reuse workflows with variables, conditions and dependencies."))
            }
            if let existingModel {
                Section {
                    NavigationLink {
                        HanlinAgentTeamRunsView(profileID: existingModel.id)
                    } label: {
                        Label(HanlinTeamText.value("runs"), systemImage: "person.3.sequence")
                    }
                    NavigationLink {
                        HanlinAgentWorkflowRunsView(profileID: existingModel.id)
                    } label: {
                        Label(HanlinWorkflowRunText.value("workflow.run.title"), systemImage: "clock.arrow.circlepath")
                    }
                    NavigationLink {
                        HanlinAgentWorkspaceBrowserView(profileID: existingModel.id)
                    } label: {
                        Label(HanlinWorkspaceText.value("workspace.title"), systemImage: "folder")
                    }
                } footer: { Text(HanlinWorkflowRunText.value("workflow.run.savedFooter")) }
            }
            Section {
                NavigationLink {
                    HanlinAgentTriggerLibraryView(profile: $profile, agents: models)
                } label: {
                    LabeledContent(HanlinTriggerText.value("trigger.title"), value: profile.triggers.count.formatted())
                }
            }
            Section {
                NavigationLink {
                    HanlinAppleDeveloperPlaygroundView(profile: profile)
                } label: { Label(ApplePlaygroundText.value("playground.title"), systemImage: "hammer.circle") }
            }
            HanlinAgentRuntimeSection(runtime: $profile.runtime, profileID: $profile.id, models: models, validity: validity)
            HanlinAgentToolExportSection(exports: $profile.toolExports, profileID: $profile.id,
                agentName: profile.name, validity: validity)
            historySection

            Section {
                Button {
                    showsAgentTesting = true
                } label: {
                    Label(HanlinAgentTestingAppText.string("Agent tests"), systemImage: "checklist")
                }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-agent-testing-open")
            }

            Section {
                Button { importing = true } label: {
                    Label(text("Import agent"), systemImage: "square.and.arrow.down")
                }
                Button {
                    do { document = try HanlinAgentProfileDocument(profile: profile); exporting = true }
                    catch { self.error = error.localizedDescription }
                } label: { Label(text("Export agent"), systemImage: "square.and.arrow.up") }
                .disabled(!invalidFields.isEmpty)
            } footer: {
                Text(text("Import changes this draft. Save the agent to keep the changes."))
            }
        }
        .id(editGeneration)
        .accessibilityIdentifier("hanlin-agent-configuration-form")
        .navigationTitle(text("Agent configuration"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Done")) { dismiss() }.disabled(!invalidFields.isEmpty)
                    .accessibilityIdentifier("hanlin-agent-configuration-done")
            }
        }
        .task {
            do {
                presentation = try OpenUICatalogs.host(
                    appID: HanlinApplicationContextRegistry.configuration(for: modelContext.container).appIdentifier,
                    capabilities: ["original-host-actions"], motion: true, motionV2: true)
            } catch { self.error = error.localizedDescription }
            await catalogSession.prepare(modelContext: modelContext)
            let otherProfiles = models.filter { $0.identity == "agent" && $0.id != profile.id }
                .compactMap { try? $0.agentProfileSnapshot() }
            capabilities = HanlinComposerCapabilities.catalog()
                + HanlinAgentAssistantToolExports.descriptors(profiles: otherProfiles)
        }
        .sheet(isPresented: $showsAgentTesting) {
            HanlinAgentTestingLaunchView(
                profile: profile,
                savedProfiles: existingModel?.agentProfileHistory ?? [])
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                replaceDraft(with: try HanlinAgentProfile.imported(from: Data(contentsOf: url)))
            } catch { self.error = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "agent-\(profile.id.uuidString).json") { result in
            if case let .failure(failure) = result { error = failure.localizedDescription }
        }
        .alert(text("Could not update agent"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func replaceDraft(with source: HanlinAgentProfile, preservingTriggerIdentity: Bool = false) {
        // Imported/template automation is a new disabled identity. Opening this
        // same agent's version as a draft retains its original definitions.
        var replacement = preservingTriggerIdentity ? source : source.duplicated(id: profile.id)
        // Import/template/version-copy edits keep the current identity and revision.
        // The existing AllModels writer advances the revision only on Save.
        replacement.id = profile.id
        replacement.revision = profile.revision
        profile = replacement
        invalidFields.removeAll()
        editGeneration = UUID()
    }

    private var toolSection: some View {
        Section {
            Picker(text("Default tool exposure"), selection: $profile.defaultToolExposure) {
                ForEach(HanlinAgentToolExposure.allCases, id: \.self) {
                    Text(HanlinAgentEditorText.exposure($0)).tag($0)
                }
            }
            ForEach($profile.tools) { $selection in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        if let descriptor = capabilities.first(where: { $0.id == selection.attachment.reference.id }) {
                            HanlinToolIdentityIcon(capability: descriptor)
                            Text(descriptor.title).font(.headline)
                            Spacer()
                            if let action = descriptor.actions.first(where: { $0.id == selection.attachment.actionID }) {
                                Text(action.title).font(.caption).foregroundStyle(.secondary)
                            }
                        } else {
                            Text(selection.attachment.title).font(.headline)
                        }
                    }
                    Picker(text("Exposure"), selection: $selection.exposure) {
                        ForEach(HanlinAgentToolExposure.allCases, id: \.self) {
                            Text(HanlinAgentEditorText.exposure($0)).tag($0)
                        }
                    }
                    if let descriptor = capabilities.first(where: { $0.id == selection.attachment.reference.id }) {
                        NavigationLink(text("Parameters")) {
                            HanlinAgentCapabilityEditor(capability: descriptor, attachment: $selection.attachment)
                        }
                    } else {
                        Label(text("Unavailable on this device"), systemImage: "exclamationmark.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { profile.tools.remove(atOffsets: $0) }
            NavigationLink {
                ScrollView {
                    HanlinCapabilityPicker(capabilities: capabilities,
                        attachments: profile.tools.map(\.attachment)) { descriptor, action in
                            let attachment = descriptor.makeAttachment(actionID: action)
                            guard !profile.tools.contains(where: { $0.id == attachment.selectionKey }) else { return }
                            profile.tools.append(.init(attachment: attachment, exposure: .direct))
                        }
                        .padding()
                }
                .navigationTitle(text("Add capabilities"))
            } label: { Label(text("Add tools, Skills, MCP or MiniApps"), systemImage: "plus.circle") }
            NavigationLink {
                HanlinAgentToolReuseBrowser(destination: profile, load: loadAgentToolReuse,
                                           apply: addAgentToolReuse)
            } label: {
                Label(HanlinAgentToolReuseText.string("Use a saved agent as a tool"),
                      systemImage: "person.crop.circle.badge.plus")
            }
            .accessibilityIdentifier("hanlin-agent-tool-reuse-open")
        } header: { Text(text("Tools and capabilities")) }
        footer: {
            Text(text("Direct tools are sent in the first model request. Other tools can be discovered when needed. Availability and system permissions are checked when they run."))
        }
    }

    private func loadAgentToolReuse() async throws -> HanlinAgentToolReuseEditing.Inventory {
        let ownerID = profile.id
        let rows = try modelContext.fetch(FetchDescriptor<AllModels>()).filter {
            !$0.isDeleted && $0.modelContext === modelContext
                && $0.identity == "agent" && $0.id != ownerID
        }.sorted { $0.presentationName.localizedStandardCompare($1.presentationName) == .orderedAscending }
        let saved = try await HanlinAgentTemplateSelection.readTemplates(rows) { row in
            guard !row.isDeleted, row.modelContext === modelContext,
                  row.identity == "agent", row.id != ownerID else { return nil }
            return try row.agentProfileSnapshot()
        }
        let descriptors = HanlinAgentAssistantToolExports.descriptors(profiles: saved.profiles)
        return try await HanlinAgentToolReuseEditing.inventory(profiles: saved.profiles,
            unavailableProfileCount: saved.unavailableCount, descriptors: descriptors,
            providerID: HanlinAgentAssistantToolExports.providerID,
            capabilityID: { HanlinAgentAssistantToolExports.toolName(profileID: $0, actionID: $1) })
    }

    private func addAgentToolReuse(_ selected: HanlinAgentToolReuseEditing.Candidate,
                                  destination: HanlinAgentTemplateSelection.Snapshot,
                                  exposure: HanlinAgentToolExposure) throws {
        // Fetch original live rows at Add, even before a @Query redraw. No await
        // separates this fetch, exact comparisons and the existing draft write.
        let rows = try modelContext.fetch(FetchDescriptor<AllModels>()).filter {
            !$0.isDeleted && $0.modelContext === modelContext
                && $0.identity == "agent" && $0.id == selected.source.profile.id
        }
        guard rows.count <= 1 else { throw HanlinAgentToolReuseEditing.Failure.ambiguousSource }
        guard let row = rows.first, let profile = try row.agentProfileSnapshot() else {
            throw HanlinAgentToolReuseEditing.Failure.sourceUnavailable
        }
        let source = try HanlinAgentToolReuseEditing.Source(profile)
        let current = try HanlinAgentToolReuseEditing.candidate(source: source,
            actionID: selected.action.id,
            descriptors: HanlinAgentAssistantToolExports.descriptors(profiles: [profile]),
            providerID: HanlinAgentAssistantToolExports.providerID,
            capabilityID: HanlinAgentAssistantToolExports.toolName(profileID: profile.id,
                                                                 actionID: selected.action.id))
        let next = try HanlinAgentToolReuseEditing.appending(selected, destination: destination,
            currentSource: current, currentDestination: self.profile, exposure: exposure)
        self.profile = next
        try HanlinAgentToolReuseEditing.verifyApplied(next, current: self.profile)
    }

    private var memorySection: some View {
        Section {
            Picker(text("Memory"), selection: $profile.memoryScope) {
                ForEach(HanlinAgentMemoryScope.allCases, id: \.self) {
                    Text(HanlinAgentEditorText.memory($0)).tag($0)
                }
            }
            Toggle(text("Allow direct API use"), isOn: $profile.freeAPIAccess)
            if profile.freeAPIAccess {
                Toggle(text("Choose allowed Apple operations"), isOn: Binding(
                    get: { profile.appleOperationIDs != nil },
                    set: { profile.appleOperationIDs = $0 ? [] : nil }))
                if profile.appleOperationIDs != nil {
                    HanlinAgentAppleOperationField(profile: $profile) {
                        let language = Locale.current.language.languageCode?.identifier ?? "en"
                        return HanlinAppleCapabilityCatalog.operations.map {
                            .init(operationID: $0.operationID,
                                title: $0.title[language] ?? $0.title["en"] ?? $0.operationID,
                                frameworks: $0.frameworks, requestSchemaJSON: $0.requestSchemaJSON,
                                implementationStatus: $0.implementationStatus,
                                runtimeAvailability: $0.runtimeAvailability,
                                sourcePath: $0.sourcePath, documentationURLs: $0.documentationURLs)
                        }
                    }
                }
            }
            NavigationLink(text("Knowledge sources")) {
                Form {
                    Section {
                        ForEach(knowledge) { record in
                            Toggle(record.name, isOn: Binding(
                                get: { profile.knowledgeReferences.contains(record.id.uuidString) },
                                set: { selected in
                                    profile.knowledgeReferences.removeAll { $0 == record.id.uuidString }
                                    if selected { profile.knowledgeReferences.append(record.id.uuidString) }
                                }))
                        }
                    }
                    Section(text("Additional knowledge references")) {
                        HanlinAgentLineListField(title: text("Knowledge references"), values: $profile.knowledgeReferences)
                    }
                }
                .navigationTitle(text("Knowledge sources"))
            }
        } header: { Text(text("Memory, knowledge and API access")) }
        footer: { Text(text("References point to existing knowledge. Apple operation IDs come from the capability catalog; an empty selected list allows none.")) }
    }

    private var profileReference: Binding<String> {
        Binding(get: {
            guard let id = profile.presentationProfileID, let version = profile.presentationProfileVersion else { return "" }
            return PresentationReference(id, version: version).key
        }, set: { key in
            guard let selected = presentation?.availableProfiles.first(where: { $0.reference.key == key }) else {
                profile.presentationProfileID = nil; profile.presentationProfileVersion = nil; return
            }
            profile.presentationProfileID = selected.id; profile.presentationProfileVersion = selected.version
        })
    }

    private var presentationSection: some View {
        HanlinAgentPresentationSection(
            presentation: presentation,
            profileReference: profileReference)
    }

    private var homeSection: some View {
        Section {
            Picker(text("Home page"), selection: $profile.home.kind) {
                ForEach(HanlinAgentHomeConfiguration.Kind.allCases, id: \.self) {
                    Text(HanlinAgentEditorText.home($0)).tag($0)
                }
            }
            .accessibilityIdentifier("hanlin-agent-home-kind")
            HanlinAgentLineListField(title: text("Conversation starters"), values: $profile.suggestedStarters)
            NavigationLink(text("Preview home")) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HanlinAgentHomeView(profile: profile, mode: .preview, onDraft: { previewPrompt = $0 })
                        if !previewPrompt.isEmpty {
                            TextField(text("Start a conversation"), text: $previewPrompt, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("hanlin-agent-home-preview-draft")
                        }
                    }.padding()
                }
                .navigationTitle(text("Preview home"))
                .accessibilityIdentifier("hanlin-agent-home-preview-screen")
            }
            .accessibilityIdentifier("hanlin-agent-home-preview-open")
            if profile.home.kind == .openUI {
                Picker(text("Component library"), selection: Binding(
                    get: { profile.home.catalogID ?? "" },
                    set: { profile.home.catalogID = $0.isEmpty ? nil : $0 })) {
                        Text(text("Use chat libraries")).tag("")
                        if let presentation {
                            ForEach(presentation.catalogProviders, id: \.reference.key) { catalog in
                                Text(catalog.reference.key).tag(catalog.reference.id)
                            }
                        }
                    }
                TextEditor(text: Binding(get: {
                    if case let .object(content) = profile.home.content, case let .string(source)? = content["source"] { return source }
                    return ""
                }, set: { source in
                    var content: HanlinObject<HanlinJSONValue> = [:]
                    if case let .object(existing) = profile.home.content { content = existing }
                    content["source"] = .string(source)
                    profile.home.content = .object(content)
                }))
                .font(.system(.body, design: .monospaced)).frame(minHeight: 140)
                .accessibilityLabel(text("OpenUI page source"))
                .accessibilityIdentifier("hanlin-agent-home-source")
            }
            if profile.home.kind == .miniApp {
                Picker(text("MiniApp"), selection: Binding(
                    get: { profile.home.catalogID ?? "" },
                    set: { profile.home.catalogID = $0.isEmpty ? nil : $0; profile.home.entrypointID = nil })) {
                        Text(text("Choose a MiniApp")).tag("")
                        ForEach(catalogSession.host.items) { item in
                            Text(item.descriptor.name.preferredValue(forLocale: Locale.current.identifier)).tag(item.id.rawValue)
                        }
                    }
                if let item = catalogSession.host.items.first(where: { $0.id.rawValue == profile.home.catalogID }) {
                    Picker(text("App entrypoint"), selection: Binding(
                        get: { profile.home.entrypointID ?? "" },
                        set: { profile.home.entrypointID = $0.isEmpty ? nil : $0 })) {
                            Text(text("Default app entrypoint")).tag("")
                            ForEach(item.descriptor.entryPoints.filter { $0.kind == .app }, id: \.handler) { entry in
                                Text(entry.handler).tag(entry.handler)
                            }
                        }
                }
            }
        } header: { Text(text("Agent Home")) }
        footer: { Text(text("Write one conversation starter per line. Selecting a starter fills the composer so you can review it before sending.")) }
    }

    private var childSection: some View {
        Section {
            ForEach($profile.children) { $child in
                DisclosureGroup {
                    TextField(text("Role"), text: $child.role)
                    TextField(text("Child instructions"), text: $child.instructions, axis: .vertical)
                    Toggle(text("Pin current revision"), isOn: Binding(
                        get: { child.revision != nil },
                        set: { pin in
                            guard pin else {
                                child.revision = nil
                                return
                            }
                            do {
                                let rows = try modelContext.fetch(FetchDescriptor<AllModels>()).filter {
                                    !$0.isDeleted && $0.modelContext === modelContext
                                        && $0.identity == "agent" && $0.id == child.agentID
                                }
                                guard rows.count == 1, let row = rows.first,
                                      let current = try row.agentProfileSnapshot() else {
                                    throw HanlinHostError.staleContext
                                }
                                child.revision = current.revision
                            } catch { self.error = error.localizedDescription }
                        }))
                    if let revision = child.revision { LabeledContent(text("Revision"), value: revision.formatted()) }
                } label: {
                    Text(models.first { $0.id == child.agentID }?.presentationName ?? child.agentID.uuidString)
                }
            }
            .onDelete { profile.children.remove(atOffsets: $0) }
            Menu {
                ForEach(models.filter { candidate in candidate.identity == "agent" && candidate.id != profile.id
                    && !profile.children.contains(where: { $0.agentID == candidate.id }) }) { childModel in
                    Button(childModel.presentationName) {
                        guard !profile.children.contains(where: { $0.agentID == childModel.id }) else { return }
                        profile.children.append(.init(agentID: childModel.id))
                    }
                }
            } label: { Label(text("Add subagent"), systemImage: "person.badge.plus") }
            Toggle(text("Allow dynamic subagents"), isOn: $profile.runtime.allowsDynamicChildren)
        } header: { Text(text("Subagents and teams")) }
    }

    @ViewBuilder private var historySection: some View {
        if let existingModel {
            Section {
                NavigationLink {
                    HanlinAgentVersionHistoryView(model: existingModel, editorRevision: profile.revision,
                        actions: historyActions, onOpenDraft: {
                            replaceDraft(with: $0, preservingTriggerIdentity: true)
                        })
                } label: {
                    Label(text("Version history"), systemImage: "clock.arrow.circlepath")
                }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-agent-version-history")
            }
        }
    }
}

@MainActor
private struct HanlinAgentCapabilityEditor: View {
    let capability: HanlinComposerCapabilityDescriptor
    @Binding var attachment: HanlinCapabilityAttachment
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            HanlinCapabilityConfigurationView(capability: capability, attachment: $attachment, onDone: { dismiss() })
                .padding()
        }
        .navigationTitle(capability.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct HanlinAgentRuntimeSection: View {
    @Binding var runtime: HanlinAgentRuntimeConfiguration
    @Binding var profileID: UUID
    let models: [AllModels]
    let validity: (String, Bool) -> Void
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private func integer(_ path: WritableKeyPath<HanlinAgentRuntimeConfiguration, Int?>) -> Binding<Double?> {
        Binding(get: { runtime[keyPath: path].map(Double.init) },
                set: { runtime[keyPath: path] = $0.flatMap { Int(exactly: $0) } })
    }
    var body: some View {
        Section {
            HanlinAgentOptionalNumberField(text("Maximum steps"), key: "maxSteps",
                value: integer(\.maxSteps), integer: true, validity: validity)
            HanlinAgentOptionalNumberField(text("Concurrent subagents"), key: "maxConcurrentChildren",
                value: integer(\.maxConcurrentChildren), integer: true, validity: validity)
            HanlinAgentOptionalNumberField(text("Timeout in seconds"), key: "timeout",
                value: $runtime.timeoutSeconds, validity: validity)
            HanlinAgentOptionalNumberField(text("Temperature"), key: "temperature",
                value: $runtime.temperature, positive: false, validity: validity)
            TextField(text("Reasoning effort"), text: Binding(
                get: { runtime.reasoningEffort ?? "" }, set: { runtime.reasoningEffort = $0.isEmpty ? nil : $0 }))
            Picker(text("Fallback model"), selection: HanlinAgentEditorFallbackModelSelection.binding(
                reference: $runtime.fallbackModel, models: models)) {
                    Text(text("None")).tag(nil as UUID?)
                    ForEach(models.filter { $0.identity == "model" && $0.supportsTextGen }) {
                        Text($0.presentationName).tag(Optional($0.id))
                    }
                }
            DisclosureGroup(text("Structured response")) {
                HanlinAgentSchemaField(text("Response schema"), key: "responseSchema",
                    value: $runtime.responseSchema,
                    context: { [profileID.uuidString, "responseSchema"] },
                    validate: { schema in
                        _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                    }, validity: validity)
            }
        } header: { Text(text("Execution")) }
        footer: { Text(text("Leave limits empty to use all supported capacity. Provider, device and system limits still apply.")) }
    }
}

@MainActor
private struct HanlinAgentToolExportSection: View {
    @Binding var exports: [HanlinAgentToolExport]
    @Binding var profileID: UUID
    let agentName: String
    let validity: (String, Bool) -> Void
    @State private var editorIDs: [UUID]

    init(exports: Binding<[HanlinAgentToolExport]>, profileID: Binding<UUID>,
         agentName: String, validity: @escaping (String, Bool) -> Void) {
        self._exports = exports; self._profileID = profileID
        self.agentName = agentName; self.validity = validity
        _editorIDs = State(initialValue: exports.wrappedValue.map { _ in UUID() })
    }

    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    var body: some View {
        Section {
            ForEach(Array(editorIDs.enumerated()), id: \.element) { index, editorID in
                exportEditor(index, editorID: editorID)
            }
            .onDelete { indices in
                for index in indices {
                    validity("input-" + editorIDs[index].uuidString, true)
                    validity("output-" + editorIDs[index].uuidString, true)
                }
                exports.remove(atOffsets: indices)
                editorIDs.remove(atOffsets: indices)
            }
            Button {
                exports.append(.init(id: "invoke_" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "_"),
                    title: agentName))
                editorIDs.append(UUID())
            } label: { Label(text("Expose an agent action"), systemImage: "plus.circle") }
        } header: { Text(text("Agent as a Tool")) }
        footer: { Text(text("Other agents can call these named actions with the declared input and output schemas.")) }
    }

    private func exportEditor(_ index: Int, editorID: UUID) -> some View {
        let item = $exports[index]
        return DisclosureGroup(item.wrappedValue.title) {
                    TextField(text("Action ID"), text: Binding(get: { item.wrappedValue.id }, set: { item.wrappedValue.id = $0 }))
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField(text("Title"), text: item.title)
                    TextField(text("Summary"), text: item.summary, axis: .vertical)
                    TextField(text("Action instructions"), text: item.instructions, axis: .vertical)
                    Picker(text("Exposure"), selection: item.exposure) {
                        ForEach(HanlinAgentToolExposure.allCases, id: \.self) {
                            Text(HanlinAgentEditorText.exposure($0)).tag($0)
                        }
                    }
                    HanlinAgentSchemaField(text("Input schema"), key: "input-" + editorID.uuidString,
                        value: schemaBinding(index, editorID: editorID, output: false), requiredObject: true,
                        context: { schemaContext(index, editorID: editorID, output: false) },
                        isAvailable: { schemaAvailable(index, editorID: editorID) },
                        validate: { schema in
                            _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                        }, validity: validity)
                    HanlinAgentSchemaField(text("Output schema"), key: "output-" + editorID.uuidString,
                        value: schemaBinding(index, editorID: editorID, output: true),
                        context: { schemaContext(index, editorID: editorID, output: true) },
                        isAvailable: { schemaAvailable(index, editorID: editorID) },
                        validate: { schema in
                            _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                        }, validity: validity)
                }
    }

    private func schemaAvailable(_ index: Int, editorID: UUID) -> Bool {
        exports.indices.contains(index) && editorIDs.indices.contains(index) && editorIDs[index] == editorID
    }

    private func schemaContext(_ index: Int, editorID: UUID, output: Bool) -> [String] {
        let identity = schemaAvailable(index, editorID: editorID) ? exports[index].id : ""
        return [profileID.uuidString, editorID.uuidString, identity, output ? "outputSchema" : "inputSchema"]
    }

    private func schemaBinding(_ index: Int, editorID: UUID, output: Bool) -> Binding<HanlinJSONValue?> {
        Binding(get: {
            guard schemaAvailable(index, editorID: editorID) else { return nil }
            return output ? exports[index].outputSchema : exports[index].inputSchema
        }, set: { value in
            guard schemaAvailable(index, editorID: editorID) else { return }
            if output { exports[index].outputSchema = value }
            else if let value { exports[index].inputSchema = value }
        })
    }
}
