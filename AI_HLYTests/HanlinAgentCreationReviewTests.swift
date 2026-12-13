import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinAgentCreationReviewTests {
    private func review(profile: HanlinAgentProfile? = nil,
        findings: [HanlinAgentAuthoringReport.Finding] = [],
        missing: [HanlinAgentComponentProposal] = [],
        canonicalRunID: UUID? = nil) -> HanlinGeneratedAgentDraftReview {
        .init(
            proposal: .init(profile: profile ?? .init(name: "סוכן בדיקה",
                model: .init(provider: "fixture-provider", modelID: "fixture-model")),
                explanation: "**literal proposal**", missingComponents: missing),
            report: .init(checkedAt: Date(timeIntervalSince1970: 12345), findings: findings),
            source: .init(conversationID: UUID(), responseRowID: UUID(), uiRunID: UUID(),
                canonicalRunID: canonicalRunID,
                model: .init(provider: "creator-provider", modelID: "creator-model")))
    }

    @Test(arguments: [
        HanlinAgentAuthoringReport.Finding.State.declared,
        .requiresRuntimeCheck, .unavailable, .invalid, .unsupported
    ])
    func preservesRecordedFindingStateAndProvenance(_ state: HanlinAgentAuthoringReport.Finding.State) throws {
        let finding = HanlinAgentAuthoringReport.Finding(field: "tools[0]",
            reference: "fixture-capability", source: "original-catalog-snapshot",
            state: state, explanation: "Recorded finding, not a new check")
        let original = review(findings: [finding])
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        #expect(projection.review == original)
        #expect(projection.findingGroups.count == 1)
        #expect(projection.findingGroups[0].state == state)
        #expect(projection.findingGroups[0].findings == [finding])
        #expect(projection.review.report.canSave == original.report.canSave)
        #expect(projection.review.report.checkedAt == Date(timeIntervalSince1970: 12345))
        #expect(projection.review.source.canonicalRunID == nil)
        #expect(projection.review.source.model != projection.profile.model)
    }

    @Test func keepsDuplicateFindingsAndEveryMissingComponentKind() throws {
        let same = HanlinAgentAuthoringReport.Finding(field: "home",
            reference: "same-reference", source: "original-source", state: .requiresRuntimeCheck,
            explanation: "Must be checked by the real host")
        let missing = HanlinAgentComponentProposal.Kind.allCases.map {
            HanlinAgentComponentProposal(kind: $0, title: $0.rawValue, explanation: "Not installed")
        }
        let original = review(findings: [same, same], missing: missing)
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        #expect(projection.findingGroups[0].findings == [same, same])
        #expect(projection.missingGroups.map(\.kind) == HanlinAgentComponentProposal.Kind.allCases)
        #expect(projection.missingGroups.flatMap(\.proposals) == missing)
        #expect(projection.review.proposal.profile == original.proposal.profile)
    }

    @Test func emptyReportDoesNotInventRuntimeEvidenceOrRunIdentity() throws {
        let original = review()
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        #expect(projection.findingGroups.isEmpty)
        #expect(projection.missingGroups.isEmpty)
        #expect(projection.review.source.canonicalRunID == nil)
        #expect(projection.review.source.uiRunID == original.source.uiRunID)
        #expect(projection.review.report == original.report)
    }

    @Test func originalPrivacyRedactsConfigurationAndEchoWithoutMutatingDraft() throws {
        let credential = "fixture-only-credential-28d7b319"
        var profile = HanlinAgentProfile(name: "Fixture", instructions: "Echo: " + credential,
            model: .init(provider: "fixture", modelID: "model"))
        profile.home = .init(kind: .openUI, content: .object([
            "access_token": .string(credential), "title": .string("כותרת")
        ]))
        let original = review(profile: profile)
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        #expect(projection.review == original)
        #expect(original.proposal.profile.home == profile.home)
        #expect(projection.profile.home.content != profile.home.content)
        #expect(!projection.text(profile.instructions).contains(credential))
        #expect(!projection.text(credential).contains(credential))
        let displayed = try projection.json(projection.profile.home.content)
        #expect(!displayed.contains(credential))
        #expect(displayed.contains("כותרת"))
        #expect(displayed.contains("<redacted>"))
    }

    @Test func originalPrivacyRedactsNestedWorkflowValuesInDefinitionDetails() throws {
        let credential = "fixture-workflow-only-secret-cae31"
        var profile = HanlinAgentProfile(name: "Fixture",
            model: .init(provider: "fixture", modelID: "model"))
        profile.workflows = [.init(title: "Workflow", defaultInputs: [
            "password": .string(credential), "safe": .integer(Int64.max)
        ], outputs: ["token": .literal(.string(credential)), "safe": .reference("/inputs/safe")])]
        let original = review(profile: profile)
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        let displayed = try projection.json(projection.profile.workflows[0])
        #expect(!displayed.contains(credential))
        #expect(displayed.contains("<redacted>"))
        #expect(projection.profile.workflows[0].outputs["safe"] == .reference("/inputs/safe"))
        #expect(original.proposal.profile.workflows[0] == profile.workflows[0])
    }


    @Test func workflowCredentialsCannotEchoThroughOrdinaryReviewFields() throws {
        let credential = "fixture-workflow-echo-secret-898298ed"
        var profile = HanlinAgentProfile(name: "Fixture",
            instructions: "Instructions echo: " + credential,
            model: .init(provider: "fixture", modelID: "model"))
        profile.summary = "Summary echo: " + credential
        profile.workflows = [.init(title: "Workflow", defaultInputs: [
            "access_token": .string(credential), "safe": .integer(Int64.max)
        ], outputs: ["note": .template("Output echo: " + credential)])]
        let finding = HanlinAgentAuthoringReport.Finding(field: "workflows[0]",
            reference: "fixture-workflow", source: "recorded-source",
            state: .requiresRuntimeCheck, explanation: "Finding echo: " + credential)
        let original = review(profile: profile, findings: [finding])
        let projection = try HanlinAgentCreationReviewProjection(review: original)

        #expect(!projection.text(profile.summary).contains(credential))
        #expect(!projection.text(profile.instructions).contains(credential))
        #expect(!projection.text(finding.explanation).contains(credential))
        #expect(!(try projection.json(projection.profile.workflows[0])).contains(credential))
        #expect(!(try projection.json(projection.profile)).contains(credential))
        #expect(projection.review == original)
        #expect(original.proposal.profile.summary.utf8.elementsEqual(profile.summary.utf8))
        #expect(original.proposal.profile.workflows[0].defaultInputs["access_token"] == .string(credential))
        #expect(original.report.findings == [finding])
    }

    @Test func literalTextAndNaturalJSONKeepUnicodeAndIntegerPrecision() throws {
        let projection = try HanlinAgentCreationReviewProjection(review: review())
        let text = "**כותרת** <b>טקסט</b> [reference](example.invalid)"
        #expect(projection.text(text) == text)
        let value = HanlinJSONValue.object([
            "count": .integer(Int64.max), "label": .string("עברית"), "enabled": .bool(false)
        ])
        let displayed = try projection.json(value)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(Data(displayed.utf8), limits: .unbounded) == value)
    }

    @Test func displayPreparationFailureDoesNotReplaceOriginalReportOrDraft() {
        var profile = HanlinAgentProfile(name: "Retain original",
            model: .init(provider: "fixture", modelID: "model"))
        profile.home.content = .number(.infinity)
        let original = review(profile: profile)
        #expect(throws: (any Error).self) {
            _ = try HanlinAgentCreationReviewProjection(review: original)
        }
        #expect(original.proposal.profile.home.content == .number(.infinity))
        #expect(original.report.findings.isEmpty)
        #expect(original.report.canSave)
    }
}
