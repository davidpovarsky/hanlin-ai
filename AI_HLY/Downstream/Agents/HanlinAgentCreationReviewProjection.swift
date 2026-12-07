import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// A read-only presentation of the original generated review. The report remains
/// the recorded authority; preparing display text does not revalidate or apply it.
@MainActor
struct HanlinAgentCreationReviewProjection {
    struct FindingGroup: Identifiable {
        let state: HanlinAgentAuthoringReport.Finding.State
        let findings: [HanlinAgentAuthoringReport.Finding]
        var id: String { state.rawValue }
    }

    struct MissingGroup: Identifiable {
        let kind: HanlinAgentComponentProposal.Kind
        let proposals: [HanlinAgentComponentProposal]
        var id: String { kind.rawValue }
    }

    struct Summary {
        struct Item {
            let title: String
            let explanation: String
        }

        let name: String
        let modelID: String
        let explanation: String
        let findings: [Item]
        let missingComponents: [Item]
    }

    let review: HanlinGeneratedAgentDraftReview
    let profile: HanlinAgentProfile
    let findingGroups: [FindingGroup]
    let missingGroups: [MissingGroup]
    private let credentials: Set<String>

    init(review: HanlinGeneratedAgentDraftReview) throws {
        self.review = review
        // These are the existing creator/SDK display redactors, never a new
        // credential detector, validation policy, or persistent profile writer.
        // Keep the original Codable scan for structured profile fields.
        // HanlinJSONValue objects use key/value records in that representation;
        // workflow defaults also need the natural JSON boundary used for home
        // and tool configurations so their semantic field names stay visible.
        let originalProfile = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(review.proposal.profile), options: [.fragmentsAllowed])
        var knownCredentials = try HanlinAgentCreatorPrivacy.configurationCredentials(in: review.proposal.profile)
            .union(AgentDiagnosticsRedactor.credentials(in: originalProfile))
        for workflow in review.proposal.profile.workflows {
            let defaults = HanlinJSONValue.object(
                try .init(uniqueMembers: workflow.defaultInputs.map { ($0.key, $0.value) }))
            let natural = try JSONSerialization.jsonObject(
                with: defaults.canonicalJSONData(limits: .unbounded), options: [.fragmentsAllowed])
            knownCredentials.formUnion(AgentDiagnosticsRedactor.credentials(in: natural))
        }
        credentials = knownCredentials
        profile = try HanlinAgentCreatorPrivacy.profileTemplate(review.proposal.profile)
        let states: [HanlinAgentAuthoringReport.Finding.State] = [
            .unavailable, .invalid, .unsupported, .requiresRuntimeCheck, .declared
        ]
        findingGroups = states.compactMap { state in
            let findings = review.report.findings.filter { $0.state == state }
            return findings.isEmpty ? nil : FindingGroup(state: state, findings: findings)
        }
        missingGroups = HanlinAgentComponentProposal.Kind.allCases.compactMap { kind in
            let proposals = review.proposal.missingComponents.filter { $0.kind == kind }
            return proposals.isEmpty ? nil : MissingGroup(kind: kind, proposals: proposals)
        }
    }

    /// The compact surface uses the same display policy as the full review.
    /// Preserve recorded order and duplicates; the original review still owns
    /// every finding, proposal and the draft passed to the caller.
    var summary: Summary {
        Summary(
            name: text(profile.name),
            modelID: text(profile.model.modelID),
            explanation: text(review.proposal.explanation),
            findings: review.report.findings.map {
                Summary.Item(title: text($0.reference), explanation: text($0.explanation))
            },
            missingComponents: review.proposal.missingComponents.map {
                Summary.Item(title: text($0.title), explanation: text($0.explanation))
            })
    }

    /// Model-generated and imported strings are displayed literally after the
    /// original SDK redactor also masks known values echoed outside their field.
    func text(_ value: String) -> String {
        let sanitized = AgentDiagnosticsRedactor.sanitize(value)
        return AgentDiagnosticsRedactor.redactKnownCredentials(in: sanitized, credentials: credentials) as? String
            ?? "<redacted>"
    }

    func json(_ value: HanlinJSONValue) throws -> String {
        let safe = try HanlinAgentCreatorPrivacy.safeValue(value)
        return try displayJSON(safe.canonicalJSONData(limits: .unbounded))
    }

    func json<Value: Encodable>(_ value: Value) throws -> String {
        // Preserve the original Codable representation for structured contracts.
        try displayJSON(JSONEncoder().encode(value))
    }

    private func displayJSON(_ data: Data) throws -> String {
        let original = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        let sanitized = AgentDiagnosticsRedactor.sanitizeJSONObject(original)
        let safe = AgentDiagnosticsRedactor.redactKnownCredentials(in: sanitized, credentials: credentials)
        let output = try JSONSerialization.data(withJSONObject: safe,
            options: [.fragmentsAllowed, .prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: output, as: UTF8.self)
    }
}
