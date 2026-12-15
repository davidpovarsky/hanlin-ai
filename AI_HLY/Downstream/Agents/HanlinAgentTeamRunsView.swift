import SwiftUI
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts

@MainActor
struct HanlinAgentTeamRunsView: View {
    let profileID: UUID
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var center: HanlinTeamRunCenter?
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }

    var body: some View {
        Group {
            if let center { HanlinTeamRunsContent(center: center) }
            else if let error {
                ContentUnavailableView(text("runUnavailable"), systemImage: "exclamationmark.circle", description: Text(error))
            } else { ProgressView() }
        }
        .navigationTitle(text("runs"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard center == nil else { return }
            guard let application = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                error = HanlinWorkflowRunUIError.contextUnavailable.localizedDescription; return
            }
            let value = HanlinTeamRunCenter(profileID: profileID, application: application)
            center = value; value.refresh()
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { center?.refresh() } }
    }
}

@MainActor
private struct HanlinTeamRunsContent: View {
    let center: HanlinTeamRunCenter
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private var started: [UUID] { center.startedDefinitions.keys.sorted { $0.uuidString < $1.uuidString } }

    var body: some View {
        List {
            if let profile = center.profile {
                Section {
                    Text(profile.name).font(.headline)
                    LabeledContent(text("profileRevision"), value: profile.revision.formatted())
                    if profile.teams.isEmpty { Text(text("empty")).foregroundStyle(.secondary) }
                    ForEach(profile.teams) { definition in
                        NavigationLink {
                            HanlinTeamStartView(center: center, profile: profile, definition: definition)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(definition.title)
                                    Text(text("revision") + " " + definition.revision.formatted()).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "play.circle") }
                        }.accessibilityIdentifier("hanlin-team-run-" + definition.id.uuidString)
                    }
                } header: { Text(text("savedTeams")) }
                footer: { Text(text("savedRunFooter")) }
            }
            if !started.isEmpty {
                Section(text("startedHere")) {
                    ForEach(started, id: \.self) { id in
                        if let definition = center.startedDefinitions[id], let controller = center.controllers[id] {
                            NavigationLink {
                                HanlinTeamConversationActivity(center: center, conversationID: id, rowID: nil)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(definition.title)
                                    HStack {
                                        if controller.isRunning { ProgressView().controlSize(.small) }
                                        Text(HanlinTeamRunLabels.state(controller.state))
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                if center.history.isEmpty {
                    if center.warnings.isEmpty {
                        ContentUnavailableView(text("noHistory"), systemImage: "clock.arrow.circlepath", description: Text(text("historyFooter")))
                    } else {
                        ContentUnavailableView(text("historyUnavailable"), systemImage: "clock.badge.exclamationmark")
                    }
                }
                ForEach(center.history) { entry in
                    NavigationLink {
                        HanlinTeamRecordedRunView(center: center, initial: entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.definition.title).font(.headline)
                            Text(text("revision") + " " + entry.definition.revision.formatted()).font(.caption)
                            if let date = entry.updatedAt { Text(date, style: .relative).font(.caption).foregroundStyle(.secondary) }
                        }
                    }.accessibilityIdentifier("hanlin-team-history-" + entry.invocationID.uuidString)
                }
            } header: { Text(text("history")) }
            footer: { Text(text("historyFooter")) }
            if !center.warnings.isEmpty {
                Section(text("historyWarnings")) {
                    ForEach(Array(center.warnings.enumerated()), id: \.offset) { Text($0.element).foregroundStyle(.secondary).textSelection(.enabled) }
                }
            }
        }
        .refreshable { center.refresh() }
        .toolbar { Button { center.refresh() } label: { Label(text("refresh"), systemImage: "arrow.clockwise") } }
        .alert(text("runFailed"), isPresented: Binding(get: { center.error != nil }, set: { if !$0 { center.error = nil } })) {
            Button(text("ok"), role: .cancel) {}
        } message: { Text(center.error ?? "") }
    }
}

@MainActor
private struct HanlinTeamStartView: View {
    let center: HanlinTeamRunCenter
    let profile: HanlinAgentProfile
    let definition: HanlinAgentTeamDefinition
    @Environment(\.dismiss) private var dismiss
    @State private var inputs: HanlinJSONValue? = .object([:])
    @State private var assignments: [UUID: UUID] = [:]
    @State private var invalidFields: Set<String> = []
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }

    var body: some View {
        Form {
            Section {
                Text(definition.title).font(.headline)
                Text(definition.goal)
                LabeledContent(text("profileRevision"), value: profile.revision.formatted())
                LabeledContent(text("revision"), value: definition.revision.formatted())
                LabeledContent(text("scheduling"), value: text("scheduling." + definition.scheduling.rawValue))
            } footer: { Text(text("newConversationFooter")) }
            Section {
                HanlinAgentJSONField(text("inputs"), key: "team-run-inputs", value: $inputs, requiredObject: true) { key, valid in
                    if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
                }
                DisclosureGroup(text("inputSchema")) { HanlinTeamJSONPreview(value: definition.inputSchema) }
            }
            Section {
                ForEach(definition.members) { member in
                    if let routing = member.routing {
                        Picker(member.title, selection: Binding(get: { assignments[member.id] }, set: { assignments[member.id] = $0 })) {
                            Text(text(routing.mode == .automatic ? "useRouter" : "chooseAgent")).tag(nil as UUID?)
                            ForEach(routing.candidates) { candidate in
                                let profile = center.candidates.first { $0.id == candidate.agentID }
                                Text(profile?.name ?? (text("unavailable") + " · " + candidate.agentID.uuidString))
                                    .tag(Optional(candidate.agentID)).disabled(profile == nil)
                            }
                        }
                        Text(text("routingMode." + routing.mode.rawValue)).font(.caption).foregroundStyle(.secondary)
                    } else {
                        LabeledContent(member.title, value: member.dynamicProfile?.name
                            ?? center.candidates.first(where: { $0.id == member.agent?.agentID })?.name ?? text("unavailable"))
                    }
                }
            } header: { Text(text("assignments")) }
            footer: { Text(text("assignmentFooter")) }
            Section {
                Button {
                    do {
                        guard let inputs else { throw HanlinHostError.invalidArguments }
                        try center.start(definition, profile: profile, inputs: inputs, assignments: assignments)
                        self.inputs = .object([:]); dismiss()
                    } catch { self.error = error.localizedDescription }
                } label: { Label(text("start"), systemImage: "play.fill") }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-team-start")
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("start"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct HanlinTeamRecordedRunView: View {
    let center: HanlinTeamRunCenter
    let initial: HanlinTeamRunHistory
    @State private var workspaces: [HanlinAgentWorkspaceRun] = []
    @State private var workspaceEntryID: String?
    @State private var workspaceError: String?
    private var entry: HanlinTeamRunHistory? { center.history.first { $0.id == initial.id } }
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    var body: some View {
        List {
            if let entry {
                Section {
                    Text(entry.definition.goal)
                    LabeledContent(text("revision"), value: entry.definition.revision.formatted())
                    Text(entry.invocationID.uuidString).font(.caption.monospaced()).textSelection(.enabled)
                    NavigationLink(text("openActivity")) {
                        HanlinTeamConversationActivity(center: center, conversationID: entry.conversationID, rowID: entry.rowID)
                    }
                }
                ForEach(entry.definition.members) { definition in
                    Section(definition.title) {
                        let receipts = entry.members.filter { $0.memberID == definition.id }
                        if receipts.isEmpty { Text(text("noMemberReceipt")).foregroundStyle(.secondary) }
                        ForEach(receipts) { member in
                            VStack(alignment: .leading, spacing: 7) {
                                if let profile = member.profile { Text(profile.name).font(.headline) }
                                Text(text("outcome." + member.outcome)).foregroundStyle(.secondary)
                                Text(member.id.uuidString).font(.caption.monospaced()).textSelection(.enabled)
                                if !member.output.isEmpty {
                                    DisclosureGroup(text("recordedOutput")) { Text(member.output).textSelection(.enabled) }
                                }
                            }
                        }
                    }
                }
                Section(text("artifacts")) {
                    if workspaceEntryID != entry.id {
                        ProgressView()
                    } else if let workspaceError {
                        Text(workspaceError).foregroundStyle(.secondary).textSelection(.enabled)
                    } else if workspaces.isEmpty {
                        Text(text("workspaceUnavailable")).foregroundStyle(.secondary)
                    } else {
                        ForEach(workspaces) { workspace in
                            NavigationLink {
                                HanlinAgentWorkspaceBrowserView(rootConversationID: entry.conversationID, runID: workspace.id)
                            } label: {
                                Label {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(workspace.profileName ?? HanlinWorkspaceText.value("workspace.title"))
                                        Text(workspace.id.uuidString).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    }
                                } icon: { Image(systemName: "folder") }
                            }
                            .accessibilityIdentifier("hanlin-team-workspace-" + workspace.id.uuidString)
                        }
                    }
                }
            } else {
                ContentUnavailableView(text("historyUnavailable"), systemImage: "clock.badge.exclamationmark")
            }
        }
        .navigationTitle(initial.definition.title)
        .refreshable {
            center.refreshHistory()
            reloadWorkspaces()
        }
        .task(id: entry) { reloadWorkspaces() }
    }

    private func reloadWorkspaces() {
        guard let entry else { workspaces = []; workspaceEntryID = nil; workspaceError = nil; return }
        do {
            workspaces = try center.workspaceRuns(for: entry)
            workspaceError = nil
        } catch {
            workspaces = []
            workspaceError = error.localizedDescription
        }
        workspaceEntryID = entry.id
    }
}

@MainActor
private struct HanlinTeamConversationActivity: View {
    let center: HanlinTeamRunCenter
    let conversationID: UUID
    let rowID: UUID?
    @State private var controller: HanlinConversationController?
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinTeamText.value(key) }
    private var messages: [HanlinConversationMessageSnapshot] {
        controller?.messages.filter { $0.role == "assistant" && (rowID == nil || $0.id == rowID) } ?? []
    }

    var body: some View {
        List {
            if let controller {
                Section {
                    Text(HanlinTeamRunLabels.state(controller.state))
                    NavigationLink(text("openConversation")) {
                        HanlinConversationView(context: center.application, conversationID: conversationID, matchedMessageID: rowID)
                    }
                    if controller.isRunning, let admission = controller.lastAdmission,
                       center.controllers[conversationID] === controller {
                        Button(text("stop"), role: .destructive) {
                            do { try center.stop(conversationID: conversationID, admission: admission) }
                            catch { self.error = error.localizedDescription }
                        }
                    } else if controller.state == .preparing, center.controllers[conversationID] === controller {
                        Button(text("stop"), role: .destructive) {
                            do { try center.stopPreparing(controller) }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                }
                if let request = controller.sessionOwner.consent.pending {
                    HanlinWorkflowOriginalApprovalView(owner: controller.sessionOwner, requestID: request.id)
                }
                ForEach(messages) { message in
                    Section {
                        HanlinToolActivityView(message: message, controller: controller,
                            isActive: controller.isRunning && controller.lastAdmission?.responseRowID == message.id)
                    }
                }
                if let result = controller.lastTeamResult {
                    Section { DisclosureGroup(text("actualResult")) { HanlinTeamJSONPreview(value: result) } }
                }
            } else if error == nil { ProgressView() }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("activity"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard controller == nil else { return }
            do {
                let value = try center.controllers[conversationID] ?? center.application.conversationController(conversationID)
                if !value.isRunning { try value.refreshHistory() }
                controller = value
            } catch { self.error = error.localizedDescription }
        }
        .refreshable {
            do {
                let value = try controller ?? center.controllers[conversationID]
                    ?? center.application.conversationController(conversationID)
                if !value.isRunning { try value.refreshHistory() }
                controller = value
                error = nil
                center.refreshHistory()
            }
            catch { self.error = error.localizedDescription }
        }
    }
}

private enum HanlinTeamRunLabels {
    static func state(_ state: HanlinConversationControllerState) -> String {
        switch state {
        case .idle: HanlinTeamText.value("runState.idle")
        case .preparing: HanlinTeamText.value("runState.preparing")
        case .streaming: HanlinTeamText.value("runState.streaming")
        case .completed: HanlinTeamText.value("runState.completed")
        case .cancelled: HanlinTeamText.value("runState.cancelled")
        case .failed(let message): HanlinTeamText.value("runState.failed") + ": " + message
        }
    }
}

private struct HanlinTeamJSONPreview: View {
    let value: HanlinJSONValue
    var body: some View {
        Text((try? HanlinWorkflowJSON.display(value)) ?? "")
            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
    }
}
