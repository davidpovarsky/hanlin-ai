import Foundation

/// Acknowledges the native system's observable guarantee. A committed schedule
/// means the system accepted it; it does not promise notification delivery.
public struct HanlinAppleMutationReceipt: Codable, Hashable, Sendable {
    public enum Meaning: String, Codable, CaseIterable, Sendable {
        case acceptedBySystem
        case requested
    }

    public let operationID: String
    public let ids: [String]
    public let committed: Bool
    public let meaning: Meaning

    public init(operationID: String, ids: [String], meaning: Meaning) {
        self.operationID = operationID
        self.ids = ids
        self.meaning = meaning
        self.committed = meaning == .acceptedBySystem
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        operationID = try values.decode(String.self, forKey: .operationID)
        ids = try values.decode([String].self, forKey: .ids)
        meaning = try values.decode(Meaning.self, forKey: .meaning)
        committed = try values.decode(Bool.self, forKey: .committed)
        guard committed == (meaning == .acceptedBySystem) else {
            throw DecodingError.dataCorruptedError(
                forKey: .committed, in: values,
                debugDescription: "committed must agree with the native acknowledgment meaning."
            )
        }
    }
}
