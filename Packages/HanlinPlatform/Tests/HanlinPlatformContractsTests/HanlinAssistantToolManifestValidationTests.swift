import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Assistant tool metadata in explicit manifest validation")
struct HanlinAssistantToolManifestValidationTests {
    enum InvalidMetadata: CaseIterable {
        case emptyActions
        case duplicateActionID
    }

    @Test(arguments: InvalidMetadata.allCases)
    func explicitManifestValidationDelegatesAssistantMetadata(_ invalid: InvalidMetadata) throws {
        var declaration = try validDeclaration()
        let expected: HanlinContractError
        switch invalid {
        case .emptyActions:
            declaration.actions = []
            expected = .invalidSchema(
                reason: "assistantTool requires a title, summary and at least one action"
            )
        case .duplicateActionID:
            declaration.actions.append(declaration.actions[0])
            expected = .invalidSchema(
                reason: "assistantTool actions require unique valid IDs, a title, summary and a nonempty handler"
            )
        }
        #expect(throws: expected) {
            try declaration.validateDefinition()
        }

        let manifest = try descriptor(assistantTool: declaration)
        let encoded = try manifest.canonicalJSONData()
        // Raw Codable still transports the same metadata; validation is explicit.
        let decoded = try JSONDecoder().decode(HanlinAppDescriptor.self, from: encoded)
        #expect(decoded == manifest)
        let issue = HanlinManifestIssue(
            code: .invalidSchema,
            path: "entryPoints[0].assistantTool",
            message: expected.localizedDescription
        )
        #expect(throws: HanlinContractError.invalidManifest([issue])) {
            try manifest.validate()
        }
        #expect(throws: HanlinContractError.invalidManifest([issue])) {
            _ = try HanlinAppDescriptor.decodeAndValidate(encoded)
        }
    }

    @Test
    func validAndAbsentMetadataKeepTheirExistingWire() throws {
        let present = try validDeclaration()
        try present.validateDefinition()
        let controls: [HanlinAssistantToolDeclaration?] = [present, nil]
        for declaration in controls {
            let manifest = try descriptor(assistantTool: declaration)
            try manifest.validate()
            let encoded = try manifest.canonicalJSONData()
            let decoded = try HanlinAppDescriptor.decodeAndValidate(encoded)
            #expect(decoded == manifest)
            #expect(try decoded.canonicalJSONData() == encoded)
        }
    }

    private func validDeclaration() throws -> HanlinAssistantToolDeclaration {
        let schema = try HanlinJSONSchemaDocument(
            dialect: .draft2020_12,
            root: .object([
                "additionalProperties": .bool(false),
                "properties": .object([:]),
                "type": .string("object")
            ])
        )
        return HanlinAssistantToolDeclaration(
            title: "Fixture tool",
            summary: "A metadata-only validation fixture.",
            actions: [HanlinAssistantToolAction(
                id: "echo",
                title: "Echo",
                summary: "Returns the fixture value.",
                inputSchema: schema
            )]
        )
    }

    private func descriptor(
        assistantTool: HanlinAssistantToolDeclaration?
    ) throws -> HanlinAppDescriptor {
        let label = try LocalizedValue(["en": "Assistant metadata fixture"])
        return HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0),
            descriptorRevision: try HanlinDescriptorRevision(1),
            id: try HanlinAppID(validating: "com.hanlin.fixture.assistant"),
            name: label,
            summary: label,
            description: label,
            version: try HanlinPackageVersion(validating: "1.0.0"),
            apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "wrench"),
            category: .utilities,
            implementation: .native(
                moduleID: try HanlinModuleID(validating: "com.hanlin.fixture.assistant")
            ),
            entryPoints: [.init(
                kind: .assistantTool,
                handler: "assistant_tool.swift",
                allowedContexts: [.mainApplication],
                assistantTool: assistantTool
            )],
            authors: [.init(name: "Fixture")],
            distribution: .init(
                sourceVisible: true,
                sourceEditable: true,
                remoteUpdates: false,
                allowedModes: [.personalDevelopment]
            )
        )
    }
}
