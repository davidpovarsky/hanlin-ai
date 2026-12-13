import Foundation

/// The existing renderer instance and its actual source/state generation.
/// rendererID is the original bridge model's commitID, not a tool receipt ID.
public struct PresentationRendererGeneration: Codable, Hashable, Sendable {
    public let rendererID: UUID
    public let identity: PresentationMessageIdentity
    public let partID: String
    public let generation: Int

    public init(rendererID: UUID, identity: PresentationMessageIdentity, partID: String, generation: Int) {
        self.rendererID = rendererID; self.identity = identity; self.partID = partID; self.generation = generation
    }
}

/// Invalidation includes its original tuple so a late teardown cannot invalidate
/// a newer renderer. Events are delivered outside SwiftUI's render/update stack.
public enum PresentationRendererLifecycleEvent: Hashable, Sendable {
    case mounted(PresentationRendererGeneration)
    case invalidated(PresentationRendererGeneration)
}

/// Intent emitted at the original OpenUI Query/Mutation invocation origin.
/// This is provenance, never permission: the original Host still resolves the
/// current binding, catalog, read policy and consent for every operation.
public enum PresentationToolInvocationPurpose: String, Codable, Hashable, Sendable {
    case query
    case explicitAction
}

/// One logical tool invocation. Repaint and a transport retry do not mint a new
/// ID. The bridge binds identity/partID to its actual parent, never to JavaScript
/// supplied identity. A replaced generation cannot reuse the old context.
public struct PresentationToolInvocationContext: Codable, Hashable, Sendable {
    public let invocationID: UUID
    public let identity: PresentationMessageIdentity
    public let partID: String
    public let rendererID: UUID
    public let generation: Int
    public let statementID: String
    public let purpose: PresentationToolInvocationPurpose

    public var rendererGeneration: PresentationRendererGeneration {
        .init(rendererID: rendererID, identity: identity, partID: partID, generation: generation)
    }

    public init(invocationID: UUID, identity: PresentationMessageIdentity, partID: String, rendererID: UUID,
                generation: Int, statementID: String, purpose: PresentationToolInvocationPurpose) {
        self.invocationID = invocationID; self.identity = identity; self.partID = partID
        self.rendererID = rendererID
        self.generation = generation; self.statementID = statementID; self.purpose = purpose
    }

    /// Only the original bridge constructs a live context from wire metadata.
    /// An absent context remains the legacy nil case; a present invalid one must
    /// fail, rather than falling back to a more permissive legacy Host callback.
    package init(bridge value: PresentationValue, renderer: PresentationRendererGeneration) throws {
        guard let object = value.object,
              Set(object.keys) == ["version", "invocationID", "purpose", "statementID", "generation"],
              object["version"] == .number(1),
              let rawID = object["invocationID"]?.string, let id = UUID(uuidString: rawID),
              id.uuidString.lowercased() == rawID.lowercased(),
              id.uuid.6 & 0xf0 == 0x40, id.uuid.8 & 0xc0 == 0x80,
              let rawPurpose = object["purpose"]?.string,
              let purpose = PresentationToolInvocationPurpose(rawValue: rawPurpose),
              let statementID = object["statementID"]?.string,
              !statementID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              renderer.generation >= 0, renderer.generation <= 9_007_199_254_740_991,
              object["generation"] == .number(Double(renderer.generation)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [],
                debugDescription: "Invalid or replaced OpenUI tool invocation context"))
        }
        self.init(invocationID: id, identity: renderer.identity, partID: renderer.partID, rendererID: renderer.rendererID,
            generation: renderer.generation, statementID: statementID, purpose: purpose)
    }
}
