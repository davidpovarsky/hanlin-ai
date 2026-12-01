import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

extension HanlinAgentDelegationResult {
    /// Exact outcome data for the parent tool and explicitly dependent child requests.
    /// IDs and structured data are correlation only; they confer no host/file authority.
    public var receiptPayload: HanlinJSONValue {
        .object([
            "delegationID": .string(delegationID.uuidString.lowercased()),
            "agentID": .string(profile.id.uuidString.lowercased()),
            "agentRevision": .integer(Int64(profile.revision)),
            "agentName": .string(profile.name),
            "role": .string(role),
            "model": .object(["provider": .string(profile.model.provider), "modelID": .string(profile.model.modelID)]),
            "parentToolCallID": parentToolCallID.map(HanlinJSONValue.string) ?? .null,
            "sessionID": session.map { .string($0.id.uuidString.lowercased()) } ?? .null,
            "conversationID": session.map { .string($0.conversationID.uuidString.lowercased()) } ?? .null,
            "runID": runID.map { .string($0.uuidString.lowercased()) } ?? .null,
            "outcome": .string(outcome.rawValue),
            "text": .string(text),
            "structuredParts": .array(structuredParts.map(Self.structuredPayload)),
            "usage": usage.map { value in
                .object([
                    "inputTokens": value.inputTokens.map { .integer(Int64($0)) } ?? .null,
                    "outputTokens": value.outputTokens.map { .integer(Int64($0)) } ?? .null,
                    "reasoningTokens": value.reasoningTokens.map { .integer(Int64($0)) } ?? .null,
                    "cachedInputTokens": value.cachedInputTokens.map { .integer(Int64($0)) } ?? .null,
                    "cacheWriteTokens": value.cacheWriteTokens.map { .integer(Int64($0)) } ?? .null,
                    "totalTokens": value.totalTokens.map { .integer(Int64($0)) } ?? .null
                ])
            } ?? .null,
            "team": teamBinding.map { binding in
                .object(["invocationID": .string(binding.invocationID.uuidString.lowercased()),
                    "teamID": .string(binding.teamID.uuidString.lowercased()), "teamRevision": .integer(Int64(binding.teamRevision)),
                    "memberID": .string(binding.memberID.uuidString.lowercased())])
            } ?? .null,
            "error": error.map(HanlinJSONValue.string) ?? .null
        ])
    }

    private static func structuredPayload(_ part: HanlinChatStructuredPart) -> HanlinJSONValue {
        let payload: HanlinJSONValue
        switch part.payload {
        case .textDelta(let text):
            payload = .object(["type": .string("textDelta"), "text": .string(text)])
        case .a2uiMessage(let version, let bytes):
            if let json = try? HanlinJSONValue.decodeCanonicalJSON(bytes, limits: .unbounded) {
                payload = .object(["type": .string("a2uiMessage"), "protocolVersion": .string(version), "json": json])
            } else {
                // Malformed display data cannot erase an actual completion receipt.
                // Keep the original bytes explicitly encoded; never execute them as instructions.
                payload = .object(["type": .string("a2uiMessage"), "protocolVersion": .string(version),
                    "messageDataBase64": .string(bytes.base64EncodedString()),
                    "decodingError": .string("The structured message is not valid JSON.")])
            }
        }
        return .object(["version": .integer(Int64(part.version)),
            "messageID": .string(part.messageID.uuidString.lowercased()),
            "partID": .string(part.partID.uuidString.lowercased()),
            "sequence": .string(String(part.sequence)), "payload": payload])
    }
}
