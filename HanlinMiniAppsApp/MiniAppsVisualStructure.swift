import Foundation
import CryptoKit

/// Exact source-edit validation for original compiler/outline metadata.
/// The existing Studio project remains the only mutation and save authority.
struct MiniAppsVisualStructure: Decodable, Sendable {
    enum Action: String, Codable, CaseIterable, Sendable {
        case moveUp = "move-up", moveDown = "move-down", remove
    }

    struct Row: Decodable, Identifiable, Sendable {
        let id: String
        let kind: String
        let name: String?
        let reasonCode: String?
        let start: Int
        let length: Int
        let expectedText: String
        let previousID: String?
        let nextID: String?

        func allows(_ action: Action) -> Bool {
            guard kind == "component" else { return false }
            switch action {
            case .moveUp: return previousID != nil
            case .moveDown: return nextID != nil
            case .remove: return true
            }
        }

        fileprivate func same(as other: Self) -> Bool {
            id == other.id && kind == other.kind && reasonCode == other.reasonCode
                && start == other.start && length == other.length
                && previousID == other.previousID && nextID == other.nextID
                && name.map { Data($0.utf8) } == other.name.map { Data($0.utf8) }
                && expectedText.utf8.elementsEqual(other.expectedText.utf8)
        }
    }

    struct Slot: Decodable, Sendable {
        let start: Int
        let length: Int
        let expectedText: String
        let type: String
        let provenance: MiniAppsVisualBindings.Provenance
        let kind: String

        fileprivate func same(as other: Self) -> Bool {
            start == other.start && length == other.length && kind == other.kind
                && expectedText.utf8.elementsEqual(other.expectedText.utf8)
                && type.utf8.elementsEqual(other.type.utf8) && provenance.same(as: other.provenance)
        }
    }

