import Foundation
import CryptoKit

/// A typed projection of original compiler metadata. Objects remain ordered
/// members until exact UTF-8 keys and the original schema have been checked.
struct MiniAppsVisualStructuredValues: Codable, Sendable {
    struct Limits: Codable, Equatable, Sendable {
        let schemaDepth: Int
        let schemaNodes: Int
        let recordMembers: Int
        let valueDepth: Int
        let valueNodes: Int
        let arrayRows: Int
        let valueBytes: Int

        static let supported = Self(schemaDepth: 8, schemaNodes: 256, recordMembers: 64,
                                    valueDepth: 8, valueNodes: 1024, arrayRows: 128, valueBytes: 262144)
    }

    struct Schema: Codable, Sendable {
        struct Field: Codable, Sendable {
            let name: String
            let required: Bool
            let schema: Schema
            let documentation: String
        }

        let kind: String
        let type: String
        let kinds: [String]?
        let broadKinds: [String]?
        let choices: [RuntimeJSONValue]?
        let unsupportedBranches: [String]?
        let fields: [Field]?
        /// Exactly one schema for a homogeneous array. An array breaks Swift's
        /// value-type recursion without introducing a second runtime model.
        let items: [Schema]?
        let reason: String?

        init(from decoder: any Decoder) throws {
            let raw = try decoder.container(keyedBy: AnyKey.self)
            kind = try raw.decode(String.self, forKey: AnyKey("kind"))
            type = try raw.decode(String.self, forKey: AnyKey("type"))
            kinds = try raw.decodeIfPresent([String].self, forKey: AnyKey("kinds"))
            broadKinds = try raw.decodeIfPresent([String].self, forKey: AnyKey("broadKinds"))
            choices = try raw.decodeIfPresent([ScalarWire].self, forKey: AnyKey("choices"))?.map(\.value)
            unsupportedBranches = try raw.decodeIfPresent([String].self, forKey: AnyKey("unsupportedBranches"))
            fields = try raw.decodeIfPresent([Field].self, forKey: AnyKey("fields"))
            items = try raw.decodeIfPresent([Schema].self, forKey: AnyKey("items"))
            reason = try raw.decodeIfPresent(String.self, forKey: AnyKey("reason"))
        }

        func validate() throws {
            var remaining = Limits.supported.schemaNodes
            try validate(depth: 0, remaining: &remaining)
        }

        private func validate(depth: Int, remaining: inout Int) throws {
            remaining -= 1
            guard depth <= Limits.supported.schemaDepth, remaining >= 0, !type.isEmpty else { throw Failure.invalidSchema }
            switch kind {
            case "scalar":
                guard let kinds, let broadKinds, let choices,
                      !kinds.isEmpty, Set(kinds).count == kinds.count, choices.count <= Limits.supported.schemaNodes,
                      (unsupportedBranches?.count ?? 0) <= Limits.supported.schemaNodes,
                      Set(kinds).isSubset(of: ["string", "number", "boolean"]),
                      Set(broadKinds).count == broadKinds.count, Set(broadKinds).isSubset(of: Set(kinds)),
                      fields == nil, items == nil, reason == nil else { throw Failure.invalidSchema }
                for choice in choices {
                    guard let valueKind = Self.scalarKind(choice), kinds.contains(valueKind),
                          Self.validScalar(choice) else { throw Failure.invalidSchema }
                }
                for valueKind in kinds where !broadKinds.contains(valueKind) {
                    guard choices.contains(where: { Self.scalarKind($0) == valueKind }) else { throw Failure.invalidSchema }
                }
            case "array":
                guard let items, items.count == 1, items[0].kind != "unsupported",
                      fields == nil, kinds == nil, broadKinds == nil, choices == nil,
                      unsupportedBranches == nil, reason == nil else { throw Failure.invalidSchema }
                try items[0].validate(depth: depth + 1, remaining: &remaining)
            case "record":
                guard let fields, !fields.isEmpty, fields.count <= Limits.supported.recordMembers,
                      items == nil, kinds == nil, broadKinds == nil, choices == nil,
                      unsupportedBranches == nil, reason == nil else { throw Failure.invalidSchema }
                try MiniAppsVisualStructuredValues.checkKeys(fields.map(\.name))
                for field in fields {
                    guard !(field.required && field.schema.kind == "unsupported") else { throw Failure.invalidSchema }
                    try field.schema.validate(depth: depth + 1, remaining: &remaining)
                }
            case "unsupported":
                guard let reason, !reason.isEmpty, items == nil, fields == nil, kinds == nil,
                      broadKinds == nil, choices == nil, unsupportedBranches == nil else { throw Failure.invalidSchema }
            default: throw Failure.invalidSchema
            }
        }

