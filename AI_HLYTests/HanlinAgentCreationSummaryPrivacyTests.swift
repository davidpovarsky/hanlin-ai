import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinAgentCreationSummaryPrivacyTests {
    private func review(profile: HanlinAgentProfile,
        explanation: String = "",
        findings: [HanlinAgentAuthoringReport.Finding] = [],
        missing: [HanlinAgentComponentProposal] = []) -> HanlinGeneratedAgentDraftReview {
        .init(proposal: .init(profile: profile, explanation: explanation, missingComponents: missing),
            report: .init(checkedAt: Date(timeIntervalSince1970: 12345), findings: findings),
            source: .init(conversationID: UUID(), responseRowID: UUID(), uiRunID: UUID(),
                canonicalRunID: nil, model: .init(provider: "creator-fixture", modelID: "creator-model")))
    }

    private func finding(reference: String, explanation: String,
        state: HanlinAgentAuthoringReport.Finding.State = .requiresRuntimeCheck)
        -> HanlinAgentAuthoringReport.Finding {
        .init(field: "home", reference: reference, source: "recorded-catalog",
            state: state, explanation: explanation)
    }

    private func displayedStrings(_ summary: HanlinAgentCreationReviewProjection.Summary) -> [String] {
        [summary.name, summary.modelID, summary.explanation]
            + summary.findings.flatMap { [$0.title, $0.explanation] }
            + summary.missingComponents.flatMap { [$0.title, $0.explanation] }
    }

    @Test(arguments: ["home", "workflow"])
    func masksKnownCredentialsInEveryOriginalInlineField(_ location: String) throws {
        let credential = "fixture-inline-only-credential-80b7"
        let echo = "Public label: " + credential
        var profile = HanlinAgentProfile(name: echo,
            model: .init(provider: "fixture", modelID: echo))
        switch location {
        case "home":
            profile.home.content = .object(["access_token": .string(credential)])
        case "workflow":
            profile.workflows = [.init(title: "Original workflow",
                defaultInputs: ["nested": .object(["password": .string(credential)])])]
        default:
            Issue.record("Unknown original credential fixture")
            return
        }
        let kind = try #require(HanlinAgentComponentProposal.Kind.allCases.first)
        let original = review(profile: profile, explanation: echo,
            findings: [finding(reference: echo, explanation: echo)],
            missing: [.init(kind: kind, title: echo, explanation: echo)])
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        let values = displayedStrings(projection.summary)

        #expect(values.count == 7)
        for value in values {
            #expect(!value.contains(credential))
            #expect(value.contains("<redacted>"))
            #expect(value.hasPrefix("Public label: "))
        }
        #expect(projection.review == original)
        #expect(original.proposal.profile == profile)
        #expect(original.proposal.explanation.utf8.elementsEqual(echo.utf8))
        #expect(original.report.findings[0].reference.utf8.elementsEqual(echo.utf8))
        #expect(original.proposal.missingComponents[0].explanation.utf8.elementsEqual(echo.utf8))
    }

    @Test(arguments: [
        "PUBLIC: Bearer fixture-inline-transport-token",
        "PUBLIC: access_token=fixture-inline-transport-token",
        "PUBLIC: https://example.invalid/?signature=fixture-inline-transport-token"
    ])
    func usesOriginalSDKRedactionForSensitiveTextWithoutProfileCredentials(_ text: String) throws {
        let profile = HanlinAgentProfile(name: text,
            model: .init(provider: "fixture", modelID: text))
        let kind = try #require(HanlinAgentComponentProposal.Kind.allCases.first)
        let original = review(profile: profile, explanation: text,
            findings: [finding(reference: text, explanation: text)],
            missing: [.init(kind: kind, title: text, explanation: text)])
        let projection = try HanlinAgentCreationReviewProjection(review: original)

        for value in displayedStrings(projection.summary) {
            #expect(!value.contains("fixture-inline-transport-token"))
            #expect(value.hasPrefix("PUBLIC: "))
        }
        #expect(projection.review == original)
        #expect(original.proposal.profile.name.utf8.elementsEqual(text.utf8))
        #expect(original.proposal.profile.model.modelID.utf8.elementsEqual(text.utf8))
    }

    @Test(arguments: [
        "עברית **literal** <b>text</b> [reference](example.invalid)",
        "e\u{301} / é 👩🏽‍💻",
        "\tline one\r\nline two\n ",
        "{not JSON}",
        ""
    ])
    func preservesOrdinaryInlineTextAsExactUTF8(_ text: String) throws {
        let profile = HanlinAgentProfile(name: text,
            model: .init(provider: "fixture", modelID: text))
        let kind = try #require(HanlinAgentComponentProposal.Kind.allCases.first)
        let original = review(profile: profile, explanation: text,
            findings: [finding(reference: text, explanation: text)],
            missing: [.init(kind: kind, title: text, explanation: text)])
        let summary = try HanlinAgentCreationReviewProjection(review: original).summary

        #expect(displayedStrings(summary).count == 7)
        for value in displayedStrings(summary) {
            #expect(value.utf8.elementsEqual(text.utf8))
        }
    }

    @Test func preservesOriginalFindingAndProposalOrderIncludingDuplicates() throws {
        let first = finding(reference: "same", explanation: "first", state: .declared)
        let second = finding(reference: "second", explanation: "second", state: .invalid)
        let third = finding(reference: "third", explanation: "third", state: .requiresRuntimeCheck)
        let findings = [first, second, first, third]
        var missing = Array(HanlinAgentComponentProposal.Kind.allCases.reversed()).enumerated().map {
            HanlinAgentComponentProposal(kind: $0.element,
                title: "proposal-\($0.offset)", explanation: $0.element.rawValue)
        }
        let repeated = try #require(missing.first)
        missing.append(repeated)
        let original = review(profile: .init(name: "Fixture",
            model: .init(provider: "fixture", modelID: "model")), findings: findings, missing: missing)
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        let summary = projection.summary

        #expect(summary.findings.map(\.title) == findings.map(\.reference))
        #expect(summary.findings.map(\.explanation) == findings.map(\.explanation))
        #expect(summary.missingComponents.map(\.title) == missing.map(\.title))
        #expect(summary.missingComponents.map(\.explanation) == missing.map(\.explanation))
        #expect(projection.review.report.findings == findings)
        #expect(projection.review.proposal.missingComponents == missing)
    }

    @Test(arguments: [
        HanlinAgentAuthoringReport.Finding.State.declared,
        .requiresRuntimeCheck, .unavailable, .invalid, .unsupported
    ])
    func leavesOriginalReportDraftAndProvenanceAuthoritative(_ state: HanlinAgentAuthoringReport.Finding.State) throws {
        let profile = HanlinAgentProfile(name: "Original draft", instructions: "Original instructions",
            model: .init(provider: "fixture", modelID: "model"))
        let original = review(profile: profile, explanation: "Recorded proposal",
            findings: [finding(reference: "recorded-reference", explanation: "Recorded explanation", state: state)])
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        _ = projection.summary

        #expect(projection.review == original)
        #expect(projection.review.proposal.profile == profile)
        #expect(projection.review.report.canSave == original.report.canSave)
        #expect(projection.review.report.checkedAt == Date(timeIntervalSince1970: 12345))
        #expect(projection.review.source == original.source)
        #expect(projection.review.source.canonicalRunID == nil)
        #expect(projection.review.source.model != projection.profile.model)
    }

    @Test func emptyInlineCollectionsDoNotInventFindingsOrProposals() throws {
        let original = review(profile: .init(name: "Original",
            model: .init(provider: "fixture", modelID: "model")))
        let projection = try HanlinAgentCreationReviewProjection(review: original)
        let summary = projection.summary

        #expect(summary.explanation.isEmpty)
        #expect(summary.findings.isEmpty)
        #expect(summary.missingComponents.isEmpty)
        #expect(projection.review == original)
        #expect(projection.review.report.canSave == original.report.canSave)
    }

    @Test(arguments: ["infinity", "-infinity", "nan"])
    func unavailableDisplayNeverFallsBackToRawProposal(_ kind: String) {
        let value: Double
        switch kind {
        case "infinity": value = .infinity
        case "-infinity": value = -.infinity
        case "nan": value = .nan
        default:
            Issue.record("Unknown original encoding failure fixture")
            return
        }
        var profile = HanlinAgentProfile(name: "Original retained draft",
            model: .init(provider: "fixture", modelID: "model"))
        profile.home.content = .number(value)
        let original = review(profile: profile, explanation: "Retained original explanation")
        let summary = try? HanlinAgentCreationReviewProjection(review: original).summary

        #expect(summary == nil)
        #expect(original.proposal.profile.name == "Original retained draft")
        #expect(original.proposal.explanation == "Retained original explanation")
        if case let .number(retained) = original.proposal.profile.home.content {
            #expect(retained.bitPattern == value.bitPattern)
        } else {
            Issue.record("Display preparation replaced the original profile value")
        }
        #expect(original.report.findings.isEmpty)
        #expect(original.report.canSave)
    }

    @Test(arguments: ["nested-array", "second-workflow", "encoded-sensitive-key"])
    func workflowDefaultCredentialsKeepOriginalSemanticKeys(_ shape: String) throws {
        let credential = "fixture-workflow-natural-credential-41e8"
        let echo = "Original label: " + credential
        let nested: HanlinJSONValue
        switch shape {
        case "nested-array":
            nested = .array([.object(["password": .string(credential)])])
        case "second-workflow":
            nested = .object(["password": .string(credential)])
        case "encoded-sensitive-key":
            nested = .object(["access%5Ftoken": .string(credential)])
        default:
            Issue.record("Unknown workflow default fixture")
            return
        }
        var profile = HanlinAgentProfile(name: echo,
            model: .init(provider: "fixture", modelID: echo))
        profile.workflows = [.init(title: "Original workflow",
            defaultInputs: ["settings": nested])]
        if shape == "second-workflow" {
            profile.workflows.insert(.init(title: "Earlier ordinary workflow",
                defaultInputs: ["label": .string("Keep this exact value")]), at: 0)
        }
        let kind = try #require(HanlinAgentComponentProposal.Kind.allCases.first)
        let original = review(profile: profile, explanation: echo,
            findings: [finding(reference: echo, explanation: echo)],
            missing: [.init(kind: kind, title: echo, explanation: echo)])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let originalBytes = try encoder.encode(original)
        let projection = try HanlinAgentCreationReviewProjection(review: original)

        let values = displayedStrings(projection.summary)
        #expect(values.count == 7)
        for value in values {
            #expect(value == "Original label: <redacted>")
        }
        #expect(projection.review == original)
        #expect(projection.review.proposal.profile.workflows == profile.workflows)
        #expect(try encoder.encode(projection.review) == originalBytes)
        #expect(original.proposal.profile.name.utf8.elementsEqual(echo.utf8))
    }

    @Test func ordinaryWorkflowDefaultsKeepExactInlineBytes() throws {
        let text = "עברית e\u{301} / é **literal** <value>"
        var profile = HanlinAgentProfile(name: text,
            model: .init(provider: "fixture", modelID: text))
        profile.workflows = [.init(title: "Ordinary workflow",
            defaultInputs: ["settings": .array([.object([
                "label": .string(text), "type": .string("object"), "value": .string(text)
            ])])])]
        let kind = try #require(HanlinAgentComponentProposal.Kind.allCases.first)
        let original = review(profile: profile, explanation: text,
            findings: [finding(reference: text, explanation: text)],
            missing: [.init(kind: kind, title: text, explanation: text)])
        let projection = try HanlinAgentCreationReviewProjection(review: original)

        for value in displayedStrings(projection.summary) {
            #expect(value.utf8.elementsEqual(text.utf8))
        }
        #expect(projection.review == original)
        #expect(projection.profile.workflows == profile.workflows)
    }
}
