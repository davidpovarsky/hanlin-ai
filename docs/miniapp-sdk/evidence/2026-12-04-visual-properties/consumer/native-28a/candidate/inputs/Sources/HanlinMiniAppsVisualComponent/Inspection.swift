import Foundation
import CryptoKit

struct MiniAppsEditorInspection: Decodable, Sendable {
    struct Completion: Decodable, Identifiable, Sendable {
        let name: String
        let kind: String
        let insertText: String
        let replacementStart: Int?
        let replacementLength: Int?
        var id: String { name }
    }
    let version: Int
    let file: String
    let compilerVersion: String
    let completions: [Completion]
    let display: String
    let documentation: String
    let signature: String
    let argumentIndex: Int?
    let diagnostics: [HanlinMiniAppAuthoringDiagnostic]
    let documentationURL: URL


    struct VisualProvenance: Decodable, Hashable, Sendable {
        let packageName: String
        let packageVersion: String
        let declarationFile: String
        let sha256: String

        var isComplete: Bool {
            !packageName.isEmpty && !packageVersion.isEmpty && !declarationFile.isEmpty
                && packageVersion.utf8.elementsEqual(packageVersion.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
                && !declarationFile.hasPrefix("/") && !declarationFile.contains("\0")
                && !declarationFile.split(separator: "/").contains("..")
                && MiniAppsEditorInspection.isSHA256(sha256)
        }
    }

    struct VisualProperty: Decodable, Hashable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let documentation: String
        let literalKind: String
        let value: RuntimeJSONValue
        let choices: [RuntimeJSONValue]?
        let start: Int
        let length: Int
        let expectedText: String
        let provenance: VisualProvenance

        func accepts(_ candidate: RuntimeJSONValue) -> Bool {
            guard matchesKind(candidate) else { return false }
            if let choices {
                return !choices.isEmpty && choices.allSatisfy(matchesKind) && choices.contains { Self.valuesEqual($0, candidate) }
            }
            return true
        }


        func isSameValue(_ candidate: RuntimeJSONValue) -> Bool {
            Self.valuesEqual(value, candidate)
        }

        private static func valuesEqual(_ lhs: RuntimeJSONValue, _ rhs: RuntimeJSONValue) -> Bool {
            switch (lhs, rhs) {
            case (.string(let left), .string(let right)):
                left.utf8.elementsEqual(right.utf8)
            case (.number(let left), .number(let right)):
                left.isFinite && right.isFinite && left == right
            case (.boolean(let left), .boolean(let right)):
                left == right
            default: false
            }
        }

        private func matchesKind(_ candidate: RuntimeJSONValue) -> Bool {
            switch (literalKind, candidate) {
            case ("string", .string(_)), ("boolean", .boolean(_)): true
            case ("number", .number(let number)): number.isFinite
            default: false
            }
        }
    }

    struct Visual: Decodable, Sendable {
        struct Selection: Decodable, Sendable {
            let kind: String
            let name: String
            let start: Int
            let length: Int
            let provenance: VisualProvenance
        }
        struct UnsupportedProperty: Decodable, Sendable {
            let name: String
            let reasonCode: String
            let reason: String
        }
        let schemaVersion: Int
        let engine: String
        let sourceSHA256: String
        let status: String
        let reasonCode: String?
        let reason: String?
        let selection: Selection?
        let properties: [VisualProperty]
        let unsupportedProperties: [UnsupportedProperty]
    }

