import Foundation
import HanlinSkillFormat
import Testing
#if HANLIN_SKILL_EDITOR_SAVE_GUARD_COMPONENT
@testable import SkillEditorSaveGuardComponent
#else
import HanlinPlatformContracts
@testable import AI_Hanlin
#endif

@Suite("Skill editor source conflict protection")
@MainActor
struct SkillEditorSaveGuardTests {
    private typealias Guard = SkillEditorSaveGuard

    @Test
    func laterDocumentCannotBeReplacedByStaleDraft() throws {
        let opening = try document("Opening instructions")
        let savedElsewhere = try opening.updating(name: opening.name, title: opening.title,
            description: opening.description, instructionBody: "Newer instructions")
        let expected = snapshot(document: opening.originalSource)
        let current = snapshot(document: savedElsewhere.originalSource)
        var savedBytes = savedElsewhere.originalSource
        var mutations = 0
        #expect(throws: Guard.Conflict.changedSource) {
            try Guard.save(expected: expected, current: current) {
                mutations += 1
                savedBytes = try savedElsewhere.updating(name: savedElsewhere.name, title: savedElsewhere.title,
                    description: savedElsewhere.description, instructionBody: opening.instructionBody).originalSource
            }
        }
        #expect(mutations == 0)
        #expect(savedBytes == savedElsewhere.originalSource)
        #expect(opening.instructionBody == "Opening instructions")
    }

    @Test
    func matchingReloadAllowsOneSynchronousMutationAndPreservesStoreErrors() throws {
        let current = snapshot(document: try document("Latest instructions").originalSource)
        var mutations = 0
        let result = try Guard.save(expected: current, current: current) {
            mutations += 1
            return "saved by original mutation"
        }
        #expect(mutations == 1)
        #expect(result == "saved by original mutation")
        enum OriginalWriteFailure: Error, Equatable { case rejected }
        #expect(throws: OriginalWriteFailure.rejected) {
            try Guard.save(expected: current, current: current) { throw OriginalWriteFailure.rejected }
        }
    }

    @Test(arguments: ["metadata", "source-kind", "skill-id"])
    func metadataAndSourceIdentityChangesPreventMutation(_ change: String) throws {
        let bytes = try document("Unchanged instructions").originalSource
        let expected = snapshot(document: bytes)
        let current: Guard.Snapshot
        switch change {
        case "metadata": current = snapshot(document: bytes, metadata: Data(#"{"preferredToolIDs":["new-tool"]}"#.utf8))
        case "source-kind": current = snapshot(document: bytes, kind: .userOverride)
        default: current = snapshot(document: bytes, id: "another-skill")
        }
        var mutated = false
        #expect(throws: Guard.Conflict.changedSource) {
            try Guard.save(expected: expected, current: current) { mutated = true }
        }
        #expect(!mutated)
    }

    @Test(arguments: ["deleted", "unreadable-current", "unreadable-opening"])
    func missingAndUnreadableSourcesRetainDraft(_ situation: String) throws {
        let original = snapshot(document: try document("Unsaved draft stays in memory").originalSource)
        let absent = Guard.Snapshot(identity: original.identity, content: .absent)
        let unreadable = Guard.Snapshot(identity: original.identity, content: .unavailable)
        let expected = situation == "unreadable-opening" ? unreadable : original
        let current = situation == "deleted" ? absent : situation == "unreadable-current" ? unreadable : original
        let error: Guard.Conflict = situation == "deleted" ? .changedSource : .unavailableSource
        var mutated = false
        #expect(throws: error) {
            try Guard.save(expected: expected, current: current) { mutated = true }
        }
        #expect(!mutated)
    }

    @Test
    func firstOverrideCannotOverwriteOverrideCreatedAfterOpening() throws {
        let identity = Guard.SourceIdentity(skillID: "editor-fixture", kind: .userOverride)
        let opening = Guard.Snapshot(identity: identity, content: .absent)
        var mutations = 0
        try Guard.save(expected: opening, current: opening) { mutations += 1 }
        #expect(mutations == 1)
        let createdElsewhere = snapshot(document: try document("Other window override").originalSource, kind: .userOverride)
        #expect(throws: Guard.Conflict.changedSource) {
            try Guard.save(expected: opening, current: createdElsewhere) { mutations += 1 }
        }
        #expect(mutations == 1)
    }

    @Test(arguments: [true, false])
    func createCollisionUsesInstalledMetadataOrStoredSource(_ hasInstalledEntry: Bool) throws {
        let ids = hasInstalledEntry ? ["editor-fixture"] : []
        let hasSource = !hasInstalledEntry
        #expect(Guard.identifierIsOccupied("editor-fixture", installedIDs: ids, hasStoredSource: hasSource))
        #expect(throws: Guard.Conflict.identifierCollision) {
            try Guard.requireAvailableIdentifier("editor-fixture", installedIDs: ids, hasStoredSource: hasSource)
        }
        try Guard.requireAvailableIdentifier("new-skill", installedIDs: ["editor-fixture"], hasStoredSource: false)
    }

    @Test
    func descriptorComparisonPreservesExactUnicodeBytes() throws {
        let first = try Guard.descriptorBytes(["title": "é", "description": "original"])
        let reordered = try Guard.descriptorBytes(["description": "original", "title": "é"])
        let changed = try Guard.descriptorBytes(["title": "e\u{301}", "description": "original"])
        #expect(first == reordered)
        #expect(first != changed)
        let original = snapshot(document: Data("same SKILL.md".utf8), metadata: first)
        let current = snapshot(document: Data("same SKILL.md".utf8), metadata: changed)
        #expect(throws: Guard.Conflict.changedSource) {
            try Guard.save(expected: original, current: current) { Issue.record("Stale Unicode metadata was accepted") }
        }
    }

    #if !HANLIN_SKILL_EDITOR_SAVE_GUARD_COMPONENT
    /// App gate only: the actual original Store and catalog, isolated temporary
    /// directories, no replacement persistence implementation or production data.
    @Test
    func originalStoreKeepsOtherWindowSaveUntilExplicitReload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("skill-editor-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "editor-fixture")
        try store.saveCustomSkill(id: id, title: "Original title", description: "Fixture", instructions: "Opening body")
        let opening = try #require(store.allStoredRecords().first { $0.id == id })
        let expected = try storeSnapshot(opening)

        try store.saveCustomSkill(id: id, title: "Other window", description: "Fixture", instructions: "Newer body")
        let latest = try #require(store.allStoredRecords().first { $0.id == id })
        let current = try storeSnapshot(latest)
        let latestBytes = try #require(latest.markdownDocument).originalSource
        #expect(throws: Guard.Conflict.changedSource) {
            try Guard.save(expected: expected, current: current) {
                try store.saveCustomSkill(id: id, title: "My title", description: "Fixture", instructions: "Opening body")
            }
        }
        #expect(store.markdownDocument(for: id, isOverride: false)?.originalSource == latestBytes)

        // Reload explicitly adopts the actual current source before saving.
        try Guard.save(expected: current, current: try storeSnapshot(try #require(store.allStoredRecords().first { $0.id == id }))) {
            try store.saveCustomSkill(id: id, title: "My title", description: "Fixture", instructions: "Newer body")
        }
        #expect(store.markdownDocument(for: id, isOverride: false)?.instructionBody == "Newer body")
        #expect(store.markdownDocument(for: id, isOverride: false)?.displayTitle == "My title")
    }

    @Test
    func actualDisabledInstalledSkillStillOccupiesCreateIdentifier() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("skill-editor-disabled-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "editor-fixture")
        try store.saveCustomSkill(id: id, title: "Preserved Skill", description: "Fixture", instructions: "Preserved body")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let catalog = HanlinSkillCatalog()
        catalog.refreshFromStore(skillStore: store)
        #expect(catalog.resolve(id: id) == nil)
        let installed = catalog.allInstalledSkills().map { $0.id.rawValue }
        #expect(installed.contains(id.rawValue))
        let before = try #require(store.markdownDocument(for: id, isOverride: false)).originalSource
        #expect(throws: Guard.Conflict.identifierCollision) {
            try Guard.requireAvailableIdentifier(id.rawValue, installedIDs: installed,
                hasStoredSource: store.directoryURL(for: id) != nil)
        }
        #expect(store.markdownDocument(for: id, isOverride: false)?.originalSource == before)
        #expect(!store.isSkillEnabled(id: id))
    }

    private func storeSnapshot(_ record: StoredSkillRecord) throws -> Guard.Snapshot {
        snapshot(document: try #require(record.markdownDocument).originalSource,
                 metadata: try Guard.descriptorBytes(record.descriptor), id: record.id.rawValue,
                 kind: record.isOverride ? .userOverride : .custom)
    }
    #endif

    private func snapshot(document: Data, metadata: Data = Data(#"{"preferredToolIDs":[]}"#.utf8),
                          id: String = "editor-fixture", kind: Guard.SourceKind = .custom) -> Guard.Snapshot {
        .init(identity: .init(skillID: id, kind: kind), content: .present(document: document, descriptor: metadata))
    }

    private func document(_ body: String) throws -> SkillMarkdownDocument {
        try SkillMarkdownDocument.create(name: "editor-fixture", title: "Fixture", description: "Editor acceptance fixture", body: body)
    }
}
