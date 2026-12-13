import Foundation
import HanlinAgentActivityCore
import HanlinPlatformContracts

/// Deterministic, local receipts for the original presentation API. This does
/// not invoke a provider, MCP server, computer, shell or real tool.
enum LabActivityScenario: String, CaseIterable {
    case webSearch, computer, terminal, parallelTools, delegation, approval, failure, cancellation, creative, all

    var title: String {
        switch self {
        case .webSearch: "Activity · Web search & sources"
        case .computer: "Activity · Computer & files"
        case .terminal: "Activity · Terminal & code"
        case .parallelTools: "Activity · Parallel tools"
        case .delegation: "Activity · Subagent"
        case .approval: "Activity · Tool approval"
        case .failure: "Activity · Tool failure"
        case .cancellation: "Activity · Cancel active tool"
        case .creative: "Activity · Audio, writing & image creation"
        case .all: "Activity · Complete local walkthrough"
        }
    }

    var answer: String {
        switch self {
        case .webSearch: "The demonstration found two sample sources. [source](https://example.org/) [source](https://example.com/) Expand the original search row to inspect its query and references. No network search was performed."
        case .approval: "The local approval scenario has ended. The activity history records your actual decision in this demonstration."
        case .failure: "The sample tool reported an error. The failed operation is retained in the activity history."
        default: "The local demonstration is complete. Expand the activity history above to review the original Hanlin tool rows and their results."
        }
    }

    var events: [LabActivityEvent] {
        let search: [LabActivityEvent] = [
            .start(.search), .complete(.search), .start(.read), .complete(.read)
        ]
        let computer: [LabActivityEvent] = [
            .start(.computer), .complete(.computer), .start(.file), .complete(.file)
        ]
        let terminal: [LabActivityEvent] = [
            .start(.terminal), .complete(.terminal), .start(.code), .complete(.code)
        ]
        let parallel: [LabActivityEvent] = [
            .start(.calendar), .start(.calculate), .complete(.calculate), .complete(.calendar)
        ]
        let creative: [LabActivityEvent] = [
            .start(.audio), .complete(.audio), .start(.draft), .complete(.draft), .start(.image), .complete(.image)
        ]
        let child: [LabActivityEvent] = [.delegate, .completeDelegate]
        let approval: [LabActivityEvent] = [.requestApproval, .complete(.approved)]
        switch self {
        case .webSearch: return search
        case .computer: return computer
        case .terminal: return terminal
        case .parallelTools: return parallel
        case .delegation: return child
        case .approval: return approval
        case .failure: return [.start(.failure), .fail(.failure)]
        case .cancellation: return [.start(.terminal), .cancel]
        case .creative: return creative
        case .all: return search + computer + terminal + parallel + creative + child + approval + [.start(.failure), .fail(.failure)]
        }
    }
}

enum LabActivityEvent {
    case start(LabDemoTool), complete(LabDemoTool), fail(LabDemoTool)
    case delegate, completeDelegate, requestApproval, cancel
}

enum LabDemoTool: String {
    case search, read, computer, file, terminal, code, calendar, calculate, approved, failure, delegate, audio, draft, image

    var name: String {
        switch self {
        case .search: "search_online"
        case .read: "read_web_page"
        case .computer: "demo_computer"
        case .file: "demo_file_read"
        case .terminal: "demo_terminal"
        case .code: "execute_python_code"
        case .calendar: "search_calendar_and_reminders"
        case .calculate: "calculate"
        case .approved: "demo_approval"
        case .failure: "demo_unavailable"
        case .delegate: "demo_delegate"
        case .audio: "apple_speech"
        case .draft: "create_knowledge_document"
        case .image: "apple_image"
        }
    }

    var input: String {
        switch self {
        case .search: #"{"query":"Hanlin SDK reference demo"}"#
        case .read: #"{"url":"https://example.org/"}"#
        case .computer: #"{"task":"Inspect local sample workspace"}"#
        case .file: #"{"path":"Demo/Report.txt"}"#
        case .terminal: #"{"command":"echo local-demo"}"#
        case .code: #"{"code":"sum([1, 2, 3])"}"#
        case .calendar: #"{"keyword":"Demo event"}"#
        case .calculate: #"{"expression":"12 + 30"}"#
        case .approved: #"{"action":"Approve a local sample receipt only"}"#
        case .failure: #"{"request":"Simulated unavailable service"}"#
        case .delegate: #"{"task":"Summarize the local sample"}"#
        case .audio: #"{"operation":"transcribe_file","path":"Sample.wav"}"#
        case .draft: #"{"title":"Sample notes"}"#
        case .image: #"{"task":"Prepare sample artwork"}"#
        }
    }

