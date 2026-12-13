import Foundation

/// Ephemeral edit-session comparison only. SkillStore remains the mutation,
/// persistence, locking and recovery authority.
enum SkillEditorSaveGuard {
    enum SourceKind: Equatable, Sendable {
        case custom
        case userOverride
    }

    struct SourceIdentity: Equatable, Sendable {
        private let identifierBytes: Data
        let kind: SourceKind

        init(skillID: String, kind: SourceKind) {
            identifierBytes = Data(skillID.utf8)
            self.kind = kind
        }
    }

    enum Content: Equatable, Sendable {
        case absent
        case present(document: Data, descriptor: Data)
        case unavailable
    }

    struct Snapshot: Equatable, Sendable {
        let identity: SourceIdentity
        let content: Content
    }

    enum Conflict: Error, Equatable {
        case changedSource
        case unavailableSource
        case identifierCollision
    }

    /// Encode the existing Codable descriptor solely for exact comparison.
    /// This is not a persisted format or a replacement descriptor/parser.
    static func descriptorBytes<Descriptor: Encodable>(_ descriptor: Descriptor) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(descriptor)
    }

    static func identifierIsOccupied(_ identifier: String, installedIDs: [String], hasStoredSource: Bool) -> Bool {
        hasStoredSource || installedIDs.contains { $0.utf8.elementsEqual(identifier.utf8) }
    }

    static func requireAvailableIdentifier(_ identifier: String, installedIDs: [String], hasStoredSource: Bool) throws {
        guard !identifierIsOccupied(identifier, installedIDs: installedIDs, hasStoredSource: hasStoredSource) else {
            throw Conflict.identifierCollision
        }
    }

    /// The UI supplies a fresh original-source read and calls the original
    /// synchronous store mutation in this same MainActor turn, without an await.
    /// Cross-process races remain governed by the original store transaction.
    @MainActor
    static func save<Result>(expected: Snapshot, current: Snapshot, mutation: () throws -> Result) throws -> Result {
        guard expected.content != .unavailable, current.content != .unavailable else {
            throw Conflict.unavailableSource
        }
        guard expected == current else { throw Conflict.changedSource }
        return try mutation()
    }
}
