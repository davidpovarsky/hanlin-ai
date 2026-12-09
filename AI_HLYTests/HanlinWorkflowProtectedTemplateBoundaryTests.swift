import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinWorkflowProtectedTemplateBoundaryTests {
    private var rejection: HanlinAgentProfileError {
        .invalid("Use an input or variable reference for a protected field; keep secret text out of template literals.")
    }

    private func fixture(schema: HanlinJSONValue? = nil,
                         requireAuthority: @escaping @MainActor () throws -> Void = {}) throws
        -> (HanlinWorkflowProtectedInputs, ChatRecords) {
        let row = ChatRecords(name: "Protected template boundary", type: "chat")
        let vault = try HanlinWorkflowProtectedInputs(profileID: UUID(),
            namespace: .init(app: "protected-template-tests", account: "owner", workspace: "workspace", space: "original"),
            keychain: .init(service: "com.hanlin.tests.protected-template.unused." + UUID().uuidString,
                            accessGroup: nil, synchronizable: false, accessibility: .afterFirstUnlock),
            temporaryConversation: row, inputSchema: { _ in schema }, requireAuthority: requireAuthority)
        return (vault, row)
    }

    @Test(arguments: ["}", " tail}", "\u{0301}}"])
    func sensitiveOutputRejectsLiteralSuffixAfterFirstBrace(suffix: String) throws {
        let (vault, row) = try fixture()
        let text = "${/inputs/token}" + suffix
        let root: HanlinJSONValue = .object(["inputs": .object([
            "token": .string("original-value"),
            "token}" + String(suffix.dropLast()): .string("different-member")
        ])])
        #expect(try HanlinWorkflowValue.template(text).resolve(in: root) == .string("original-value" + suffix))
        let definition = HanlinAgentWorkflowDefinition(title: "Protected output",
            outputs: ["password": .template(text)])
        #expect(throws: rejection) { try vault.protect(definition) }
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
        #expect(row.agentSDKRecordData == nil && row.agentChildSDKRecordsData == nil)
    }

    @Test(arguments: [true, false])
    func originalSchemaSensitivityRejectsTheSameSuffix(writeOnly: Bool) throws {
        let sensitive: HanlinJSONValue = writeOnly
            ? .object(["type": .string("string"), "writeOnly": .bool(true)])
            : .object(["type": .string("string"), "format": .string("password")])
        let schema: HanlinJSONValue = .object(["type": .string("object"),
            "properties": .object(["value": sensitive])])
        let (vault, row) = try fixture(schema: schema)
        let step = HanlinWorkflowStep(id: "original-tool", kind: .tool,
            reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "protected_template"),
            arguments: .object(["value": .template("${/inputs/token} suffix}")]))
        let definition = HanlinAgentWorkflowDefinition(title: "Schema protected argument", steps: [step])
        #expect(throws: rejection) { try vault.protect(definition) }
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
    }

    @Test func nestedTriggerInputUsesTheOriginalProtectionEntry() throws {
        let (vault, row) = try fixture()
        let trigger = HanlinAgentTriggerDefinition(title: "Nested protected input", eventKind: .dataChanged,
            workflowID: UUID(), inputs: .object(["credentials": .array([
                .object(["password": .template("${/event/payload/token} tail}")])
            ])]))
        #expect(throws: rejection) { try vault.protect(trigger) }
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
    }

    @Test(arguments: ["", "/inputs/token", "/inputs/a~1b", "/inputs/\u{0301}name"])
    func anEntireReferenceKeepsItsExactPointerAndResolvedType(pointer: String) throws {
        let (vault, row) = try fixture()
        let definition = HanlinAgentWorkflowDefinition(title: "Whole protected reference",
            outputs: ["password": .template("${" + pointer + "}")])
        let protected = try vault.protect(definition)
        let expression = try #require(protected.outputs["password"])
        #expect(expression == .reference(pointer))
        let root: HanlinJSONValue = .object(["inputs": .object([
            "token": .integer(7), "a/b": .bool(true), "\u{0301}name": .string("scalar-member")
        ])])
        #expect(try expression.resolve(in: root) == HanlinWorkflowValue.reference(pointer).resolve(in: root))
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
    }

    @Test(arguments: ["prefix ${/inputs/token}", "${/inputs/token}${/inputs/other}", "${/inputs/token"])
    func originalDynamicTemplateRejectionsRemain(text: String) throws {
        let (vault, row) = try fixture()
        let definition = HanlinAgentWorkflowDefinition(title: "Rejected protected template",
            outputs: ["password": .template(text)])
        #expect(throws: rejection) { try vault.protect(definition) }
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
    }

    @Test func ordinaryTemplateKeepsItsExpressionAndLiteralSuffix() throws {
        let (vault, row) = try fixture()
        let text = "${/inputs/token} tail}"
        let definition = HanlinAgentWorkflowDefinition(title: "Ordinary output",
            outputs: ["summary": .template(text)])
        let protected = try vault.protect(definition)
        #expect(protected == definition)
        let expression = try #require(protected.outputs["summary"])
        let root: HanlinJSONValue = .object(["inputs": .object(["token": .string("original-value")])])
        #expect(try expression.resolve(in: root) == .string("original-value tail}"))
        #expect(row.agentTransientWorkflowSecrets.isEmpty)
    }

    @Test func constantTemplateStillUsesTheOriginalTransientVaultAndAuthority() throws {
        var authorized = true
        let (vault, row) = try fixture(requireAuthority: {
            guard authorized else { throw HanlinHostError.staleContext }
        })
        let secret = "synthetic-constant-template-value"
        let definition = HanlinAgentWorkflowDefinition(title: "Constant protected template",
            outputs: ["password": .template(secret)])
        let protected = try vault.protect(definition)
        guard case .literal(let value)? = protected.outputs["password"] else {
            Issue.record("A constant protected template must use the original vault reference")
            return
        }
        #expect(row.agentTransientWorkflowSecrets.count == 1)
        #expect(row.agentSDKRecordData == nil && row.agentChildSDKRecordsData == nil)
        #expect(!String(decoding: try JSONEncoder().encode(protected), as: UTF8.self).contains(secret))
        #expect(try vault.resolve(value) == .string(secret))
        authorized = false
        #expect(throws: HanlinHostError.staleContext) { try vault.resolve(value) }
        authorized = true
        row.agentTransientWorkflowSecrets = [:]
        #expect(throws: HanlinWorkflowInputUnavailable.self) { try vault.resolve(value) }
    }
}
