import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

public struct HanlinWorkflowStepInvocation: Sendable {
    public let workflowRunID: UUID
    public let checkpointPath: String
    public let invocationID: UUID
    public let step: HanlinWorkflowStep
    public let arguments: HanlinJSONValue
    public let value: HanlinJSONValue?
    public let profile: HanlinAgentProfile
    /// Set only by the original scheduler when the executing definition is saved
    /// in this exact profile. An ad-hoc workflow cannot grant historical authority.
    let savedWorkflowDefinition: HanlinAgentWorkflowDefinition?

    /// Preserve the original scheduled step's saved-reference authority when the
    /// host delegates through the existing agent/session coordinator.
    public func agentDelegation(profile selected: HanlinAgentProfile,
                                parentToolCallID: String? = nil) throws -> HanlinAgentDelegationRequest {
        guard step.kind == .agent, let reference = step.agent,
              reference.agentID == selected.id,
              reference.revision.map({ $0 == selected.revision }) ?? true,
              case .string(let task)? = value else { throw HanlinHostError.invalidArguments }
        try selected.validate()
        let request = HanlinAgentDelegationRequest(id: invocationID, profile: selected,
            task: reference.instructions.isEmpty ? task : reference.instructions + "\n\n" + task,
            role: reference.role, parentToolCallID: parentToolCallID)
            .boundToWorkflow(self)
        _ = try request.configuredSavedReference(owner: profile)
        return request
    }
}
public struct HanlinWorkflowStepOutcome: Sendable {
    public let output: HanlinJSONValue
    public let receipt: HanlinWorkflowExecutionReceipt
    public init(output: HanlinJSONValue, receipt: HanlinWorkflowExecutionReceipt) {
        self.output = output; self.receipt = receipt
    }
}

public struct HanlinWorkflowStepFailure: Error, LocalizedError, Sendable {
    public let message: String
    public let receipt: HanlinWorkflowExecutionReceipt
    public let output: HanlinJSONValue?
    public var errorDescription: String? { message }
    public init(message: String, receipt: HanlinWorkflowExecutionReceipt, output: HanlinJSONValue? = nil) {
        self.message = message; self.receipt = receipt; self.output = output
    }
}


public struct HanlinWorkflowInputUnavailable: Error, LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
    public init(message: String) { self.message = message }
}

/// Hosts protect sensitive values with their existing credential store. The coordinator
/// persists only the protected snapshot and resolves values transiently at execution boundaries.
public struct HanlinWorkflowValueProtection: Sendable {
    public let protectSnapshot: @MainActor @Sendable (HanlinAgentWorkflowRun) throws -> HanlinAgentWorkflowRun
    public let resolveValue: @MainActor @Sendable (HanlinJSONValue) throws -> HanlinJSONValue
    public init(protectSnapshot: @escaping @MainActor @Sendable (HanlinAgentWorkflowRun) throws -> HanlinAgentWorkflowRun,
                resolveValue: @escaping @MainActor @Sendable (HanlinJSONValue) throws -> HanlinJSONValue) {
        self.protectSnapshot = protectSnapshot; self.resolveValue = resolveValue
    }
}

/// Durable scheduling around the original host/agent execution paths. This does not
/// evaluate scripts, dispatch host tools or implement a model engine of its own.
@MainActor
public final class HanlinAgentWorkflowCoordinator {
    public typealias Performer = @MainActor @Sendable (HanlinWorkflowStepInvocation) async throws -> HanlinWorkflowStepOutcome
    public typealias Admission = @MainActor @Sendable (HanlinAgentWorkflowRun) async throws -> Void
    public var onChange: (@MainActor @Sendable (HanlinAgentWorkflowRun) -> Void)?
    public private(set) var snapshot: HanlinAgentWorkflowRun?
    public private(set) var isRunning = false
    private let store: any HanlinConversationStore
    private let namespace: HanlinConversationNamespace
    private let performer: Performer
    private let admission: Admission
    private let valueProtection: HanlinWorkflowValueProtection?
    private var admissionPhase: AdmissionPhase?
    private var revision: UInt64?
    private var journal: [HanlinTranscriptEntry] = []
    private var lastSnapshot: HanlinAgentWorkflowRun?
    private var persistenceTail: Task<Void, Error>?
    private var pauseRequested = false
    private var cancellationRequested = false
    private var activeSteps: [String: Task<HanlinWorkflowStepOutcome, Error>] = [:]
    private enum AdmissionPhase { case execution, inspection, reconciliation, failedStepRetry }
    private enum Boundary: Error { case paused, waiting, cancelled }

