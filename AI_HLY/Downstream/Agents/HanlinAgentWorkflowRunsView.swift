import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HanlinChatUI
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinLocalization
import HanlinMiniAppCore

enum HanlinWorkflowRunText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "WorkflowRuns", bundle: HanlinLocalization.bundle)
    }
    static func state(_ value: HanlinAgentWorkflowRun.State) -> String { Self.value("workflow.run.state." + value.rawValue) }
    static func checkpoint(_ value: HanlinWorkflowStepCheckpoint.State) -> String { Self.value("workflow.run.checkpoint." + value.rawValue) }
}

/// Reads saved profiles and original workflow receipts. The optional chat owner
/// is the actual ChatView instance, passed through without an extra registry.
@MainActor
struct HanlinAgentWorkflowRunsView: View {
    let profileID: UUID
    var conversationID: UUID? = nil
    var liveOwner: HanlinAppAgentSessionOwner? = nil
    var temporary = false
    var lifetime: HanlinConversationLifetime? = nil
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var center: HanlinWorkflowRunCenter?
    @State private var initializationError: String?
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    private struct SourceIdentity: Hashable {
        let profileID: UUID
        let lifetime: ObjectIdentifier?
        let isInvalidated: Bool
    }
    private var sourceIdentity: SourceIdentity {
        .init(profileID: profileID, lifetime: lifetime.map(ObjectIdentifier.init),
              isInvalidated: lifetime?.isInvalidated ?? false)
    }
    private var hasCurrentCenter: Bool {
        center?.profileID == profileID && center?.lifetime === lifetime
    }

    var body: some View {
        Group {
            if let center, hasCurrentCenter { HanlinWorkflowRunsContent(center: center) }
            else if let initializationError {
                ContentUnavailableView(text("workflow.run.unavailable"), systemImage: "exclamationmark.circle",
                    description: Text(initializationError))
            } else { ProgressView() }
        }
        .navigationTitle(text("workflow.run.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: sourceIdentity) {
            if hasCurrentCenter {
                center?.refresh()
                return
            }
            initializationError = nil
            guard let application = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                initializationError = HanlinWorkflowRunUIError.contextUnavailable.localizedDescription
                return
            }
            let value = HanlinWorkflowRunCenter(profileID: profileID, application: application,
                liveOwner: liveOwner, conversationID: conversationID, temporary: temporary, lifetime: lifetime)
            center = value
            value.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, hasCurrentCenter { center?.refresh() }
        }
    }
}

@MainActor
private struct HanlinWorkflowRunsContent: View {
    let center: HanlinWorkflowRunCenter
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    var body: some View {
        List {
            if let profile = center.profile {
                Section {
                    Text(profile.name).font(.headline)
                    LabeledContent(text("workflow.run.profileRevision"), value: profile.revision.formatted())
                    if profile.workflows.isEmpty {
                        Text(text("workflow.run.noDefinitions")).foregroundStyle(.secondary)
                    }
                    ForEach(profile.workflows) { definition in
                        NavigationLink {
                            HanlinWorkflowStartView(center: center, profile: profile, definition: definition)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(definition.title)
                                    Text(text("workflow.run.revision") + " " + definition.revision.formatted())
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "play.circle") }
                        }
                        .accessibilityIdentifier("hanlin-workflow-run-definition-" + definition.id.uuidString)
                    }
                } header: { Text(text("workflow.run.savedDefinitions")) }
                footer: { Text(text("workflow.run.savedFooter")) }
            }
            if !center.preparingRequests.isEmpty {
                Section {
                    HStack {
                        ProgressView()
                        Text(text("workflow.run.preparing") + " · " + center.preparingRequests.count.formatted())
                    }
                }
            }
            if !center.approvals.isEmpty {
                Section(text("workflow.run.pendingRequests")) {
                    ForEach(center.approvals) { approval in
                        HanlinWorkflowOriginalApprovalView(owner: approval.owner, requestID: approval.id) { allowed in
                            do { try center.answerApproval(approval, allowed: allowed) }
                            catch { center.error = error.localizedDescription }
                        }
                    }
                }
            }
            Section {
                if center.runs.isEmpty {
                    ContentUnavailableView(text("workflow.run.empty"), systemImage: "clock.arrow.circlepath",
                        description: Text(text("workflow.run.emptyDetail")))
                }
                ForEach(center.runs) { entry in
                    NavigationLink {
                        HanlinWorkflowRunDetailView(center: center, entryID: entry.id)
                    } label: {
                        HanlinWorkflowRunSummary(entry: entry, live: center.hasLiveOwner(entry),
                            executing: center.isExecuting(entry))
                    }
                    .accessibilityIdentifier("hanlin-workflow-history-" + entry.run.id.uuidString)
                }
            } header: { Text(text("workflow.run.history")) }
            if !center.historyWarnings.isEmpty {
                Section(text("workflow.run.historyWarnings")) {
                    ForEach(Array(center.historyWarnings.enumerated()), id: \.offset) { item in
                        Text(item.element).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
        }
        .refreshable { center.refresh() }
        .onChange(of: center.liveAdmissionIDs) { _, _ in center.refreshHistory() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { center.refresh() } label: { Label(text("workflow.run.refresh"), systemImage: "arrow.clockwise") }
            }
        }
        .alert(text("workflow.run.requestFailed"), isPresented: Binding(
            get: { center.error != nil }, set: { if !$0 { center.error = nil } })) {
                Button(text("workflow.run.ok"), role: .cancel) {}
            } message: { Text(center.error ?? "") }
    }
}

