import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
#if canImport(AI_Hanlin)
@testable import AI_Hanlin
#elseif canImport(WorkflowGraphComponent)
@testable import WorkflowGraphComponent
#endif

@Suite("Original workflow graph projection")
struct HanlinWorkflowGraphProjectionTests {
    typealias Graph = HanlinWorkflowGraphProjection
    private let workflowID = UUID(uuidString: "7188A2B1-FB82-424A-9713-FEEBB28C0486")!

    private func step(_ id: String, after dependencies: [String] = [],
                      kind: HanlinWorkflowStep.Kind = .assign) -> HanlinWorkflowStep {
        .init(id: id, title: "שלום " + id, kind: kind, dependencies: dependencies,
              arguments: .object(["text": .literal(.string("é 😀"))]),
              variable: "value", value: .literal(.null))
    }

    private func snapshot(_ steps: [HanlinWorkflowStep], path: String = "steps",
                          owner: UUID? = nil) throws -> Graph.Snapshot {
        try .init(context: .init(workflowID: owner ?? workflowID, path: path), steps: steps)
    }

    @Test
    func diagramRetainsStoredOrderAndEveryExplicitFanOutJoinEdge() throws {
        let steps = [step("root"), step("right", after: ["root"]),
                     step("left", after: ["root"]), step("join", after: ["left", "right"])]
        let source = try snapshot(steps)
        let group = Graph.Group(source)
        #expect(group.nodes.map(\.stepID) == ["root", "right", "left", "join"])
        #expect(group.edges.map(\.dependency) == ["root", "root", "left", "right"])
        #expect(group.edges.map(\.targetIndex) == [1, 2, 3, 3])
        #expect(group.edges.map(\.sourceIndex) == [0, 0, 2, 1])
        #expect(group.edges.allSatisfy { $0.state == .connected })
        #expect(group.nodes[0].outgoingEdges == [0, 1])
        #expect(group.nodes[3].incomingEdges == [2, 3])
        #expect(group.originalValidationError == nil)
        #expect(source.steps == steps)
    }

    @Test(arguments: ["missing", "duplicate", "self", "cycle", "nested"])
    func invalidOriginalGroupsRemainVisibleWithTheOriginalValidatorError(_ kind: String) throws {
        var steps: [HanlinWorkflowStep]
        switch kind {
        case "missing": steps = [step("a", after: ["absent"])]
        case "duplicate": steps = [step("a"), step("a"), step("b", after: ["a"])]
        case "self": steps = [step("a", after: ["a"])]
        case "cycle": steps = [step("a", after: ["b"]), step("b", after: ["a"])]
        default:
            var branch = step("branch", kind: .branch)
            branch.condition = .exists("/inputs/value")
            branch.steps = [step("child", after: ["missing"])]
            steps = [branch]
        }
        let source = try snapshot(steps)
        let group = Graph.Group(source)
        var originalError: String?
        do { try HanlinWorkflowStep.validateGraph(steps) }
        catch { originalError = error.localizedDescription }
        #expect(originalError != nil)
        #expect(group.originalValidationError == originalError)
        #expect(group.nodes.count == steps.count)
        #expect(group.edges.count == steps.reduce(0) { $0 + $1.dependencies.count })
        #expect(group.snapshot.bytes == source.bytes)
        switch kind {
        case "missing": #expect(group.edges.first?.state == .missing)
        case "duplicate":
            #expect(group.edges.first?.state == .ambiguous)
            #expect(group.edges.first?.sourceIndices == [0, 1])
        case "self": #expect(group.edges.first?.state == .selfReference)
        case "nested": #expect(group.nodes.first?.nestedSteps == 1)
        default: #expect(group.edges.allSatisfy { $0.state == .connected })
        }
    }

    @Test
    func emptyAndDuplicateDependencyListsKeepOriginalMeaning() throws {
        let empty = Graph.Group(try snapshot([]))
        #expect(empty.nodes.isEmpty)
        #expect(empty.edges.isEmpty)
        #expect(empty.originalValidationError == nil)
        let steps = [step("a"), step("b", after: ["a", "a"])]
        let group = Graph.Group(try snapshot(steps))
        #expect(group.edges.map(\.dependency) == ["a", "a"])
        #expect(group.nodes[1].incomingEdges.count == 2)
        // Admission is still the original SDK's decision, never a drawing rule.
        try HanlinWorkflowStep.validateGraph(steps)
        #expect(group.originalValidationError == nil)
    }