    var profile: ToolPresentationProfile {
        // Use the existing registry for built-in tools. The remaining metadata
        // is explicit host-provided presentation metadata, not a second renderer.
        switch self {
        case .search, .read, .code, .calendar, .calculate:
            return ToolPresentationProfileRegistry.resolve(toolName: name, argumentsJSON: input)
        default:
            let kind: ToolActivityPresentationKind
            let family: HanlinExecutionPresentationFamilyID
            let symbol: String
            let running: String
            let completed: String
            switch self {
            case .computer: (kind, family, symbol, running, completed) = (.inspect, .generic, "desktopcomputer", "Inspecting sample computer", "Inspected sample computer")
            case .file: (kind, family, symbol, running, completed) = (.read, .fileOperation, "doc.text", "Reading sample file", "Read sample file")
            case .terminal: (kind, family, symbol, running, completed) = (.execute, .command, "terminal", "Running sample command", "Ran sample command")
            case .approved: (kind, family, symbol, running, completed) = (.generic, .generic, "checkmark.shield", "Applying local approval", "Applied local approval")
            case .failure: (kind, family, symbol, running, completed) = (.inspect, .generic, "exclamationmark.triangle", "Checking sample service", "Checked sample service")
            case .delegate: (kind, family, symbol, running, completed) = (.generic, .generic, "person.crop.circle", "Delegating sample review", "Delegated sample review")
            case .audio: (kind, family, symbol, running, completed) = (.inspect, "audio-processing", "waveform", "Analyzing sample audio", "Analyzed sample audio")
            case .draft: (kind, family, symbol, running, completed) = (.write, "document-writing", "square.and.pencil", "Drafting sample notes", "Drafted sample notes")
            case .image: (kind, family, symbol, running, completed) = (.generate, .imageGeneration, "photo", "Creating sample artwork", "Created sample artwork")
            default: return ToolPresentationProfileRegistry.resolve(toolName: name, argumentsJSON: input)
            }
            return .init(identity: "lab.\(rawValue)", activity: .init(kind: kind, systemImage: symbol,
                runningTitle: running, completedTitle: completed, failedTitle: "Tool failed",
                visibleArgumentKeys: ["task", "path", "command", "action", "request"]),
                canonicalExecutionPresentation: .init(familyID: family, systemImage: symbol))
        }
    }

    var sources: [AgentActivitySource] {
        self == .search ? [
            .init(id: "lab-source-a", title: "Sample source A", url: "https://example.org/"),
            .init(id: "lab-source-b", title: "Sample source B", url: "https://example.com/")
        ] : []
    }

    var output: String {
        switch self {
        case .search: "Two local sample source receipts."
        case .read: "Sample reference content."
        case .computer: "Sample workspace inspected. No computer was accessed."
        case .file: "Report.txt — sample document contents."
        case .terminal: (1...40).map { "Sample output line \($0): verified local fixture" }.joined(separator: "\n")
            + "\nEnd of local sample output."
        case .code: "6"
        case .calendar: "Sample event: Reference review."
        case .calculate: "42"
        case .approved: "Local demonstration receipt approved."
        case .failure: "The sample service is unavailable."
        case .delegate: "Sample review completed."
        case .audio: "Local sample transcript; no audio was recorded or analyzed."
        case .draft: "Local sample document receipt."
        case .image: "Local sample image receipt; no image service was invoked."
        }
    }

    var kind: AgentActivityKind {
        self == .search ? .webSearch : .toolExecution
    }

    func callID(in run: AgentRun) -> String { "lab-\(run.id.uuidString)-\(rawValue)" }
}

/// The same AgentRun contract used by the production UI. Only local fixture
/// receipts are authored here; the SDK owns grouping, animation, title policy,
/// approvals, source disclosure and historical presentation.
enum LabActivityReceipts {
    static func begin(groupID: UUID, startedAt: Date) -> AgentRun {
        var run = AgentRun(groupID: groupID, providerID: "lab-local", modelID: "lab-fixture", startedAt: startedAt)
        run.pendingModelRequestID = "lab-model-\(run.id.uuidString)"
        return run
    }

    // Explicit public demonstration text, not a raw model thought trace.
    static let publicReasoningSummary = "The local demonstration compares the requested options and prepares a concise answer."
    static func publicReasoning(in run: inout AgentRun, now: Date = .now) {
        let step = AgentActivityStep(sequence: run.steps.count, kind: .reasoning,
            title: "Reasoning", userFacingSummary: "Comparing the requested options",
            summarySource: .providerReasoningSummary, status: .completed,
            startedAt: now, completedAt: now)
        run.steps.append(step)
        run.transcriptItems.append(.init(sequence: run.transcriptItems.count, kind: .reasoning,
            roundID: run.pendingModelRequestID, activityStepID: step.id,
            startedAt: now, completedAt: now, status: .completed, text: publicReasoningSummary,
            visibilityAfterCompletion: .collapseIntoThinking))
    }

    static func progress(_ title: String, family: HanlinExecutionPresentationFamilyID? = nil,
                         in run: inout AgentRun, now: Date = .now) {
        guard run.status == .running, run.finalAnswerStartedAt == nil else { return }
        let round = run.pendingModelRequestID ?? "lab-round-\(run.id.uuidString)"
        let step = AgentActivityStep(sequence: run.steps.count, kind: .progress,
            title: title, userFacingSummary: title, summarySource: .applicationGenerated,
            status: .completed, startedAt: now, completedAt: now,
            canonicalExecutionPresentation: family.map { .init(familyID: $0) })
        run.steps.append(step)
        run.transcriptItems.append(.init(sequence: run.transcriptItems.count, kind: .progress,
            roundID: round, activityStepID: step.id, startedAt: now, completedAt: now,
            status: .completed, text: title, visibilityAfterCompletion: .collapseIntoThinking))
    }

