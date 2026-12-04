import Foundation
import CryptoKit

/// A consumer of the original NativeScript assignment and shared typed-value
/// protocol. Schemas, ordered values and local field drafts remain the original
/// MiniAppsVisualStructuredValues types.
struct MiniAppsVisualNativeValues: Codable, Sendable {
    typealias Schema = MiniAppsVisualStructuredValues.Schema
    typealias Value = MiniAppsVisualStructuredValues.Value
    typealias Limits = MiniAppsVisualStructuredValues.Limits

    struct Alternative: Codable, Identifiable, Sendable {
        let id: String
        let type: String
        let documentation: String
        let provenance: MiniAppsVisualBindings.Provenance
        let schema: Schema
    }

    struct Opening: Codable, Sendable {
        let kind: String
        let branchID: String?
        let schema: Schema?
        let value: Value
    }

    struct Property: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let documentation: String
        let start: Int
        let length: Int
        let expectedText: String
        let provenance: MiniAppsVisualBindings.Provenance
        let branches: [Alternative]
        let opening: Opening
    }

    struct UnsupportedType: Codable, Sendable {
        let type: String
        let reason: String
    }

    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let propertyID: String
        let branchID: String
        let value: Value
    }

    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let propertyID: String?
        let branchID: String?
        let value: Value?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }

    struct Response: Decodable, Sendable {
        let visualNativeValues: MiniAppsVisualNativeValues?
        let visualNativeValuesEdit: Proposal?
    }

    enum Failure: Error, Equatable {
        case unavailable(String?), staleSource, invalidSnapshot, unknownAlternative
        case unchanged, invalidProposal, rejected(String?)
    }

    let schemaVersion: Int
    let status: String
    let context: MiniAppsVisualBindings
    let limits: Limits
    let property: Property?
    let unsupportedTypes: [UnsupportedType]
    let reasonCode: String?
    let reason: String?

    func validatedProperty(source: String, file: String, version: Int, engine: String) throws -> Property? {
        guard schemaVersion == 1, status == "supported", engine == "nativescript" else {
            throw Failure.unavailable(reasonCode)
        }
        _ = try context.validatedProperties(source: source, file: file, version: version, engine: engine)
        guard context.properties.isEmpty, context.engine == "nativescript", limits == .supported,
              let selection = context.selection, selection.kind == "nativescript-property",
              unsupportedTypes.count <= limits.schemaNodes,
              unsupportedTypes.allSatisfy({ !$0.type.isEmpty && !$0.reason.isEmpty }) else { throw Failure.invalidSnapshot }
        guard let property else {
            guard let reasonCode, !reasonCode.isEmpty, let reason, !reason.isEmpty else { throw Failure.invalidSnapshot }
            return nil
        }
        guard reasonCode == nil, reason == nil, Self.isDigest(property.id), !property.name.isEmpty,
              !property.type.isEmpty, property.provenance.isComplete, property.length > 0,
              let range = Self.range(start: property.start, length: property.length, source: source),
              range.location > selection.start, NSMaxRange(range) == selection.start + selection.length,
              (source as NSString).substring(with: range).utf8.elementsEqual(property.expectedText.utf8),
              !property.branches.isEmpty, property.branches.count <= limits.schemaNodes,
              Set(property.branches.map(\.id)).count == property.branches.count else { throw Failure.invalidSnapshot }
        // The shared schema validator keeps its own exact rules. This count
        // additionally bounds the entire set, not a fresh budget per branch.
        var remaining = limits.schemaNodes - unsupportedTypes.count - property.branches.count
        for branch in property.branches {
            guard Self.isDigest(branch.id), !branch.type.isEmpty,
                  branch.type.utf8.elementsEqual(branch.schema.type.utf8),
                  branch.provenance.isComplete, ["record", "array"].contains(branch.schema.kind) else {
                throw Failure.invalidSnapshot
            }
            try branch.schema.validate()
            try Self.consume(branch.schema, remaining: &remaining)
        }
        switch property.opening.kind {
        case "branch":
            guard property.opening.schema == nil, let id = property.opening.branchID,
                  let branch = property.branches.first(where: { $0.id == id }) else { throw Failure.invalidSnapshot }
            _ = try property.opening.value.validatedRuntimeValue(schema: branch.schema)
            let matches = property.branches.filter { branch in
                (try? property.opening.value.validatedRuntimeValue(schema: branch.schema)) != nil
            }
            guard matches.count == 1 else { throw Failure.invalidSnapshot }
        case "scalar":
            guard property.opening.branchID == nil, let schema = property.opening.schema,
                  schema.kind == "scalar" else { throw Failure.invalidSnapshot }
            try schema.validate()
            try Self.consume(schema, remaining: &remaining)
            _ = try property.opening.value.validatedRuntimeValue(schema: schema)
        default: throw Failure.invalidSnapshot
        }
        return property
    }

    func editRequest(propertyID: String, branchID: String, value: Value, source: String,
                     file: String, version: Int, engine: String) throws -> EditRequest {
        guard let property = try validatedProperty(source: source, file: file, version: version, engine: engine),
              property.id == propertyID, let branch = property.branches.first(where: { $0.id == branchID }) else {
            throw Failure.unknownAlternative
        }
        _ = try value.validatedRuntimeValue(schema: branch.schema)
        guard property.opening.branchID != branchID || !property.opening.value.same(as: value) else {
            throw Failure.unchanged
        }
        return .init(version: context.version, sourceSHA256: context.sourceSHA256,
                     manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256,
                     propertyID: propertyID, branchID: branchID, value: value)
    }

    func validatedProposal(_ response: Response, propertyID: String, branchID: String, value: Value,
                           source: String, file: String, version: Int, engine: String) throws -> (source: String, caret: Int) {
        _ = try editRequest(propertyID: propertyID, branchID: branchID, value: value,
            source: source, file: file, version: version, engine: engine)
        guard let original = property, let snapshot = response.visualNativeValues,
              snapshot.context.compilerVersion.utf8.elementsEqual(context.compilerVersion.utf8),
              snapshot.context.manifestSHA256 == context.manifestSHA256,
              snapshot.context.appleTypesSHA256 == context.appleTypesSHA256,
              try Self.sameEncoding(snapshot.context.selection, context.selection) else { throw Failure.staleSource }
        guard let current = try snapshot.validatedProperty(source: source, file: file, version: version, engine: engine),
              try Self.sameEncoding(original, current) else { throw Failure.staleSource }
        guard let proposal = response.visualNativeValuesEdit, proposal.schemaVersion == 1 else { throw Failure.invalidProposal }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.propertyID == propertyID, proposal.branchID == branchID,
              let echoed = proposal.value, echoed.same(as: value),
              proposal.start == original.start, proposal.length == original.length,
              let expected = proposal.expectedText, expected.utf8.elementsEqual(original.expectedText.utf8),
              let replacement = proposal.replacement, !replacement.isEmpty,
              let range = Self.range(start: original.start, length: original.length, source: source),
              let proposed = proposal.source, let proposedDigest = proposal.sourceSHA256 else { throw Failure.invalidProposal }
        let accepted = (source as NSString).replacingCharacters(in: range, with: replacement)
        guard proposed.utf8.elementsEqual(accepted.utf8), proposedDigest == Self.digest(accepted) else { throw Failure.invalidProposal }
        return (accepted, range.location + replacement.utf16.count)
    }

    private static func consume(_ schema: Schema, remaining: inout Int) throws {
        remaining -= 1
        guard remaining >= 0 else { throw Failure.invalidSnapshot }
        for field in schema.fields ?? [] { try consume(field.schema, remaining: &remaining) }
        for item in schema.items ?? [] { try consume(item, remaining: &remaining) }
    }

    private static func sameEncoding<T: Encodable>(_ first: T, _ second: T) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(first) == encoder.encode(second)
    }

    private static func range(start: Int, length: Int, source: String) -> NSRange? {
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

/// Selection state only. Every field/row remains the original shared draft.
/// Selecting another declared alternative deliberately discards numeric values;
/// there is no inferred conversion between units or retention of incompatible data.
struct MiniAppsNativeValueDraft: Sendable {
    let property: MiniAppsVisualNativeValues.Property
    private(set) var branchID: String?
    var fields: MiniAppsStructuredValueDraft?

    init(property: MiniAppsVisualNativeValues.Property) {
        self.property = property
        branchID = nil
        fields = nil
        if let id = property.opening.branchID, let branch = property.branches.first(where: { $0.id == id }) {
            branchID = id
            fields = .init(schema: branch.schema, value: property.opening.value)
        }
    }

    mutating func choose(branchID id: String) throws {
        guard let branch = property.branches.first(where: { $0.id == id }) else {
            throw MiniAppsVisualNativeValues.Failure.unknownAlternative
        }
        guard id != branchID else { return }
        branchID = id
        var fresh = MiniAppsStructuredValueDraft(schema: branch.schema)
        fresh.isSet = true
        fields = fresh
    }

    func wireValue() throws -> MiniAppsVisualStructuredValues.Value {
        guard let branchID, let branch = property.branches.first(where: { $0.id == branchID }), let fields else {
            throw MiniAppsVisualNativeValues.Failure.unknownAlternative
        }
        let value = try fields.wireValue()
        _ = try value.validatedRuntimeValue(schema: branch.schema)
        return value
    }
}
