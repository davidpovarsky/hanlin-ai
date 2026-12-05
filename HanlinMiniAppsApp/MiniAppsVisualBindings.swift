import Foundation
import CryptoKit

/// Source-bound metadata from the original TypeScript visual inspector.
/// This validates a proposal; the original Studio project owns editing and saving.
struct MiniAppsVisualBindings: Codable, Sendable {
    struct Provenance: Codable, Sendable {
        let packageName: String
        let packageVersion: String
        let declarationFile: String
        let sha256: String

        var isComplete: Bool {
            !packageName.isEmpty && !packageVersion.isEmpty && !declarationFile.isEmpty
                && packageVersion.utf8.elementsEqual(packageVersion.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
                && !declarationFile.hasPrefix("/") && !declarationFile.contains("\0")
                && !declarationFile.split(separator: "/").contains("..")
                && MiniAppsVisualBindings.isDigest(sha256)
        }

        func same(as other: Self) -> Bool {
            packageName.utf8.elementsEqual(other.packageName.utf8)
                && packageVersion.utf8.elementsEqual(other.packageVersion.utf8)
                && declarationFile.utf8.elementsEqual(other.declarationFile.utf8) && sha256 == other.sha256
        }
    }

    struct Selection: Codable, Sendable {
        let kind: String
        let name: String
        let start: Int
        let length: Int
        let provenance: Provenance
    }

    struct Candidate: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let kind: String
        /// Printed by the original TypeScript factory, never assembled by the UI.
        let replacement: String

        func same(as other: Self) -> Bool {
            id == other.id && kind == other.kind && name.utf8.elementsEqual(other.name.utf8)
                && type.utf8.elementsEqual(other.type.utf8)
                && replacement.utf8.elementsEqual(other.replacement.utf8)
        }
    }

    struct Property: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let documentation: String
        let start: Int
        let length: Int
        let expectedText: String
        let provenance: Provenance
        let currentName: String?
        let candidates: [Candidate]

