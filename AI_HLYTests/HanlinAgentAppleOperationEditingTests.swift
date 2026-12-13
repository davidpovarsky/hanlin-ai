import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@Suite("Original Apple operation selection")
struct HanlinAgentAppleOperationEditingTests {
    private typealias Editing = HanlinAgentAppleOperationEditing
    private typealias Operation = HanlinAgentAuthoringInventory.AppleOperation

    private func operation(id: String = "fixture.read", title: String = "Read fixture",
                           frameworks: [String] = ["FixtureKit"], schema: String = "{\"type\":\"object\"}",
                           implementation: String = "implemented", availability: String = "unknown",
                           source: String = "Fixtures/NativeRead.swift",
                           documentation: [String] = ["https://example.invalid/native-read"]) -> Operation {
        .init(operationID: id, title: title, frameworks: frameworks, requestSchemaJSON: schema,
            implementationStatus: implementation, runtimeAvailability: availability,
            sourcePath: source, documentationURLs: documentation)
    }

    private func profile(ids: [String]? = ["legacy.operation"]) -> HanlinAgentProfile {
        .init(revision: 7, name: "Existing agent", instructions: "Keep existing instructions",
            model: .init(provider: "fixture", modelID: "model"), appleOperationIDs: ids,
            knowledgeReferences: ["knowledge-1"], home: .init(content: .object([
                "exact": .integer(Int64.max), "name": .string("e\u{0301}")
            ])))
    }

    private func snapshot(ids: [String]? = ["legacy.operation"]) throws -> Editing.Snapshot {
        try Editing.opening(profile: profile(ids: ids), operations: [
            operation(), operation(id: "fixture.write", title: "Write fixture")
        ])
    }

    private func exact(_ ids: [String]?) -> [Data]? { ids?.map { Data($0.utf8) } }

    @Test func explicitApplyChangesOnlyTheSelectedOriginalList() throws {
        let opening = try snapshot()
        let proposed = try Editing.settingSelected(true, id: "fixture.read",
            in: try #require(opening.profile.appleOperationIDs), operations: opening.operations)
        let result = try Editing.committing(proposed, expected: opening, current: opening)
        var expected = opening.profile
        expected.appleOperationIDs = ["legacy.operation", "fixture.read"]
        #expect(try Editing.equal(result, expected))
        #expect(result.id == opening.profile.id && result.revision == opening.profile.revision)
        #expect(result.freeAPIAccess == opening.profile.freeAPIAccess)
    }

    @Test func noOpKeepsUnknownOrderDuplicatesAndUnavailableSelections() throws {
        let ids = ["missing", "fixture.read", "e\u{0301}", "missing", "\u{00e9}"]
        let original = try Editing.opening(profile: profile(ids: ids),
            operations: [operation(implementation: "notImplemented")])
        let result = try Editing.committing(ids, expected: original, current: original)
        #expect(exact(result.appleOperationIDs) == exact(ids))
        #expect(try Editing.equal(result, original.profile))
    }

    @Test func selectingKnownOperationAppendsExactCatalogIDOnlyOnce() throws {
        let id = "fixture.e\u{0301}"
        let catalog = [operation(id: id)]
        let original = ["unknown", "\u{00e9}", "unknown"]
        let once = try Editing.settingSelected(true, id: id, in: original, operations: catalog)
        let twice = try Editing.settingSelected(true, id: id, in: once, operations: catalog)
        #expect(exact(once) == exact(original + [id]))
        #expect(exact(twice) == exact(once))
        #expect(throws: Editing.Failure.unavailableOperation) {
            try Editing.settingSelected(true, id: "fixture.\u{00e9}", in: original, operations: catalog)
        }
    }