    public init(namespace: HanlinConversationNamespace, store: any HanlinConversationStore,
                admission: @escaping Admission, performer: @escaping Performer,
                valueProtection: HanlinWorkflowValueProtection? = nil) {
        self.namespace = namespace; self.store = store; self.admission = admission; self.performer = performer
        self.valueProtection = valueProtection
    }

    public func start(_ run: HanlinAgentWorkflowRun) async throws -> HanlinAgentWorkflowRun {
        guard !isRunning, admissionPhase == nil, snapshot == nil else { throw HanlinHostError.duplicateInvocation }
        admissionPhase = .execution; defer { admissionPhase = nil }
        cancellationRequested = false
        try run.validate()
        guard run.parentSession.context.namespace == namespace,
              try await store.load(run.id, namespace: namespace) == nil else { throw HanlinHostError.storeConflict }
        var run = run
        guard case .object(let supplied) = run.inputs else { throw HanlinHostError.invalidArguments }
        run.inputs = try mergingInputs(run.definition.defaultInputs.map { ($0.key, $0.value) }, with: supplied)
        try HanlinHostSchemaValidation(schemaJSON: run.definition.inputSchema.canonicalJSONData())
            .validate(argumentsJSON: resolved(run.inputs).canonicalJSONData())
        if let valueProtection { run = try valueProtection.protectSnapshot(run) }
        snapshot = run; revision = nil
        try await persist()
        return try await execute()
    }

    public func resume(_ runID: UUID) async throws -> HanlinAgentWorkflowRun {
        guard !isRunning, admissionPhase == nil else { throw HanlinHostError.duplicateInvocation }
        admissionPhase = .execution; defer { admissionPhase = nil }
        pauseRequested = false; cancellationRequested = false
        let saved = try await loadSnapshot(runID)
        // A process loss after a durable pending marker is never permission to repeat its effect.
        if saved.checkpoints.values.contains(where: { $0.state == .running || $0.state == .uncertain }) {
            snapshot?.state = .needsReconciliation
            try await persist()
            throw HanlinHostError.unresolvedWrite
        }
        if saved.state == .completed { return saved }
        guard !saved.checkpoints.values.contains(where: { $0.state == .failed }) else {
            throw HanlinAgentProfileError.invalid("Resolve or explicitly retry the failed step before resuming.")
        }
        return try await execute()
    }

    /// Loads a durable snapshot without resuming, dispatching or claiming a live run.
    public func inspect(_ runID: UUID) async throws -> HanlinAgentWorkflowRun {
        guard !isRunning, admissionPhase == nil else { throw HanlinHostError.duplicateInvocation }
        admissionPhase = .inspection; defer { admissionPhase = nil }
        return try await loadSnapshot(runID)
    }

    private func loadSnapshot(_ runID: UUID) async throws -> HanlinAgentWorkflowRun {
        try await persistenceTail?.value
        guard let record = try await store.load(runID, namespace: namespace),
              record.entries.allSatisfy({ if case .workflowEvent = $0.payload { return true }; return false }),
              let saved = record.workflowRun, saved.id == runID else { throw HanlinHostError.invalidRecord }
        try record.validate(); snapshot = saved; revision = record.revision; persistenceTail = nil
        journal = record.entries; lastSnapshot = saved
        return saved
    }

