import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinLocalization
import HanlinHostContracts
import HanlinPlatformContracts

enum HanlinTriggerText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AgentTriggers", bundle: HanlinLocalization.bundle)
    }
    static func event(_ kind: HanlinAgentTriggerEvent.Kind) -> String { value("trigger.event." + kind.rawValue) }
    static func state(_ state: HanlinAgentTriggerDelivery.State) -> String { value("trigger.state." + state.rawValue) }
}

/// Transforms the original profile draft; the original profile writer remains
/// responsible for persistence, reference resolution and execution validation.
enum HanlinTriggerEditing {
    static func upserting(_ draft: HanlinAgentTriggerDefinition,
                          replacing original: HanlinAgentTriggerDefinition?,
                          in definitions: [HanlinAgentTriggerDefinition]) throws -> [HanlinAgentTriggerDefinition] {
        var candidate = draft
        var result = definitions
        if let original {
            guard candidate.id == original.id,
                  let index = result.firstIndex(where: { $0.id == original.id }),
                  result[index] == original else { throw HanlinAgentProfileError.revisionConflict }
            candidate.revision = original.revision
            if candidate != original {
                guard original.revision < Int.max else {
                    throw HanlinAgentProfileError.invalid(HanlinTriggerText.value("trigger.revisionOverflow"))
                }
                candidate.revision += 1
            }
            result[index] = candidate
        } else {
            guard !result.contains(where: { $0.id == candidate.id }) else {
                throw HanlinAgentProfileError.revisionConflict
            }
            candidate.revision = 1
            result.append(candidate)
        }
        guard Set(result.map(\.id)).count == result.count else { throw HanlinAgentProfileError.revisionConflict }
        for definition in result { try definition.validate() }
        return result
    }

    static func blank(workflows: [HanlinAgentWorkflowDefinition]) -> HanlinAgentTriggerDefinition {
        if let workflow = workflows.first {
            return .init(title: HanlinTriggerText.value("trigger.new"), eventKind: .manual, workflowID: workflow.id)
        }
        return .init(title: HanlinTriggerText.value("trigger.new"), eventKind: .manual,
                     target: .agent, task: .reference("/event/payload/task"))
    }

    static func imported(from data: Data) throws -> HanlinAgentTriggerDefinition {
        let value = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        let definition = try HanlinWorkflowJSON.decode(HanlinAgentTriggerDefinition.self, from: value)
        try definition.validate()
        return definition
    }

    /// A local filter/mapping preview, not a queued delivery or a run receipt.
    static func preview(_ definition: HanlinAgentTriggerDefinition,
                        event: HanlinAgentTriggerEvent) throws -> Preview {
        try definition.validate()
        try event.validate()
        let matches = try definition.matches(event)
        guard matches else { return .init(matches: false, inputs: nil, task: nil) }
        let inputs = try definition.inputs.resolve(in: event.environment)
        var task: String?
        if let expression = definition.task {
            guard case .string(let resolved) = try expression.resolve(in: event.environment) else {
                throw HanlinHostError.invalidArguments
            }
            task = resolved
        }
        return .init(matches: true, inputs: inputs, task: task)
    }

    struct Preview: Equatable {
        let matches: Bool
        let inputs: HanlinJSONValue?
        let task: String?
    }
}

struct HanlinTriggerDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ definition: HanlinAgentTriggerDefinition) throws {
        try definition.validate()
        data = Data(try HanlinWorkflowJSON.display(definition).utf8)
    }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        _ = try HanlinTriggerEditing.imported(from: bytes)
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
