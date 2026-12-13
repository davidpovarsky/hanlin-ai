import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Editor-only operations on the original workflow expressions. Serialization,
/// reference resolution and execution remain owned by HanlinHostContracts.
enum HanlinWorkflowExpressionEditing {
    /// Store this entire snapshot in State. A reconstructed View may receive a
    /// newer source, but its existing draft must retain the baseline it opened.
    struct Draft<Value> {
        let baseline: Value
        var value: Value

        init(initial: Value) {
            baseline = initial
            value = initial
        }
    }

    enum ValueKind: String, CaseIterable {
        case literal = "Literal value"
        case reference = "Reference"
        case object = "Object of expressions"
        case array = "List of expressions"
        case template = "Text with references"
    }

    enum ConditionKind: String, CaseIterable {
        case equals = "Values are equal"
        case exists = "Reference exists"
        case all = "All conditions"
        case any = "Any condition"
        case not = "Not"
    }

    enum EditError: Error, Equatable {
        case invalidReference(String)
        case invalidTemplate
        case invalidLiteral
        case invalidNumber
        case duplicateMember(String)
        case changedValue
    }

    static func kind(of value: HanlinWorkflowValue) -> ValueKind {
        switch value {
        case .literal: .literal
        case .reference: .reference
        case .object: .object
        case .array: .array
        case .template: .template
        }
    }

    static func kind(of condition: HanlinWorkflowCondition) -> ConditionKind {
        switch condition {
        case .equals: .equals
        case .exists: .exists
        case .all: .all
        case .any: .any
        case .not: .not
        }
    }

    static func initialValue(_ kind: ValueKind) -> HanlinWorkflowValue {
        switch kind {
        case .literal: .literal(.string(""))
        case .reference: .reference("")
        case .object: .object([:])
        case .array: .array([])
        case .template: .template("")
        }
    }

    static func initialCondition(_ kind: ConditionKind) -> HanlinWorkflowCondition {
        switch kind {
        case .equals: .equals(.literal(.null), .literal(.null))
        case .exists: .exists("")
        case .all: .all([])
        case .any: .any([])
        case .not: .not(.exists(""))
        }
    }

    /// The empty pointer is the original RFC 6901 root reference. Do not trim:
    /// spaces and Unicode can be part of a real member's name.
    static func validatePointer(_ pointer: String) throws {
        let scalars = pointer.unicodeScalars
        guard scalars.isEmpty || scalars.first == "/" else {
            throw EditError.invalidReference(pointer)
        }
        var index = scalars.startIndex
        while index < scalars.endIndex {
            if scalars[index] == "~" {
                index = scalars.index(after: index)
                guard index < scalars.endIndex, scalars[index] == "0" || scalars[index] == "1" else {
                    throw EditError.invalidReference(pointer)
                }
            }
            index = scalars.index(after: index)
        }
    }

    static func validate(_ value: HanlinWorkflowValue) throws {
        switch value {
        case .literal(let value):
            _ = try value.canonicalJSONData(limits: .unbounded)
        case .reference(let pointer):
            try validatePointer(pointer)
        case .object(let members):
            for member in members.values { try validate(member) }
        case .array(let items):
            for item in items { try validate(item) }
        case .template(let text):
            var remaining = text[...]
            while let opening = remaining.range(of: "$" + "{") {
                let tail = remaining[opening.upperBound...]
                let tailScalars = tail.unicodeScalars
                guard let end = tailScalars.firstIndex(of: "}") else { throw EditError.invalidTemplate }
                try validatePointer(String(tail[..<end]))
                remaining = tail[tailScalars.index(after: end)...]
            }
        }
    }

    static func validate(_ condition: HanlinWorkflowCondition) throws {
        switch condition {
        case .equals(let left, let right):
            try validate(left); try validate(right)
        case .exists(let pointer):
            try validatePointer(pointer)
        case .all(let conditions), .any(let conditions):
            for condition in conditions { try validate(condition) }
        case .not(let condition):
            try validate(condition)
        }
    }

    static func number(from text: String) throws -> HanlinJSONValue {
        let value: HanlinJSONValue
        do { value = try HanlinJSONValue.decodeCanonicalJSON(Data(text.utf8), limits: .unbounded) }
        catch { throw EditError.invalidNumber }
        switch value {
        case .integer, .number: return value
        default: throw EditError.invalidNumber
        }
    }