    public func requestPause() async throws {
        guard isRunning else { throw HanlinHostError.invalidArguments }
        pauseRequested = true; snapshot?.state = .pauseRequested
        try await persist()
    }
    public func cancel() async throws {
        if admissionPhase == .execution || isRunning {
            // Execution admission can suspend before this run owns the loaded snapshot.
            cancellationRequested = true
            for task in activeSteps.values { task.cancel() }
            return
        }
        guard admissionPhase == nil else { throw HanlinHostError.duplicateInvocation }
        guard let state = snapshot?.state else { throw HanlinHostError.invalidRecord }
        switch state {
        case .completed, .failed, .cancelled, .needsReconciliation:
            try await persistenceTail?.value
        case .queued, .running, .pauseRequested, .paused, .awaitingInput:
            let nextState: HanlinAgentWorkflowRun.State = hasUncertainStep ? .needsReconciliation : .cancelled
            snapshot?.state = nextState
            try await persist()
        }
    }
    /// Variable patches apply at the next boundary. Input repair is explicit and only
    /// available while paused/awaiting input; completed or uncertain calls keep their receipts.
    public func intervene(variables: [String: HanlinJSONValue], inputs: HanlinJSONValue? = nil) async throws {
        guard var candidate = snapshot else { throw HanlinHostError.invalidRecord }
        if let inputs {
            guard !isRunning, [.paused, .awaitingInput].contains(candidate.state),
                  case .object(let existing) = candidate.inputs, case .object(let patch) = inputs else {
                throw HanlinHostError.invalidArguments
            }
            candidate.inputs = try mergingInputs(existing.map { ($0.key, $0.value) }, with: patch)
            try HanlinHostSchemaValidation(schemaJSON: candidate.definition.inputSchema.canonicalJSONData())
                .validate(argumentsJSON: resolved(candidate.inputs).canonicalJSONData())
            // These argument values were frozen BEFORE host admission and have no effect
            // receipt. An explicit input repair may reevaluate them at the next boundary.
            for (path, checkpoint) in candidate.checkpoints where checkpoint.state == .pending && checkpoint.receipt == nil {
                candidate.checkpoints[path]?.arguments = nil
                candidate.checkpoints[path]?.value = nil
            }
        }
        candidate.variables.merge(variables, uniquingKeysWith: { _, updated in updated })
        // Protect the candidate before it becomes observable or durable.
        if let valueProtection { candidate = try valueProtection.protectSnapshot(candidate) }
        snapshot = candidate
        try await persist()
    }
    /// Host reconciliation is required; callers cannot supply a claimed success as a checkpoint.
    public func reconcile(path: String,
                          resolver: @MainActor @Sendable (HanlinWorkflowStepCheckpoint) async throws -> HanlinWorkflowStepOutcome) async throws {
        guard !isRunning, admissionPhase == nil, let pending = snapshot?.checkpoints[path],
              pending.state == .running || pending.state == .uncertain else { throw HanlinHostError.invalidArguments }
        admissionPhase = .reconciliation; defer { admissionPhase = nil }
        let result = try await resolver(pending)
        guard result.receipt.invocationID == pending.invocationID,
              result.receipt.effectState == .confirmedCommitted || result.receipt.effectState == .confirmedNoEffect else {
            throw HanlinHostError.unresolvedWrite
        }
        snapshot?.checkpoints[path]?.state = .completed
        snapshot?.checkpoints[path]?.output = result.output
        snapshot?.checkpoints[path]?.receipt = result.receipt
        snapshot?.checkpoints[path]?.finishedAt = .now
        snapshot?.state = .paused
        try await persist()
    }
    public func retryFailed(path: String) async throws {
        guard !isRunning, admissionPhase == nil, let checkpoint = snapshot?.checkpoints[path], checkpoint.state == .failed,
              checkpoint.receipt?.effectState == .notDispatched || checkpoint.receipt?.effectState == .confirmedNoEffect else {
            throw HanlinHostError.unresolvedWrite
        }
        admissionPhase = .failedStepRetry; defer { admissionPhase = nil }
        snapshot?.checkpoints[path] = .init(path: path)
        snapshot?.state = .paused
        try await persist()
    }

    private func execute() async throws -> HanlinAgentWorkflowRun {
        guard !isRunning, let value = snapshot else { throw HanlinHostError.duplicateInvocation }
        if !hasCancellationRequest { try await admission(value) }
        isRunning = true
        defer { isRunning = false }
        if !hasCancellationRequest {
            snapshot?.state = .running
            try await persist()
        }
        do {
            try boundary()
            try await executeGraph(value.definition.steps, prefix: "", localVariables: [:],
                                   inputs: value.inputs, workflowStack: [value.definition.id])
            try boundary()
            let root = try environment(localVariables: [:], inputs: value.inputs)
            snapshot?.output = .object(try .init(uniqueMembers: value.definition.outputs.map { ($0.key, try $0.value.resolve(in: root)) }))
            snapshot?.state = .completed
        } catch Boundary.paused { snapshot?.state = .paused }
        catch Boundary.waiting { snapshot?.state = .awaitingInput }
        catch is HanlinWorkflowInputUnavailable { snapshot?.state = .awaitingInput }
        catch Boundary.cancelled {
            let nextState: HanlinAgentWorkflowRun.State = hasUncertainStep ? .needsReconciliation : .cancelled
            snapshot?.state = nextState
        }
        catch is CancellationError {
            let nextState: HanlinAgentWorkflowRun.State = hasUncertainStep ? .needsReconciliation : .cancelled
            snapshot?.state = nextState
        }
        catch {
            // End the read of snapshot before entering its optional-chained mutation.
            let nextState: HanlinAgentWorkflowRun.State = hasUncertainStep ? .needsReconciliation : .failed
            snapshot?.state = nextState
            try await persist()
            throw error
        }
        try await persist()
        guard let result = snapshot else { throw HanlinHostError.invalidRecord }
        return result
    }

