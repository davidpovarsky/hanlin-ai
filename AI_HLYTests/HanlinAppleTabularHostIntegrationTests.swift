import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original tabular tool integration", .serialized)
@MainActor
struct HanlinAppleTabularHostIntegrationTests {
    private func object(_ json: String) throws -> HanlinObject<HanlinJSONValue> {
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            throw HanlinContractError.invalidSchema(reason: "Expected a fixture object.")
        }
        return value
    }

    @Test func previewPreservesIntegerExtremesAndDistinguishesMissingAndEmpty() throws {
        let table = HanlinTabularTable(columns: [
            .init(name: "id", type: .integer, values: ["-9223372036854775808", "9223372036854775807", nil]),
            .init(name: "label", type: .string, values: ["", nil, "value"])
        ])
        let items = try AppleNativeTool.tabularRowItems(table)
        #expect(items.count == 3 && Set(items.map(\.id)).count == 3)
        #expect(items[0].body?.contains("-9223372036854775808") == true)
        #expect(items[1].body?.contains("9223372036854775807") == true)
        #expect(items[0].body != items[1].body)
        #expect(items.allSatisfy { $0.url == nil && $0.actions.isEmpty })
        let missingAndEmpty = try AppleNativeTool.tabularRowItems(.init(columns: [
            .init(name: "same", type: .string, values: [nil, ""])
        ]))
        #expect(missingAndEmpty[0].body != missingAndEmpty[1].body)
    }

    @Test func malformedNativeShapeCannotIndexBeyondAColumn() {
        let table = HanlinTabularTable(columns: [
            .init(name: "a", type: .string, values: ["x"]),
            .init(name: "b", type: .string, values: [])
        ])
        #expect(throws: (any Error).self) { try AppleNativeTool.tabularRowItems(table) }
    }

    @Test func composerRetainsFalseNativeCSVOptionsAndIgnoresSecondInputOutsideJoin() throws {
        var parameters = try object(#"{"input":{"csvBase64":"aWQKMQo=","csvOptions":{"columnTypes":{"id":"integer"},"nilEncodings":[]}},"column":"id"}"#)
        try HanlinAppleDiscoveryInputs.applyTabularComposer(configuration: try object(
            #"{"inputHasHeader":"false","inputDelimiter":"semicolon","rightHasHeader":"true","ascending":"false","rowLimit":3}"#),
            operationID: "tabular.sort", parameters: &parameters)
        guard case let .object(input)? = parameters["input"],
              case let .object(options)? = input["csvOptions"] else {
            Issue.record("Original input options must remain an object"); return
        }
        let falseValue = try object(#"{"value":false}"#)["value"]
        #expect(options["hasHeaderRow"] == falseValue)
        #expect(options["delimiter"] == .string(";"))
        #expect(options["columnTypes"] != nil && options["nilEncodings"] == .array([]))
        #expect(parameters["ascending"] == falseValue)
        #expect(parameters["right"] == nil)
    }

    @Test func contractRejectionPrecedesAnyAttachmentResolution() async {
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in
                Issue.record("Invalid table contracts must not resolve an attachment")
                return Data()
            })
        let result = await AppleNativeTool(kind: .tabular).execute(
            argumentsJSON: #"{"operationID":"tabular.inspect","parameters":{"input":{"csvBase64":"aWQKMQo="}},"inputAttachments":["unused-handle"]}"#,
            context: context)
        #expect(result.isError)
    }

    @Test func nativeCatalogAndBuiltinSchemaExposeTheSameElevenOperations() throws {
        let descriptors = HanlinAppleCapabilityCatalog.search(.init(family: "tabular"))
        #expect(Set(descriptors.map(\.operationID)) == Set(HanlinTabularOperation.allCases.map { "tabular." + $0.rawValue }))
        let tool = AppleNativeTool(kind: .tabular)
        #expect(tool.name == "apple_tabular")
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let parameters = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(parameters["properties"] as? [String: Any])
        #expect(properties["inputAttachments"] != nil)
        #expect(properties["path"] == nil && properties["url"] == nil)
        #expect(tool.catalogEntry.composerConfiguration != nil)
    }
    @Test func previewCountsAndFileActionsComeOnlyFromTheNativeResult() throws {
        var result = HanlinTabularResult(operation: .inspect)
        result.table = .init(columns: [.init(name: "id", type: .integer, values: ["1", "2"])])
        result.rowCount = 20
        result.returnedRowCount = 2
        result.truncated = true
        let blocks = try AppleNativeTool.tabularPresentationBlocks(result)
        let block = try #require(blocks.first)
        let values = Dictionary(uniqueKeysWithValues: block.keyValues.map { ($0.id, $0.value) })
        #expect(values["total"] == "20" && values["returned"] == "2" && values["columns"] == "1")
        #expect(block.footnote?.isEmpty == false)
        #expect(block.file == nil && block.actions.isEmpty)
        #expect(block.children.allSatisfy { $0.file == nil && $0.actions.isEmpty })
    }

    @Test func CSVSettingsCannotReinterpretATypedTableOrChangeCapabilities() throws {
        let typed = #"{"input":{"table":{"columns":[{"name":"x","type":"integer","values":["1"]}]}}}"#
        var parameters = try object(typed)
        #expect(throws: (any Error).self) {
            try HanlinAppleDiscoveryInputs.applyTabularComposer(
                configuration: object(#"{"inputHasHeader":"false"}"#),
                operationID: "tabular.inspect", parameters: &parameters)
        }
        parameters = try object("{}")
        try HanlinAppleDiscoveryInputs.applyTabularComposer(
            configuration: object(#"{"inputHasHeader":"false","rowLimit":2}"#),
            operationID: "tabular.capabilities", parameters: &parameters)
        #expect(parameters.isEmpty)
        #expect(HanlinAppleDiscoveryInputs.tabularComposer().definitionIssues().isEmpty)
    }

    @Test func untouchedOptionalSettingsPreserveOriginalRequestDefaultsAndValues() throws {
        let original = #"{"input":{"csvOptions":{"hasHeaderRow":true,"delimiter":";"}},"column":"id","ascending":true}"#
        var parameters = try object(original)
        try HanlinAppleDiscoveryInputs.applyTabularComposer(
            configuration: object(#"{"ascending":"model","inputHasHeader":"model","rightHasHeader":"model","inputDelimiter":"model","rightDelimiter":"model"}"#),
            operationID: "tabular.sort", parameters: &parameters)
        #expect(parameters == (try object(original)))
        let fields = HanlinAppleDiscoveryInputs.tabularComposer().panels.flatMap(\.fields)
        for key in ["ascending", "inputHasHeader", "rightHasHeader"] {
            let field = try #require(fields.first { $0.key == key })
            #expect(field.kind == .choice && field.defaultValue == .string("model"))
            #expect(Set(field.options.map(\.id)) == ["model", "true", "false"])
        }
    }

}