        func accepts(_ value: RuntimeJSONValue) -> Bool {
            guard kind == "scalar", let valueKind = Self.scalarKind(value),
                  kinds?.contains(valueKind) == true, Self.validScalar(value) else { return false }
            return broadKinds?.contains(valueKind) == true
                || choices?.contains(where: { Self.sameScalar($0, value) }) == true
        }

        static func scalarKind(_ value: RuntimeJSONValue) -> String? {
            switch value {
            case .string: "string"
            case .number: "number"
            case .boolean: "boolean"
            default: nil
            }
        }

        static func validScalar(_ value: RuntimeJSONValue) -> Bool {
            switch value {
            case .string, .boolean: return true
            case .number(let number):
                return number.isFinite && !(number == 0 && number.sign == .minus)
                    && (number.rounded(.towardZero) != number || abs(number) <= 9_007_199_254_740_991)
            default: return false
            }
        }

        static func sameScalar(_ first: RuntimeJSONValue, _ second: RuntimeJSONValue) -> Bool {
            switch (first, second) {
            case let (.string(a), .string(b)): return a.utf8.elementsEqual(b.utf8)
            case let (.number(a), .number(b)): return a.bitPattern == b.bitPattern
            case let (.boolean(a), .boolean(b)): return a == b
            default: return false
            }
        }
    }

    struct Value: Codable, Sendable {
        struct Member: Codable, Sendable {
            let name: String
            let value: Value

            init(name: String, value: Value) { self.name = name; self.value = value }

            init(from decoder: any Decoder) throws {
                let raw = try decoder.container(keyedBy: AnyKey.self)
                guard Set(raw.allKeys.map(\.stringValue)) == ["name", "value"] else { throw Failure.invalidValue }
                name = try raw.decode(String.self, forKey: AnyKey("name"))
                value = try raw.decode(Value.self, forKey: AnyKey("value"))
            }
        }

        let kind: String
        let scalar: RuntimeJSONValue?
        let items: [Value]?
        let members: [Member]?

        init(kind: String, scalar: RuntimeJSONValue? = nil, items: [Value]? = nil, members: [Member]? = nil) {
            self.kind = kind; self.scalar = scalar; self.items = items; self.members = members
        }

        init(from decoder: any Decoder) throws {
            let raw = try decoder.container(keyedBy: AnyKey.self)
            kind = try raw.decode(String.self, forKey: AnyKey("kind"))
            switch kind {
            case "scalar":
                guard Set(raw.allKeys.map(\.stringValue)) == ["kind", "scalar"] else { throw Failure.invalidValue }
                // Do not decode RuntimeJSONValue.object here: it would collapse
                // canonically equal dictionary keys before their validation.
                let value = try raw.superDecoder(forKey: AnyKey("scalar")).singleValueContainer()
                if let boolean = try? value.decode(Bool.self) { scalar = .boolean(boolean) }
                else if let number = try? value.decode(Double.self) { scalar = .number(number) }
                else if let string = try? value.decode(String.self) { scalar = .string(string) }
                else { throw Failure.invalidValue }
                items = nil; members = nil
            case "array":
                guard Set(raw.allKeys.map(\.stringValue)) == ["kind", "items"] else { throw Failure.invalidValue }
                items = try raw.decode([Value].self, forKey: AnyKey("items")); scalar = nil; members = nil
            case "record":
                guard Set(raw.allKeys.map(\.stringValue)) == ["kind", "members"] else { throw Failure.invalidValue }
                members = try raw.decode([Member].self, forKey: AnyKey("members")); scalar = nil; items = nil
            default: throw Failure.invalidValue
            }
        }

