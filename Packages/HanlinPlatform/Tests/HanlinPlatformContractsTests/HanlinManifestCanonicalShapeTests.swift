import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Canonical manifest resource shapes")
struct HanlinManifestCanonicalShapeTests {
    @Test
    func canonicalToolIdentitySatisfiesBundledToolShape() throws {
        let descriptor = try ContractFixtures.descriptor()
        let manifest = try object(descriptor.canonicalJSONData())
        let tools = try #require(manifest["tools"] as? [[String: Any]])
        let encodedTool = try #require(tools.first)
        let sourceTool = try #require(descriptor.tools.first)
        let definitions = try schemaDefinitions()
        let toolSchema = try #require(definitions["tool"])
        let required = try #require(toolSchema["required"] as? [String])

        #expect(Set(required).isSubset(of: Set(encodedTool.keys)))
        #expect(required.contains("logicalID"))
        #expect(!required.contains("id"))
        #expect(encodedTool["id"] == nil)

        let toolProperties = try properties(toolSchema)
        let identitySchema = try #require(toolProperties["logicalID"])
        let identity = try #require(encodedTool["logicalID"] as? [String: Any])
        let identityRequired = try #require(identitySchema["required"] as? [String])
        let identityProperties = try properties(identitySchema)
        #expect(identitySchema["type"] as? String == "object")
        #expect(Set(identityRequired) == Set(identity.keys))
        #expect(Set(identityRequired) == ["providerInstanceID", "localToolID"])
        #expect(identityProperties["providerInstanceID"]?["$ref"] as? String == "#/$defs/identifier")
        #expect(identityProperties["localToolID"]?["$ref"] as? String == "#/$defs/identifier")
        #expect(identity["providerInstanceID"] as? String == sourceTool.logicalID.providerInstanceID.rawValue)
        #expect(identity["localToolID"] as? String == sourceTool.logicalID.localToolID.rawValue)

        let input = try #require(encodedTool["inputSchema"] as? [String: Any])
        let documentSchema = try #require(definitions["jsonSchemaDocument"])
        let documentRequired = try #require(documentSchema["required"] as? [String])
        #expect(Set(documentRequired).isSubset(of: Set(input.keys)))
        #expect(input["contentHash"] == nil)
        #expect(input["sourceProviderInstanceID"] == nil)
        #expect((input["findings"] as? [Any])?.isEmpty == true)
    }

    @Test(arguments: DocumentSlot.allCases)
    func canonicalSchemaDocumentsUseTheBundledDocumentShape(_ slot: DocumentSlot) throws {
        let document = try makeDocument()
        let owner = try encodedOwner(document: document, slot: slot)
        let encoded = try #require(owner[slot.propertyName] as? [String: Any])
        let definitions = try schemaDefinitions()
        let ownerSchema = try #require(definitions[slot.definitionName])
        let ownerProperties = try properties(ownerSchema)
        let slotSchema = try #require(ownerProperties[slot.propertyName])
        #expect(slotSchema["$ref"] as? String == "#/$defs/jsonSchemaDocument")

        let documentSchema = try #require(definitions["jsonSchemaDocument"])
        let required = try #require(documentSchema["required"] as? [String])
        let documentProperties = try properties(documentSchema)
        #expect(documentSchema["type"] as? String == "object")
        #expect(Set(required) == ["dialect", "root", "findings"])
        #expect(Set(required).isSubset(of: Set(encoded.keys)))
        #expect(encoded["type"] == nil)

        let dialectData = try JSONEncoder().encode(document.dialect)
        let dialect = try #require(
            try JSONSerialization.jsonObject(with: dialectData, options: [.fragmentsAllowed]) as? String
        )
        #expect(dialect == document.dialect.rawValue)
        #expect(encoded["dialect"] as? String == dialect)
        #expect(documentProperties["dialect"]?["type"] as? String == "string")
        #expect(documentProperties["contentHash"]?["type"] as? String == "string")
        #expect(encoded["contentHash"] as? String == document.contentHash)
        #expect(documentProperties["sourceProviderInstanceID"]?["$ref"] as? String == "#/$defs/identifier")
        #expect(encoded["sourceProviderInstanceID"] as? String == document.sourceProviderInstanceID?.rawValue)