    private var hasUncertainStep: Bool {
        snapshot?.checkpoints.values.contains { $0.state == .running || $0.state == .uncertain } == true
    }
    private var hasCancellationRequest: Bool { cancellationRequested || Task.isCancelled }

    private func boundary() throws {
        if hasCancellationRequest { throw Boundary.cancelled }
        if pauseRequested { throw Boundary.paused }
    }

    private func executeGraph(_ steps: [HanlinWorkflowStep], prefix: String,
                              localVariables: [String: HanlinJSONValue], inputs: HanlinJSONValue,
                              workflowStack: [UUID]) async throws {
        var pending = steps
        var complete = Set<String>()
        for step in steps where snapshot?.checkpoints[prefix + step.id]?.state == .completed {
            complete.insert(step.id)
        }
        pending.removeAll { complete.contains($0.id) }
        while !pending.isEmpty {
            try boundary()
            let ready = pending.filter { Set($0.dependencies).isSubset(of: complete) }
            guard !ready.isEmpty else { throw HanlinHostError.invalidRecord }
            let limit = snapshot?.definition.maximumParallelSteps ?? ready.count
            let batch = Array(ready.prefix(limit))
            try await withThrowingTaskGroup(of: String.self) { group in
                for step in batch {
                    group.addTask { [coordinator = self, step, prefix, localVariables, inputs, workflowStack] in
                        try await coordinator.executeStep(step, path: prefix + step.id, localVariables: localVariables,
                                                   inputs: inputs, workflowStack: workflowStack)
                        return step.id
                    }
                }
                for try await id in group { complete.insert(id) }
            }
            pending.removeAll { complete.contains($0.id) }
        }
    }