    @Test(arguments: 0..<14)
    func everyObservedOwnerChangeRejectsTheOldSelection(change: Int) throws {
        let opening = try snapshot()
        var current = opening.profile
        switch change {
        case 0: current.id = UUID()
        case 1: current.revision += 1
        case 2: current.name = "Changed name"
        case 3: current.instructions = "Changed instructions"
        case 4: current.model = .init(provider: current.model.provider, modelID: "changed-model")
        case 5: current.home.content = .integer(1)
        case 6: current.knowledgeReferences.append("another-source")
        case 7: current.runtime.responseSchema = .bool(false)
        case 8: current.workflows.append(.init(title: "New workflow"))
        case 9: current.memoryScope = .shared
        case 10: current.children.append(.init(agentID: UUID()))
        case 11: current.freeAPIAccess = false
        case 12: current.appleOperationIDs = nil
        default: current.appleOperationIDs?.append("fixture.write")
        }
        #expect(throws: Editing.Failure.changedContext) {
            try Editing.committing(["fixture.read"], expected: opening,
                current: .init(profile: current, operations: opening.operations))
        }
    }

    @Test(arguments: 0..<9)
    func fullOriginalCatalogMetadataAndOrderArePartOfTheBaseline(change: Int) throws {
        let opening = try snapshot()
        let first = operation(id: change == 0 ? "changed.id" : "fixture.read",
            title: change == 1 ? "Changed title" : "Read fixture",
            frameworks: change == 2 ? ["ChangedKit"] : ["FixtureKit"],
            schema: change == 3 ? "{\"type\":\"boolean\"}" : "{\"type\":\"object\"}",
            implementation: change == 4 ? "notImplemented" : "implemented",
            availability: change == 5 ? "unavailable" : "unknown",
            source: change == 6 ? "Fixtures/Changed.swift" : "Fixtures/NativeRead.swift",
            documentation: change == 7 ? ["https://example.invalid/changed"] : ["https://example.invalid/native-read"])
        var catalog = [first, opening.operations[1]]
        if change == 8 { catalog.reverse() }
        #expect(throws: Editing.Failure.changedContext) {
            try Editing.committing(["fixture.read"], expected: opening,
                current: .init(profile: opening.profile, operations: catalog))
        }
    }

    @Test(arguments: 0..<3)
    func newChoiceCannotInventOrDisambiguateUnavailableMetadata(kind: Int) throws {
        let catalog: [Operation]
        let failure: Editing.Failure
        switch kind {
        case 0: catalog = []; failure = .unavailableOperation
        case 1: catalog = [operation(), operation(title: "Different source")]; failure = .ambiguousOperation
        default: catalog = [operation(implementation: "planned")]; failure = .unavailableOperation
        }
        #expect(throws: failure) {
            try Editing.settingSelected(true, id: "fixture.read", in: [], operations: catalog)
        }
    }

    @Test(arguments: [false, true])
    func unavailableSavedIDCanBeKeptOrExplicitlyRemoved(remove: Bool) throws {
        let original = try Editing.opening(profile: profile(ids: ["saved.unknown"]), operations: [])
        let ids = try Editing.settingSelected(!remove, id: "saved.unknown",
            in: ["saved.unknown"], operations: original.operations)
        let candidate = try Editing.committing(ids, expected: original, current: original)
        #expect(exact(candidate.appleOperationIDs) == exact(remove ? [] : ["saved.unknown"]))
        #expect(candidate.freeAPIAccess)
    }

    @Test(arguments: 0..<3)
    func commitRejectsInventedIDsAndAdditionalDuplicateOccurrences(kind: Int) throws {
        let original = try snapshot()
        let proposed = kind == 0 ? ["legacy.operation", "legacy.operation"]
            : kind == 1 ? ["fixture.read", "fixture.read"] : ["not.in.the.catalog"]
        let expected: Editing.Failure = kind == 2 ? .unavailableOperation : .additionalDuplicate
        #expect(throws: expected) {
            try Editing.committing(proposed, expected: original, current: original)
        }
    }

    @Test func explicitOccurrenceRemovalPreservesEveryOtherExactString() throws {
        let original = ["e\u{0301}", "\u{00e9}", "e\u{0301}", "legacy"]
        let result = try Editing.removing(at: 0, expectedID: "e\u{0301}", from: original)
        #expect(exact(result) == exact(["\u{00e9}", "e\u{0301}", "legacy"]))
        let deselected = try Editing.settingSelected(false, id: "e\u{0301}",
            in: original, operations: [])
        #expect(exact(deselected) == exact(["\u{00e9}", "legacy"]))
    }

    @Test(arguments: 0..<3)
    func delayedOccurrenceRemovalRejectsChangedBytesOrPosition(kind: Int) throws {
        let ids = ["first", "e\u{0301}", "last"]
        let index = kind == 0 ? 3 : kind == 1 ? 1 : 0
        let expectedID = kind == 1 ? "\u{00e9}" : "e\u{0301}"
        #expect(throws: Editing.Failure.changedContext) {
            try Editing.removing(at: index, expectedID: expectedID, from: ids)
        }
    }

    @Test(arguments: 0..<3)
    func openingDoesNotEnableOrCreateAnOperationPolicy(kind: Int) throws {
        var original = profile(ids: kind == 0 ? [] : nil)
        original.freeAPIAccess = kind == 2
        #expect(throws: Editing.Failure.unavailableSelection) {
            try Editing.opening(profile: original, operations: [operation()])
        }
    }

    @Test func emptyListRemainsAnExplicitEmptyList() throws {
        let original = try snapshot(ids: [])
        let result = try Editing.committing([], expected: original, current: original)
        #expect(result.appleOperationIDs != nil)
        #expect(result.appleOperationIDs?.isEmpty == true)
        #expect(result.freeAPIAccess)
        #expect(try Editing.equal(result, original.profile))
    }

    @Test(arguments: 0..<3)
    func canonicalEquivalentStringsStillInvalidateChangedExactContext(kind: Int) throws {
        var original = profile(ids: ["e\u{0301}"])
        original.name = "e\u{0301}"
        let operations = [operation(title: "e\u{0301}")]
        let opening = try Editing.opening(profile: original, operations: operations)
        var current = original
        var catalog = operations
        switch kind {
        case 0: current.name = "\u{00e9}"
        case 1: current.appleOperationIDs = ["\u{00e9}"]
        default: catalog = [operation(title: "\u{00e9}")]
        }
        #expect(throws: Editing.Failure.changedContext) {
            try Editing.committing([], expected: opening, current: .init(profile: current, operations: catalog))
        }
    }

    @Test func adjacentLargeIntegersNeverCollapseInTheOriginalContext() throws {
        let opening = try snapshot()
        var current = opening.profile
        current.home.content = .object(["exact": .integer(Int64.max - 1), "name": .string("e\u{0301}")])
        #expect(throws: Editing.Failure.changedContext) {
            try Editing.committing([], expected: opening,
                current: .init(profile: current, operations: opening.operations))
        }
        let candidate = try Editing.committing([], expected: opening, current: opening)
        #expect(try Editing.equal(candidate.home, opening.profile.home))
    }

    @Test(arguments: [Double.nan, Double.infinity])
    func unencodableOriginalContextNeverBecomesAnEmptyEditableSnapshot(value: Double) throws {
        var invalid = profile()
        invalid.runtime.temperature = value
        #expect(throws: (any Error).self) {
            try Editing.opening(profile: invalid, operations: [operation()])
        }
        let snapshot = Editing.Snapshot(profile: invalid, operations: [operation()])
        #expect(throws: (any Error).self) {
            try Editing.committing([], expected: snapshot, current: snapshot)
        }
    }

    @Test(arguments: [false, true])
    func commitAlsoRejectsAnUnavailableIdenticalSnapshot(unrestricted: Bool) throws {
        var original = profile(ids: unrestricted ? nil : [])
        original.freeAPIAccess = unrestricted
        let snapshot = Editing.Snapshot(profile: original, operations: [operation()])
        #expect(throws: Editing.Failure.unavailableSelection) {
            try Editing.committing([], expected: snapshot, current: snapshot)
        }
    }
}