        let root = try #require(encoded["root"] as? [String: Any])
        let rootSchema = try #require(documentProperties["root"])
        let rootProperties = try properties(rootSchema)
        let rootRequired = try #require(rootSchema["required"] as? [String])
        #expect(rootSchema["type"] as? String == "object")
        #expect(Set(rootRequired).isSubset(of: Set(root.keys)))
        #expect(rootProperties["type"]?["const"] as? String == "object")
        #expect(root["type"] as? String == "object")
        let members = try #require(root["value"] as? [[String: Any]])
        let valueSchema = try #require(rootProperties["value"])
        let memberSchema = try #require(valueSchema["items"] as? [String: Any])
        let memberProperties = try properties(memberSchema)
        let memberRequired = try #require(memberSchema["required"] as? [String])
        #expect(valueSchema["type"] as? String == "array")
        #expect(memberSchema["type"] as? String == "object")
        #expect(memberProperties["key"]?["type"] as? String == "string")
        #expect(memberProperties["value"]?["$ref"] as? String == "#/$defs/value")
        for member in members {
            #expect(Set(memberRequired).isSubset(of: Set(member.keys)))
            #expect(member["key"] is String)
            #expect(member["value"] is [String: Any])
        }
        let dialectMember = try #require(members.first { $0["key"] as? String == "$schema" })
        let dialectValue = try #require(dialectMember["value"] as? [String: Any])
        #expect(dialectValue["type"] as? String == "string")
        #expect(dialectValue["value"] as? String == dialect)

        let findingsSchema = try #require(documentProperties["findings"])
        let findingSchema = try #require(findingsSchema["items"] as? [String: Any])
        let findingRequired = try #require(findingSchema["required"] as? [String])
        let findingProperties = try properties(findingSchema)
        let findings = try #require(encoded["findings"] as? [[String: Any]])
        let finding = try #require(findings.first)
        let sourceFinding = try #require(document.findings.first)
        let severities = try #require(findingProperties["severity"]?["enum"] as? [String])
        #expect(findingsSchema["type"] as? String == "array")
        #expect(findingSchema["type"] as? String == "object")
        #expect(Set(findingRequired).isSubset(of: Set(finding.keys)))
        #expect(severities.contains(sourceFinding.severity.rawValue))
        #expect(finding["severity"] as? String == sourceFinding.severity.rawValue)
        #expect(finding["keyword"] as? String == sourceFinding.keyword)
        #expect(finding["path"] as? String == sourceFinding.path)
        #expect(finding["message"] as? String == sourceFinding.message)
    }

    enum DocumentSlot: CaseIterable, Sendable {
        case routeParameterSchema
        case actionInputSchema
        case actionOutputSchema
        case toolInputSchema
        case toolOutputSchema

        var definitionName: String {
            switch self {
            case .routeParameterSchema: return "route"
            case .actionInputSchema, .actionOutputSchema: return "action"
            case .toolInputSchema, .toolOutputSchema: return "tool"
            }
        }

        var propertyName: String {
            switch self {
            case .routeParameterSchema: return "parameterSchema"
            case .actionInputSchema, .toolInputSchema: return "inputSchema"
            case .actionOutputSchema, .toolOutputSchema: return "outputSchema"
            }
        }
    }

    private func makeDocument() throws -> HanlinJSONSchemaDocument {
        let provider = try HanlinProviderInstanceID(validating: "native.app.com.example.transit")
        return try HanlinJSONSchemaDocument(
            dialect: .draft2020_12,
            root: .object([
                "type": .string("object"),
                "properties": .object(["stop": .object(["type": .string("string")])]),
                "required": .array([.string("stop")]),
                "additionalProperties": .bool(false)
            ]),
            contentHash: String(repeating: "c", count: 64),
            sourceProviderInstanceID: provider,
            findings: [
                HanlinSchemaFinding(
                    severity: .warning,
                    keyword: "properties",
                    path: "/properties/stop",
                    message: "Preserve the provider finding."
                )
            ]
        )
    }

    private func encodedOwner(document: HanlinJSONSchemaDocument, slot: DocumentSlot) throws -> [String: Any] {
        let title = try ContractFixtures.localized("Shape")
        switch slot {
        case .routeParameterSchema:
            let route = HanlinRouteDescriptor(
                id: try HanlinRouteID(validating: "details"),
                title: title,
                parameterSchema: document
            )
            return try encodedObject(route)
        case .actionInputSchema, .actionOutputSchema:
            let action = HanlinActionDescriptor(
                id: try HanlinActionID(validating: "refresh"),
                title: title,
                inputSchema: document,
                outputSchema: document,
                risk: .read
            )
            return try encodedObject(action)
        case .toolInputSchema, .toolOutputSchema:
            let descriptor = try ContractFixtures.descriptor()
            let source = try #require(descriptor.tools.first)
            let tool = HanlinToolDescriptor(
                logicalID: source.logicalID,
                descriptorRevision: source.descriptorRevision,
                owner: source.owner,
                title: title,
                summary: source.summary,
                inputSchema: document,
                outputSchema: document,
                capabilities: source.capabilities,
                risk: source.risk,
                presentation: source.presentation
            )
            return try encodedObject(tool)
        }
    }

    private func schemaDefinitions() throws -> [String: [String: Any]] {
        let schema = try object(HanlinManifestSchema.data())
        return try #require(schema["$defs"] as? [String: [String: Any]])
    }

    private func properties(_ schema: [String: Any]) throws -> [String: [String: Any]] {
        try #require(schema["properties"] as? [String: [String: Any]])
    }

    private func encodedObject<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try object(data)
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
