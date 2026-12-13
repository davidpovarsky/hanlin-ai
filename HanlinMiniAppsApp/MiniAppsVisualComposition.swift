import Foundation
import CryptoKit

/// Validates original compiler metadata and exact edits. The existing Studio
/// project remains the sole authority for source mutation and persistence.
struct MiniAppsVisualComposition: Codable, Sendable {
    typealias Literal = MiniAppsVisualPropertyInsertion.Literal
    typealias Input = MiniAppsVisualPropertyInsertion.Input

    struct Catalog: Codable, Sendable {
        let moduleName: String
        let provenance: MiniAppsVisualBindings.Provenance
    }
    struct Component: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let documentation: String
        let provenance: MiniAppsVisualBindings.Provenance
    }
    struct Anchor: Codable, Sendable {
        let start: Int
        let length: Int
        let expectedText: String
        let kind: String
        let closingText: String
    }
    struct Change: Codable, Sendable {
        let start: Int
        let length: Int
        let expectedText: String
        let replacement: String
    }
    struct ChildChange: Codable, Sendable {
        let start: Int
        let length: Int
        let expectedText: String
        let kind: String
        let closingText: String
        let replacement: String
        var change: Change { .init(start: start, length: length, expectedText: expectedText, replacement: replacement) }
    }
    struct Content: Codable, Sendable {
        let required: Bool
        let acceptsText: Bool
        let type: String
        let provenance: MiniAppsVisualBindings.Provenance?
    }
    struct Detail: Codable, Sendable {
        let id: String
        let componentID: String
        let status: String
        let reasonCode: String?
        let reason: String?
        let localName: String?
        let importOperation: String?
        let imports: [Change]?
        let anchor: Anchor?
        let content: Content?
        let fields: MiniAppsVisualPropertyInsertion?
    }
    struct FieldValue: Codable, Sendable {
        let propertyID: String
        let mode: String
        let candidateID: String?
        let literalKind: String?
        let value: Literal?
    }
    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let componentID: String
        let detailID: String
        let inputs: [FieldValue]
        let content: String?
    }
    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let componentID: String?
        let detailID: String?
        let inputs: [FieldValue]?
        let content: String?
        let importOperation: String?
        let imports: [Change]?
        let childChange: ChildChange?
        let caret: Int?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }
    struct Response: Decodable, Sendable {
        let visualComposition: MiniAppsVisualComposition?
        let visualCompositionEdit: Proposal?
    }
    enum Failure: Error, Equatable {
        case unavailable(String?), invalidSnapshot, invalidValue, staleSource, invalidProposal
        case rejected(String?)
    }

    let schemaVersion: Int
    let status: String
    let reasonCode: String?
    let reason: String?
    let context: MiniAppsVisualBindings
    let catalog: Catalog?
    let components: [Component]
    let anchor: Anchor?
    let detail: Detail?

    func validatedComponents(source: String, file: String, version: Int, engine: String) throws -> [Component] {
        guard schemaVersion == 1, status == "supported", engine == "expo" else { throw Failure.unavailable(reason) }
        guard try context.validatedProperties(source: source, file: file, version: version, engine: engine).isEmpty,
              let selection = context.selection, let anchor, let catalog,
              catalog.moduleName == "@hanlin/expo-ui", catalog.provenance.isComplete,
              let selectionRange = Self.range(selection.start, selection.length, source),
              let range = Self.range(anchor.start, anchor.length, source),
              range.location >= selectionRange.location, NSMaxRange(range) <= NSMaxRange(selectionRange),
              Self.bytes((source as NSString).substring(with: range), anchor.expectedText),
              Set(components.map(\.id)).count == components.count,
              Set(components.map { Data($0.name.utf8) }).count == components.count else { throw Failure.invalidSnapshot }
        switch anchor.kind {
        case "self-closing":
            guard anchor.length == 2, anchor.expectedText == "/>", NSMaxRange(range) == NSMaxRange(selectionRange),
                  anchor.closingText.utf8.starts(with: "</".utf8), anchor.closingText.utf8.suffix(1).elementsEqual(">".utf8),
                  !anchor.closingText.contains("\n"), !anchor.closingText.contains("\r") else { throw Failure.invalidSnapshot }
        case "children":
            guard anchor.length == 0, anchor.expectedText.isEmpty, anchor.closingText.isEmpty,
                  anchor.start < NSMaxRange(selectionRange),
                  (source as NSString).substring(from: anchor.start).utf8.starts(with: "</".utf8) else {
                throw Failure.invalidSnapshot
            }
        default: throw Failure.invalidSnapshot
        }
        for component in components {
            guard Self.isDigest(component.id), Self.isName(component.name), !component.name.contains("."),
                  !component.type.isEmpty, component.provenance.isComplete else { throw Failure.invalidSnapshot }
        }
        return components
    }

    func validatedDetail(componentID: String, source: String, file: String, version: Int,
                         engine: String) throws -> Detail {
        let available = try validatedComponents(source: source, file: file, version: version, engine: engine)
        guard available.contains(where: { $0.id == componentID }), let detail,
              detail.componentID == componentID, Self.isDigest(detail.id) else { throw Failure.invalidSnapshot }
        guard detail.status == "supported" else { throw Failure.unavailable(detail.reason) }
        guard let localName = detail.localName, Self.isName(localName), let operation = detail.importOperation,
              let imports = detail.imports, let detailAnchor = detail.anchor, let anchor,
              try Self.same(detailAnchor, anchor), let fields = detail.fields,
              fields.bindings.compilerVersion.utf8.elementsEqual(context.compilerVersion.utf8),
              fields.bindings.manifestSHA256 == context.manifestSHA256,
              fields.bindings.appleTypesSHA256 == context.appleTypesSHA256,
              try Self.same(fields.bindings.selection, context.selection),
              let selected = context.selection else { throw Failure.invalidSnapshot }
        guard (imports.isEmpty && operation == "existing-binding")
                || (!imports.isEmpty && operation == "TypeScript.codefix.createImportAdder.addImportFromExportedSymbol") else {
            throw Failure.invalidSnapshot
        }
        let items = try fields.validatedItems(source: source, file: file, version: version, engine: engine)
        guard items.allSatisfy({ $0.capability.required }) else { throw Failure.invalidSnapshot }
        var previousEnd: Int?
        for change in imports {
            guard let range = Self.range(change.start, change.length, source),
                  change.length > 0 || !change.replacement.isEmpty,
                  Self.bytes((source as NSString).substring(with: range), change.expectedText),
                  NSMaxRange(range) <= selected.start || range.location >= selected.start + selected.length,
                  previousEnd.map({ range.location > $0 }) ?? true else { throw Failure.invalidSnapshot }
            previousEnd = NSMaxRange(range)
        }
        if let content = detail.content {
            guard !content.type.isEmpty, !content.required || content.acceptsText,
                  !content.acceptsText || content.provenance?.isComplete == true else { throw Failure.invalidSnapshot }
        }
        return detail
    }

    func editRequest(componentID: String, values: [String: Input], content: String?,
                     source: String, file: String, version: Int, engine: String) throws -> EditRequest {
        let detail = try validatedDetail(componentID: componentID, source: source, file: file,
                                         version: version, engine: engine)
        guard let fields = detail.fields else { throw Failure.invalidSnapshot }
        let items = try fields.validatedItems(source: source, file: file, version: version, engine: engine)
        guard Set(values.keys) == Set(items.map(\.id)),
              content == nil || detail.content?.acceptsText == true,
              detail.content?.required != true || content != nil else { throw Failure.invalidValue }
        let inputs: [FieldValue] = try items.map { item in
            guard let input = values[item.id] else { throw Failure.invalidValue }
            switch input {
            case .literal(let value):
                guard item.capability.permits(value) else { throw Failure.invalidValue }
                return .init(propertyID: item.id, mode: "literal", candidateID: nil, literalKind: value.kind, value: value)
            case .binding(let candidateID):
                guard item.property.candidates.contains(where: { $0.id == candidateID }) else { throw Failure.invalidValue }
                return .init(propertyID: item.id, mode: "binding", candidateID: candidateID, literalKind: nil, value: nil)
            }
        }
        return .init(version: context.version, sourceSHA256: context.sourceSHA256,
            manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256,
            componentID: componentID, detailID: detail.id, inputs: inputs, content: content)
    }

    func validatedProposal(_ response: Response, componentID: String, values: [String: Input], content: String?,
                           source: String, file: String, version: Int, engine: String) throws -> (source: String, caret: Int) {
        let request = try editRequest(componentID: componentID, values: values, content: content,
                                      source: source, file: file, version: version, engine: engine)
        let original = try validatedDetail(componentID: componentID, source: source, file: file,
                                           version: version, engine: engine)
        guard let snapshot = response.visualComposition,
              snapshot.context.compilerVersion.utf8.elementsEqual(context.compilerVersion.utf8),
              snapshot.context.manifestSHA256 == context.manifestSHA256,
              snapshot.context.appleTypesSHA256 == context.appleTypesSHA256,
              try Self.same(snapshot.context.selection, context.selection),
              try Self.same(snapshot.catalog, catalog),
              try Self.same(snapshot.components.first(where: { $0.id == componentID }),
                            components.first(where: { $0.id == componentID })) else { throw Failure.staleSource }
        let refreshed = try snapshot.validatedDetail(componentID: componentID, source: source, file: file,
                                                     version: version, engine: engine)
        guard try Self.same(original, refreshed) else { throw Failure.staleSource }
        guard let proposal = response.visualCompositionEdit, proposal.schemaVersion == 1 else { throw Failure.invalidProposal }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.componentID == componentID, proposal.detailID == request.detailID,
              let inputs = proposal.inputs, try Self.same(inputs, request.inputs),
              proposal.content.map({ Data($0.utf8) }) == content.map({ Data($0.utf8) }),
              proposal.importOperation == original.importOperation, let imports = proposal.imports,
              try Self.same(imports, original.imports), let child = proposal.childChange, let anchor = original.anchor,
              child.start == anchor.start, child.length == anchor.length, child.kind == anchor.kind,
              Self.bytes(child.expectedText, anchor.expectedText), Self.bytes(child.closingText, anchor.closingText),
              let localName = original.localName, let caret = proposal.caret,
              let proposed = proposal.source, let proposedDigest = proposal.sourceSHA256,
              let boundedStart = proposal.start, let boundedLength = proposal.length,
              let expectedText = proposal.expectedText, let replacement = proposal.replacement else {
            throw Failure.invalidProposal
        }
        let prefix = (anchor.kind == "self-closing" ? ">\n<" : "\n<") + localName
        let bytes = Array(child.replacement.utf8), prefixBytes = Array(prefix.utf8)
        guard bytes.starts(with: prefixBytes), bytes.count > prefixBytes.count,
              [UInt8(ascii: " "), UInt8(ascii: "/"), UInt8(ascii: ">")].contains(bytes[prefixBytes.count]),
              child.replacement.utf8.suffix(anchor.closingText.utf8.count).elementsEqual(anchor.closingText.utf8) else {
            throw Failure.invalidProposal
        }
        let changes = (imports + [child.change]).sorted { $0.start < $1.start }
        var previousEnd: Int?
        for change in changes {
            guard let range = Self.range(change.start, change.length, source),
                  Self.bytes((source as NSString).substring(with: range), change.expectedText),
                  previousEnd.map({ range.location > $0 }) ?? true else { throw Failure.invalidProposal }
            previousEnd = NSMaxRange(range)
        }
        var expected = source
        for change in changes.reversed() {
            expected = (expected as NSString).replacingCharacters(
                in: NSRange(location: change.start, length: change.length), with: change.replacement)
        }
        let start = changes.map(\.start).min() ?? 0
        let end = changes.map { $0.start + $0.length }.max() ?? 0
        let delta = changes.reduce(0) { $0 + $1.replacement.utf16.count - $1.length }
        let expectedCaret = anchor.start
            + imports.filter { $0.start < anchor.start }.reduce(0) { $0 + $1.replacement.utf16.count - $1.length }
            + (anchor.kind == "self-closing" ? 2 : 1) + 1
        guard boundedStart == start, boundedLength == end - start,
              let bounded = Self.range(start, end - start, source),
              let changed = Self.range(start, end + delta - start, expected),
              Self.bytes(expectedText, (source as NSString).substring(with: bounded)),
              Self.bytes(replacement, (expected as NSString).substring(with: changed)),
              Self.bytes(proposed, expected), proposedDigest == Self.digest(expected),
              caret == expectedCaret, Self.range(caret, 0, expected) != nil else { throw Failure.invalidProposal }
        // The original compiler is responsible for JSX printing and semantics.
        // This client verifies its request echo, all exact edits, their combined
        // span, byte digest and caret before the existing Project transaction.
        return (expected, caret)
    }

    private static func bytes(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }
    private static func same<T: Encodable>(_ a: T, _ b: T) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(a) == encoder.encode(b)
    }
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
    private static func isName(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        let first = CharacterSet.letters.union(CharacterSet(charactersIn: "_$"))
        let rest = first.union(.decimalDigits).union(.nonBaseCharacters)
        return !parts.isEmpty && parts.allSatisfy { part in
            guard let initial = part.unicodeScalars.first, first.contains(initial) else { return false }
            return part.unicodeScalars.allSatisfy(rest.contains)
        }
    }
}
