import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Ephemeral selection over the original metadata. This neither grants access
/// nor replaces the original profile writer, authoring report or native service.
enum HanlinAgentAppleOperationEditing {
    typealias Operation = HanlinAgentAuthoringInventory.AppleOperation

    enum Failure: Error, Equatable {
        case unavailableSelection, changedContext, unavailableOperation
        case ambiguousOperation, additionalDuplicate
    }

    struct Snapshot: Codable, Sendable {
        let profile: HanlinAgentProfile
        let operations: [Operation]
    }

    static func opening(profile: HanlinAgentProfile, operations: [Operation]) throws -> Snapshot {
        guard profile.freeAPIAccess, profile.appleOperationIDs != nil else {
            throw Failure.unavailableSelection
        }
        let snapshot = Snapshot(profile: profile, operations: operations)
        _ = try identity(snapshot)
        return snapshot
    }

    static func sameID(_ left: String, _ right: String) -> Bool {
        left.utf8.elementsEqual(right.utf8)
    }

    static func contains(_ id: String, in selected: [String]) -> Bool {
        selected.contains { sameID($0, id) }
    }

    static func matches(_ id: String, in operations: [Operation]) -> [Operation] {
        operations.filter { sameID($0.operationID, id) }
    }

    static func counts(_ ids: [String]) -> [Data: Int] {
        ids.reduce(into: [:]) { $0[Data($1.utf8), default: 0] += 1 }
    }

    /// Existing missing, unimplemented or duplicated selections stay intact
    /// until an explicit edit. A new choice must identify one original entry.
    static func settingSelected(_ selected: Bool, id: String, in ids: [String],
                                operations: [Operation]) throws -> [String] {
        if !selected { return ids.filter { !sameID($0, id) } }
        if contains(id, in: ids) { return ids }
        let operation = try selectable(id, in: operations)
        return ids + [operation.operationID]
    }

    /// Row removal compares the retained occurrence before using its index.
    static func removing(at index: Int, expectedID: String, from ids: [String]) throws -> [String] {
        guard ids.indices.contains(index), sameID(ids[index], expectedID) else {
            throw Failure.changedContext
        }
        var result = ids
        result.remove(at: index)
        return result
    }

    static func committing(_ selected: [String], expected: Snapshot,
                           current: Snapshot) throws -> HanlinAgentProfile {
        guard try equal(expected, current) else { throw Failure.changedContext }
        guard current.profile.freeAPIAccess, let original = current.profile.appleOperationIDs else {
            throw Failure.unavailableSelection
        }
        let before = counts(original), after = counts(selected)
        for (bytes, count) in after {
            let retained = before[bytes, default: 0]
            if count <= retained { continue }
            guard retained == 0, count == 1 else { throw Failure.additionalDuplicate }
            // Data came directly from a Swift String, so this decoding is exact.
            _ = try selectable(String(decoding: bytes, as: UTF8.self), in: current.operations)
        }
        var result = current.profile
        result.appleOperationIDs = selected
        return result
    }

    static func equal<Value: Encodable>(_ left: Value, _ right: Value) throws -> Bool {
        try identity(left) == identity(right)
    }

    private static func identity<Value: Encodable>(_ value: Value) throws -> Data {
        // Reuse the original Codable adapter and exact integer/UTF-8 codec.
        // These transient bytes are never displayed, logged or persisted.
        try HanlinWorkflowJSON.value(value).canonicalJSONData(limits: .unbounded)
    }

    private static func selectable(_ id: String, in operations: [Operation]) throws -> Operation {
        let found = matches(id, in: operations)
        guard found.count <= 1 else { throw Failure.ambiguousOperation }
        guard let operation = found.first, operation.implementationStatus == "implemented" else {
            throw Failure.unavailableOperation
        }
        return operation
    }
}