private struct HanlinWorkflowRunSummary: View {
    let entry: HanlinWorkflowRunEntry
    let live: Bool
    let executing: Bool
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.run.definition.title).font(.headline)
            HStack {
                if executing { ProgressView().controlSize(.small) }
                Text(HanlinWorkflowRunText.state(entry.run.state))
                Text("·")
                Text(text(live ? "workflow.run.liveOwner" : "workflow.run.storedReceipt"))
            }.font(.caption).foregroundStyle(.secondary)
            if !entry.conversationTitle.isEmpty {
                Text(entry.conversationTitle).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text(entry.run.updatedAt, style: .relative)
                if entry.temporary { Text("·"); Text(text("workflow.run.temporary")) }
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}

@MainActor
private struct HanlinWorkflowStartView: View {
    let center: HanlinWorkflowRunCenter
    let profile: HanlinAgentProfile
    let definition: HanlinAgentWorkflowDefinition
    @Environment(\.dismiss) private var dismiss
    @State private var inputs: HanlinJSONValue? = .object([:])
    @State private var invalidFields: Set<String> = []
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    var body: some View {
        Form {
            Section {
                Text(definition.title).font(.headline)
                if !definition.summary.isEmpty { Text(definition.summary) }
                LabeledContent(text("workflow.run.profileRevision"), value: profile.revision.formatted())
                LabeledContent(text("workflow.run.workflowRevision"), value: definition.revision.formatted())
            } footer: { Text(text("workflow.run.newConversationFooter")) }
            Section {
                HanlinAgentJSONField(text("workflow.run.inputs"), key: "workflow-run-inputs", value: $inputs,
                    requiredObject: true) { key, valid in
                        if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
                    }
                DisclosureGroup(text("workflow.run.inputSchema")) { json(definition.inputSchema) }
                DisclosureGroup(text("workflow.run.savedDefaults")) {
                    Text((try? HanlinWorkflowJSON.display(definition.defaultInputs)) ?? "")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
                }
            } footer: { Text(text("workflow.run.inputFooter")) }
            Section {
                Button {
                    do {
                        guard let inputs else { throw HanlinWorkflowRunUIError.invalidInputs }
                        try center.start(definition, profile: profile, inputs: inputs)
                        self.inputs = .object([:])
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                } label: { Label(text("workflow.run.start"), systemImage: "play.fill") }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-workflow-run-start")
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("workflow.run.start"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func json(_ value: HanlinJSONValue) -> some View {
        Text((try? HanlinWorkflowJSON.display(value)) ?? "")
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
    }
}

@MainActor
struct HanlinWorkflowOriginalApprovalView: View {
    let owner: HanlinAppAgentSessionOwner
    let requestID: UUID
    var answer: (@MainActor (Bool) -> Void)? = nil
    var body: some View {
        if let request = owner.consent.pending, request.id == requestID {
            let presentation = ChatToolApprovalPresentation.original(request) { allowed in
                guard owner.consent.pending?.id == request.id else { return }
                if let answer { answer(allowed) }
                else { owner.consent.answer(id: request.id, allowed: allowed) }
            }
            HanlinInlineToolApproval(requestID: presentation.requestID,
                toolName: presentation.toolName, reviewText: presentation.reviewText,
                remembersDecision: presentation.remembersDecision, answer: presentation.answer)
        }
    }
}

@MainActor
private struct HanlinWorkflowRunDetailView: View {
    let center: HanlinWorkflowRunCenter
    let entryID: String
    @State private var intervening = false
    @State private var copying: HanlinWorkflowRecordedCopy?
    @State private var workspaces: [HanlinAgentWorkspaceRun] = []
    @State private var workspaceEntryID: String?
    @State private var workspaceError: String?
    @State private var exporting = false
    @State private var document: ApplePlaygroundDocument?
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    var body: some View {
        Group {
            if let entry = center.entry(entryID) {
                detail(entry)
            } else {
                ContentUnavailableView(text("workflow.run.receiptUnavailable"), systemImage: "doc.questionmark")
            }
        }
        .navigationTitle(text("workflow.run.detail"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { refresh() } label: { Label(text("workflow.run.refresh"), systemImage: "arrow.clockwise") }
            }
        }
        .sheet(isPresented: $intervening) {
            if let entry = center.entry(entryID) {
                NavigationStack {
                    HanlinWorkflowInterventionView(center: center, entry: entry).id(entry.id)
                }
            }
        }
        .sheet(item: $copying) { review in
            NavigationStack { HanlinWorkflowRecordedCopyView(center: center, review: review) }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
            defaultFilename: "workflow-run-" + (center.entry(entryID)?.run.id.uuidString ?? "receipt") + ".json") { result in
                if case .failure(let failure) = result { error = failure.localizedDescription }
            }
        .alert(text("workflow.run.requestFailed"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("workflow.run.ok"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func detail(_ entry: HanlinWorkflowRunEntry) -> some View {
        List {
            Section {
                HanlinWorkflowRunSummary(entry: entry, live: center.hasLiveOwner(entry), executing: center.isExecuting(entry))
                LabeledContent(text("workflow.run.profileRevision"), value: entry.run.profile.revision.formatted())
                LabeledContent(text("workflow.run.workflowRevision"), value: entry.run.definition.revision.formatted())
                LabeledContent(text("workflow.run.completedCheckpoints"),
                    value: entry.run.checkpoints.values.filter { $0.state == .completed }.count.formatted())
                LabeledContent(text("workflow.run.recordedCheckpoints"), value: entry.run.checkpoints.count.formatted())
                LabeledContent(text("workflow.run.createdAt")) { Text(entry.run.createdAt, format: .dateTime) }
            } footer: {
                if !center.hasLiveOwner(entry), [.running, .pauseRequested, .queued].contains(entry.run.state) {
                    Text(text("workflow.run.noLiveClaim"))
                }
            }
            Section {
                if center.isExecuting(entry), entry.run.state == .running {
                    Button { command(.pause, entry: entry) } label: {
                        Label(text("workflow.run.pause"), systemImage: "pause.fill")
                    }
                }
                if HanlinWorkflowRunPresentation.canResume(entry.run, executing: center.isExecuting(entry)) {
                    Button { command(.resume, entry: entry) } label: {
                        Label(text("workflow.run.resume"), systemImage: "play.fill")
                    }
                }
                if entry.run.state != .completed {
                    Button {
                        do { try center.requireSource(); intervening = true }
                        catch { self.error = error.localizedDescription }
                    } label: {
                        Label(text("workflow.run.intervene"), systemImage: "slider.horizontal.3")
                    }
                }
                if ![.completed, .cancelled].contains(entry.run.state) {
                    Button(role: .destructive) { command(.cancel, entry: entry) } label: {
                        Label(text("workflow.run.cancel"), systemImage: "stop.fill")
                    }
                    if center.cancellationRequests.contains(entry.id) {
                        Label(text("workflow.run.cancellationRequested"), systemImage: "clock")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: { Text(text("workflow.run.controlFooter")) }
            if !center.approvals.isEmpty {
                Section(text("workflow.run.pendingRequests")) {
                    ForEach(center.approvals) { approval in
                        HanlinWorkflowOriginalApprovalView(owner: approval.owner, requestID: approval.id) { allowed in
                            do { try center.answerApproval(approval, allowed: allowed) }
                            catch { center.error = error.localizedDescription }
                        }
                    }
                }
            }
            Section(text("workflow.run.checkpoints")) {
                ForEach(entry.run.checkpoints.keys.sorted(), id: \.self) { path in
                    if let checkpoint = entry.run.checkpoints[path] {
                        checkpointRow(checkpoint, entry: entry)
                    }
                }
            }
            Section(text("workflow.run.artifacts")) {
                if workspaceEntryID != entry.id {
                    ProgressView()
                } else if let workspaceError {
                    Text(workspaceError).foregroundStyle(.secondary)
                } else if workspaces.isEmpty {
                    Text(text("workflow.run.workspaceUnavailable")).foregroundStyle(.secondary)
                } else {
                    ForEach(workspaces) { workspace in
                        NavigationLink {
                            HanlinAgentWorkspaceBrowserView(rootConversationID: entry.conversationID,
                                runID: workspace.id, lifetime: center.lifetime)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(workspace.profileName ?? text("workflow.run.openWorkspace"))
                                    Text(workspace.id.uuidString).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "folder") }
                        }
                        .accessibilityIdentifier("hanlin-workflow-workspace-" + workspace.id.uuidString)
                    }
                }
            }
            Section {
                DisclosureGroup(text("workflow.run.inputs")) { json(entry.run.inputs) }
                DisclosureGroup(text("workflow.run.variables")) {
                    Text((try? HanlinWorkflowJSON.display(entry.run.variables)) ?? "")
                        .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                }
                if let output = entry.run.output { DisclosureGroup(text("workflow.run.output")) { json(output) } }
                if let result = center.lastResults[entry.id] {
                    DisclosureGroup(text("workflow.run.controlReceipt")) { json(result) }
                }
                Button {
                    do { copying = try center.recordedCopy(of: entry) }
                    catch { self.error = error.localizedDescription }
                } label: { Label(text("workflow.run.saveAsWorkflow"), systemImage: "plus.square.on.square") }
                .disabled(center.profile == nil)
                .accessibilityIdentifier("hanlin-workflow-copy-recorded-definition")
                Button {
                    do { document = .init(text: try center.exportReceipt(for: entry)); exporting = true }
                    catch { self.error = error.localizedDescription }
                } label: { Label(text("workflow.run.exportReceipt"), systemImage: "square.and.arrow.up") }
                LabeledContent(text("workflow.run.runID"), value: entry.run.id.uuidString).font(.caption).textSelection(.enabled)
                LabeledContent(text("workflow.run.conversationID"), value: entry.conversationID.uuidString).font(.caption).textSelection(.enabled)
            }
        }
        .refreshable { refresh() }
        .task(id: entry) { loadWorkspaces(for: entry) }
    }

    private func refresh() {
        center.refreshHistory()
        guard let current = center.entry(entryID) else {
            workspaces = []
            workspaceError = nil
            workspaceEntryID = nil
            return
        }
        // Explicit refresh also retries artifact reads when the run itself is unchanged.
        loadWorkspaces(for: current)
    }

    private func loadWorkspaces(for entry: HanlinWorkflowRunEntry) {
        do {
            workspaces = try center.workspaceRuns(for: entry)
            workspaceError = nil
        } catch {
            workspaces = []
            workspaceError = error.localizedDescription
        }
        workspaceEntryID = entry.id
    }

    private func checkpointRow(_ checkpoint: HanlinWorkflowStepCheckpoint, entry: HanlinWorkflowRunEntry) -> some View {
        DisclosureGroup {
            LabeledContent(text("workflow.run.invocationID"), value: checkpoint.invocationID.uuidString)
                .font(.caption).textSelection(.enabled)
            if let error = checkpoint.error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            if let started = checkpoint.startedAt { LabeledContent(text("workflow.run.startedAt")) { Text(started, format: .dateTime) } }
            if let ended = checkpoint.finishedAt { LabeledContent(text("workflow.run.finishedAt")) { Text(ended, format: .dateTime) } }
            if let output = checkpoint.output { json(output) }
            if let receipt = checkpoint.receipt {
                Text((try? HanlinWorkflowJSON.display(receipt)) ?? "")
                    .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
            if HanlinWorkflowRunPresentation.canReconcile(checkpoint, executing: center.isExecuting(entry)) {
                Button { command(.reconcile, entry: entry, checkpoint: checkpoint.path) } label: {
                    Label(text("workflow.run.reconcile"), systemImage: "arrow.triangle.2.circlepath")
                }
            }
            if HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: center.isExecuting(entry)) {
                Button { command(.retry, entry: entry, checkpoint: checkpoint.path) } label: {
                    Label(text("workflow.run.retry"), systemImage: "arrow.clockwise")
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(checkpoint.path).font(.system(.body, design: .monospaced))
                    .environment(\.layoutDirection, .leftToRight)
                Text(HanlinWorkflowRunText.checkpoint(checkpoint.state)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func command(_ operation: HanlinAgentWorkflowCommand.Operation, entry: HanlinWorkflowRunEntry,
                         checkpoint: String? = nil) {
        Task { @MainActor in
            do { try await center.control(operation, entry: entry, checkpointPath: checkpoint) }
            catch { self.error = error.localizedDescription }
        }
    }
    private func json(_ value: HanlinJSONValue) -> some View {
        Text((try? HanlinWorkflowJSON.display(value)) ?? "")
            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
    }
}

@MainActor
private struct HanlinWorkflowRecordedCopyView: View {
    let center: HanlinWorkflowRunCenter
    let review: HanlinWorkflowRecordedCopy
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var models: [AllModels]
    @State private var catalogSession = NativeAppsLaunchSession()
    @State private var capabilities: [HanlinComposerCapabilityDescriptor] = []
    @State private var catalogReady = false
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    private var agents: [AllModels] {
        models.filter { $0.identity == "agent" && $0.id != review.profile.id
            && !$0.isHidden && !$0.isDeleted && $0.agentProfile != nil }
            .sorted { $0.presentationName.localizedStandardCompare($1.presentationName) == .orderedAscending }
    }
    private var reviewSummary: String {
        [
            text("workflow.run.copyReview"),
            review.profile.name + " · " + text("workflow.run.profileRevision") + " " + review.profile.revision.formatted(),
            review.source.run.definition.title + " · " + text("workflow.run.workflowRevision") + " " + review.source.run.definition.revision.formatted(),
            text("workflow.run.runID") + ": " + review.source.run.id.uuidString
        ].joined(separator: "\n")
    }

    var body: some View {
        HanlinWorkflowDefinitionEditor(initial: review.definition, original: nil,
            library: review.profile.workflows, capabilities: capabilities, agents: agents,
            reviewSummary: reviewSummary, saveTitle: text("workflow.run.saveCopy"),
            saveFooter: text("workflow.run.copySaveFooter")) { candidate in
                try center.saveRecordedCopy(candidate, from: review)
                dismiss()
            }
        .task {
            guard !catalogReady else { return }
            await catalogSession.prepare(modelContext: modelContext)
            capabilities = HanlinComposerCapabilities.catalog()
                + HanlinAgentAssistantToolExports.descriptors(profiles: agents.compactMap { try? $0.agentProfileSnapshot() })
            catalogReady = true
        }
    }
}

struct HanlinWorkflowInterventionSubmissionState {
    struct Request {
        let id: UUID
        let variables: [String: HanlinJSONValue]
        let inputs: HanlinJSONValue?
    }

    private enum Phase {
        case ready
        case submitting(UUID)
        case retired
    }

    private var phase = Phase.ready

    var canSubmit: Bool {
        if case .ready = phase { return true }
        return false
    }

    mutating func admit(
        variables: [String: HanlinJSONValue],
        updatesInputs: Bool,
        inputPatch: HanlinJSONValue?,
        hasInvalidFields: Bool,
        canRepairInputs: Bool
    ) throws -> Request? {
        guard canSubmit, !hasInvalidFields else { return nil }
        if updatesInputs {
            guard canRepairInputs, let inputPatch, case .object = inputPatch else {
                throw HanlinHostError.staleContext
            }
        }
        let request = Request(id: UUID(), variables: variables, inputs: updatesInputs ? inputPatch : nil)
        phase = .submitting(request.id)
        return request
    }

    func owns(_ request: Request) -> Bool {
        guard case .submitting(let id) = phase else { return false }
        return id == request.id
    }

    mutating func finish(_ request: Request, allowsRetry: Bool) -> Bool {
        guard owns(request) else { return false }
        phase = allowsRetry ? .ready : .retired
        return true
    }

    mutating func retire() {
        phase = .retired
    }
}

@MainActor
private struct HanlinWorkflowInterventionView: View {
    let center: HanlinWorkflowRunCenter
    let entry: HanlinWorkflowRunEntry
    @Environment(\.dismiss) private var dismiss
    @State private var patch: [String: HanlinJSONValue] = [:]
    @State private var updatesInputs = false
    @State private var inputPatch: HanlinJSONValue? = .object([:])
    @State private var invalid: Set<String> = []
    @State private var submission = HanlinWorkflowInterventionSubmissionState()
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinWorkflowRunText.value(key) }

    private var canRepairInputs: Bool {
        guard let current = center.entry(entry.id) else { return false }
        return [.paused, .awaitingInput].contains(current.run.state) && !center.isExecuting(current)
    }

    var body: some View {
        Form {
            Section {
                HanlinWorkflowCodableField(text("workflow.run.variablePatch"), key: "workflow-run-patch", value: $patch) { key, valid in
                    if valid { invalid.remove(key) } else { invalid.insert(key) }
                }
            } footer: { Text(text("workflow.run.interventionFooter")) }
            if canRepairInputs || updatesInputs {
                Section {
                    Toggle(text("workflow.run.updateInputs"), isOn: Binding(get: { updatesInputs }, set: { enabled in
                        updatesInputs = enabled
                        if !enabled { invalid = invalid.filter { !$0.hasPrefix("workflow-input-patch") } }
                    }))
                    .disabled(!canRepairInputs && !updatesInputs)
                    if updatesInputs {
                        HanlinAgentJSONField(text("workflow.run.inputPatch"), key: "workflow-input-patch",
                            value: $inputPatch, requiredObject: true) { key, valid in
                                if valid { invalid.remove(key) } else { invalid.insert(key) }
                            }
                    }
                } footer: { Text(text("workflow.run.inputRepairFooter")) }
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("workflow.run.intervene"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { submission.retire() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("workflow.run.dismiss")) {
                    submission.retire()
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("workflow.run.apply")) { apply() }
                    .disabled(!invalid.isEmpty || !submission.canSubmit || (updatesInputs && !canRepairInputs))
            }
        }
    }

    private func apply() {
        let request: HanlinWorkflowInterventionSubmissionState.Request
        do {
            guard let admitted = try submission.admit(
                variables: patch, updatesInputs: updatesInputs, inputPatch: inputPatch,
                hasInvalidFields: !invalid.isEmpty, canRepairInputs: updatesInputs && canRepairInputs
            ) else { return }
            request = admitted
        } catch {
            self.error = error.localizedDescription
            return
        }

        Task { @MainActor in
            guard submission.owns(request) else { return }
            do {
                if request.inputs != nil, !canRepairInputs {
                    throw HanlinHostError.staleContext
                }
                try await center.control(.intervene, entry: entry, variables: request.variables, inputs: request.inputs)
                guard submission.finish(request, allowsRetry: false) else { return }
                patch = [:]
                inputPatch = .object([:])
                dismiss()
            } catch {
                guard submission.finish(request, allowsRetry: true) else { return }
                self.error = error.localizedDescription
            }
        }
    }
}