    /// Compare stored text without Unicode normalization. Literal numbers keep
    /// their original equality; validity remains the candidate validator's job.
    private static func sameForCommit(_ left: HanlinWorkflowValue, _ right: HanlinWorkflowValue) -> Bool {
        switch (left, right) {
        case (.literal(let left), .literal(let right)):
            return sameForCommit(left, right)
        case (.reference(let left), .reference(let right)), (.template(let left), .template(let right)):
            return left.utf8.elementsEqual(right.utf8)
        case (.object(let left), .object(let right)):
            guard left.count == right.count else { return false }
            return left.allSatisfy { member in
                guard let index = right.index(forKey: member.key) else { return false }
                let other = right[index]
                return member.key.utf8.elementsEqual(other.key.utf8)
                    && sameForCommit(member.value, other.value)
            }
        case (.array(let left), .array(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { sameForCommit($0.0, $0.1) }
        default: return false
        }
    }

    private static func sameForCommit(_ left: HanlinWorkflowCondition, _ right: HanlinWorkflowCondition) -> Bool {
        switch (left, right) {
        case (.equals(let leftA, let leftB), .equals(let rightA, let rightB)):
            return sameForCommit(leftA, rightA) && sameForCommit(leftB, rightB)
        case (.exists(let left), .exists(let right)):
            return left.utf8.elementsEqual(right.utf8)
        case (.all(let left), .all(let right)), (.any(let left), .any(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { sameForCommit($0.0, $0.1) }
        case (.not(let left), .not(let right)):
            return sameForCommit(left, right)
        default: return false
        }
    }

    private static func sameForCommit(_ left: HanlinJSONValue, _ right: HanlinJSONValue) -> Bool {
        switch (left, right) {
        case (.string(let left), .string(let right)):
            return left.utf8.elementsEqual(right.utf8)
        case (.array(let left), .array(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { sameForCommit($0.0, $0.1) }
        case (.object(let left), .object(let right)):
            // HanlinObject keeps its members sorted by exact UTF-8 key bytes.
            return left.count == right.count && zip(left, right).allSatisfy {
                $0.0.key.utf8.elementsEqual($0.1.key.utf8) && sameForCommit($0.0.value, $0.1.value)
            }
        default: return left == right
        }
    }

    static func committing(_ candidate: HanlinWorkflowValue, expected: HanlinWorkflowValue,
                           current: HanlinWorkflowValue) throws -> HanlinWorkflowValue {
        guard sameForCommit(current, expected) else { throw EditError.changedValue }
        try validate(candidate)
        return candidate
    }

    static func committing(_ candidate: HanlinWorkflowCondition, expected: HanlinWorkflowCondition,
                           current: HanlinWorkflowCondition) throws -> HanlinWorkflowCondition {
        guard sameForCommit(current, expected) else { throw EditError.changedValue }
        try validate(candidate)
        return candidate
    }

    static func addingMember(named name: String, to members: [String: HanlinWorkflowValue]) throws
        -> [String: HanlinWorkflowValue] {
        guard members[name] == nil else { throw EditError.duplicateMember(name) }
        var updated = members
        updated[name] = .literal(.string(""))
        return updated
    }

    static func renamingMember(_ name: String, to replacement: String,
                               in members: [String: HanlinWorkflowValue]) throws -> [String: HanlinWorkflowValue] {
        guard let value = members[name] else { throw EditError.changedValue }
        guard name != replacement else { return members }
        guard members[replacement] == nil else { throw EditError.duplicateMember(replacement) }
        var updated = members
        updated.removeValue(forKey: name)
        updated[replacement] = value
        return updated
    }
}

/// Suggestions are supplied by the actual editing context. They do not establish
/// that a reference will exist at runtime or grant access to any data.
struct HanlinWorkflowExpressionReference: Identifiable, Hashable {
    let title: String
    let pointer: String
    var id: String { pointer }

    static func unique(_ references: [Self]) -> [Self] {
        var seen = Set<String>()
        return references.filter { seen.insert($0.pointer).inserted }
    }
}