    struct VisualEdit: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }

    enum VisualEditFailure: Error, Equatable {
        case unsupported, staleSource, invalidValue, invalidProposal
        case rejected(String?)
    }

    var manifestSHA256: String? = nil
    var appleTypesSHA256: String? = nil
    var visual: Visual? = nil
    var visualEdit: VisualEdit? = nil

    static func sourceDigest(_ source: String) -> String {
        SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }

    private static func range(start: Int, length: Int, in source: String) -> NSRange? {
        let count = source.utf16.count
        guard start >= 0, length >= 0, start <= count, length <= count - start else { return nil }
        let result = NSRange(location: start, length: length)
        // A producer range may never bisect an actual UTF-16 surrogate pair.
        guard Range(result, in: source) != nil else { return nil }
        return result
    }

    func editableVisual(in source: String, engine: String) -> Visual? {
        guard let visual, visual.schemaVersion == 1, visual.engine == engine,
              visual.status == "supported", visual.sourceSHA256 == Self.sourceDigest(source),
              let manifestSHA256, Self.isSHA256(manifestSHA256),
              let appleTypesSHA256, Self.isSHA256(appleTypesSHA256),
              let selection = visual.selection, selection.provenance.isComplete,
              (engine == "expo" && selection.kind == "expo-jsx")
                || (engine == "nativescript" && selection.kind == "nativescript-property"),
              let selectionRange = Self.range(start: selection.start, length: selection.length, in: source),
              Set(visual.properties.map(\.id)).count == visual.properties.count else { return nil }
        let original = source as NSString
        for property in visual.properties {
            guard !property.id.isEmpty, !property.name.isEmpty, !property.type.isEmpty,
                  property.provenance.isComplete, property.accepts(property.value),
                  let range = Self.range(start: property.start, length: property.length, in: source),
                  range.location >= selectionRange.location,
                  NSMaxRange(range) <= NSMaxRange(selectionRange),
                  original.substring(with: range).utf8.elementsEqual(property.expectedText.utf8) else { return nil }
        }
        return visual
    }

    func visualEditRequest(property: VisualProperty, value: RuntimeJSONValue,
                           source: String, engine: String) throws -> RuntimeJSONValue {
        guard let visual = editableVisual(in: source, engine: engine),
              visual.properties.contains(property),
              let manifestSHA256, let appleTypesSHA256 else { throw VisualEditFailure.unsupported }
        guard property.accepts(value) else { throw VisualEditFailure.invalidValue }
        return .object([
            "schemaVersion": .number(1), "version": .number(Double(version)),
            "sourceSHA256": .string(visual.sourceSHA256),
            "manifestSHA256": .string(manifestSHA256), "appleTypesSHA256": .string(appleTypesSHA256),
            "propertyID": .string(property.id), "literalKind": .string(property.literalKind), "value": value
        ])
    }

    func validatedVisualProposal(_ response: Self, property: VisualProperty,
                                 source: String, engine: String) throws -> (source: String, caret: Int) {
        guard let visual = editableVisual(in: source, engine: engine),
              visual.properties.contains(property),
              response.version == version, response.file.utf8.elementsEqual(file.utf8),
              response.compilerVersion == compilerVersion,
              response.manifestSHA256 == manifestSHA256, response.appleTypesSHA256 == appleTypesSHA256,
              let replyVisual = response.editableVisual(in: source, engine: engine),
              replyVisual.properties.contains(property) else { throw VisualEditFailure.staleSource }
        guard let proposal = response.visualEdit, proposal.schemaVersion == 1 else {
            throw VisualEditFailure.invalidProposal
        }
        if proposal.status == "rejected" { throw VisualEditFailure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.start == property.start,
              proposal.length == property.length, let expectedText = proposal.expectedText,
              expectedText.utf8.elementsEqual(property.expectedText.utf8),
              let replacement = proposal.replacement, let proposedSource = proposal.source,
              let proposedDigest = proposal.sourceSHA256,
              let range = Self.range(start: property.start, length: property.length, in: source) else {
            throw VisualEditFailure.invalidProposal
        }
        let expectedSource = (source as NSString).replacingCharacters(in: range, with: replacement)
        guard proposedSource.utf8.elementsEqual(expectedSource.utf8),
              proposedDigest == Self.sourceDigest(expectedSource) else { throw VisualEditFailure.invalidProposal }
        return (expectedSource, range.location + replacement.utf16.count)
    }

    static func completionPrefixRange(in source: NSString, at position: Int) -> NSRange {
        let prefix = source.substring(to: min(max(0, position), source.length)) as NSString
        let expression = try? NSRegularExpression(pattern: #"[$\p{L}\p{N}\p{M}_]+$"#)
        return expression?.firstMatch(in: prefix as String, range: NSRange(location: 0, length: prefix.length))?.range
            ?? NSRange(location: min(max(0, position), source.length), length: 0)
    }

    func matchingCompletions(in text: String, atUTF16Position position: Int) -> [Completion] {
        let source = text as NSString
        let range = Self.completionPrefixRange(in: source, at: min(position, source.length))
        let prefix = source.substring(with: range)
        return prefix.isEmpty ? completions : completions.filter { $0.name.hasPrefix(prefix) }
    }
}
