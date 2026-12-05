import Foundation
import HanlinSkillFormat
import Testing
#if HANLIN_SKILL_IMPORT_PREVIEW_COMPONENT
@testable import SkillImportPreviewComponent
#else
@testable import AI_Hanlin
#endif

@Suite("Skill import requirements preview")
struct SkillImportRequirementsSummaryTests {
    @Test
    func declaredRequirementsCompatibilityAndInvocationKeepOriginalNodes() throws {
        let document = try parse("""
        requires:
          anyBins: [node, python]
          npm: ["@scope/pkg@^2"]
          env: [API_TOKEN]
        compatibility: "iOS; native engine required"
        user-invocable: false
        disable-model-invocation: true
        metadata:
          openclaw:
            requires:
              bins: [node]
            os: [darwin]
            install:
              - kind: node
                package: "example@1.0.0"
          clawdbot:
            requires:
              anyBins: [node, python]
        """)
        let summary = SkillImportRequirementsSummary(document: document, actionRoutes: [])
        #expect(summary.hasOriginalDocument)
        #expect(summary.requirements.count == 1)
        #expect(summary.requirements.first?.value == document.root["requires"])
        #expect(summary.compatibility.first?.value == document.root["compatibility"])
        #expect(summary.invocation.map(\.fieldPath) == ["user-invocable", "disable-model-invocation"])
        #expect(summary.invocation[0].kind == .manualInvocation)
        #expect(summary.invocation[0].value == document.root["user-invocable"])
        #expect(summary.invocation[1].kind == .modelInvocation)
        #expect(summary.invocation[1].value == document.root["disable-model-invocation"])
        #expect(summary.runtimeMetadata.map(\.fieldPath) == ["metadata.openclaw", "metadata.clawdbot"])
        #expect(summary.runtimeMetadata[0].value == document.metadata?["openclaw"])
        #expect(summary.runtimeMetadata[1].value == document.metadata?["clawdbot"])
        #expect(summary.findings == document.findings)
    }

    @Test(arguments: [false, true])
    func absentDeclarationsDoNotCreatePolicyOrReadiness(_ hasDocument: Bool) throws {
        let document = hasDocument ? try parse("") : nil
        let summary = SkillImportRequirementsSummary(document: document, actionRoutes: [])
        #expect(summary.hasOriginalDocument == hasDocument)
        #expect(summary.requirements.isEmpty)
        #expect(summary.compatibility.isEmpty)
        #expect(summary.invocation.isEmpty)
        #expect(summary.runtimeMetadata.isEmpty)
        #expect(summary.actionRoutes.isEmpty)
        #expect(summary.findings.isEmpty)
    }

    @Test
    func upstreamMetadataStringAndQuotedPolicyStayUninterpreted() throws {
        let document = try parse("""
        metadata: '{"openclaw":{"requires":{"bins":["node"]},"install":[{"kind":"node","package":"pkg@1"}]}}'
        user-invocable: "false"
        disable-model-invocation: "true"
        """)
        let summary = SkillImportRequirementsSummary(document: document, actionRoutes: [])
        #expect(summary.runtimeMetadata.count == 1)
        #expect(summary.runtimeMetadata[0].fieldPath == "metadata")
        #expect(summary.runtimeMetadata[0].value == document.metadata)
        #expect(summary.runtimeMetadata[0].value.mapping == nil)
        #expect(summary.runtimeMetadata[0].value.stringValue?.hasPrefix("{") == true)
        #expect(summary.invocation[0].value.stringValue == "false")
        #expect(summary.invocation[0].value.booleanValue == nil)
        #expect(summary.invocation[1].value.stringValue == "true")
        #expect(summary.invocation[1].value.booleanValue == nil)
    }

    @Test
    func taggedValuesAndDistinctUnicodeSpellingsRemainExact() throws {
        let document = try parse("""
        requires: !custom
          literals: ["é", "e\u{301}", "", false, "false", 7]
          nested:
            - !vendor [a, b]
        """)
        let summary = SkillImportRequirementsSummary(document: document, actionRoutes: [])
        let declaration = try #require(summary.requirements.first)
        #expect(declaration.value == document.root["requires"])
        guard case .mapping(let tag, _) = declaration.value else {
            Issue.record("Expected original tagged mapping")
            return
        }
        #expect(tag.rawValue == "!custom")
        let values = try #require(declaration.value["literals"]?.sequence)
        #expect(values.count == 6)
        #expect(Data(try #require(values[0].stringValue).utf8) == Data("é".utf8))
        #expect(Data(try #require(values[1].stringValue).utf8) == Data("e\u{301}".utf8))
        #expect(Data(try #require(values[0].stringValue).utf8) != Data(try #require(values[1].stringValue).utf8))
        #expect(values[2].stringValue == "")
        #expect(values[3].booleanValue == false)
        #expect(values[4].booleanValue == nil)
        #expect(values[4].stringValue == "false")
        #expect(values[5].scalar?.tag.rawValue == "tag:yaml.org,2002:int")
    }

    @Test
    func originalParserFindingsRemainVisible() throws {
        let document = try parse("compatibility: 123")
        let summary = SkillImportRequirementsSummary(document: document, actionRoutes: [])
        #expect(summary.findings == document.findings)
        #expect(summary.findings.contains { $0.code == "compatibility-type" })
        #expect(summary.compatibility.first?.value == document.root["compatibility"])
        #expect(summary.compatibility.first?.value.scalar?.text == "123")
    }

    @Test
    func suppliedRouteHintsPreserveOrderAndAreNeverRecomputed() throws {
        let routes: [SkillImportRequirementsSummary.ActionRoute] = [
            .init(relativePath: "scripts/é.py", suggestedEngineID: "hanlin.future"),
            .init(relativePath: "scripts/e\u{301}.py", suggestedEngineID: "hanlin.ios-system"),
            .init(relativePath: "assets/not-a-script.data", suggestedEngineID: "hanlin.node")
        ]
        let summary = SkillImportRequirementsSummary(document: try parse(""), actionRoutes: routes)
        #expect(summary.actionRoutes.count == routes.count)
        for (actual, expected) in zip(summary.actionRoutes, routes) {
            #expect(Data(actual.relativePath.utf8) == Data(expected.relativePath.utf8))
            #expect(actual.suggestedEngineID == expected.suggestedEngineID)
        }
    }

    private func parse(_ declarations: String) throws -> SkillMarkdownDocument {
        try SkillDocumentParser.parse(Data("""
        ---
        name: preview-fixture
        description: Original import preview acceptance fixture.
        \(declarations)
        ---

        Instruction-only content remains installable.
        """.utf8))
    }
}
