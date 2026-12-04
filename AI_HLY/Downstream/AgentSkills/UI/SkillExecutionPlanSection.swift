import HanlinLocalization
import Foundation
import HanlinPlatformContracts
import SwiftUI

/// Keeps passive plan/policy results within the lifetime of the selected action.
/// Lookups may finish after cancellation, so publication is checked after each await.
@MainActor
enum SkillExecutionPlanSelection {
    static func refresh<Plan, Policy>(
        loadPlan: @MainActor () async throws -> Plan,
        loadPolicy: @MainActor () async -> Policy,
        isCurrent: @MainActor () -> Bool,
        publish: @MainActor (Plan, Policy) throws -> Void
    ) async throws {
        guard !Task.isCancelled, isCurrent() else { return }
        do {
            let plan = try await loadPlan()
            guard !Task.isCancelled, isCurrent() else { return }
            let policy = await loadPolicy()
            guard !Task.isCancelled, isCurrent() else { return }
            try publish(plan, policy)
        } catch {
            guard !Task.isCancelled, isCurrent() else { return }
            throw error
        }
    }

    /// A cancelled job still needs current engine facts to recognize its receipt.
    /// This refresh is passive, independent of the cancelled observer, and still
    /// cannot publish after another selection or operation takes ownership.
    static func refreshCancelledPlan<Plan: Sendable>(
        loadPlan: @escaping @MainActor () async throws -> Plan,
        isCurrent: @MainActor () -> Bool,
        publish: @MainActor (Plan) -> Void
    ) async throws {
        guard isCurrent() else { return }
        do {
            let plan = try await Task { @MainActor in try await loadPlan() }.value
            guard isCurrent() else { return }
            publish(plan)
        } catch {
            guard isCurrent() else { return }
            throw error
        }
    }
}

/// Native controls over Runtime05 and the same execution tool used by chat.
@MainActor
struct SkillExecutionPlanSection: View {
    let skillID: HanlinSkillID
    let resources: [SkillResourceFile]
    @State private var path = ""
    @State private var engine: RuntimeKind = .node
    @State private var plan: SkillRuntimeContract.ExecutionPlan?
    @State private var receipt: SkillRuntimeService.Receipt?
    @State private var originalPolicy: SkillRuntimeOpenClaw.Report?
    @State private var output = ""
    @State private var findings: [SkillSyntaxFinding] = []
    @State private var error: String?
    @State private var working = false
    @State private var confirmRun = false
    @State private var operation: Task<Void, Never>?
    @State private var revision = UUID()

    private var scripts: [SkillResourceFile] {
        resources.filter { SkillRuntimeRequirements.suggestedEngine(path: $0.relativePath) != nil }
    }
    private var selectionID: String {
        skillID.rawValue + ":" + path + ":" + engine.rawValue + ":" + String(SkillStore.shared.revision)
    }

    var body: some View {
        let store = SkillStore.shared
        let _ = store.revision
        if HanlinSkillCatalog.shared.isInlineSystemInstruction(skillID) {
            Section(SkillL10n.string("Compatibility")) {
                statusRow(store.isSkillEnabled(id: skillID) ? SkillL10n.string("Unknown") : "DISABLED")
                lastTestRow(SkillL10n.string("Not recorded"))
            }
        } else {
            packageSection
        }
    }

