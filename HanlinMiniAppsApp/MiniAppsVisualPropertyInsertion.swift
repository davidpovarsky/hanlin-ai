import Foundation
import CryptoKit

/// A missing-property consumer of the existing source/provenance/binding DTO.
/// The original Studio project still owns its only editing and save transaction.
struct MiniAppsVisualPropertyInsertion: Codable, Sendable {
    enum Literal: Codable, Sendable, Equatable {
        case string(String), number(Double), boolean(Bool)

        var kind: String {
            switch self {
            case .string: "string"
            case .number: "number"
            case .boolean: "boolean"
            }
        }

        var isValid: Bool {
            if case .number(let value) = self { return value.isFinite }
            return true
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.string(let a), .string(let b)): a.utf8.elementsEqual(b.utf8)
            case (.number(let a), .number(let b)): a == b
            case (.boolean(let a), .boolean(let b)): a == b
            default: false
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Bool.self) { self = .boolean(value) }
            else if let value = try? container.decode(String.self) { self = .string(value) }
            else {
                let value = try container.decode(Double.self)
                guard value.isFinite else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "A finite literal is required.")
                }
                self = .number(value)
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .boolean(let value): try container.encode(value)
            }
        }
    }

    struct Capability: Codable, Sendable {
        let propertyID: String
        let required: Bool
        let literalKinds: [String]
        let broadLiteralKinds: [String]
        let choices: [Literal]

        func permits(_ value: Literal) -> Bool {
            value.isValid && literalKinds.contains(value.kind)
                && (broadLiteralKinds.contains(value.kind) || choices.contains(value))
        }

        func same(as other: Self) -> Bool {
            propertyID == other.propertyID && required == other.required
                && literalKinds == other.literalKinds && broadLiteralKinds == other.broadLiteralKinds
                && choices == other.choices
        }
    }

    struct Item: Identifiable, Sendable {
        let property: MiniAppsVisualBindings.Property
        let capability: Capability
        var id: String { property.id }
    }

    enum Input: Sendable, Equatable {
        case literal(Literal), binding(String)
        var mode: String { if case .literal = self { "literal" } else { "binding" } }
    }

    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let propertyID: String
        let mode: String
        let candidateID: String?
        let literalKind: String?
        let value: Literal?
    }

    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let propertyID: String?
        let mode: String?
        let candidateID: String?
        let literalKind: String?
        let value: Literal?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }

    struct Response: Decodable, Sendable {
        let visualPropertyInsertion: MiniAppsVisualPropertyInsertion?
        let visualPropertyInsertionEdit: Proposal?
    }

    enum Failure: Error, Equatable {
        case unavailable(String?), invalidSnapshot, invalidValue, staleSource, invalidProposal
        case rejected(String?)
    }

    let schemaVersion: Int
    let status: String
    let reasonCode: String?
    let reason: String?
    let bindings: MiniAppsVisualBindings
    let capabilities: [Capability]
    let unsupportedProperties: [MiniAppsVisualBindings.UnsupportedProperty]

    func validatedItems(source: String, file: String, version: Int, engine: String) throws -> [Item] {
        guard schemaVersion == 1, status == "supported", engine == "expo", bindings.engine == "expo" else {
            throw Failure.unavailable(reason)
        }
        // Reuse the existing complete source, SDK, selection, provenance,
        // UTF-16 and candidate validation without a second implementation.
        let properties = try bindings.validatedProperties(source: source, file: file, version: version, engine: engine)
        guard capabilities.count == properties.count,
              Set(capabilities.map(\.propertyID)) == Set(properties.map(\.id)) else {
            throw Failure.invalidSnapshot
        }
        return try properties.map { property in
            guard property.name != "children", property.length == 0, property.expectedText.isEmpty,
                  property.start == properties.first?.start,
                  let capability = capabilities.first(where: { $0.propertyID == property.id }),
                  Set(capability.literalKinds).count == capability.literalKinds.count,
                  Set(capability.broadLiteralKinds).count == capability.broadLiteralKinds.count,
                  capability.literalKinds.allSatisfy({ ["string", "number", "boolean"].contains($0) }),
                  capability.broadLiteralKinds.allSatisfy({ capability.literalKinds.contains($0) }),
                  capability.choices.allSatisfy({ $0.isValid && capability.literalKinds.contains($0.kind) }),
                  capability.literalKinds.allSatisfy({ kind in
                      capability.broadLiteralKinds.contains(kind) || capability.choices.contains(where: { $0.kind == kind })
                  }) else { throw Failure.invalidSnapshot }
            return Item(property: property, capability: capability)
        }
    }

    func editRequest(propertyID: String, input: Input, source: String,
                     file: String, version: Int, engine: String) throws -> EditRequest {
        let items = try validatedItems(source: source, file: file, version: version, engine: engine)
        guard let item = items.first(where: { $0.id == propertyID }) else { throw Failure.invalidValue }
        let candidateID: String?
        let value: Literal?
        switch input {
        case .literal(let literal):
            guard item.capability.permits(literal) else { throw Failure.invalidValue }
            candidateID = nil
            value = literal
        case .binding(let identifier):
            guard item.property.candidates.contains(where: { $0.id == identifier }) else { throw Failure.invalidValue }
            candidateID = identifier
            value = nil
        }
        return EditRequest(version: bindings.version, sourceSHA256: bindings.sourceSHA256,
            manifestSHA256: bindings.manifestSHA256, appleTypesSHA256: bindings.appleTypesSHA256,
            propertyID: propertyID, mode: input.mode, candidateID: candidateID,
            literalKind: value?.kind, value: value)
    }

    func validatedProposal(_ response: Response, propertyID: String, input: Input,
                           source: String, file: String, version: Int, engine: String) throws -> (source: String, caret: Int) {
        _ = try editRequest(propertyID: propertyID, input: input, source: source, file: file, version: version, engine: engine)
        guard let item = try validatedItems(source: source, file: file, version: version, engine: engine)
                .first(where: { $0.id == propertyID }),
              let snapshot = response.visualPropertyInsertion,
              snapshot.bindings.compilerVersion.utf8.elementsEqual(bindings.compilerVersion.utf8),
              snapshot.bindings.manifestSHA256 == bindings.manifestSHA256,
              snapshot.bindings.appleTypesSHA256 == bindings.appleTypesSHA256,
              let selection = bindings.selection, let replySelection = snapshot.bindings.selection,
              selection.start == replySelection.start, selection.length == replySelection.length,
              selection.kind == replySelection.kind, selection.name.utf8.elementsEqual(replySelection.name.utf8),
              selection.provenance.same(as: replySelection.provenance) else { throw Failure.staleSource }
        let replyItems = try snapshot.validatedItems(source: source, file: file, version: version, engine: engine)
        guard let replyItem = replyItems.first(where: { $0.id == propertyID }),
              item.property.same(as: replyItem.property), item.capability.same(as: replyItem.capability) else {
            throw Failure.staleSource
        }
        guard let proposal = response.visualPropertyInsertionEdit, proposal.schemaVersion == 1 else {
            throw Failure.invalidProposal
        }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.propertyID == propertyID, proposal.mode == input.mode,
              proposal.start == item.property.start, proposal.length == 0, proposal.expectedText == "",
              let replacement = proposal.replacement, !replacement.isEmpty,
              let proposed = proposal.source, let proposedDigest = proposal.sourceSHA256 else {
            throw Failure.invalidProposal
        }
        switch input {
        case .binding(let identifier):
            guard proposal.candidateID == identifier, proposal.literalKind == nil, proposal.value == nil,
                  let candidate = item.property.candidates.first(where: { $0.id == identifier }),
                  replacement.utf8.elementsEqual((" " + item.property.name + candidate.replacement).utf8) else {
                throw Failure.invalidProposal
            }
        case .literal(let literal):
            guard proposal.candidateID == nil, proposal.literalKind == literal.kind, proposal.value == literal,
                  replacement.utf8.starts(with: (" " + item.property.name + "={").utf8),
                  replacement.utf8.suffix(1).elementsEqual("}".utf8) else {
                throw Failure.invalidProposal
            }
        }
        // The trusted original compiler prints and validates literal source.
        // The client validates its exact request echo and a single zero-span
        // edit; it deliberately does not implement another TypeScript printer.
        let range = NSRange(location: item.property.start, length: 0)
        guard Range(range, in: source) != nil else { throw Failure.invalidProposal }
        let expected = (source as NSString).replacingCharacters(in: range, with: replacement)
        let digest = SHA256.hash(data: Data(expected.utf8)).map { String(format: "%02x", $0) }.joined()
        guard expected.utf8.elementsEqual(proposed.utf8), proposedDigest == digest else { throw Failure.invalidProposal }
        return (expected, range.location + replacement.utf16.count)
    }
}