    private func executeStep(_ step: HanlinWorkflowStep, path: String,
                             localVariables: [String: HanlinJSONValue], inputs: HanlinJSONValue,
                             workflowStack: [UUID]) async throws {
        try boundary()
        guard let run = snapshot else { throw HanlinHostError.invalidRecord }
        try await admission(run)
        if run.checkpoints[path]?.state == .completed { return }
        if let checkpoint = run.checkpoints[path],
           checkpoint.state == .running || checkpoint.state == .uncertain { throw HanlinHostError.unresolvedWrite }
        let prefix = String(path.dropLast(step.id.count))
        let root = try environment(localVariables: localVariables, inputs: inputs, stepPrefix: prefix)
        let invocationID = run.checkpoints[path]?.invocationID ?? UUID()
        let isExternal = [.tool, .appleAPI, .agent].contains(step.kind)
        var initial = run.checkpoints[path] ?? .init(path: path, invocationID: invocationID, startedAt: .now)
        initial.state = .pending
        snapshot?.checkpoints[path] = initial
        try await persist()
        var enteredHost = false
        do {
            let outcome: HanlinWorkflowStepOutcome
            switch step.kind {
            case .tool, .appleAPI, .agent:
                let arguments = try resolved(initial.arguments ?? step.arguments.resolve(in: root))
                let value = try (initial.value ?? step.value?.resolve(in: root)).map(resolved)
                snapshot?.checkpoints[path]?.arguments = arguments
                snapshot?.checkpoints[path]?.value = value
                let savedDefinition = workflowStack.last.flatMap { id in
                    id == run.definition.id
                        ? run.profile.workflows.first { $0 == run.definition }
                        : run.profile.workflows.first { $0.id == id }
                }
                let call = HanlinWorkflowStepInvocation(workflowRunID: run.id, checkpointPath: path,
                    invocationID: invocationID, step: step, arguments: arguments, value: value,
                    profile: run.profile, savedWorkflowDefinition: savedDefinition)
                try boundary()
                snapshot?.checkpoints[path]?.state = .running
                try await persist() // Durable pending evidence precedes every possible host dispatch.
                try boundary()
                enteredHost = true
                let task = Task { @MainActor in try await self.performer(call) }
                activeSteps[path] = task
                defer { activeSteps.removeValue(forKey: path) }
                outcome = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
                guard outcome.receipt.invocationID == invocationID else { throw HanlinHostError.resultMismatch }
                guard outcome.receipt.effectState != .uncertain else {
                    throw HanlinWorkflowStepFailure(message: HanlinHostError.unresolvedWrite.localizedDescription,
                        receipt: outcome.receipt, output: outcome.output)
                }
            case .assign:
                guard let key = step.variable, let value = try step.value?.resolve(in: root) else { throw HanlinHostError.invalidArguments }
                snapshot?.variables[key] = value
                outcome = .init(output: value, receipt: .init(invocationID: invocationID))
            case .branch:
                guard let condition = step.condition else { throw HanlinHostError.invalidArguments }
                let chosen: Bool
                if case .bool(let saved)? = initial.value { chosen = saved }
                else { chosen = try condition.evaluate(in: root) }
                snapshot?.checkpoints[path]?.value = .bool(chosen)
                try await persist()
                try await executeGraph(chosen ? step.steps : step.otherwise, prefix: path + (chosen ? "/then/" : "/else/"),
                    localVariables: localVariables, inputs: inputs, workflowStack: workflowStack)
                outcome = .init(output: .bool(chosen), receipt: .init(invocationID: invocationID))
            case .forEach:
                guard let variable = step.variable, let resolved = try initial.value ?? step.value?.resolve(in: root),
                      case .array(let items) = try self.resolved(resolved) else {
                    throw HanlinHostError.invalidArguments
                }
                snapshot?.checkpoints[path]?.value = .array(items)
                try await persist()
                for (index, item) in items.enumerated() {
                    var locals = localVariables; locals[variable] = item; locals[variable + "Index"] = .integer(Int64(index))
                    try await executeGraph(step.steps, prefix: path + "/" + String(index) + "/",
                        localVariables: locals, inputs: inputs, workflowStack: workflowStack)
                }
                outcome = .init(output: .integer(Int64(items.count)), receipt: .init(invocationID: invocationID))
            case .workflow:
                guard let id = step.workflowID, !workflowStack.contains(id),
                      let definition = run.profile.workflows.first(where: { $0.id == id }) else {
                    throw HanlinHostError.invalidArguments
                }
                let subinputs: HanlinJSONValue
                if let saved = initial.arguments {
                    subinputs = try resolved(saved)
                } else {
                    guard case .object(let supplied) = try step.arguments.resolve(in: root) else {
                        throw HanlinHostError.invalidArguments
                    }
                    subinputs = try resolved(mergingInputs(definition.defaultInputs.map { ($0.key, $0.value) },
                        with: supplied))
                }
                guard case .object = subinputs else { throw HanlinHostError.invalidArguments }
                // Freeze effective inputs before any child can commit an effect.
                snapshot?.checkpoints[path]?.arguments = subinputs
                try await persist()
                try HanlinHostSchemaValidation(schemaJSON: definition.inputSchema.canonicalJSONData())
                    .validate(argumentsJSON: subinputs.canonicalJSONData())
                try await executeGraph(definition.steps, prefix: path + "/workflow/", localVariables: localVariables,
                                       inputs: subinputs, workflowStack: workflowStack + [id])
                outcome = .init(output: .object(try .init(uniqueMembers: definition.outputs.map {
                    ($0.key, try $0.value.resolve(in: environment(localVariables: localVariables, inputs: subinputs, stepPrefix: path + "/workflow/")))
                })), receipt: .init(invocationID: invocationID))
            case .waitForInput:
                guard let key = step.variable else { throw HanlinHostError.invalidArguments }
                guard let value = snapshot?.variables[key] else {
                    snapshot?.checkpoints[path]?.state = .waiting
                    throw Boundary.waiting
                }
                outcome = .init(output: value, receipt: .init(invocationID: invocationID))
            }
            snapshot?.checkpoints[path]?.state = .completed
            snapshot?.checkpoints[path]?.output = outcome.output
            snapshot?.checkpoints[path]?.receipt = outcome.receipt
            snapshot?.checkpoints[path]?.finishedAt = .now
            try await persist()
        } catch let boundary as Boundary {
            if !enteredHost, isExternal { snapshot?.checkpoints[path]?.state = .pending; try await persist() }
            throw boundary
        } catch {
            let failure = error as? HanlinWorkflowStepFailure
            let known = failure?.receipt.invocationID == invocationID ? failure?.receipt : nil
            let uncertain = enteredHost && (known == nil || known?.effectState == .uncertain)
            snapshot?.checkpoints[path]?.state = uncertain ? .uncertain : .failed
            snapshot?.checkpoints[path]?.error = error.localizedDescription
            snapshot?.checkpoints[path]?.output = failure?.output
            snapshot?.checkpoints[path]?.receipt = known ?? (enteredHost ? nil : .init(invocationID: invocationID, effectState: .notDispatched))
            try await persist()
            // Recovery branches may handle a confirmed no-effect failure; uncertainty must be reconciled.
            if !uncertain, !step.onFailure.isEmpty {
                try await executeGraph(step.onFailure, prefix: path + "/failure/", localVariables: localVariables,
                    inputs: inputs, workflowStack: workflowStack)
                snapshot?.checkpoints[path]?.state = .completed
                snapshot?.checkpoints[path]?.output = .null
                try await persist()
            } else { throw error }
        }
    }

