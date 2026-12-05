import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Ephemeral selection and display only. AllModels and the original editor's
/// replaceDraft remain the profile and duplication authorities.
@MainActor
enum HanlinAgentTemplateSelection {
    enum Conflict: Error, Equatable {
        case templateUnavailable
        case templateChanged
        case destinationChanged
    }

    /// Swift String equality intentionally folds canonically equivalent Unicode.
    /// Original Codable bytes retain the exact text the user reviewed, including
    /// NFC/NFD differences. These bytes are never persisted or logged.
    struct Snapshot: Hashable, Sendable {
        let profile: HanlinAgentProfile
        private let encoded: Data

        init(_ profile: HanlinAgentProfile) throws {
            self.profile = profile
            encoded = try Self.bytes(profile)
        }

        func matches(_ profile: HanlinAgentProfile) throws -> Bool {
            encoded == (try Self.bytes(profile))
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.encoded == rhs.encoded }
        func hash(into hasher: inout Hasher) { hasher.combine(encoded) }

        private static func bytes(_ profile: HanlinAgentProfile) throws -> Data {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            // Do not validate an unfinished destination draft or use a redacted
            // export as its comparison baseline. This is the original Codable.
            return try encoder.encode(profile)
        }
    }

    struct Preview {
        let snapshot: Snapshot
        let profile: HanlinAgentProfile
        let name: String
        let summary: String
        let provider: String
        let modelID: String
        private let credentials: Set<String>
        private let searchFields: [String]

        @MainActor
        init(_ source: HanlinAgentProfile) throws {
            snapshot = try Snapshot(source)
            // Reuse the original creator/SDK privacy implementation. The raw
            // snapshot is used only for comparison and the original Apply path.
            let originalObject = try JSONSerialization.jsonObject(
                with: JSONEncoder().encode(source), options: [.fragmentsAllowed])
            let credentials = try HanlinAgentCreatorPrivacy.configurationCredentials(in: source)
                .union(AgentDiagnosticsRedactor.credentials(in: originalObject))
            let profile = try HanlinAgentCreatorPrivacy.profileTemplate(source)
            self.credentials = credentials
            self.profile = profile
            func display(_ value: String) -> String {
                let sanitized = AgentDiagnosticsRedactor.sanitize(value)
                return AgentDiagnosticsRedactor.redactKnownCredentials(
                    in: sanitized, credentials: credentials) as? String ?? "<redacted>"
            }
            name = display(profile.name)
            summary = display(profile.summary)
            provider = display(profile.model.provider)
            modelID = display(profile.model.modelID)
            searchFields = [name, summary, provider, modelID, source.id.uuidString]
                + profile.roles.map(display)
        }

        func matches(_ query: String) -> Bool {
            let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || searchFields.contains { $0.localizedStandardContains(query) }
        }

        func text(_ value: String) -> String {
            let sanitized = AgentDiagnosticsRedactor.sanitize(value)
            return AgentDiagnosticsRedactor.redactKnownCredentials(
                in: sanitized, credentials: credentials) as? String ?? "<redacted>"
        }

        /// Called only by the presented complete-configuration detail. Preserve
        /// the entire original Codable shape, with original privacy redaction.
        func configurationJSON() throws -> String {
            let data = try JSONEncoder().encode(profile)
            let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            let sanitized = AgentDiagnosticsRedactor.sanitizeJSONObject(object)
            let safe = AgentDiagnosticsRedactor.redactKnownCredentials(
                in: sanitized, credentials: credentials)
            let output = try JSONSerialization.data(withJSONObject: safe,
                options: [.fragmentsAllowed, .prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            return String(decoding: output, as: UTF8.self)
        }
    }

    struct Inventory {
        let profiles: [HanlinAgentProfile]
        let unavailableCount: Int
    }

    /// A presented, cancellable read of the caller's original rows. Failed reads
    /// are counted rather than silently becoming a successful empty library.
    /// There is no registry, persistence, migration or provider call here.
    static func readTemplates<Source>(_ sources: [Source],
        snapshot: (Source) throws -> HanlinAgentProfile?) async throws -> Inventory {
        var profiles: [HanlinAgentProfile] = []
        var unavailableCount = 0
        for source in sources {
            try Task.checkCancellation()
            do {
                if let value = try snapshot(source) { profiles.append(value) }
                else { unavailableCount += 1 }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                unavailableCount += 1
            }
            await Task.yield()
        }
        try Task.checkCancellation()
        return Inventory(profiles: profiles, unavailableCount: unavailableCount)
    }

    /// The caller reads the selected original row and destination binding afresh,
    /// then calls this and unchanged replaceDraft in one MainActor turn.
    /// Search, preview, refresh and cancellation never invoke the replacement.
    static func apply(template: Snapshot, destination: Snapshot,
                      currentTemplate: HanlinAgentProfile?,
                      currentDestination: HanlinAgentProfile,
                      replace: (HanlinAgentProfile) throws -> Void) throws {
        guard let currentTemplate else { throw Conflict.templateUnavailable }
        guard try template.matches(currentTemplate) else { throw Conflict.templateChanged }
        guard try destination.matches(currentDestination) else { throw Conflict.destinationChanged }
        try replace(template.profile)
    }
}