    struct Change: Sendable {
        let start: Int
        let length: Int
        let expectedText: String
        let replacement: String
        let caret: Int
    }

    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let structureID: String
        let parentID: String
        let childID: String
        let action: Action
        let neighborID: String?
    }

    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let structureID: String?
        let parentID: String?
        let childID: String?
        let action: Action?
        let neighborID: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
        let caret: Int?
        let source: String?
        let sourceSHA256: String?
    }

    struct Response: Decodable, Sendable {
        let visualStructure: MiniAppsVisualStructure?
        let visualStructureEdit: Proposal?
    }

    enum Failure: Error, Equatable {
        case unavailable(String?), staleSource, invalidSnapshot, invalidAction, invalidProposal, unchanged
        case rejected(String?)
    }

    let schemaVersion: Int
    let status: String
    let reasonCode: String?
    let reason: String?
    let context: MiniAppsVisualBindings
    let id: String?
    let parentID: String?
    let outline: MiniAppsComponentOutline?
    let slot: Slot?
    let rows: [Row]

    func validatedRows(source: String, file: String, version: Int, engine: String) throws -> [Row] {
        guard schemaVersion == 1, status == "supported", engine == "expo" else {
            throw Failure.unavailable(reason)
        }
        guard try context.validatedProperties(source: source, file: file, version: version, engine: engine).isEmpty,
              let id, Self.isDigest(id), let parentID, let outline, let slot,
              let selection = context.selection, selection.kind == "expo-jsx" else {
            throw Failure.invalidSnapshot
        }
        _ = try outline.tree(source: source, file: file, version: version, engine: engine)
        guard let parent = outline.nodes.first(where: { $0.id == parentID }),
              parent.start == selection.start, parent.length == selection.length,
              Self.bytes(parent.name, selection.name),
              Self.bytes(parent.packageName, selection.provenance.packageName),
              Self.bytes(parent.packageVersion, selection.provenance.packageVersion),
              let body = Self.range(slot.start, slot.length, source),
              slot.start > parent.start, NSMaxRange(body) < parent.start + parent.length,
              Self.bytes((source as NSString).substring(with: body), slot.expectedText),
              !slot.type.isEmpty, slot.provenance.isComplete,
              Set(rows.map(\.id)).count == rows.count else { throw Failure.invalidSnapshot }
        switch slot.kind {
        case "self-closing":
            guard slot.length == 0, slot.start == parent.start + parent.length - 2, rows.isEmpty,
                  (source as NSString).substring(with: NSRange(location: slot.start, length: 2)) == "/>" else {
                throw Failure.invalidSnapshot
            }
        case "children":
            guard slot.start > 0,
                  (source as NSString).substring(with: NSRange(location: slot.start - 1, length: 1)) == ">",
                  (source as NSString).substring(from: NSMaxRange(body)).utf8.starts(with: "</".utf8) else {
                throw Failure.invalidSnapshot
            }
        default: throw Failure.invalidSnapshot
        }
        var previousEnd = body.location
        for (index, row) in rows.enumerated() {
            guard Self.isDigest(row.id), row.length > 0,
                  let range = Self.range(row.start, row.length, source),
                  range.location >= previousEnd, NSMaxRange(range) <= NSMaxRange(body),
                  Self.bytes((source as NSString).substring(with: range), row.expectedText) else {
                throw Failure.invalidSnapshot
            }
            if row.kind == "component" {
                guard let entry = outline.nodes.first(where: { $0.id == row.id }), entry.parentID == parentID,
                      entry.start == row.start, entry.length == row.length,
                      let name = row.name, Self.bytes(name, entry.name), row.reasonCode == nil else {
                    throw Failure.invalidSnapshot
                }
                let previous = index > 0 && rows[index - 1].kind == "component" ? rows[index - 1].id : nil
                let next = index + 1 < rows.count && rows[index + 1].kind == "component" ? rows[index + 1].id : nil
                guard row.previousID == previous, row.nextID == next else { throw Failure.invalidSnapshot }
            } else if row.kind == "barrier" {
                guard row.name == nil, row.previousID == nil, row.nextID == nil,
                      !outline.nodes.contains(where: { $0.id == row.id }), let reasonCode = row.reasonCode,
                      ["FRAGMENT_CHILD", "DYNAMIC_CHILD", "COMMENT_CHILD", "TEXT_CHILD",
                       "UNVERIFIED_CHILD", "UNSUPPORTED_CHILD"].contains(reasonCode) else {
                    throw Failure.invalidSnapshot
                }
            } else { throw Failure.invalidSnapshot }
            previousEnd = NSMaxRange(range)
        }
        return rows
    }

    /// A preview of the exact source permutation, derived only from validated
    /// original spans. TypeScript still has to accept it when Apply is chosen.
    func preview(childID: String, action: Action, source: String, file: String,
                 version: Int, engine: String) throws -> Change {
        let rows = try validatedRows(source: source, file: file, version: version, engine: engine)
        guard let row = rows.first(where: { $0.id == childID }), row.allows(action),
              let outline, let parentID, let parent = outline.nodes.first(where: { $0.id == parentID }),
              let entry = outline.nodes.first(where: { $0.id == childID }) else { throw Failure.invalidAction }
        let change: Change
        switch action {
        case .remove:
            change = .init(start: row.start, length: row.length, expectedText: row.expectedText,
                           replacement: "", caret: parent.selectionStart)
        case .moveUp, .moveDown:
            let neighborID = action == .moveUp ? row.previousID : row.nextID
            guard let neighbor = rows.first(where: { $0.id == neighborID }), neighbor.kind == "component" else {
                throw Failure.invalidAction
            }
            let first = row.start < neighbor.start ? row : neighbor
            let second = row.start < neighbor.start ? neighbor : row
            let betweenStart = first.start + first.length
            let between = (source as NSString).substring(
                with: NSRange(location: betweenStart, length: second.start - betweenStart))
            let length = second.start + second.length - first.start
            let movedStart = action == .moveUp ? first.start : first.start + second.length + between.utf16.count
            change = .init(start: first.start, length: length,
                expectedText: (source as NSString).substring(with: NSRange(location: first.start, length: length)),
                replacement: second.expectedText + between + first.expectedText,
                caret: movedStart + entry.selectionStart - row.start)
        }
        let projected = (source as NSString).replacingCharacters(
            in: NSRange(location: change.start, length: change.length), with: change.replacement)
        guard !Self.bytes(projected, source) else { throw Failure.unchanged }
        guard Self.range(change.caret, 0, projected) != nil else { throw Failure.invalidSnapshot }
        return change
    }

    func editRequest(childID: String, action: Action, source: String, file: String,
                     version: Int, engine: String) throws -> EditRequest {
        _ = try preview(childID: childID, action: action, source: source, file: file, version: version, engine: engine)
        guard let id, let parentID, let row = rows.first(where: { $0.id == childID }) else {
            throw Failure.invalidSnapshot
        }
        let neighborID = action == .moveUp ? row.previousID : action == .moveDown ? row.nextID : nil
        return .init(version: context.version, sourceSHA256: context.sourceSHA256,
            manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256,
            structureID: id, parentID: parentID, childID: childID, action: action, neighborID: neighborID)
    }

    func validatedProposal(_ response: Response, childID: String, action: Action, source: String,
                           file: String, version: Int, engine: String) throws -> (source: String, caret: Int) {
        let request = try editRequest(childID: childID, action: action, source: source,
                                      file: file, version: version, engine: engine)
        let change = try preview(childID: childID, action: action, source: source,
                                 file: file, version: version, engine: engine)
        guard let snapshot = response.visualStructure,
              snapshot.id == id, snapshot.parentID == parentID,
              Self.bytes(snapshot.context.compilerVersion, context.compilerVersion),
              snapshot.context.manifestSHA256 == context.manifestSHA256,
              snapshot.context.appleTypesSHA256 == context.appleTypesSHA256,
              let originalSelection = context.selection, let replySelection = snapshot.context.selection,
              originalSelection.provenance.same(as: replySelection.provenance) else { throw Failure.staleSource }
        let replyRows = try snapshot.validatedRows(source: source, file: file, version: version, engine: engine)
        guard replyRows.count == rows.count, zip(replyRows, rows).allSatisfy({ $0.0.same(as: $0.1) }),
              let originalSlot = slot, let replySlot = snapshot.slot, originalSlot.same(as: replySlot),
              let originalOutline = outline, let replyOutline = snapshot.outline,
              Self.sameOutline(originalOutline, replyOutline) else { throw Failure.staleSource }
        guard let proposal = response.visualStructureEdit, proposal.schemaVersion == 1 else {
            throw Failure.invalidProposal
        }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.structureID == request.structureID,
              proposal.parentID == request.parentID, proposal.childID == request.childID,
              proposal.action == action, proposal.neighborID == request.neighborID,
              proposal.start == change.start, proposal.length == change.length,
              let expectedText = proposal.expectedText, Self.bytes(expectedText, change.expectedText),
              let replacement = proposal.replacement, Self.bytes(replacement, change.replacement),
              proposal.caret == change.caret, let proposed = proposal.source, let proposedDigest = proposal.sourceSHA256 else {
            throw Failure.invalidProposal
        }
        let expected = (source as NSString).replacingCharacters(
            in: NSRange(location: change.start, length: change.length), with: change.replacement)
        guard Self.bytes(proposed, expected), proposedDigest == Self.digest(expected),
              Self.range(change.caret, 0, expected) != nil else { throw Failure.invalidProposal }
        return (expected, change.caret)
    }

    private static func sameOutline(_ a: MiniAppsComponentOutline, _ b: MiniAppsComponentOutline) -> Bool {
        guard a.schemaVersion == b.schemaVersion, a.status == b.status, a.engine == b.engine,
              a.version == b.version, a.sourceSHA256 == b.sourceSHA256, Self.bytes(a.file, b.file),
              a.reasonCode == b.reasonCode, a.unsupportedNodeCount == b.unsupportedNodeCount,
              a.nodes.count == b.nodes.count else { return false }
        return zip(a.nodes, b.nodes).allSatisfy { pair in
            let (left, right) = pair
            return left.id == right.id && left.kind == right.kind && left.parentID == right.parentID
                && left.start == right.start && left.length == right.length && left.selectionStart == right.selectionStart
                && Self.bytes(left.name, right.name) && Self.bytes(left.packageName, right.packageName)
                && Self.bytes(left.packageVersion, right.packageVersion)
                && left.editablePropertyCount == right.editablePropertyCount
                && left.unsupportedPropertyCount == right.unsupportedPropertyCount
        }
    }

    private static func bytes(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }
    private static func range(_ start: Int, _ length: Int, _ source: String) -> NSRange? {
        let count = source.utf16.count
        guard start >= 0, length >= 0, start <= count, length <= count - start else { return nil }
        let range = NSRange(location: start, length: length)
        return Range(range, in: source) == nil ? nil : range
    }
    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