    private func environment(localVariables: [String: HanlinJSONValue], inputs: HanlinJSONValue,
                             stepPrefix: String = "") throws -> HanlinJSONValue {
        var checkpoints = snapshot?.checkpoints ?? [:]
        if !stepPrefix.isEmpty {
            for (path, checkpoint) in snapshot?.checkpoints ?? [:] where path.hasPrefix(stepPrefix) {
                let local = String(path.dropFirst(stepPrefix.count))
                if !local.contains("/") { checkpoints[local] = checkpoint }
            }
        }
        return try resolved(.object([
            "inputs": inputs,
            "variables": .object(try .init(uniqueMembers: (snapshot?.variables ?? [:])
                .merging(localVariables, uniquingKeysWith: { _, local in local }).map { ($0.key, $0.value) })),
            "steps": .object(try .init(uniqueMembers: checkpoints.map {
                ($0.key, .object(["state": .string($0.value.state.rawValue), "output": $0.value.output ?? .null]))
            }))
        ]))
    }

    private func mergingInputs(_ base: [(String, HanlinJSONValue)],
                               with updates: HanlinObject<HanlinJSONValue>) throws -> HanlinJSONValue {
        // Input objects identify keys by UTF-8 bytes, not String canonical equivalence.
        let replacedKeys = Set(updates.map { Data($0.key.utf8) })
        let retained = base.filter { !replacedKeys.contains(Data($0.0.utf8)) }
        return .object(try .init(uniqueMembers: retained + updates.map { ($0.key, $0.value) }))
    }

    private func resolved(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        try valueProtection?.resolveValue(value) ?? value
    }

    private func persist() async throws {
        guard var run = snapshot else { throw HanlinHostError.invalidRecord }
        run.updatedAt = .now
        do {
            if let valueProtection { run = try valueProtection.protectSnapshot(run) }
        } catch {
            // A vault failure must not expose a newly introduced secret through live state.
            snapshot = lastSnapshot
            throw error
        }
        snapshot = run
        try run.validate()
        let old = revision
        guard old != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        let next = old.map { $0 + 1 } ?? 0
        revision = next
        var changes: [HanlinWorkflowJournalEvent] = []
        if lastSnapshot?.state != run.state { changes.append(.state(run.state)) }
        if lastSnapshot?.variables != run.variables { changes.append(.variables(run.variables)) }
        if lastSnapshot?.inputs != run.inputs { changes.append(.inputs(run.inputs)) }
        for key in run.checkpoints.keys.sorted() {
            if let checkpoint = run.checkpoints[key], checkpoint != lastSnapshot?.checkpoints[key] {
                changes.append(.checkpoint(checkpoint))
            }
        }
        for change in changes {
            guard journal.last?.sequence != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
            journal.append(.init(runID: run.id, step: 0, sequence: journal.last.map { $0.sequence + 1 } ?? 0,
                                 payload: .workflowEvent(change)))
        }
        lastSnapshot = run
        let record = HanlinConversationRecord(namespace: namespace, conversationID: run.id, revision: next,
                                               entries: journal, workflowRun: run)
        let previous = persistenceTail, store = self.store
        let work = Task {
            try await previous?.value
            try await store.save(record, replacing: old)
        }
        persistenceTail = work
        try await work.value
        onChange?(run)
    }
}