    @Test(arguments: ["workflow", "path", "reorder", "title", "dependency", "nested", "argument"])
    func anOpeningCannotResolveAfterAnyCurrentGroupChange(_ change: String) throws {
        let opening = try snapshot([step("a"), step("b", after: ["a"])])
        let selection = try Graph.selection(at: 1, in: opening)
        var steps = opening.steps
        var path = opening.context.path
        var owner = workflowID
        switch change {
        case "workflow": owner = UUID()
        case "path": path = "steps/branch/then"
        case "reorder": steps.reverse()
        case "title": steps[0].title = "Changed elsewhere"
        case "dependency": steps[1].dependencies = []
        case "nested": steps[0].onFailure = [step("recovery")]
        default: steps[0].arguments = .object(["text": .literal(.string("e\u{301} 😀"))])
        }
        let current = try snapshot(steps, path: path, owner: owner)
        #expect(throws: Graph.Failure.changedContext) {
            try Graph.resolve(selection, current: current)
        }
        let insertion = Graph.Insertion(snapshot: opening, predecessorIndex: nil)
        #expect(throws: Graph.Failure.changedContext) {
            try Graph.predecessorID(for: insertion, current: current)
        }
    }

    @Test
    func snapshotGuardsPreserveExactUnicodeWhileSDKRelationshipsRetainStringSemantics() throws {
        var nfc = step("é")
        nfc.title = "é"
        var nfd = nfc
        nfd.title = "e\u{301}"
        #expect(nfc.title == nfd.title)
        let first = try snapshot([nfc])
        let second = try snapshot([nfd])
        #expect(first != second)
        let selection = try Graph.selection(at: 0, in: first)
        #expect(throws: Graph.Failure.changedContext) {
            try Graph.resolve(selection, current: second)
        }
        let ambiguous = Graph.Group(try snapshot([step("é"), step("e\u{301}"), step("last", after: ["é"])]))
        #expect(ambiguous.edges.first?.state == .ambiguous)
        #expect(ambiguous.nodes[0].identifierIsUnique == false)
    }

    @Test(arguments: [-1, 1, 100])
    func anOutOfRangeSelectionCannotReachAnEditor(_ index: Int) throws {
        let source = try snapshot([step("only")])
        #expect(throws: Graph.Failure.unavailableStep) {
            try Graph.selection(at: index, in: source)
        }
    }

    @Test(arguments: [0, 1])
    func duplicateIdentifiersCannotSelectEitherRow(_ index: Int) throws {
        let source = try snapshot([step("same"), step("same")])
        #expect(throws: Graph.Failure.ambiguousStep) {
            try Graph.selection(at: index, in: source)
        }
    }

    @Test(arguments: [HanlinWorkflowStep.Kind.tool, .appleAPI, .agent, .assign,
                      .branch, .forEach, .workflow, .waitForInput])
    func replacingOneStepPreservesEveryUneditedOriginalFieldAndSibling(_ kind: HanlinWorkflowStep.Kind) throws {
        var value = step("chosen", after: ["first"], kind: kind)
        value.steps = [step("nested")]
        value.otherwise = [step("otherwise")]
        value.onFailure = [step("recovery")]
        value.condition = .equals(.reference("/inputs/name"), .literal(.string("שלום")))
        let before = try snapshot([step("first"), value, step("last", after: ["chosen"])])
        let selection = try Graph.selection(at: 1, in: before)
        value.title = "Edited title"
        let after = try Graph.replacing(value, selection: selection, current: before)
        #expect(after.context == before.context)
        #expect(after.steps == [before.steps[0], value, before.steps[2]])
        #expect(after.steps[1].steps == before.steps[1].steps)
        #expect(after.steps[1].otherwise == before.steps[1].otherwise)
        #expect(after.steps[1].onFailure == before.steps[1].onFailure)
        #expect(after.steps[1].arguments == before.steps[1].arguments)
        #expect(after.steps[1].condition == before.steps[1].condition)
        // Incomplete action drafts remain editable; the complete definition's
        // original validator still owns admission when the user applies it.
    }

    @Test(arguments: ["different", "e\u{301}"])
    func replacingCannotChangeTheExactOpeningIdentifier(_ identifier: String) throws {
        let opening = try snapshot([step("é")])
        let selection = try Graph.selection(at: 0, in: opening)
        var edited = opening.steps[0]
        edited.id = identifier
        #expect(throws: Graph.Failure.changedIdentity) {
            try Graph.replacing(edited, selection: selection, current: opening)
        }
    }

    @Test
    func aConfirmedOwnEditCanAdvanceItsSelectionWithoutAdmittingTheOldSelection() throws {
        let opening = try snapshot([step("a")])
        let oldSelection = try Graph.selection(at: 0, in: opening)
        var edited = opening.steps[0]
        edited.title = "First edit"
        let first = try Graph.replacing(edited, selection: oldSelection, current: opening)
        try Graph.verifyApplied(first, current: first)
        let currentSelection = try Graph.selection(at: 0, in: first)
        edited.title = "Second edit"
        let second = try Graph.replacing(edited, selection: currentSelection, current: first)
        try Graph.verifyApplied(second, current: second)
        #expect(second.steps[0].title == "Second edit")
        #expect(throws: Graph.Failure.changedContext) {
            try Graph.replacing(edited, selection: oldSelection, current: first)
        }
    }

    @Test(arguments: [nil, Optional(0), Optional(1)])
    func appendingUsesOnlyTheChosenOriginalPredecessorAndPreservesStoredSteps(_ index: Int?) throws {
        let current = try snapshot([step("a"), step("b", after: ["a"])])
        let insertion = Graph.Insertion(snapshot: current, predecessorIndex: index)
        let predecessor = try Graph.predecessorID(for: insertion, current: current)
        #expect(predecessor == index.map { current.steps[$0].id })
        let value = step("new", after: predecessor.map { [$0] } ?? [])
        let result = try Graph.appending(value, insertion: insertion, current: current)
        #expect(result.steps == current.steps + [value])
        #expect(result.context == current.context)
        #expect(result.steps.last?.dependencies == value.dependencies)
    }

    @Test(arguments: ["duplicate", "canonicalDuplicate", "missingDependency", "extraDependency", "changedContext"])
    func rejectedInsertionNeverProducesAReplacementGroup(_ change: String) throws {
        let opening = try snapshot([step("é"), step("last", after: ["é"])])
        let insertion = Graph.Insertion(snapshot: opening, predecessorIndex: 1)
        var current = opening
        var value = step("new", after: ["last"])
        let expected: Graph.Failure
        switch change {
        case "duplicate": value.id = "last"; expected = .duplicateStep
        case "canonicalDuplicate": value.id = "e\u{301}"; expected = .duplicateStep
        case "missingDependency": value.dependencies = []; expected = .unexpectedDependency
        case "extraDependency": value.dependencies = ["last", "é"]; expected = .unexpectedDependency
        default:
            current = try snapshot(opening.steps, owner: UUID())
            expected = .changedContext
        }
        #expect(throws: expected) {
            try Graph.appending(value, insertion: insertion, current: current)
        }
        #expect(opening.steps.map(\.id) == ["é", "last"])
    }

    @Test(arguments: ["discarded", "transformed", "replacedOwner"])
    func writeAcknowledgementRequiresTheExactRetainedGroup(_ outcome: String) throws {
        let before = try snapshot([step("a")])
        let selection = try Graph.selection(at: 0, in: before)
        var edited = before.steps[0]
        edited.title = "Requested"
        let expected = try Graph.replacing(edited, selection: selection, current: before)
        let actual: Graph.Snapshot
        switch outcome {
        case "discarded": actual = before
        case "transformed":
            edited.title = "Different retained value"
            actual = try snapshot([edited])
        default: actual = try snapshot(expected.steps, owner: UUID())
        }
        #expect(throws: Graph.Failure.writeNotRetained) {
            try Graph.verifyApplied(expected, current: actual)
        }
    }
}
