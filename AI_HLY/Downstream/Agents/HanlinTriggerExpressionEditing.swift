import Foundation
import HanlinHostContracts

/// A local consumer draft over the original trigger, owner and selected target.
/// Execution, permissions, persistence and definition validation stay with the host.
enum HanlinTriggerExpressionEditing {
    struct Context: Encodable {
        var owner: HanlinAgentProfile
        var targetProfile: HanlinAgentProfile?
        var definition: HanlinAgentTriggerDefinition
    }

    /// Keep the opening context together with the visible values in State. A new
    /// View initializer must not replace the baseline of an already-open draft.
    struct Draft {
        let baseline: Context
        var filter: HanlinWorkflowCondition?
        var inputs: HanlinWorkflowValue
        var task: HanlinWorkflowValue?

        init(_ context: Context) {
            baseline = context
            filter = context.definition.filter
            inputs = context.definition.inputs
            task = context.definition.task
        }
    }

    enum EditError: Error, Equatable {
        case changedContext
        case changedExpression
        case invalidRawDraft
    }

    /// JSONEncoder uses the original Codable representations. Comparing their
    /// bytes also distinguishes canonically equivalent but different UTF-8 text.
    /// These transient bytes are never logged, displayed or persisted.
    static func equal<Value: Encodable>(_ left: Value, _ right: Value) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(left) == encoder.encode(right)
    }

    static func hasInvalidExpressionDraft(_ keys: Set<String>) -> Bool {
        let fields = ["trigger-filter", "trigger-inputs", "trigger-task", "trigger-definition"]
        return keys.contains { key in fields.contains { key == $0 || key.hasPrefix($0 + "-") } }
    }

    static func committing(_ draft: Draft, current: Context,
                           invalidFields: Set<String> = []) throws -> HanlinAgentTriggerDefinition {
        guard !hasInvalidExpressionDraft(invalidFields) else { throw EditError.invalidRawDraft }
        guard try equal(draft.baseline, current) else { throw EditError.changedContext }
        if let filter = draft.filter { try HanlinWorkflowExpressionEditing.validate(filter) }
        try HanlinWorkflowExpressionEditing.validate(draft.inputs)
        if let task = draft.task { try HanlinWorkflowExpressionEditing.validate(task) }
        var result = current.definition
        result.filter = draft.filter
        result.inputs = draft.inputs
        result.task = draft.task
        return result
    }

    /// Nested editors must not resurrect an optional field removed in the
    /// meantime. The caller supplies its current optional value, not a fallback.
    static func replacing<Value: Encodable>(_ candidate: Value, expected: Value,
                                           current: Value) throws -> Value {
        guard try equal(expected, current) else { throw EditError.changedExpression }
        return candidate
    }

    /// Only keys defined by HanlinAgentTriggerEvent.environment are suggested.
    /// Payload children remain user-authored references, not invented choices.
    static var references: [HanlinWorkflowExpressionReference] {
        [
            .init(title: "Event", pointer: "/event"),
            .init(title: "Event identifier", pointer: "/event/id"),
            .init(title: "Event kind", pointer: "/event/kind"),
            .init(title: "Event source", pointer: "/event/sourceID"),
            .init(title: "Event time", pointer: "/event/occurredAt"),
            .init(title: "Correlation identifier", pointer: "/event/correlationID"),
            .init(title: "Event payload", pointer: "/event/payload"),
            .init(title: "Test event", pointer: "/event/isTest")
        ]
    }
}
