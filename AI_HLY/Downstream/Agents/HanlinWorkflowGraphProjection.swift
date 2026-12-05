import Foundation
import HanlinHostContracts

/// Ephemeral presentation and guarded edits over the original workflow group.
/// Drawing order never determines execution, validation or dependency semantics.
enum HanlinWorkflowGraphProjection {
    enum Failure: Error, Equatable {
        case changedContext, unavailableStep, ambiguousStep, changedIdentity
        case duplicateStep, unexpectedDependency, writeNotRetained
    }

    struct Context: Codable, Hashable, Sendable {
        let workflowID: UUID
        let path: String
    }

    struct Snapshot: Hashable, Sendable {
        let context: Context
        let steps: [HanlinWorkflowStep]
        let bytes: Data

        private struct Payload: Encodable {
            let context: Context
            let steps: [HanlinWorkflowStep]
        }

        init(context: Context, steps: [HanlinWorkflowStep]) throws {
            self.context = context
            self.steps = steps
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            bytes = try encoder.encode(Payload(context: context, steps: steps))
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.bytes == rhs.bytes }
        func hash(into hasher: inout Hasher) { hasher.combine(bytes) }
    }

    struct Selection: Hashable, Sendable {
        let snapshot: Snapshot
        let index: Int
        let stepID: String

        fileprivate init(snapshot: Snapshot, index: Int) {
            self.snapshot = snapshot
            self.index = index
            stepID = snapshot.steps[index].id
        }
    }

    struct Insertion: Hashable, Sendable {
        let snapshot: Snapshot
        /// Nil intentionally requests an independent step, using the original
        /// factory's nil predecessor. It does not imply runtime parallelism.
        let predecessorIndex: Int?
    }

    struct Node: Identifiable, Hashable, Sendable {
        let id: Int
        let stepID: String
        let title: String
        let kind: HanlinWorkflowStep.Kind
        let identifierIsUnique: Bool
        let incomingEdges: [Int]
        let outgoingEdges: [Int]
        let nestedSteps: Int
        let otherwiseSteps: Int
        let failureSteps: Int
    }

    struct Edge: Identifiable, Hashable, Sendable {
        enum State: Hashable, Sendable { case connected, missing, ambiguous, selfReference }
        let id: Int
        let targetIndex: Int
        let dependency: String
        let sourceIndices: [Int]
        let state: State

        var sourceIndex: Int? { sourceIndices.count == 1 ? sourceIndices.first : nil }
    }

    struct Group: Sendable {
        let snapshot: Snapshot
        let nodes: [Node]
        let edges: [Edge]
        /// This is the ORIGINAL SDK's step-group validator result, not a run
        /// readiness assertion or a second graph validator.
        let originalValidationError: String?

        init(_ snapshot: Snapshot) {
            self.snapshot = snapshot
            var indices: [String: [Int]] = [:]
            for (index, step) in snapshot.steps.enumerated() {
                // Match the original SDK's String identity semantics for
                // relationships, while snapshot guards retain exact UTF-8.
                indices[step.id, default: []].append(index)
            }
            var edges: [Edge] = []
            var incoming = Array(repeating: [Int](), count: snapshot.steps.count)
            var outgoing = Array(repeating: [Int](), count: snapshot.steps.count)
            for (target, step) in snapshot.steps.enumerated() {
                for dependency in step.dependencies {
                    let sources = indices[dependency] ?? []
                    let state: Edge.State
                    if sources.isEmpty { state = .missing }
                    else if sources.count > 1 { state = .ambiguous }
                    else if sources[0] == target { state = .selfReference }
                    else { state = .connected }
                    let edge = Edge(id: edges.count, targetIndex: target,
                        dependency: dependency, sourceIndices: sources, state: state)
                    incoming[target].append(edge.id)
                    for index in sources { outgoing[index].append(edge.id) }
                    edges.append(edge)
                }
            }
            self.edges = edges
            nodes = snapshot.steps.enumerated().map { index, step in
                Node(id: index, stepID: step.id, title: step.title, kind: step.kind,
                     identifierIsUnique: indices[step.id]?.count == 1,
                     incomingEdges: incoming[index], outgoingEdges: outgoing[index],
                     nestedSteps: step.steps.count, otherwiseSteps: step.otherwise.count,
                     failureSteps: step.onFailure.count)
            }
            do {
                try HanlinWorkflowStep.validateGraph(snapshot.steps)
                originalValidationError = nil
            } catch {
                originalValidationError = error.localizedDescription
            }
        }
    }

    static func selection(at index: Int, in snapshot: Snapshot) throws -> Selection {
        guard snapshot.steps.indices.contains(index) else { throw Failure.unavailableStep }
        let stepID = snapshot.steps[index].id
        guard snapshot.steps.filter({ $0.id == stepID }).count == 1 else {
            throw Failure.ambiguousStep
        }
        return Selection(snapshot: snapshot, index: index)
    }

    static func resolve(_ selection: Selection, current: Snapshot) throws -> Int {
        guard current == selection.snapshot else { throw Failure.changedContext }
        guard current.steps.indices.contains(selection.index),
              sameText(current.steps[selection.index].id, selection.stepID) else {
            throw Failure.unavailableStep
        }
        guard current.steps.filter({ $0.id == selection.stepID }).count == 1 else {
            throw Failure.ambiguousStep
        }
        return selection.index
    }

    static func replacing(_ step: HanlinWorkflowStep, selection: Selection,
                          current: Snapshot) throws -> Snapshot {
        let index = try resolve(selection, current: current)
        guard sameText(step.id, selection.stepID) else { throw Failure.changedIdentity }
        var steps = current.steps
        steps[index] = step
        return try Snapshot(context: current.context, steps: steps)
    }

    static func predecessorID(for insertion: Insertion, current: Snapshot) throws -> String? {
        guard current == insertion.snapshot else { throw Failure.changedContext }
        guard let index = insertion.predecessorIndex else { return nil }
        return try selection(at: index, in: current).stepID
    }

    /// The caller obtains this exact step from HanlinWorkflowEditing.step.
    /// Incomplete new actions remain editable, just like the existing list.
    static func appending(_ step: HanlinWorkflowStep, insertion: Insertion,
                          current: Snapshot) throws -> Snapshot {
        let predecessor = try predecessorID(for: insertion, current: current)
        guard !current.steps.contains(where: { $0.id == step.id }) else {
            throw Failure.duplicateStep
        }
        let expected = predecessor.map { [$0] } ?? []
        guard step.dependencies.count == expected.count,
              zip(step.dependencies, expected).allSatisfy({ sameText($0.0, $0.1) }) else {
            throw Failure.unexpectedDependency
        }
        return try Snapshot(context: current.context, steps: current.steps + [step])
    }

    static func verifyApplied(_ expected: Snapshot, current: Snapshot) throws {
        guard expected == current else { throw Failure.writeNotRetained }
    }

    static func sameText(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }
}