    static func start(_ tool: LabDemoTool, in run: inout AgentRun, now: Date = .now) {
        guard run.status == .running, !run.steps.contains(where: { $0.toolCallID == tool.callID(in: run) }) else { return }
        run.pendingModelRequestID = nil
        let profile = tool.profile
        let call = tool.callID(in: run)
        let step = AgentActivityStep(externalID: "execution:\(call)", sequence: run.steps.count,
            kind: tool.kind, presentationProfile: profile, title: profile.activity.runningTitle,
            subtitle: tool.name, status: .running, startedAt: now, input: tool.input,
            queryItems: tool == .search ? ["Hanlin SDK reference demo"] : [])
        run.steps.append(step)
        run.transcriptItems.append(.init(sequence: run.transcriptItems.count, kind: .toolActivity,
            callID: call, toolName: tool.name, activityStepID: step.id, startedAt: now,
            status: .running, visibilityAfterCompletion: .collapseIntoThinking))
    }

    static func complete(_ tool: LabDemoTool, status: AgentActivityStatus = .completed,
                         in run: inout AgentRun, now: Date = .now) {
        let call = tool.callID(in: run)
        guard let index = run.steps.firstIndex(where: { $0.toolCallID == call }),
              run.steps[index].status == .running || run.steps[index].status == .pending else { return }
        run.steps[index].status = status
        run.steps[index].completedAt = now
        if status == .completed {
            run.steps[index].output = tool.output
            run.steps[index].sourceItems = tool.sources
        } else if status == .failed {
            run.steps[index].errorDescription = tool.output
        }
        if let index = run.transcriptItems.firstIndex(where: { $0.callID == call }) {
            run.transcriptItems[index].status = status
            run.transcriptItems[index].completedAt = now
        }
    }

    static func requestApproval(in run: inout AgentRun) {
        start(.approved, in: &run)
        let call = LabDemoTool.approved.callID(in: run)
        run.approvals.append(.init(id: "approval-\(call)", canonicalRunID: run.id,
            callID: call, toolName: LabDemoTool.approved.name,
            reviewText: LabDemoTool.approved.input, disposition: .awaiting))
    }

    static func answerApproval(_ id: String, allow: Bool, in run: inout AgentRun) -> Bool {
        guard run.status == .running,
              let index = run.approvals.firstIndex(where: { $0.id == id && $0.disposition == .awaiting }) else { return false }
        run.approvals[index].disposition = allow ? .allowedOnce : .notApproved
        if !allow { complete(.approved, status: .cancelled, in: &run) }
        return true
    }

    static func delegate(in run: inout AgentRun, now: Date = .now) {
        start(.delegate, in: &run, now: now)
        let call = LabDemoTool.delegate.callID(in: run)
        var child = begin(groupID: UUID(), startedAt: now)
        progress("Reviewing local sample", in: &child, now: now)
        run.applyDelegation(.init(id: UUID(), parentRunID: run.id, parentToolCallID: call,
            agentID: UUID(), agentRevision: 1, agentName: "Sample reviewer", agentIcon: "person.crop.circle",
            providerID: "lab-local", modelID: "lab-fixture", role: "Local demonstration",
            sessionID: UUID(), status: .running, startedAt: now, run: child))
    }

    static func completeDelegate(in run: inout AgentRun, now: Date = .now) {
        guard var child = run.delegations.last, child.status == .running else { return }
        child.status = .completed; child.completedAt = now; child.resultText = "Local sample reviewed."
        if var childRun = child.run {
            finish(.completed, in: &childRun, now: now)
            child.run = childRun
        }
        run.applyDelegation(child)
        complete(.delegate, in: &run, now: now)
    }

    static func answerStarted(in run: inout AgentRun, now: Date = .now) {
        guard run.finalAnswerStartedAt == nil else { return }
        run.pendingModelRequestID = nil
        run.finalAnswerStartedAt = now
    }

    static func finish(_ status: AgentActivityStatus, in run: inout AgentRun, now: Date = .now) {
        run.pendingModelRequestID = nil
        run.status = status; run.completedAt = now
        for index in run.steps.indices where run.steps[index].status == .running || run.steps[index].status == .pending {
            run.steps[index].status = .cancelled; run.steps[index].completedAt = now
        }
        for index in run.transcriptItems.indices where run.transcriptItems[index].status == .running || run.transcriptItems[index].status == .pending {
            run.transcriptItems[index].status = .cancelled; run.transcriptItems[index].completedAt = now
        }
        for index in run.approvals.indices where run.approvals[index].disposition == .awaiting {
            run.approvals[index].disposition = .notApproved
        }
        for index in run.delegations.indices where run.delegations[index].status == .running {
            run.delegations[index].status = .cancelled; run.delegations[index].completedAt = now
            if var child = run.delegations[index].run {
                finish(.cancelled, in: &child, now: now)
                run.delegations[index].run = child
            }
        }
    }
}