        func same(as other: Self) -> Bool {
            guard kind == other.kind else { return false }
            switch kind {
            case "scalar":
                guard let scalar, let otherScalar = other.scalar else { return false }
                return Schema.sameScalar(scalar, otherScalar)
            case "array":
                guard let items, let otherItems = other.items, items.count == otherItems.count else { return false }
                return zip(items, otherItems).allSatisfy { $0.same(as: $1) }
            case "record":
                guard let members, let otherMembers = other.members, members.count == otherMembers.count else { return false }
                return zip(members, otherMembers).allSatisfy {
                    $0.name.utf8.elementsEqual($1.name.utf8) && $0.value.same(as: $1.value)
                }
            default: return false
            }
        }

        func validatedRuntimeValue(schema: Schema) throws -> RuntimeJSONValue {
            try schema.validate()
            var remaining = Limits.supported.valueNodes
            let result = try runtimeValue(schema: schema, depth: 0, remaining: &remaining)
            guard try JSONEncoder().encode(self).count <= Limits.supported.valueBytes else { throw Failure.invalidValue }
            return result
        }

        private func runtimeValue(schema: Schema, depth: Int, remaining: inout Int) throws -> RuntimeJSONValue {
            remaining -= 1
            guard kind == schema.kind, depth <= Limits.supported.valueDepth, remaining >= 0 else { throw Failure.invalidValue }
            switch kind {
            case "scalar":
                guard let scalar, items == nil, members == nil, schema.accepts(scalar) else { throw Failure.invalidValue }
                return scalar
            case "array":
                guard let items, let itemSchema = schema.items?.first, scalar == nil, members == nil,
                      items.count <= Limits.supported.arrayRows else { throw Failure.invalidValue }
                return .array(try items.map { try $0.runtimeValue(schema: itemSchema, depth: depth + 1, remaining: &remaining) })
            case "record":
                guard let members, let fields = schema.fields, scalar == nil, items == nil,
                      members.count <= Limits.supported.recordMembers else { throw Failure.invalidValue }
                // Both exact byte duplicates and Swift's canonical-equivalence
                // collisions are rejected BEFORE Dictionary insertion.
                try MiniAppsVisualStructuredValues.checkKeys(members.map(\.name))
                let names = Set(members.map { Data($0.name.utf8) })
                guard fields.allSatisfy({ !$0.required || names.contains(Data($0.name.utf8)) }) else { throw Failure.missingValue }
                var object: [String: RuntimeJSONValue] = [:]
                for member in members {
                    guard let field = fields.first(where: { $0.name.utf8.elementsEqual(member.name.utf8) }) else {
                        throw Failure.invalidValue
                    }
                    object[member.name] = try member.value.runtimeValue(schema: field.schema, depth: depth + 1, remaining: &remaining)
                }
                return .object(object)
            default: throw Failure.invalidValue
            }
        }
    }

