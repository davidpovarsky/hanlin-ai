import CryptoKit
import Foundation

private final class AgentDiagnosticsRegistry: @unchecked Sendable {
    static let shared = AgentDiagnosticsRegistry()
    private let lock = NSLock()
    private var recentRecorders: [UUID: AgentDiagnosticsRecorder] = [:]
    private var lastSnapshotAt: [UUID: TimeInterval] = [:]

    func register(_ recorder: AgentDiagnosticsRecorder, for runID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        recentRecorders[runID] = recorder
        if recentRecorders.count > 50 {
            let removed = recentRecorders.remove(at: recentRecorders.startIndex)
            lastSnapshotAt.removeValue(forKey: removed.key)
        }
    }

    func recorder(for runID: UUID) -> AgentDiagnosticsRecorder? {
        lock.lock()
        defer { lock.unlock() }
        return recentRecorders[runID]
    }

    func acceptsSnapshot(for runID: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - (lastSnapshotAt[runID] ?? 0) >= 0.25 else { return false }
        lastSnapshotAt[runID] = now
        return true
    }
}

actor AgentDiagnosticsRecorder {
    static func current(runID: UUID) async -> AgentDiagnosticsRecorder? {
        AgentDiagnosticsRegistry.shared.recorder(for: runID)
    }

    nonisolated static func trace(runID: UUID, stage: String, text: @autoclosure () -> String, fields: [String: String] = [:]) {
        guard let journal = AgentDiagnosticsRegistry.shared.recorder(for: runID)?.journal else { return }
        if stage.hasSuffix("snapshot"), !AgentDiagnosticsRegistry.shared.acceptsSnapshot(for: runID) { return }
        journal.stage(stage, text: text(), fields: fields)
    }

    private(set) var session: AgentDiagnosticsSession
    private let directoryURL: URL
    private let jsonURL: URL
    private let textURL: URL
    private let encoder: JSONEncoder
    nonisolated let journal: AgentDiagnosticsJournal
    private var lastStreamCheckpoint = Date.distantPast
    private var textQuotes: [UUID: OpenRouterTextTokenQuote] = [:]
    private var knownCredentials: Set<String> = []

    static func start(
        runID: UUID,
        groupID: UUID,
        providerID: String,
        modelID: String,
        endpointKind: String = "chatCompletions"
    ) async -> AgentDiagnosticsRecorder? {
        guard AgentDiagnosticsConfiguration.level != .off,
              let directory = NativeToolTraceLogger.shared.diagnosticsDirectoryURL else { return nil }
        let recorder = AgentDiagnosticsRecorder(
            runID: runID,
            groupID: groupID,
            providerID: providerID,
            modelID: modelID,
            endpointKind: endpointKind,
            directoryURL: directory,
            level: AgentDiagnosticsConfiguration.level
        )
        await recorder.persist()
        // Journal initialization and its first disk write can stall independently
        // of the model. Queue the checkpoint before publishing the recorder so
        // every subsequent event follows it, including an explicit final drain.
        recorder.journal.enqueueCheckpoint(status: "running")
        AgentDiagnosticsRegistry.shared.register(recorder, for: runID)
        await recorder.cleanupRetention()
        let sessionPath = (await recorder.fileURLs()).json.path
        NativeToolTraceLogger.shared.log(
            "AgentRunStarted",
            ["runID": String(runID.uuidString.prefix(8)), "sessionPath": sessionPath],
            conversationID: groupID.uuidString
        )
        return recorder
    }

    private init(
        runID: UUID,
        groupID: UUID,
        providerID: String,
        modelID: String,
        endpointKind: String,
        directoryURL: URL,
        level: AgentDiagnosticsLevel
    ) {
        let now = Date()
        let bundle = Bundle.main
        session = AgentDiagnosticsSession(
            id: UUID(),
            runID: runID,
            groupID: groupID,
            startedAt: now,
            lastUpdatedAt: now,
            providerID: providerID,
            modelID: modelID,
            endpointKind: endpointKind,
            appVersion: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            buildNumber: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
            status: "running",
            isComplete: false,
            error: nil,
            level: level,
            rounds: [],
            totals: .unavailable,
            efficiency: AgentEfficiencyReport()
        )
        self.directoryURL = directoryURL
        if let url = HanlinApplicationResources.bundle.url(forResource: "HanlinDiagnosticsBuildProvenance", withExtension: "json"),
           let data = try? Data(contentsOf: url), let object = try? JSONSerialization.jsonObject(with: data) {
            session.buildProvenanceJSON = AgentDiagnosticsRedactor.sanitizedJSONString(from: object)
        }
        session.captureEnvironment = ["os": ProcessInfo.processInfo.operatingSystemVersionString,
                                      "locale": Locale.current.identifier,
                                      "timeZone": TimeZone.current.identifier]
        let stamp = Self.fileDateFormatter.string(from: now)
        let shortID = String(runID.uuidString.prefix(8)).lowercased()
        let base = "agent-session-\(stamp)-\(shortID)"
        jsonURL = directoryURL.appendingPathComponent(base).appendingPathExtension("json")
        textURL = directoryURL.appendingPathComponent(base).appendingPathExtension("txt")
        journal = AgentDiagnosticsJournal(baseURL: directoryURL.appendingPathComponent(base),
            runID: runID, groupID: groupID, full: level == .fullLocalDebug)
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
    }

    func setAgentEngineKind(_ kind: String) async {
        session.agentEngineKind = kind
        session.lastUpdatedAt = Date()
        await persist()
        trace("AgentEngineSelected", fields: ["agentEngineKind": kind])
    }

    @discardableResult
    func beginRound(
        index: Int,
        trigger: String,
        requestData: Data,
        loadedSkillIDs: [String]? = nil,
        modelVisibleToolAliases: [String]? = nil,
        modelVisibleToolCount: Int? = nil,
        modelVisibleSchemaBytes: Int? = nil,
        providerID: String? = nil,
        modelID: String? = nil
    ) async -> UUID {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", fields: ["operation": "beginRound", "roundIndex": index])
            return UUID()
        }
        let requestObject = (try? JSONSerialization.jsonObject(with: requestData)) ?? [:]
        knownCredentials.formUnion(AgentDiagnosticsRedactor.credentials(in: requestObject))
        let sanitizedJSON = AgentDiagnosticsRedactor.sanitizedJSONString(from: requestObject, pretty: true)
        let metadataOnly = session.level != .fullLocalDebug
        let requestText = metadataOnly ? nil : sanitizedJSON
        let request = AgentDiagnosticsModelRequest(
            sanitizedJSON: requestText,
            byteCount: sanitizedJSON.utf8.count,
            contentHash: Self.sha256(sanitizedJSON),
            composition: Self.composition(from: requestObject)
        )
        let round = AgentDiagnosticsRound(
            id: UUID(),
            index: index,
            startedAt: Date(),
            trigger: trigger,
            request: request,
            response: AgentDiagnosticsModelResponse(streamEventCount: 0),
            toolCalls: [],
            usage: .unavailable,
            loadedSkillIDs: loadedSkillIDs,
            modelVisibleToolAliases: modelVisibleToolAliases,
            modelVisibleToolCount: modelVisibleToolCount ?? modelVisibleToolAliases?.count,
            modelVisibleSchemaBytes: modelVisibleSchemaBytes,
            providerID: providerID ?? session.providerID,
            modelID: modelID ?? session.modelID,
            meaningfulStreamEventCount: 0
        )
        session.rounds.append(round)
        journal.setRound(round.id)
        journal.stage("model.request.prepared", round: round.id, text: requestText ?? "")
        updateDerivedValues()
        await persist()
        var traceFields: [String: Any] = [
            "bytes": request.byteCount,
            "hash": request.contentHash
        ]
        if let loadedSkillIDs { traceFields["loadedSkillIDs"] = loadedSkillIDs }
        if let modelVisibleToolAliases { traceFields["modelVisibleToolAliases"] = modelVisibleToolAliases }
        if let count = round.modelVisibleToolCount { traceFields["modelVisibleToolCount"] = count }
        if let bytes = modelVisibleSchemaBytes { traceFields["modelVisibleSchemaBytes"] = bytes }
        trace("ModelRoundStarted", roundIndex: index, fields: traceFields)
        trace("ModelRequestPrepared", roundIndex: index, fields: ["bytes": request.byteCount, "hash": request.contentHash])
        return round.id
    }

    func latestRoundID() -> UUID? {
        session.rounds.last?.id
    }

    func roundID(forIndex index: Int) -> UUID? {
        session.rounds.first(where: { $0.index == index })?.id
    }

    func recordModelRequest(
        roundID: UUID,
        requestData: Data,
        httpHeaders: [String: String]? = nil,
        catalog: ProviderModelCatalogMetadata? = nil,
        endpoint: URL? = nil
    ) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, fields: ["operation": "recordModelRequest"])
            return
        }
        textQuotes[roundID] = nil
        guard !requestData.isEmpty else { return }
        for (name, value) in httpHeaders ?? [:] where name.lowercased().contains("authorization") || name.lowercased().contains("api-key") {
            let secret = value.hasPrefix("Bearer ") ? String(value.dropFirst(7)) : value
            if secret.count >= 4 { knownCredentials.insert(secret) }
        }

        let requestObject = (try? JSONSerialization.jsonObject(with: requestData)) ?? [:]
        textQuotes[roundID] = OpenRouterTextTokenQuote(catalog, endpoint: endpoint, request: requestObject)
        knownCredentials.formUnion(AgentDiagnosticsRedactor.credentials(in: [
            "headers": httpHeaders ?? [:],
            "body": requestObject
        ]))
        let sanitizedJSON = AgentDiagnosticsRedactor.sanitizedJSONString(from: requestObject, pretty: true)
        let metadataOnly = session.level != .fullLocalDebug
        let requestText = metadataOnly ? nil : sanitizedJSON
        let sanitizedHeaders = httpHeaders.map { headers in
            headers.reduce(into: [String: String]()) { dict, item in
                let lower = item.key.lowercased()
                if lower.contains("auth") || lower.contains("key") || lower.contains("token") || lower.contains("cookie") || lower.contains("secret") {
                    dict[item.key] = "<redacted>"
                } else {
                    dict[item.key] = AgentDiagnosticsRedactor.sanitize(item.value)
                }
            }
        }
        let request = AgentDiagnosticsModelRequest(
            sanitizedJSON: requestText,
            byteCount: sanitizedJSON.utf8.count,
            contentHash: Self.sha256(sanitizedJSON),
            composition: Self.composition(from: requestObject),
            sanitizedHeaders: sanitizedHeaders
        )

        updateRound(roundID) { round in
            round.request = request
        }
        journal.setRound(roundID)
        journal.stage("model.request.effective", round: roundID, text: requestText ?? "")
        await persist()

        trace("ModelRequestPrepared", roundID: roundID, fields: [
            "bytes": request.byteCount,
            "hash": request.contentHash
        ])
    }

    func responseStarted(roundID: UUID, httpStatus: Int?, providerRequestID: String?) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, fields: ["operation": "responseStarted"])
            return
        }
        let responseStartedAt = Date()
        updateRound(roundID) { round in
            round.response.httpStatus = httpStatus
            round.response.providerRequestID = providerRequestID
            round.response.timeToFirstToken = responseStartedAt.timeIntervalSince(round.startedAt)
        }
        await persist()
        trace("ModelResponseStarted", roundID: roundID)
    }

    func recordStreamEvent(
        roundID: UUID,
        visibleContent: String?,
        visibleReasoningSummary: String?,
        isMeaningful: Bool = true
    ) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, fields: ["operation": "recordStreamEvent"])
            return
        }
        let shouldStoreFullContent = session.level == .fullLocalDebug
        if let visibleContent { journal.stage("StreamData.content", round: roundID, text: visibleContent) }
        if let visibleReasoningSummary { journal.stage("StreamData.reasoning", round: roundID, text: visibleReasoningSummary) }

        updateRound(roundID) { round in
            round.response.streamEventCount += 1
            if isMeaningful && ((visibleContent?.isEmpty == false) || (visibleReasoningSummary?.isEmpty == false)) {
                round.meaningfulStreamEventCount = (round.meaningfulStreamEventCount ?? 0) + 1
            }

            guard shouldStoreFullContent else { return }

            if let visibleContent {
                round.response.visibleContent = (round.response.visibleContent ?? "") + visibleContent
            }
            if let visibleReasoningSummary {
                round.response.visibleReasoningSummary =
                    (round.response.visibleReasoningSummary ?? "") + visibleReasoningSummary
            }
        }
        if Date().timeIntervalSince(lastStreamCheckpoint) >= 1 {
            lastStreamCheckpoint = Date()
            await persist()
        }
    }

    func recordToolCall(roundID: UUID, call: AgentToolCall) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, toolName: call.name, fields: ["operation": "recordToolCall", "callID": call.id])
            return
        }
        for round in session.rounds {
            if round.toolCalls.contains(where: { $0.callID == call.id }) {
                return
            }
        }
        let argumentHash = Self.sha256(call.sanitizedArgumentsJSON)
        var duplicateOf: String?
        for round in session.rounds {
            duplicateOf = round.toolCalls.first(where: {
                $0.toolName == call.name && Self.sha256($0.argumentsAfterMetadataRemoval ?? "") == argumentHash
            })?.callID
            if duplicateOf != nil { break }
        }
        let full = session.level == .fullLocalDebug
        let argumentKeys = Self.argumentKeys(from: call.sanitizedArgumentsJSON)
        let diagnosticsCall = AgentDiagnosticsToolCall(
            callID: call.id,
            toolName: call.name,
            progressSummary: call.progressSummary,
            presentationProfileIdentity: call.presentationProfile.identity,
            resultPresentationRequested: call.resultPresentationRequest.rawValue,
            resultPresentationEffective: nil,
            resultRendererKind: nil,
            resultPresentationSuppressed: nil,
            suppressionReason: nil,
            requestedAt: Date(),
            executionStartedAt: Date(),
            status: "running",
            rawArgumentsBeforeSanitization: full ? AgentDiagnosticsRedactor.sanitize(call.rawArgumentsJSON) : nil,
            argumentsAfterMetadataRemoval: full ? AgentDiagnosticsRedactor.sanitize(call.sanitizedArgumentsJSON) : argumentHash,
            resultForModel: nil,
            resultForUser: nil,
            resultByteCount: 0,
            error: nil,
            wasDeduplicated: duplicateOf != nil,
            duplicateOfCallID: duplicateOf,
            modelFacingAlias: call.name,
            argumentKeys: argumentKeys,
            argumentHash: argumentHash
        )
        updateRound(roundID) { round in
            if !round.toolCalls.contains(where: { $0.callID == call.id }) {
                round.toolCalls.append(diagnosticsCall)
            }
        }
        updateDerivedValues()
        await persist()
        trace("ToolCallReceived", roundID: roundID, toolName: call.name, fields: ["callID": call.id])
        trace("ToolExecutionStarted", roundID: roundID, toolName: call.name)
    }

    func completeToolCall(
        roundID: UUID,
        callID: String,
        resultForModel: String,
        resultForUser: String?,
        duration: TimeInterval,
        outcome: NativeToolExecutionOutcome = .succeeded,
        diagnostics: NativeToolExecutionDiagnostics = .init(),
        error: String? = nil,
        presentationDecision: ToolResultPresentationDecision? = nil
    ) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, fields: ["operation": "completeToolCall", "callID": callID])
            return
        }
        let shouldStoreFullContent = session.level == .fullLocalDebug
        let completedAt = Date()
        let sanitizedError = error.map(AgentDiagnosticsRedactor.sanitize)
        let sanitizedModelResult = shouldStoreFullContent
            ? AgentDiagnosticsRedactor.sanitize(resultForModel)
            : nil
        let sanitizedUserResult = shouldStoreFullContent
            ? resultForUser.map(AgentDiagnosticsRedactor.sanitize)
            : nil
        let resultByteCount = resultForModel.utf8.count

        var targetRoundID = roundID
        if !session.rounds.contains(where: { $0.id == roundID && $0.toolCalls.contains(where: { $0.callID == callID }) }) {
            if let containingRound = session.rounds.first(where: { $0.toolCalls.contains(where: { $0.callID == callID }) }) {
                targetRoundID = containingRound.id
            }
        }

        updateRound(targetRoundID) { round in
            guard let index = round.toolCalls.firstIndex(where: { $0.callID == callID }) else { return }

            var call = round.toolCalls[index]
            call.executionCompletedAt = completedAt
            call.status = outcome.rawValue
            call.outcome = outcome.rawValue
            call.failureCategory = diagnostics.failureCategory ?? (outcome.isSuccess ? nil : outcome.rawValue)
            call.resultByteCount = resultByteCount
            call.error = sanitizedError
            call.resultForModel = sanitizedModelResult
            call.resultForUser = sanitizedUserResult
            call.resultPresentationEffective = presentationDecision?.shouldPresent
            call.resultRendererKind = presentationDecision?.rendererKind?.rawValue
            call.resultPresentationSuppressed = presentationDecision.map { !$0.shouldPresent }
            call.suppressionReason = presentationDecision?.suppressionReason?.rawValue
            call.canonicalLogicalToolID = diagnostics.canonicalLogicalToolID ?? call.canonicalLogicalToolID ?? call.modelFacingAlias
            call.modelFacingAlias = diagnostics.modelFacingAlias ?? call.modelFacingAlias
            call.backendRoute = diagnostics.backendRoute
            call.backendSource = diagnostics.source
            call.runtimeKind = diagnostics.runtimeKind
            call.argumentKeys = diagnostics.argumentKeys.isEmpty ? call.argumentKeys : diagnostics.argumentKeys
            call.capabilityDecision = diagnostics.capabilityDecision
            call.availabilityDecision = diagnostics.availabilityDecision
            call.runtimeStateBefore = diagnostics.runtimeStateBefore
            call.runtimeStateAfter = diagnostics.runtimeStateAfter
            call.exitCode = diagnostics.exitCode
            call.didTimeOut = diagnostics.didTimeOut
            call.wasCancelled = diagnostics.wasCancelled
            call.outputWasTruncated = diagnostics.outputWasTruncated
            call.stdoutByteCount = diagnostics.stdoutByteCount
            call.stderrByteCount = diagnostics.stderrByteCount
            call.valueType = diagnostics.valueType
            call.modelResultByteCount = diagnostics.modelResultByteCount
            call.userResultByteCount = diagnostics.userResultByteCount
            call.uiBlockTypes = diagnostics.uiBlockTypes
            call.callerIdentity = diagnostics.callerIdentity
            call.durationMilliseconds = Int(max(0, duration) * 1_000)
            round.toolCalls[index] = call
        }
        updateDerivedValues()
        await persist()
        trace(
            outcome.isSuccess ? "ToolExecutionSucceeded" : "ToolExecutionFailed",
            roundID: roundID,
            fields: [
                "callID": callID,
                "duration": duration,
                "resultBytes": resultByteCount,
                "outcome": outcome.rawValue,
                "failureCategory": diagnostics.failureCategory as Any,
                "backendRoute": diagnostics.backendRoute as Any,
                "runtimeKind": diagnostics.runtimeKind as Any,
                "exitCode": diagnostics.exitCode as Any,
                "didTimeOut": diagnostics.didTimeOut,
                "wasCancelled": diagnostics.wasCancelled
            ]
        )
    }

    func finishRound(
        roundID: UUID,
        finishReason: String?,
        usage: AgentTokenUsage?,
        error: String? = nil,
        meaningfulEventCount: Int? = nil
    ) async {
        if session.isComplete {
            trace("LateMutationAttemptedAfterTerminal", roundID: roundID, fields: ["operation": "finishRound"])
            return
        }
        if let quote = textQuotes.removeValue(forKey: roundID), error == nil,
           let usage, usage.source == .providerReported,
           let estimate = quote.estimateUSD(input: usage.inputTokens, output: usage.outputTokens,
                                            read: usage.cachedInputTokens, written: usage.cacheWriteTokens,
                                            total: usage.totalTokens) {
            journal.stage("model.textTokenEstimateUSD", round: roundID, text: NSDecimalNumber(decimal: estimate).stringValue)
        }
        let completedAt = Date()
        let sanitizedError = error.map(AgentDiagnosticsRedactor.sanitize)

        updateRound(roundID) { round in
            round.completedAt = completedAt
            round.response.finishReason = finishReason
            round.response.error = sanitizedError
            round.response.totalLatency = completedAt.timeIntervalSince(round.startedAt)
            if let meaningfulEventCount {
                round.meaningfulStreamEventCount = meaningfulEventCount
            }
            if let usage {
                round.usage = usage
            } else {
                let input = AgentTokenEstimator.estimate(round.request.sanitizedJSON ?? "")
                let output = AgentTokenEstimator.estimate((round.response.visibleContent ?? "") + (round.response.visibleReasoningSummary ?? ""))
                round.usage = AgentTokenUsage(inputTokens: input, outputTokens: output, source: .locallyEstimated)
            }
        }
        updateDerivedValues()
        await persist()
        var fields: [String: Any] = [:]
        if let finishReason { fields["finishReason"] = finishReason }
        if let count = session.rounds.first(where: { $0.id == roundID })?.meaningfulStreamEventCount {
            fields["meaningfulStreamEvents"] = count
        }
        trace("ModelRoundCompleted", roundID: roundID, fields: fields)
    }

    var isComplete: Bool {
        session.isComplete
    }

    func complete(status: String, error: String? = nil, waitForJournal: Bool = true) async {
        guard !session.isComplete else {
            if waitForJournal { await journal.drain() }
            return
        }
        let normalizedStatus: String
        switch status.lowercased() {
        case "completed", "succeeded", "success":
            normalizedStatus = "completed"
        case "cancelled", "canceled", "cancel":
            normalizedStatus = "cancelled"
        default:
            normalizedStatus = "failed"
        }

        let terminalDate = Date()
        session.completedAt = terminalDate
        session.lastUpdatedAt = terminalDate
        session.status = normalizedStatus
        session.isComplete = true
        if let error {
            let sanitized = AgentDiagnosticsRedactor.sanitize(error)
            session.error = sanitized
            session.efficiency.warnings.append(sanitized)
        }
        updateDerivedValues()
        await persist()

        let eventName: String
        switch normalizedStatus {
        case "completed": eventName = "AgentRunCompleted"
        case "cancelled": eventName = "AgentRunCancelled"
        case "failed": eventName = "AgentRunFailed"
        default: eventName = "AgentRun\(normalizedStatus.capitalized)"
        }
        trace(eventName)
        journal.enqueueCheckpoint(status: normalizedStatus)
        if waitForJournal { await journal.drain() }
    }

    func fileURLs() -> (json: URL, text: URL) { (jsonURL, textURL) }

    private func updateRound(_ id: UUID, update: (inout AgentDiagnosticsRound) -> Void) {
        guard !session.isComplete else { return }
        guard let index = session.rounds.firstIndex(where: { $0.id == id }) else { return }

        var round = session.rounds[index]
        update(&round)
        session.rounds[index] = round
        session.lastUpdatedAt = Date()
    }

    private func updateDerivedValues() {
        session.totals = session.rounds.map(\.usage).reduce(.unavailable, +)
        var report = AgentEfficiencyReport()
        report.modelRoundCount = session.rounds.count
        let calls = session.rounds.flatMap(\.toolCalls)
        report.toolCallCount = calls.count
        report.uniqueToolCallCount = calls.filter { !$0.wasDeduplicated }.count
        report.duplicateToolCallCount = calls.filter(\.wasDeduplicated).count
        report.totalInputTokens = session.totals.inputTokens
        report.totalOutputTokens = session.totals.outputTokens
        if let initial = session.rounds.first?.usage.inputTokens, initial > 0,
           let total = session.totals.inputTokens {
            report.tokenAmplificationRatio = Double(total) / Double(initial)
        }
        report.largestToolResultCharacters = calls.map(\.resultByteCount).max() ?? 0
        report.historyGrowthByRound = session.rounds.map(\.request.composition.historyCharacters)
        report.toolSchemaOverheadTokens = session.rounds.reduce(0) { $0 + $1.request.composition.estimatedTokensBySection["toolSchemas", default: 0] }
        report.resultPresentationSchemaToolCount = session.rounds.compactMap {
            $0.request.composition.resultPresentationSchemaToolCount
        }.max()
        report.resultPresentationSchemaEstimatedTokens = session.rounds.compactMap {
            $0.request.composition.resultPresentationSchemaEstimatedTokens
        }.max()
        let succeededStatuses = Set([NativeToolExecutionOutcome.succeeded.rawValue, "completed"])
        let completedCalls = calls.filter { $0.status != "running" }
        report.succeededToolCount = completedCalls.filter { succeededStatuses.contains($0.status) }.count
        report.failedToolCount = completedCalls.filter { !succeededStatuses.contains($0.status) }.count
        report.invalidArgumentToolCount = completedCalls.filter { $0.status == NativeToolExecutionOutcome.invalidArguments.rawValue }.count
        report.capabilityDeniedToolCount = completedCalls.filter { $0.status == NativeToolExecutionOutcome.rejectedByCapability.rawValue }.count
        report.availabilityDeniedToolCount = completedCalls.filter { $0.status == NativeToolExecutionOutcome.rejectedByAvailability.rawValue }.count
        report.timedOutToolCount = completedCalls.filter { $0.status == NativeToolExecutionOutcome.timedOut.rawValue }.count
        report.cancelledToolCount = completedCalls.filter { $0.status == NativeToolExecutionOutcome.cancelled.rawValue }.count
        report.totalDuration = session.completedAt.map { $0.timeIntervalSince(session.startedAt) }
        if report.duplicateToolCallCount > 0 { report.warnings.append("Repeated identical tool calls detected") }
        if report.modelRoundCount > 8 { report.warnings.append("High model round count") }
        if report.toolSchemaOverheadTokens > 8_000 { report.warnings.append("Excessive tool schema overhead") }
        if report.largestToolResultCharacters > 100_000 { report.warnings.append("Very large tool result") }
        session.efficiency = report
        if session.isComplete, let completedAt = session.completedAt {
            session.lastUpdatedAt = completedAt
        }
    }

    private func persist() async {
        let snapshot = session

        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let raw = try encoder.encode(snapshot)
            let object = try JSONSerialization.jsonObject(with: raw)
            let safe = AgentDiagnosticsRedactor.redactKnownCredentials(in: AgentDiagnosticsRedactor.sanitizeJSONObject(object), credentials: knownCredentials)
            let data = try JSONSerialization.data(withJSONObject: safe, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: jsonURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            let readable = AgentDiagnosticsRedactor.redactKnownCredentials(in: Self.readableText(snapshot), credentials: knownCredentials) as? String ?? ""
            try Data(readable.utf8).write(to: textURL, options: [.atomic, .completeFileProtectionUnlessOpen])
        } catch {
            NativeToolTraceLogger.shared.logError("AgentDiagnosticsWriteFailed", error: error)
        }
    }

    private func cleanupRetention() async {
        let limit = AgentDiagnosticsConfiguration.retentionLimit
        guard limit > 0,
              let files = try? FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else { return }
        let sessionJSON = files.filter { $0.lastPathComponent.hasPrefix("agent-session-") && $0.pathExtension == "json" && !$0.lastPathComponent.hasSuffix("-manifest.json") && !$0.lastPathComponent.hasSuffix("-stage-snapshots.json") }
            .sorted {
                let lhs = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rhs = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return lhs > rhs
            }
        for oldJSON in sessionJSON.dropFirst(limit) {
            Self.deleteSessionFiles(jsonURL: oldJSON)
        }
    }

    nonisolated static func deleteSessionFiles(jsonURL: URL) {
        let base = jsonURL.deletingPathExtension().lastPathComponent
        guard let files = try? FileManager.default.contentsOfDirectory(at: jsonURL.deletingLastPathComponent(), includingPropertiesForKeys: [.isRegularFileKey]) else { return }
        for file in files where file.lastPathComponent.hasPrefix(base + ".") || file.lastPathComponent.hasPrefix(base + "-") {
            if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func trace(
        _ event: String,
        roundID: UUID? = nil,
        roundIndex: Int? = nil,
        toolName: String? = nil,
        fields: [String: Any] = [:]
    ) {
        let index = roundIndex ?? roundID.flatMap { id in session.rounds.first(where: { $0.id == id })?.index }
        var metadata = fields
        metadata["runID"] = String(session.runID.uuidString.prefix(8))
        metadata["provider"] = session.providerID
        metadata["model"] = session.modelID
        metadata["sessionPath"] = jsonURL.path
        NativeToolTraceLogger.shared.log(
            event,
            metadata,
            requestID: session.runID.uuidString,
            conversationID: session.groupID.uuidString,
            modelStep: index,
            toolName: toolName
        )
    }

    private static func composition(from request: Any) -> AgentPromptCompositionMetrics {
        guard let dictionary = request as? [String: Any] else { return AgentPromptCompositionMetrics() }
        let messages = dictionary["messages"] as? [[String: Any]] ?? []
        let tools = dictionary["tools"] as? [[String: Any]] ?? []
        let texts = messages.map { message -> (String, String) in
            let role = message["role"] as? String ?? ""
            let content = stringify(message["content"])
            return (role, content)
        }
        var result = AgentPromptCompositionMetrics()
        result.systemCharacters = texts.filter { $0.0 == "system" || $0.0 == "developer" }.map { $0.1.count }.reduce(0, +)
        result.currentUserCharacters = texts.last(where: { $0.0 == "user" })?.1.count ?? 0
        result.toolResultCharacters = texts.filter { $0.0 == "tool" || $0.1.contains("result has been obtained") }.map { $0.1.count }.reduce(0, +)
        result.historyCharacters = max(0, texts.map { $0.1.count }.reduce(0, +) - result.currentUserCharacters)
        result.toolSchemaCharacters = sanitizedJSONString(from: tools).count
        let resultPresentationSchemas = tools.filter(Self.hasResultPresentationProperty)
        result.resultPresentationSchemaToolCount = resultPresentationSchemas.count
        result.resultPresentationSchemaEstimatedTokens = AgentTokenEstimator.estimate(
            sanitizedJSONString(from: resultPresentationSchemas)
        )
        result.estimatedTokensBySection = [
            "system": AgentTokenEstimator.estimate(String(repeating: "x", count: result.systemCharacters)),
            "toolSchemas": AgentTokenEstimator.estimate(String(repeating: "x", count: result.toolSchemaCharacters)),
            "history": AgentTokenEstimator.estimate(String(repeating: "x", count: result.historyCharacters)),
            "currentUser": AgentTokenEstimator.estimate(String(repeating: "x", count: result.currentUserCharacters)),
            "toolResults": AgentTokenEstimator.estimate(String(repeating: "x", count: result.toolResultCharacters))
        ]
        return result
    }

    private static func hasResultPresentationProperty(_ schema: [String: Any]) -> Bool {
        let objectSchema: [String: Any]
        if let function = schema["function"] as? [String: Any] {
            objectSchema = function["parameters"] as? [String: Any] ?? [:]
        } else if let input = schema["input_schema"] as? [String: Any] {
            objectSchema = input
        } else {
            objectSchema = schema["parameters"] as? [String: Any] ?? schema
        }
        let properties = objectSchema["properties"] as? [String: Any] ?? [:]
        return properties[ToolSchemaDecorator.resultPresentationKey] != nil
    }

    private static func stringify(_ value: Any?) -> String {
        guard let value else { return "" }
        if let string = value as? String { return string }
        return sanitizedJSONString(from: value)
    }

    private static func argumentKeys(from json: String) -> [String] {
        guard let data = json.data(using: .utf8),
              let dictionary = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        return dictionary.keys.sorted()
    }

    private static func sanitizedJSONString(from value: Any) -> String {
        AgentDiagnosticsRedactor.sanitizedJSONString(from: value)
    }

    private static func sha256(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func readableText(_ session: AgentDiagnosticsSession) -> String {
        var lines = [
            "Session", "Run ID: \(session.runID.uuidString)", "Provider: \(session.providerID)",
            "Model: \(session.modelID)", "Start time: \(ISO8601DateFormatter().string(from: session.startedAt))",
            "End time: \(session.completedAt.map { ISO8601DateFormatter().string(from: $0) } ?? "—")", "Status: \(session.status)", ""
        ]
        lines += ["Prompt cache"] + session.promptCacheSummary.readableLines + [""]
        for round in session.rounds.sorted(by: { $0.index < $1.index }) {
            lines += [
                "Round \(round.index)", "Trigger: \(round.trigger)",
                "Request bytes: \(round.request.byteCount)", "Request hash: \(round.request.contentHash)"
            ]
            if let request = round.request.sanitizedJSON { lines += ["", "Request", request] }
            lines += ["", "Provider response"]
            if let reasoning = round.response.visibleReasoningSummary { lines += ["Visible reasoning summary", reasoning] }
            if let content = round.response.visibleContent { lines.append(content) }
            lines += ["Finish reason: \(round.response.finishReason ?? "—")", "Token usage: \(round.usage.source.rawValue)"]
            lines += AgentPromptCacheSummary(usages: [round.usage]).readableLines
            for tool in round.toolCalls {
                lines += [
                    "", "Tool execution", "Tool name: \(tool.toolName)", "Call ID: \(tool.callID)",
                    "Status: \(tool.status)",
                    "Outcome: \(tool.outcome ?? tool.status)",
                    "Failure category: \(tool.failureCategory ?? "—")",
                    "Canonical tool: \(tool.canonicalLogicalToolID ?? "—")",
                    "Model alias: \(tool.modelFacingAlias ?? tool.toolName)",
                    "Backend: \(tool.backendRoute ?? "—")",
                    "Runtime: \(tool.runtimeKind ?? "—")",
                    "Presentation profile: \(tool.presentationProfileIdentity ?? "—")",
                    "Result requested: \(tool.resultPresentationRequested ?? "none")",
                    "Result presented: \(tool.resultPresentationEffective.map(String.init) ?? "—")",
                    "Result renderer: \(tool.resultRendererKind ?? "—")",
                    "Suppression reason: \(tool.suppressionReason ?? "—")"
                ]
                if let arguments = tool.argumentsAfterMetadataRemoval { lines += ["Arguments", arguments] }
                if let result = tool.resultForModel { lines += ["Result returned to model", result] }
            }
            lines.append("")
        }
        lines += [
            "Token totals", "Input: \(session.totals.inputTokens.map(String.init) ?? "unavailable")",
            "Output: \(session.totals.outputTokens.map(String.init) ?? "unavailable")",
            "Source: \(session.totals.source.rawValue)", "", "Efficiency report",
            "Model rounds: \(session.efficiency.modelRoundCount)", "Tool calls: \(session.efficiency.toolCallCount)",
            "Succeeded tools: \(session.efficiency.succeededToolCount ?? 0)",
            "Failed tools: \(session.efficiency.failedToolCount)",
            "Invalid arguments: \(session.efficiency.invalidArgumentToolCount ?? 0)",
            "Capability denied: \(session.efficiency.capabilityDeniedToolCount ?? 0)",
            "Availability denied: \(session.efficiency.availabilityDeniedToolCount ?? 0)",
            "Timed out: \(session.efficiency.timedOutToolCount ?? 0)",
            "Cancelled: \(session.efficiency.cancelledToolCount ?? 0)",
            "Duplicate tool calls: \(session.efficiency.duplicateToolCallCount)", "Warnings: \(session.efficiency.warnings.joined(separator: "; "))"
        ]
        return AgentDiagnosticsRedactor.sanitize(lines.joined(separator: "\n"))
    }

    private static let fileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss"
        return formatter
    }()
}
