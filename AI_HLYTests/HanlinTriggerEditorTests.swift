import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Trigger drafts and actual expression previews")
struct HanlinTriggerEditorTests {
    private func trigger() -> HanlinAgentTriggerDefinition {
        .init(title: "אירוע נכנס", enabled: true, eventKind: .dataChanged,
            sourceID: "fixture-source", target: .agent,
            inputs: .object(["value": .reference("/event/payload/value")]),
            task: .template("Value: " + "$" + "{/event/payload/value}"))
    }

    @Test func revisionAdvancesOnlyForChangedDefinitionAndKeepsIdentity() throws {
        let original = trigger()
        #expect(try HanlinTriggerEditing.upserting(original, replacing: original, in: [original]) == [original])
        var changed = original; changed.title = "Updated"; changed.revision = 400
        let updated = try #require(HanlinTriggerEditing.upserting(changed, replacing: original, in: [original]).first)
        #expect(updated.id == original.id && updated.revision == 2 && updated.title == "Updated")
        #expect(original.revision == 1)
    }

    @Test func staleDraftCannotOverwriteNewerDefinitionOrIdentity() throws {
        let original = trigger()
        var newest = original; newest.revision = 2; newest.delaySeconds = 10
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinTriggerEditing.upserting(original, replacing: original, in: [newest])
        }
        var wrongID = original; wrongID.id = UUID()
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinTriggerEditing.upserting(wrongID, replacing: original, in: [original])
        }
    }

    @Test func importRoundTripsAndDuplicateCannotEnableAnAutomaticTrigger() throws {
        var original = trigger(); original.mode = .automatic
        let document = try HanlinTriggerDocument(original)
        let imported = try HanlinTriggerEditing.imported(from: document.data)
        #expect(imported == original)
        let copy = imported.duplicated()
        #expect(copy.id != original.id && copy.revision == 1 && !copy.enabled)
        #expect(copy.inputs == original.inputs && copy.task == original.task)
        var profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "fixture"))
        profile.triggers = [original]
        let duplicatedProfile = profile.duplicated()
        #expect(duplicatedProfile.triggers.first?.enabled == false)
        #expect(duplicatedProfile.triggers.first?.id != original.id)
    }

    @Test func previewUsesCanonicalConditionAndTypedMappingWithoutCreatingAReceipt() throws {
        var definition = trigger()
        definition.filter = .equals(.reference("/event/payload/enabled"), .literal(.bool(true)))
        let event = HanlinAgentTriggerEvent(id: "preview-1", kind: .dataChanged, sourceID: "fixture-source",
            payload: .object(["enabled": .bool(true), "value": .integer(42)]), isTest: true)
        let preview = try HanlinTriggerEditing.preview(definition, event: event)
        #expect(preview.matches && preview.inputs == .object(["value": .integer(42)]))
        #expect(preview.task == "Value: 42")
        var disabled = definition; disabled.enabled = false
        #expect(try HanlinTriggerEditing.preview(disabled, event: event).matches == false)
        var other = event; other.sourceID = "other-source"
        #expect(try HanlinTriggerEditing.preview(definition, event: other).inputs == nil)
    }

    @Test func invalidTaskTypeAndInvalidScheduleFailCanonicalValidation() throws {
        var definition = trigger()
        definition.task = .literal(.integer(7))
        let event = HanlinAgentTriggerEvent(id: "preview-2", kind: .dataChanged, sourceID: "fixture-source",
            payload: .object(["value": .integer(42)]), isTest: true)
        #expect(throws: (any Error).self) { try HanlinTriggerEditing.preview(definition, event: event) }
        definition = trigger(); definition.eventKind = .scheduled
        definition.schedule = .init(kind: .interval, startAt: .now, intervalSeconds: -5)
        #expect(throws: (any Error).self) {
            try HanlinTriggerEditing.upserting(definition, replacing: nil, in: [])
        }
    }

    @Test func scheduleRoundTripKeepsTimeZoneDSTAndMissedRunPolicy() throws {
        var definition = trigger(); definition.eventKind = .scheduled
        definition.schedule = .init(kind: .calendar, startAt: Date(timeIntervalSince1970: 1_800_000_000),
            components: .init(hour: 1, minute: 30, weekday: 1), timeZoneIdentifier: "America/New_York",
            missedRunPolicy: .catchUp, repeatedTimePolicy: .last, latenessToleranceSeconds: 30)
        let decoded = try HanlinTriggerEditing.imported(from: HanlinTriggerDocument(definition).data)
        #expect(decoded.schedule == definition.schedule)
        let schedule = try #require(decoded.schedule)
        #expect(try schedule.next(after: schedule.startAt) != nil)
    }

    @Test func userSelectedConcurrencyIsNotCappedAndEmptyRemainsUnspecified() throws {
        var definition = trigger()
        #expect(definition.maximumConcurrentRuns == nil)
        definition.maximumConcurrentRuns = 5000
        let saved = try #require(HanlinTriggerEditing.upserting(definition, replacing: nil, in: []).first)
        #expect(saved.maximumConcurrentRuns == 5000)
        definition.maximumConcurrentRuns = 0
        #expect(throws: (any Error).self) {
            try HanlinTriggerEditing.upserting(definition, replacing: nil, in: [])
        }
    }
}