    struct Property: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let type: String
        let documentation: String
        let required: Bool
        let mode: String
        let schema: Schema
        let start: Int
        let length: Int
        let expectedText: String
        let provenance: MiniAppsVisualBindings.Provenance
        let value: Value?
    }

    struct EditRequest: Encodable, Sendable {
        let schemaVersion = 1
        let version: Int
        let sourceSHA256: String
        let manifestSHA256: String
        let appleTypesSHA256: String
        let propertyID: String
        let value: Value
    }

    struct Proposal: Decodable, Sendable {
        let schemaVersion: Int
        let status: String
        let code: String?
        let message: String?
        let propertyID: String?
        let value: Value?
        let source: String?
        let sourceSHA256: String?
        let start: Int?
        let length: Int?
        let expectedText: String?
        let replacement: String?
    }

    struct Response: Decodable, Sendable {
        let visualStructuredValues: MiniAppsVisualStructuredValues?
        let visualStructuredValuesEdit: Proposal?
    }

    enum Failure: Error, Equatable {
        case unavailable(String?), staleSource, invalidSnapshot, invalidSchema
        case invalidValue, missingValue, unknownProperty, unchanged, invalidProposal
        case rejected(String?)
    }

    let schemaVersion: Int
    let status: String
    let context: MiniAppsVisualBindings
    let limits: Limits
    let properties: [Property]
    let unsupportedProperties: [MiniAppsVisualBindings.UnsupportedProperty]
    let reasonCode: String?
    let reason: String?

    func validatedProperties(source: String, file: String, version: Int, engine: String) throws -> [Property] {
        guard schemaVersion == 1, status == "supported", engine == "expo" else { throw Failure.unavailable(reasonCode) }
        _ = try context.validatedProperties(source: source, file: file, version: version, engine: engine)
        guard context.properties.isEmpty, context.engine == "expo", limits == .supported,
              let selection = context.selection, selection.kind == "expo-jsx",
              properties.count <= limits.schemaNodes,
              Set(properties.map(\.id)).count == properties.count else { throw Failure.invalidSnapshot }
        try Self.checkKeys(properties.map(\.name))
        for property in properties {
            guard Self.isDigest(property.id), !property.name.isEmpty, !property.type.isEmpty,
                  property.provenance.isComplete, ["record", "array"].contains(property.schema.kind),
                  let range = Self.range(start: property.start, length: property.length, source: source),
                  range.location >= selection.start, NSMaxRange(range) <= selection.start + selection.length,
                  (source as NSString).substring(with: range).utf8.elementsEqual(property.expectedText.utf8) else {
                throw Failure.invalidSnapshot
            }
            try property.schema.validate()
            if property.mode == "insert" {
                guard property.length == 0, property.expectedText.isEmpty, property.value == nil else { throw Failure.invalidSnapshot }
            } else if property.mode == "replace", let value = property.value, property.length > 0 {
                _ = try value.validatedRuntimeValue(schema: property.schema)
            } else { throw Failure.invalidSnapshot }
        }
        let replacements = properties.filter { $0.mode == "replace" }.sorted { $0.start < $1.start }
        for pair in zip(replacements, replacements.dropFirst()) {
            guard pair.0.start + pair.0.length <= pair.1.start else { throw Failure.invalidSnapshot }
        }
        return properties
    }

    func editRequest(propertyID: String, value: Value, source: String,
                     file: String, version: Int, engine: String) throws -> EditRequest {
        let properties = try validatedProperties(source: source, file: file, version: version, engine: engine)
        guard let property = properties.first(where: { $0.id == propertyID }) else { throw Failure.unknownProperty }
        _ = try value.validatedRuntimeValue(schema: property.schema)
        guard property.value?.same(as: value) != true else { throw Failure.unchanged }
        return .init(version: context.version, sourceSHA256: context.sourceSHA256,
                     manifestSHA256: context.manifestSHA256, appleTypesSHA256: context.appleTypesSHA256,
                     propertyID: propertyID, value: value)
    }

    func validatedProposal(_ response: Response, propertyID: String, value: Value, source: String,
                           file: String, version: Int, engine: String) throws -> (source: String, caret: Int) {
        _ = try editRequest(propertyID: propertyID, value: value, source: source, file: file, version: version, engine: engine)
        guard let original = properties.first(where: { $0.id == propertyID }),
              let snapshot = response.visualStructuredValues,
              snapshot.context.compilerVersion.utf8.elementsEqual(context.compilerVersion.utf8),
              snapshot.context.manifestSHA256 == context.manifestSHA256,
              snapshot.context.appleTypesSHA256 == context.appleTypesSHA256,
              try Self.sameEncoding(snapshot.context.selection, context.selection) else { throw Failure.staleSource }
        let candidates = try snapshot.validatedProperties(source: source, file: file, version: version, engine: engine)
        guard let current = candidates.first(where: { $0.id == propertyID }),
              try Self.sameEncoding(original, current) else { throw Failure.staleSource }
        guard let proposal = response.visualStructuredValuesEdit, proposal.schemaVersion == 1 else { throw Failure.invalidProposal }
        if proposal.status == "rejected" { throw Failure.rejected(proposal.message) }
        guard proposal.status == "proposed", proposal.propertyID == propertyID,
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

    private struct ScalarWire: Decodable {
        let value: RuntimeJSONValue

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let boolean = try? container.decode(Bool.self) { value = .boolean(boolean) }
            else if let number = try? container.decode(Double.self) { value = .number(number) }
            else if let string = try? container.decode(String.self) { value = .string(string) }
            else { throw Failure.invalidValue }
        }
    }

    private struct AnyKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    private static func checkKeys(_ keys: [String]) throws {
        guard Set(keys.map { Data($0.utf8) }).count == keys.count, Set(keys).count == keys.count,
              !keys.contains(where: { ["__proto__", "prototype", "constructor"].contains($0) }) else { throw Failure.invalidValue }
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

/// Local UI drafts preserve invalid number text and stable row identities.
/// No source, model, workspace or runtime is mutated by draft edits.
struct MiniAppsStructuredValueDraft: Identifiable, Sendable {
    struct Member: Identifiable, Sendable {
        let id = UUID()
        let name: String
        let required: Bool
        let documentation: String
        var draft: MiniAppsStructuredValueDraft
    }

    let id = UUID()
    let schema: MiniAppsVisualStructuredValues.Schema
    var isSet: Bool
    var scalarKind: String?
    var text: String
    var boolean: Bool
    var items: [MiniAppsStructuredValueDraft]
    var members: [Member]

    init(schema: MiniAppsVisualStructuredValues.Schema, value: MiniAppsVisualStructuredValues.Value? = nil) {
        self.schema = schema
        isSet = value != nil
        scalarKind = value?.scalar.flatMap(MiniAppsVisualStructuredValues.Schema.scalarKind)
            ?? (schema.kinds?.count == 1 ? schema.kinds?.first : nil)
        text = ""
        boolean = false
        if let scalar = value?.scalar {
            switch scalar {
            case .string(let value): text = value
            case .number(let value): text = String(value)
            case .boolean(let value): boolean = value
            default: break
            }
        }
        items = value?.items?.compactMap { value in
            schema.items?.first.map { .init(schema: $0, value: value) }
        } ?? []
        let existingFields = value?.members?.compactMap { member in
            schema.fields?.first(where: { $0.name.utf8.elementsEqual(member.name.utf8) })
        } ?? []
        let remainingFields = schema.fields?.filter { field in
            !existingFields.contains(where: { $0.name.utf8.elementsEqual(field.name.utf8) })
        } ?? []
        members = (existingFields + remainingFields).map { field in
            .init(name: field.name, required: field.required, documentation: field.documentation,
                  draft: .init(schema: field.schema,
                    value: value?.members?.first(where: { $0.name.utf8.elementsEqual(field.name.utf8) })?.value))
        }
    }

    mutating func addRow() {
        guard schema.kind == "array", let item = schema.items?.first,
              items.count < MiniAppsVisualStructuredValues.Limits.supported.arrayRows else { return }
        var row = Self(schema: item)
        if ["array", "record"].contains(item.kind) { row.isSet = true }
        items.append(row)
    }

    mutating func choose(_ value: RuntimeJSONValue) {
        guard schema.accepts(value) else { return }
        scalarKind = MiniAppsVisualStructuredValues.Schema.scalarKind(value)
        switch value {
        case .string(let value): text = value
        case .number(let value): text = String(value)
        case .boolean(let value): boolean = value
        default: return
        }
        isSet = true
    }

    func wireValue() throws -> MiniAppsVisualStructuredValues.Value {
        guard isSet else { throw MiniAppsVisualStructuredValues.Failure.missingValue }
        let result: MiniAppsVisualStructuredValues.Value
        switch schema.kind {
        case "scalar":
            let value: RuntimeJSONValue
            switch scalarKind {
            case "string": value = .string(text)
            case "number":
                guard let number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                    throw MiniAppsVisualStructuredValues.Failure.invalidValue
                }
                value = .number(number)
            case "boolean": value = .boolean(boolean)
            default: throw MiniAppsVisualStructuredValues.Failure.missingValue
            }
            result = .init(kind: "scalar", scalar: value)
        case "array": result = .init(kind: "array", items: try items.map { try $0.wireValue() })
        case "record":
            guard members.allSatisfy({ !$0.required || $0.draft.isSet }) else { throw MiniAppsVisualStructuredValues.Failure.missingValue }
            result = .init(kind: "record", members: try members.filter { $0.draft.isSet }.map {
                .init(name: $0.name, value: try $0.draft.wireValue())
            })
        default: throw MiniAppsVisualStructuredValues.Failure.invalidSchema
        }
        _ = try result.validatedRuntimeValue(schema: schema)
        return result
    }
}