    private var packageSection: some View {
        Section(SkillL10n.string("Compatibility")) {
            Picker(hanlin: "Action", selection: $path) {
                Text("Instructions", bundle: HanlinLocalization.bundle).tag("")
                ForEach(scripts) { Text($0.relativePath).tag($0.relativePath) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("hanlin-skill-action-picker")
            if !path.isEmpty {
                Picker(hanlin: "Engine", selection: $engine) {
                    ForEach(RuntimeKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("hanlin-skill-engine-picker")
            }
            statusRow(status)
            if let plan {
                LabeledContent(hanlin: "Source", value: String(plan.action.actionFingerprint.prefix(12)))
                if let binding = plan.binding {
                    LabeledContent(hanlin: "Observed engine", value: binding.engineVersion)
                }
                ForEach(plan.missingRequirements, id: \.id) { requirement in
                    Label(requirement.key.name, systemImage: "exclamationmark.circle")
                }
                ForEach(Array(plan.issues.enumerated()), id: \.offset) { _, issue in
                    Text(issue.code.rawValue).font(HanlinTypography.footnote).foregroundStyle(.secondary)
                }
            }
            if let originalPolicy {
                let availability = SkillL10n.string(originalPolicy.known
                    ? (originalPolicy.rawUpstreamResult?.eligible == true ? "Available" : "Unavailable") : "Unknown")
                LabeledContent(SkillL10n.string("Skill requirements"), value: availability)
                    .accessibilityValue(availability)
                    .accessibilityIdentifier("hanlin-skill-openclaw-policy")
                if !originalPolicy.invocation.userInvocable { Text(SkillL10n.string("This Skill does not allow manual invocation.")).font(HanlinTypography.footnote) }
                if originalPolicy.invocation.disableModelInvocation { Text(SkillL10n.string("This Skill is hidden from automatic model invocation.")).font(HanlinTypography.footnote) }
                ForEach(originalPolicy.unobserved, id: \.self) { Text($0).font(HanlinTypography.caption).foregroundStyle(.secondary) }
                if !originalPolicy.installHints.isEmpty {
                    Text(SkillL10n.string("Suggested installation")).font(HanlinTypography.headline)
                    ForEach(Array(originalPolicy.installHints.enumerated()), id: \.offset) { _, hint in
                        LabeledContent(hint.label ?? hint.kind, value: hint.target)
                            .accessibilityValue(hint.target)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("hanlin-skill-openclaw-install-hint")
                    }
                    Text(SkillL10n.string("Installer suggestions do not install anything automatically. Use a package manager available for the selected runtime."))
                        .font(HanlinTypography.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(Array(findings.prefix(64).enumerated()), id: \.offset) { _, finding in
                VStack(alignment: .leading) {
                    Text("\(finding.source.file):\(finding.source.line):\(finding.source.utf8Column)", bundle: HanlinLocalization.bundle)
                    Text(finding.value ?? finding.reason).textSelection(.enabled)
                    Text("\(finding.confidence.rawValue) · \(finding.reason)", bundle: HanlinLocalization.bundle).foregroundStyle(.secondary)
                }.font(HanlinTypography.caption)
            }
            lastTestRow(lastTest)
            if let receipt {
                Text("\(receiptIsCurrent ? receipt.status.rawValue : "Historical \(receipt.status.rawValue) — source or engine changed") · \(receipt.result.executionID.uuidString.prefix(8))", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.caption).textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-skill-execution-receipt")
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            if !path.isEmpty || HanlinSkillCatalog.shared.markdownDocument(for: skillID).map({ SkillRuntimeOpenClaw.requiresPolicy($0) || SkillRuntimeOpenClaw.hasInvocationMetadata($0) }) == true {
                Button(SkillL10n.string(path.isEmpty ? "Check compatibility" : "Start engine and recheck")) { begin(run: false) }
                    .accessibilityIdentifier("hanlin-skill-recheck")
                    .disabled(working || !SkillStore.shared.isSkillEnabled(id: skillID))
            }
            if !path.isEmpty {
                Button(hanlin: "Run with approval") { confirmRun = true }
                    .accessibilityIdentifier("hanlin-skill-run")
                    .disabled(working || !SkillStore.shared.isSkillEnabled(id: skillID)
                              || originalPolicy?.invocation.userInvocable == false)
            }
            if working {
                ProgressView()
                Button(hanlin: "Cancel", role: .cancel) { operation?.cancel() }
                    .accessibilityIdentifier("hanlin-skill-cancel-execution")
            }
            if !output.isEmpty {
                Text(output).font(HanlinTypography.body.monospaced()).textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-skill-execution-output")
            }
            Text("Compatibility is evaluated without running imported code. Run executes code with this app’s access after your approval.", bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.footnote).foregroundStyle(.secondary)
        }
        .task(id: selectionID) {
            guard !Task.isCancelled else { return }
            operation?.cancel(); revision = UUID(); working = false; plan = nil; receipt = nil; originalPolicy = nil; findings = []; output = ""; error = nil
            let token = revision, selectedID = selectionID
            let selectedSkillID = skillID, selectedPath = path, selectedEngine = engine
            let isCurrent: @MainActor @Sendable () -> Bool = { revision == token && selectionID == selectedID }
            receipt = try? SkillRuntimeService.shared.receipt(skillID: selectedSkillID, path: selectedPath)
            guard SkillStore.shared.isSkillEnabled(id: selectedSkillID) else { return }
            do {
                try await SkillExecutionPlanSelection.refresh {
                    try await SkillRuntimeService.shared.plan(skillID: selectedSkillID,
                        path: selectedPath.isEmpty ? nil : selectedPath,
                        engine: selectedPath.isEmpty ? nil : SkillRuntimeRequirements.engine(selectedEngine))
                } loadPolicy: {
                    await SkillRuntimeService.shared.policyReport(skillID: selectedSkillID)
                } isCurrent: {
                    isCurrent()
                } publish: { value, policy in
                    let currentReceipt = try SkillRuntimeService.shared.receipt(skillID: selectedSkillID, path: selectedPath)
                    let currentFindings = SkillRuntimeService.shared.findings(skillID: selectedSkillID, path: selectedPath.isEmpty ? nil : selectedPath)
                    plan = value
                    originalPolicy = policy
                    findings = currentFindings
                    receipt = currentReceipt
                    if let receipt = currentReceipt, receipt.test?.sourceFingerprint == value.action.sourceFingerprint,
                       receipt.test?.actionFingerprint == value.action.actionFingerprint {
                        output = receipt.result.stdout + receipt.result.stderr
                    }
                }
            } catch { if !Task.isCancelled, isCurrent() { self.error = error.localizedDescription } }
        }
        .onChange(of: path) { _, value in
            if let suggestion = SkillRuntimeRequirements.suggestedEngine(path: value),
               let kind = SkillRuntimeRequirements.kind(suggestion) { engine = kind }
        }
        .onDisappear { revision = UUID(); operation?.cancel() }
        .confirmationDialog(Text("Run imported code?", bundle: HanlinLocalization.bundle), isPresented: $confirmRun, titleVisibility: .visible) {
            Button(hanlin: "Allow once") { begin(run: true) }
            Button(hanlin: "Cancel", role: .cancel) {}
        } message: { Text("\(skillID.rawValue) · \(path) · \(engine.rawValue)", bundle: HanlinLocalization.bundle) }
    }

    private func statusRow(_ value: String) -> some View {
        LabeledContent(SkillL10n.string("Status"), value: value)
            .accessibilityValue(value)
            .accessibilityIdentifier("hanlin-skill-detail-compatibility-status")
    }

    private func lastTestRow(_ value: String) -> some View {
        LabeledContent(SkillL10n.string("Last tested"), value: value)
            .accessibilityValue(value)
            .accessibilityIdentifier("hanlin-skill-detail-compatibility-last-tested")
    }

    private var status: String {
        guard SkillStore.shared.isSkillEnabled(id: skillID) else { return "DISABLED" }
        guard let plan else { return SkillL10n.string("Unknown") }
        if plan.action.kind == .instructions {
            return plan.action.requirementsComplete ? "PARSE_ONLY" : "UNKNOWN"
        }
        if receiptIsCurrent, let receipt, receipt.status != .executionPass { return receipt.status.rawValue }
        return plan.isExecutable ? (plan.readiness == .verified ? "EXECUTION_PASS" : "PLAN_READY") : plan.readiness.rawValue
    }

    private var receiptIsCurrent: Bool {
        guard let receipt, let test = receipt.test, let plan else { return false }
        return test.sourceFingerprint == plan.action.sourceFingerprint
            && test.actionFingerprint == plan.action.actionFingerprint
            && test.binding == plan.binding
            && test.invocationFingerprint == plan.action.invocationFingerprint
    }

    private var lastTest: String {
        if let receipt {
            return receipt.recordedAt.formatted(date: .abbreviated, time: .shortened)
                + (receiptIsCurrent ? "" : " · Historical")
        }
        guard let date = plan?.lastTest?.evidence.observedAt else { return SkillL10n.string("Not recorded") }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func begin(run: Bool) {
        guard SkillStore.shared.isSkillEnabled(id: skillID) else { return }
        operation?.cancel()
        let token = UUID(); revision = token
        let selectedID = selectionID, selectedSkillID = skillID
        let selectedPath = path, selectedEngine = engine
        let isCurrent: @MainActor @Sendable () -> Bool = { revision == token && selectionID == selectedID }
        working = true; error = nil
        operation = Task { @MainActor in
            defer { if revision == token { working = false; operation = nil } }
            do {
                if run {
                    let session = AssistantCapabilitySession(chatID: "skill-center-" + selectedSkillID.rawValue)
                    guard let descriptor = HanlinSkillCatalog.shared.resolve(id: selectedSkillID) else { throw RuntimeCoreError.invalidPath }
                    let instructions = await HanlinSkillCatalog.shared.loadInstructions(for: descriptor)
                    try Task.checkCancellation()
                    guard isCurrent() else { return }
                    session.recordSkillLoaded(id: selectedSkillID, instructionText: instructions)
                    let args = try JSONSerialization.data(withJSONObject: ["skill_id": selectedSkillID.rawValue,
                        "relative_path": selectedPath, "engine": selectedEngine.rawValue])
                    let result = await RuntimeJobProgress.$reporter.withValue({ job in
                        guard isCurrent(), job.stdoutBytes > 0 else { return }
                        let file = AppRuntimeCore.shared.jobs.directory(id: job.executionID, kind: selectedEngine).appending(path: "stdout.log")
                        if let bytes = try? Data(contentsOf: file, options: .mappedIfSafe), bytes.count <= 1_048_576 {
                            output = String(decoding: bytes, as: UTF8.self)
                        }
                    }) {
                        await SkillRuntimeAuthorization.$invocationSource.withValue(.user) {
                            await SkillRuntimeAuthorization.$approved.withValue(true) {
                                await SkillResourceExecutor().execute(argumentsJSON: String(decoding: args, as: UTF8.self),
                                    session: session)
                            }
                        }
                    }
                    guard isCurrent() else { return }
                    output = result.userText ?? result.modelText
                } else {
                    _ = try await SkillRuntimeService.shared.recheck(skillID: selectedSkillID, path: selectedPath.isEmpty ? nil : selectedPath,
                        engine: selectedPath.isEmpty ? nil : SkillRuntimeRequirements.engine(selectedEngine))
                }
                guard isCurrent() else { return }
                receipt = try SkillRuntimeService.shared.receipt(skillID: selectedSkillID, path: selectedPath)
                if Task.isCancelled {
                    if let receipt { output = receipt.result.stdout + receipt.result.stderr }
                    // The cancellation receipt describes the engine that actually ran. Refresh
                    // passive facts outside the cancelled observer, rather than compare it with
                    // the pre-start Unknown plan and falsely label it historical.
                    try await SkillExecutionPlanSelection.refreshCancelledPlan {
                        try await SkillRuntimeService.shared.plan(skillID: selectedSkillID, path: selectedPath.isEmpty ? nil : selectedPath,
                            engine: selectedPath.isEmpty ? nil : SkillRuntimeRequirements.engine(selectedEngine))
                    } isCurrent: {
                        isCurrent()
                    } publish: {
                        plan = $0
                    }
                    return
                }
                try await SkillExecutionPlanSelection.refresh {
                    try await SkillRuntimeService.shared.plan(skillID: selectedSkillID, path: selectedPath.isEmpty ? nil : selectedPath,
                        engine: selectedPath.isEmpty ? nil : SkillRuntimeRequirements.engine(selectedEngine))
                } loadPolicy: {
                    await SkillRuntimeService.shared.policyReport(skillID: selectedSkillID)
                } isCurrent: {
                    isCurrent()
                } publish: { value, policy in
                    let currentReceipt = try SkillRuntimeService.shared.receipt(skillID: selectedSkillID, path: selectedPath)
                    let currentFindings = SkillRuntimeService.shared.findings(skillID: selectedSkillID, path: selectedPath.isEmpty ? nil : selectedPath)
                    plan = value
                    receipt = currentReceipt
                    originalPolicy = policy
                    findings = currentFindings
                }
            } catch { if isCurrent() { self.error = error.localizedDescription } }
        }
    }
}
