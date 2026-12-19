import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Message revision graph")
struct HanlinMessageRevisionGraphTests {
    @Test(arguments: [0, 2, 4])
    func editingKeepsEveryOriginalTurnAndOnlySendsThePrefix(at index: Int) throws {
        let original = (0..<6).map { _ in UUID() }
        let conversation = UUID(), edited = UUID(), answer = UUID()
        var graph = try HanlinMessageRevisionGraph(conversationID: conversation, path: original)
        let root = graph.active
        try graph.edit(source: original[index], user: edited, assistant: answer, expected: graph.generation)
        #expect(graph.current == Array(original.prefix(index)) + [edited, answer])
        let data = try JSONEncoder().encode(graph)
        var reopened = try JSONDecoder().decode(HanlinMessageRevisionGraph.self, from: data)
        try reopened.synchronize(conversation: conversation, visible: graph.current,
                                 archived: Set(original[index...]))
        try reopened.select(root, for: edited, expected: reopened.generation)
        #expect(reopened.current == original)
        #expect(reopened.choices(for: original[index]).count == 2)
    }

    @Test func multipleVersionsDoNotAdmitStaleWritersOrUnrelatedBranches() throws {
        let first = UUID(), second = UUID(), alternate = UUID(), last = UUID()
        var graph = try HanlinMessageRevisionGraph(conversationID: UUID(), path: [first, second])
        let initial = graph.generation, root = graph.active
        try graph.edit(source: second, user: alternate, assistant: UUID(), expected: initial)
        #expect(throws: HanlinMessageRevisionGraph.Failure.stale) {
            try graph.select(root, for: alternate, expected: initial)
        }
        try graph.edit(source: alternate, user: last, assistant: UUID(), expected: graph.generation)
        #expect(graph.choices(for: last).count == 3)
        let earlier = UUID()
        try graph.edit(source: first, user: earlier, assistant: UUID(), expected: graph.generation)
        #expect(graph.choices(for: last).isEmpty)
        #expect(graph.choices(for: earlier).count == 2)
    }

    @Test func rejectsForeignMissingOrDuplicateRowsWithoutMutating() throws {
        let original = UUID(), owner = UUID()
        var graph = try HanlinMessageRevisionGraph(conversationID: owner, path: [original])
        let before = graph
        #expect(throws: HanlinMessageRevisionGraph.Failure.stale) {
            try graph.synchronize(conversation: UUID(), visible: [original], archived: [])
        }
        #expect(throws: HanlinMessageRevisionGraph.Failure.stale) {
            try graph.synchronize(conversation: owner, visible: [], archived: [])
        }
        #expect(throws: HanlinMessageRevisionGraph.Failure.stale) {
            try graph.edit(source: original, user: original, assistant: UUID(), expected: graph.generation)
        }
        #expect(graph == before)
    }
}
