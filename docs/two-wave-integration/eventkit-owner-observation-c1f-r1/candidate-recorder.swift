@MainActor private final class AppPresentationRecorder: HanlinAppAgentPresentationConsumer {
    var installed: [HanlinHostSession] = []
    var live: [HanlinAppAgentRowBinding] = []
    var replayed: [HanlinAppAgentRowBinding] = []
    var drained: [UUID] = []
    var eventKitDiagnostic: AppEventKitOwnerDiagnostic?
    func installed(session: HanlinAgentSession) { installed.append(session.identity) }
    func validateCompleteParts(_ parts: [HanlinChatStructuredPart]) throws {
        // This recorder proves application correlation, not official A2UI validation/rendering.
        throw HanlinHostError.unsupportedProviderCapability
    }
    func receive(_ event: HanlinAgentEvent, binding: HanlinAppAgentRowBinding) throws {
        if case .structuredPart = event.event { live.append(binding) }
    }
    func completed(_ completion: HanlinAgentRunCompletion) { eventKitDiagnostic?.completed(completion) }
    func hostResult(_ result: HanlinHostResultEvent) { eventKitDiagnostic?.hostResult(result) }
    func invalidated(_ session: HanlinHostSession) {}
    func producerStreamDrained(runID: UUID) { drained.append(runID) }
    func replay(_ record: HanlinConversationRecord, bindings: [HanlinAppAgentRowBinding]) throws {
        try record.validate(); replayed += bindings
    }
}

