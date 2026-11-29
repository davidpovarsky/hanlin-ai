/// Opted in only by the original EventKit owner case; contains no business payloads.
@MainActor private final class AppEventKitOwnerDiagnostic {
    enum Phase: String {
        case preparing, firstStream, initialRead, reversedDates, directCancellation
        case recoveredRead, secondStream, restoringHistory
    }

    enum Boundary: String { case streamReturned, streamDrained }

    private let attemptID = UUID()
    private let conversationID: UUID
    private let started = ContinuousClock.now
    private var phase: Phase = .preparing
    private var rows: [[String: String]] = []
    private var droppedRows = 0
    private var finished = false
    private var observedSession: HanlinHostSession?

    init(conversationID: UUID) { self.conversationID = conversationID }

    func mark(_ value: Phase) {
        phase = value
        record("phase")
    }

    func reached(_ boundary: Boundary) { record(boundary.rawValue) }

    func nativeEntered(callID: String?) { record("nativeEntered", ["providerCallID": uuid(callID)]) }

    func nativeOutcome(_ outcome: NativeToolExecutionOutcome, callID: String?) {
        record("nativeOutcome", ["providerCallID": uuid(callID), "outcome": outcome.rawValue])
    }

    func caughtNegative(_ error: any Error) {
        let code = (error as? HanlinHostError)?.rawValue
            ?? (error is HanlinInlineToolError ? "inlineToolError" : "other")
        record("negativeCaught", ["errorCode": code])
    }

    func hostResult(_ event: HanlinHostResultEvent) {
        if event.call.session.conversationID == conversationID { observedSession = event.call.session }
        var values = callFields(event.call)
        values["resultID"] = event.resultID.uuidString
        values["effect"] = event.result.effectState.rawValue
        values["outcome"] = outcomeName(event.result)
        record("hostResult", values)
    }

    func completed(_ completion: HanlinAgentRunCompletion) {
        if completion.session.conversationID == conversationID { observedSession = completion.session }
        let outcome: String
        switch completion.outcome {
        case .completed: outcome = "completed"
        case .cancelled: outcome = "cancelled"
        case .failed(let error): outcome = "failed:" + error.rawValue
        }
        record("runCompletion", ["sessionID": completion.session.id.uuidString,
            "canonicalRunID": completion.runID.uuidString, "outcome": outcome])
    }

    func finish() { finished = true }

    func emitIfIncomplete(owner: HanlinAppAgentSessionOwner, row: ChatRecords) {
        guard !finished else { return }
        let session = owner.session?.identity ?? observedSession
        let payload: [String: Any] = [
            "schemaVersion": 1, "case": "actualEventKitToolRecoversTheOriginalChatAndReadsTheFullDateWindow",
            "attemptID": attemptID.uuidString, "conversationID": conversationID.uuidString,
            "phase": phase.rawValue, "observations": rows, "droppedRows": droppedRows,
            "ownerHasSession": owner.session != nil, "inlineToolIsRunning": owner.inlineToolIsRunning,
            "sessionIsRunning": owner.session.map { String($0.isRunning) } ?? "unobserved",
            "persistedMetadata": persistedMetadata(row: row, session: session)
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              data.count <= 65_536, let text = String(data: data, encoding: .utf8) else {
            print("HANLIN_EVENTKIT_OWNER_DIAGNOSTIC outputUnavailable")
            return
        }
        print("HANLIN_EVENTKIT_OWNER_DIAGNOSTIC " + text)
    }

    private func record(_ kind: String, _ values: [String: String] = [:]) {
        guard rows.count < 64 else { droppedRows += 1; return }
        let elapsed = started.duration(to: .now).components
        var entry = values
        entry["kind"] = kind
        entry["phase"] = phase.rawValue
        entry["elapsedSeconds"] = String(Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18)
        rows.append(entry)
    }

    private func uuid(_ value: String?) -> String {
        guard let value, value.utf8.count <= 64, UUID(uuidString: value) != nil else { return "unobserved" }
        return value
    }

    private func callFields(_ call: HanlinHostCallIdentity) -> [String: String] {
        ["sessionID": call.session.id.uuidString, "canonicalRunID": call.runID.uuidString,
         "providerCallID": uuid(call.providerCallID), "invocationID": uuid(call.invocationID.rawValue),
         "step": String(call.step), "conversationMatches": String(call.session.conversationID == conversationID),
         "logicalToolMatches": String(call.logicalToolID.providerInstanceID.rawValue == "hanlin-legacy"
            && call.logicalToolID.localToolID.rawValue == "search_calendar_and_reminders")]
    }

    private func outcomeName(_ result: HanlinHostExecutionResult) -> String {
        switch result.result.outcome {
        case .completed: "completed"
        case .failed: "failed"
        case .denied: "denied"
        case .cancelled: "cancelled"
        case .timedOut: "timedOut"
        }
    }

    private func persistedMetadata(row: ChatRecords, session: HanlinHostSession?) -> [String: Any] {
        guard row.id == conversationID, let session, session.conversationID == conversationID else {
            return ["status": "originalIdentityUnavailable"]
        }
        guard let bytes = row.agentSDKRecordData else { return ["status": "absent"] }
        guard bytes.count <= 4 * 1_048_576 else { return ["status": "recordByteLimit"] }
        guard let record = try? JSONDecoder().decode(HanlinConversationRecord.self, from: bytes),
              record.conversationID == conversationID, record.namespace == session.context.namespace,
              (try? record.validate()) != nil else { return ["status": "recordInvalid"] }
        guard record.entries.count <= 128 else { return ["status": "recordEntryLimit"] }
        var metadata: [[String: String]] = []
        var pending = Set<String>()
        for entry in record.entries {
            var values = ["canonicalRunID": entry.runID.uuidString, "sequence": String(entry.sequence)]
            switch entry.payload {
            case .toolCall(let id, let alias, _):
                guard uuid(id) != "unobserved" else { return ["status": "providerIdentityUnavailable"] }
                pending.insert(entry.runID.uuidString + id)
                values["kind"] = "toolCall"
                values["providerCallID"] = id
                values["aliasMatches"] = String(alias == "search_calendar_and_reminders")
            case .toolResult(let id, let result):
                guard uuid(id) != "unobserved" else { return ["status": "providerIdentityUnavailable"] }
                if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
                values["kind"] = "toolResult"
                values["providerCallID"] = id
                values["effect"] = result.effectState.rawValue
                values["outcome"] = outcomeName(result)
                values["invocationID"] = uuid(result.result.invocationID.rawValue)
            case .hostResultIdentity(let id, let call):
                values.merge(callFields(call)) { _, actual in actual }
                values["kind"] = "hostResultIdentity"
                values["resultID"] = id.uuidString
            default: continue
            }
            guard metadata.count < 64 else { return ["status": "metadataEntryLimit"] }
            metadata.append(values)
        }
        // This is the persisted record only; a failed save may leave different live Session entries.
        return ["status": "observedPersistedOnly", "revision": String(record.revision),
            "entries": metadata, "pendingKeys": pending.sorted(), "pendingCount": pending.count]
    }
}