        func same(as other: Self) -> Bool {
            id == other.id && start == other.start && length == other.length
                && name.utf8.elementsEqual(other.name.utf8)
                && type.utf8.elementsEqual(other.type.utf8)
                && documentation.utf8.elementsEqual(other.documentation.utf8)
                && expectedText.utf8.elementsEqual(other.expectedText.utf8)
                && provenance.same(as: other.provenance)
                && currentName.map { Data($0.utf8) } == other.currentName.map { Data($0.utf8) }
                && candidates.count == other.candidates.count
                && zip(candidates, other.candidates).allSatisfy { pair in pair.0.same(as: pair.1) }
        }
    }

    struct UnsupportedProperty: Codable, Identifiable, Sendable {
        let name: String
        let reasonCode: String
        let reason: String
        var id: String { name + ":" + reasonCode }
    }

    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let propertyID: String
        let candidateID: String
    }

    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let propertyID: String?
        let candidateID: String?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }

    struct Response: Decodable, Sendable {
        let visualBindings: MiniAppsVisualBindings?
        let visualBindingEdit: Proposal?
    }

    enum Failure: Error, Equatable {
        case unavailable, staleSource, invalidSnapshot, unknownBinding, invalidProposal
        case rejected(String?)
    }

    let schemaVersion: Int
    let file: String
    let version: Int
    let engine: String
    let sourceSHA256: String
    let compilerVersion: String
    let manifestSHA256: String
    let appleTypesSHA256: String
    let status: String
    let reasonCode: String?
    let reason: String?
    let selection: Selection?
    let properties: [Property]
    let unsupportedProperties: [UnsupportedProperty]

    func validatedProperties(source: String, file currentFile: String, version currentVersion: Int,
                             engine currentEngine: String) throws -> [Property] {
        try validate(source: source, file: currentFile, version: currentVersion, engine: currentEngine)
        return properties
    }

    func editRequest(propertyID: String, candidateID: String, source: String,
                     file currentFile: String, version currentVersion: Int,
                     engine currentEngine: String) throws -> EditRequest {
        try validate(source: source, file: currentFile, version: currentVersion, engine: currentEngine)
        guard properties.contains(where: { $0.id == propertyID && $0.candidates.contains(where: { $0.id == candidateID }) }) else {
            throw Failure.unknownBinding
        }
        return EditRequest(version: version, sourceSHA256: sourceSHA256, manifestSHA256: manifestSHA256,
                           appleTypesSHA256: appleTypesSHA256, propertyID: propertyID, candidateID: candidateID)
    }

    func validatedProposal(_ response: Response, propertyID: String, candidateID: String,
                           source: String, file currentFile: String, version currentVersion: Int,
                           engine currentEngine: String) throws -> (source: String, caret: Int) {
        _ = try editRequest(propertyID: propertyID, candidateID: candidateID, source: source,
                            file: currentFile, version: currentVersion, engine: currentEngine)
        guard let property = properties.first(where: { $0.id == propertyID }),
              let candidate = property.candidates.first(where: { $0.id == candidateID }),
              let snapshot = response.visualBindings,
              snapshot.compilerVersion.utf8.elementsEqual(compilerVersion.utf8),
              snapshot.manifestSHA256 == manifestSHA256, snapshot.appleTypesSHA256 == appleTypesSHA256 else {
            throw Failure.staleSource
        }
        try snapshot.validate(source: source, file: currentFile, version: currentVersion, engine: currentEngine)
        guard let replyProperty = snapshot.properties.first(where: { $0.id == propertyID }),
              property.same(as: replyProperty) else { throw Failure.staleSource }
        guard let proposal = response.visualBindingEdit, proposal.schemaVersion == 1 else { throw Failure.invalidProposal }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.propertyID == propertyID, proposal.candidateID == candidateID,
              proposal.start == property.start, proposal.length == property.length,
              let expected = proposal.expectedText, expected.utf8.elementsEqual(property.expectedText.utf8),
              let replacement = proposal.replacement, replacement.utf8.elementsEqual(candidate.replacement.utf8),
              let proposed = proposal.source, let proposedDigest = proposal.sourceSHA256,
              let range = Self.range(start: property.start, length: property.length, source: source) else {
            throw Failure.invalidProposal
        }
        let expectedSource = (source as NSString).replacingCharacters(in: range, with: replacement)
        guard proposed.utf8.elementsEqual(expectedSource.utf8),
              proposedDigest == Self.digest(expectedSource) else { throw Failure.invalidProposal }
        return (expectedSource, range.location + replacement.utf16.count)
    }

    private func validate(source: String, file currentFile: String, version currentVersion: Int,
                          engine currentEngine: String) throws {
        guard schemaVersion == 1, status == "supported", ["expo", "nativescript"].contains(engine) else {
            throw Failure.unavailable
        }
        guard version == currentVersion, version >= 0, file.utf8.elementsEqual(currentFile.utf8),
              engine == currentEngine, sourceSHA256 == Self.digest(source) else { throw Failure.staleSource }
        guard !compilerVersion.isEmpty, Self.isDigest(manifestSHA256), Self.isDigest(appleTypesSHA256),
              let selection, !selection.name.isEmpty, selection.provenance.isComplete, selection.length > 0,
              (engine == "expo" && selection.kind == "expo-jsx")
                || (engine == "nativescript" && selection.kind == "nativescript-property"),
              let selected = Self.range(start: selection.start, length: selection.length, source: source),
              Set(properties.map(\.id)).count == properties.count else { throw Failure.invalidSnapshot }
        var previousEnd = selection.start
        var candidateIDs = Set<String>()
        for property in properties {
            guard Self.isDigest(property.id), !property.name.isEmpty, !property.type.isEmpty,
                  property.provenance.isComplete, property.start >= previousEnd,
                  let range = Self.range(start: property.start, length: property.length, source: source),
                  range.location >= selected.location, NSMaxRange(range) <= NSMaxRange(selected),
                  (source as NSString).substring(with: range).utf8.elementsEqual(property.expectedText.utf8) else {
                throw Failure.invalidSnapshot
            }
            for candidate in property.candidates {
                guard Self.isDigest(candidate.id), candidateIDs.insert(candidate.id).inserted,
                      !candidate.name.isEmpty, !candidate.type.isEmpty, !candidate.replacement.isEmpty,
                      ["value", "handler"].contains(candidate.kind) else { throw Failure.invalidSnapshot }
            }
            previousEnd = NSMaxRange(range)
        }
    }

    private static func range(start: Int, length: Int, source: String) -> NSRange? {
        let count = source.utf16.count
        guard start >= 0, length >= 0, start <= count, length <= count - start else { return nil }
        let result = NSRange(location: start, length: length)
        return Range(result, in: source) == nil ? nil : result
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
