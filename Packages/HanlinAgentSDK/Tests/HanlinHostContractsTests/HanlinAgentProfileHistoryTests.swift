import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinAgentProfileHistoryTests {
    private func profile() -> HanlinAgentProfile {
        .init(name: "סוכן מקורי", model: .init(provider: "fixture", modelID: "base"))
    }

    @Test func originalArrayHistoryMigratesWithoutInventingPublicationOrDates() throws {
        let old = profile()
        let data = try JSONEncoder().encode([old])
        let history = try HanlinAgentProfileHistory.imported(from: data, profileID: old.id, currentRevision: 2)
        #expect(history.snapshots == [old] && history.revision == 0)
        #expect(history.versions.isEmpty && history.latestPublishedRevision == nil)
        let reopened = try HanlinAgentProfileHistory.imported(from: history.encoded(), profileID: old.id, currentRevision: 2)
        #expect(reopened == history)
    }

    @Test func metadataAndIncompleteDraftPreserveExactImmutableSnapshots() throws {
        let old = profile()
        var current = old; current.revision = 2; current.instructions = "New behavior"
        var incomplete = current; incomplete.name = ""
        var history = HanlinAgentProfileHistory(snapshots: [old],
            draft: .init(baseProfileRevision: 2, profile: incomplete))
        try history.setState(.published, for: 1, current: current, at: Date(timeIntervalSince1970: 100))
        #expect(history.snapshots == [old] && current.instructions == "New behavior")
        #expect(history.latestPublishedRevision == 1 && history.metadata(for: 1)?.recordedAt == nil)
        try history.setState(.archived, for: 1, current: current)
        let reopened = try HanlinAgentProfileHistory.imported(from: history.encoded(), profileID: old.id, currentRevision: 2)
        #expect(try reopened.profile(revision: 1, current: current) == old)
        #expect(reopened.draft?.profile.name == "" && reopened.latestPublishedRevision == nil)
    }

    @Test func missingMalformedAndForeignHistoryNeverFallBackToCurrent() throws {
        let current = profile()
        let empty = HanlinAgentProfileHistory()
        #expect(throws: HanlinAgentProfileError.missingRevision(40)) {
            try empty.profile(revision: 40, current: current)
        }
        var future = empty; future.schemaVersion = 2
        #expect(throws: HanlinAgentProfileError.unsupportedSchema(2)) {
            try HanlinAgentProfileHistory.imported(from: future.encoded(), profileID: current.id, currentRevision: 1)
        }
        let foreign = profile()
        #expect(throws: (any Error).self) {
            try HanlinAgentProfileHistory(snapshots: [foreign]).validate(profileID: current.id, currentRevision: 2)
        }
        #expect(throws: (any Error).self) {
            try HanlinAgentProfileHistory(snapshots: [current, current]).validate(profileID: current.id, currentRevision: 2)
        }
        #expect(throws: (any Error).self) {
            try HanlinAgentProfileHistory(versions: [.init(revision: 8)]).validate(profileID: current.id, currentRevision: 1)
        }
    }

    @Test func generatedAndRestoredMetadataRoundTripsWithoutInventingLegacySources() throws {
        let first = profile()
        let source = HanlinAgentAuthoringSource(conversationID: UUID(), responseRowID: UUID(), uiRunID: UUID(),
            canonicalRunID: nil, model: first.model)
        var second = first; second.revision = 2
        var history = HanlinAgentProfileHistory(snapshots: [first])
        history.recordSavedVersion(first, source: source)
        history.recordSavedVersion(second, restoredFromRevision: 1)
        try history.setState(.published, for: 1, current: second)
        let decoded = try HanlinAgentProfileHistory.imported(from: history.encoded(), profileID: first.id, currentRevision: 2)
        #expect(decoded.metadata(for: 1)?.source == source)
        #expect(decoded.metadata(for: 2)?.restoredFromRevision == 1 && decoded.metadata(for: 2)?.source == nil)
        let legacy = Data(#"{"schemaVersion":1,"versions":[{"revision":1,"state":"draft","note":""}]}"#.utf8)
        let migrated = try HanlinAgentProfileHistory.imported(from: legacy, profileID: first.id, currentRevision: 1)
        #expect(migrated.metadata(for: 1)?.source == nil && migrated.metadata(for: 1)?.restoredFromRevision == nil)
        history.versions = [.init(revision: 1, restoredFromRevision: 2)]
        #expect(throws: (any Error).self) { try history.validate(profileID: first.id, currentRevision: 2) }
    }

    @Test func exactDiffPreservesTypedToolExposureAndNestedConfiguration() throws {
        let old = profile()
        var new = old; new.revision = 2; new.name = "Edited"
        new.tools = [.init(attachment: .init(reference: .init(kind: .tool, sourceID: "native.swift",
            capabilityID: "apple_notifications"), title: "Notifications"), exposure: .direct)]
        new.home.content = .object(["title": .string("שלום")])
        let diff = try HanlinAgentProfileDiff.compare(old, new)
        #expect(diff.profileID == old.id && diff.fromRevision == 1 && diff.toRevision == 2)
        #expect(Set(diff.changes.map(\.field)) == ["name", "tools", "home"])
        #expect(diff.changes.first { $0.field == "tools" }?.category == .tools)
        #expect(diff.changes.first { $0.field == "home" }?.category == .home)
        #expect(try HanlinAgentProfileDiff.compare(old, old).changes.isEmpty)
        #expect(throws: HanlinAgentProfileError.identityMismatch) { try HanlinAgentProfileDiff.compare(old, profile()) }
    }
}
