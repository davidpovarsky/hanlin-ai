import Foundation
import Testing
import HanlinPlatformContracts

struct HanlinJSONSchemaDocumentCodableValidationTests {
    @Test(arguments: [
        "non-object-root",
        "non-string-declaration",
        "conflicting-declaration",
        "short-content-hash",
        "uppercase-content-hash"
    ])
    func typedDecodingAppliesExistingDocumentInvariants(_ name: String) throws {
        let fixture: (root: HanlinJSONValue, contentHash: String?)
        switch name {
        case "non-object-root":
            fixture = (.array([]), nil)
        case "non-string-declaration":
            fixture = (.object(["$schema": .integer(1)]), nil)
        case "conflicting-declaration":
            fixture = (
                .object(["$schema": .string("https://json-schema.org/draft/2019-09/schema")]),
                nil
            )
        case "short-content-hash":
            fixture = (.object(["type": .string("object")]), "a")
        case "uppercase-content-hash":
            fixture = (
                .object(["type": .string("object")]),
                String(repeating: "A", count: 64)
            )
        default:
            Issue.record("Unexpected fixed fixture name")
            return
        }
        let data = try JSONEncoder().encode(TaggedSchemaEnvelope(
            dialect: .draft2020_12,
            root: fixture.root,
            contentHash: fixture.contentHash,
            sourceProviderInstanceID: nil,
            findings: []
        ))

        #expect(throws: HanlinContractError.self) {
            try JSONDecoder().decode(HanlinJSONSchemaDocument.self, from: data)
        }
    }

    @Test
    func typedDecodingAddsTheMissingDeclarationThroughTheExistingInitializer() throws {
        let root = HanlinJSONValue.object([
            "type": .string("object"),
            "futureKeyword": .string("retained")
        ])
        let data = try JSONEncoder().encode(TaggedSchemaEnvelope(
            dialect: .draft2020_12,
            root: root,
            contentHash: nil,
            sourceProviderInstanceID: nil,
            findings: []
        ))
        let decoded = try JSONDecoder().decode(HanlinJSONSchemaDocument.self, from: data)
        let expected = try HanlinJSONSchemaDocument(dialect: .draft2020_12, root: root)

        #expect(decoded == expected)
        guard case let .object(members) = decoded.root else {
            Issue.record("Validated document root was not an object")
            return
        }
        #expect(members["$schema"] == .string(HanlinSchemaDialect.draft2020_12.rawValue))
    }

    @Test
    func validTaggedEnvelopeRetainsItsBytesAndOpaqueSchemaKeywords() throws {
        let provider = try HanlinProviderInstanceID(validating: "native.app.com.example.transit")
        let root = HanlinJSONValue.object([
            "$schema": .string(HanlinSchemaDialect.draft2020_12.rawValue),
            "type": .string("object"),
            "futureSecurityKeyword": .object(["mode": .string("strict")]),
            "unevaluatedProperties": .bool(false)
        ])
        let contentHash = String(repeating: "a", count: 64)
        let findings = [HanlinSchemaFinding(
            severity: .warning,
            keyword: "futureSecurityKeyword",
            path: "/futureSecurityKeyword",
            message: "Caller-provided annotation"
        )]
        let envelope = TaggedSchemaEnvelope(
            dialect: .draft2020_12,
            root: root,
            contentHash: contentHash,
            sourceProviderInstanceID: provider,
            findings: findings
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        let decoded = try JSONDecoder().decode(HanlinJSONSchemaDocument.self, from: data)
        let expected = try HanlinJSONSchemaDocument(
            dialect: .draft2020_12,
            root: root,
            contentHash: contentHash,
            sourceProviderInstanceID: provider,
            findings: findings
        )

        #expect(decoded == expected)
        #expect(try encoder.encode(decoded) == data)
    }
}

private struct TaggedSchemaEnvelope: Encodable {
    let dialect: HanlinSchemaDialect
    let root: HanlinJSONValue
    let contentHash: String?
    let sourceProviderInstanceID: HanlinProviderInstanceID?
    let findings: [HanlinSchemaFinding]
}
