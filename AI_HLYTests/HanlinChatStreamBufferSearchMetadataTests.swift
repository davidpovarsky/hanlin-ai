import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Chat stream search metadata boundaries")
struct HanlinChatStreamBufferSearchMetadataTests {
    private enum Metadata: CaseIterable {
        case callID, queries, resources, snapshot
    }

    @Test
    func searchMetadataFlushesAdjacentAnswerAndReasoningWithoutLosingValues() throws {
        for reasoning in [false, true] {
            for metadata in Metadata.allCases {
                var delivered: [StreamData] = []
                // No await or sleep drives this oracle. A long interval keeps
                // the ordinary tail pending until the metadata boundary.
                let buffer = HanlinChatStreamBuffer(interval: .seconds(3_600)) {
                    delivered.append($0)
                }
                defer { buffer.cancel() }

                buffer.append(plain("first", reasoning: reasoning))
                buffer.append(plain("tail-a", reasoning: reasoning))
                buffer.append(plain("tail-b", reasoning: reasoning))
                try #require(delivered.count == 1)

                var marked = plain("marked", reasoning: reasoning)
                switch metadata {
                case .callID:
                    marked.searchActivityCallID = "original-search-call"
                case .queries:
                    marked.searchActivityQueries = []
                case .resources:
                    marked.searchActivityResources = []
                case .snapshot:
                    marked.isSearchResourceSnapshot = true
                }
                buffer.append(marked)

                // The pending plain tail and exact metadata packet must be
                // published separately, synchronously, and in their order.
                try #require(delivered.count == 3)
                #expect(text(in: delivered[0], reasoning: reasoning) == "first")
                #expect(text(in: delivered[1], reasoning: reasoning) == "tail-atail-b")
                #expect(text(in: delivered[2], reasoning: reasoning) == "marked")
                #expect(delivered[2].searchActivityCallID == marked.searchActivityCallID)
                #expect(delivered[2].searchActivityQueries == marked.searchActivityQueries)
                #expect(delivered[2].searchActivityResources?.isEmpty == marked.searchActivityResources?.isEmpty)
                #expect(delivered[2].isSearchResourceSnapshot == marked.isSearchResourceSnapshot)

                buffer.append(plain("after", reasoning: reasoning))
                try #require(delivered.count == 3)
                buffer.flush()
                try #require(delivered.count == 4)
                #expect(text(in: delivered[3], reasoning: reasoning) == "after")
            }
        }
    }

    @Test
    func bufferedSearchKeepsOriginalCallCorrelationAndSnapshotSuppression() throws {
        var adapter = HanlinStreamEventAdapter(runID: UUID())
        var delivered: [StreamData] = []
        var events: [AgentEvent] = []
        let buffer = HanlinChatStreamBuffer(interval: .seconds(3_600)) { data in
            delivered.append(data)
            events.append(contentsOf: adapter.events(from: data))
        }
        defer { buffer.cancel() }

        buffer.append(StreamData(content: "first"))
        buffer.append(StreamData(content: "tail"))
        try #require(delivered.count == 1)

        let callID = "canonical-search-call"
        buffer.append(StreamData(content: "",
            searchActivityCallID: callID,
            searchActivityQueries: ["original query"],
            searchActivityResources: []))
        try #require(delivered.count == 3)

        let starts = events.compactMap { event -> String? in
            guard case let .searchStarted(id, _, queries, _) = event else { return nil }
            #expect(queries == ["original query"])
            return id
        }
        let completions = events.compactMap { event -> String? in
            guard case let .searchCompleted(id, sources, output) = event else { return nil }
            #expect(sources.isEmpty)
            #expect(output == nil)
            return id
        }
        #expect(starts == [callID])
        #expect(completions == [callID])

        buffer.append(StreamData(content: "next tail"))
        try #require(delivered.count == 3)
        buffer.append(StreamData(content: "",
            searchActivityCallID: "snapshot-only-call",
            searchActivityQueries: ["snapshot-only query"],
            searchActivityResources: [],
            isSearchResourceSnapshot: true))
        try #require(delivered.count == 5)
        #expect(delivered[3].content == "next tail")
        #expect(delivered[4].content == "")
        #expect(delivered[4].searchActivityCallID == "snapshot-only-call")
        #expect(delivered[4].searchActivityQueries == ["snapshot-only query"])
        #expect(delivered[4].searchActivityResources?.isEmpty == true)
        #expect(delivered[4].isSearchResourceSnapshot)

        // Exercise the actual adapter's existing distinction between an
        // executed search and a resource snapshot, without a search provider.
        let finalStarts = events.compactMap { event -> String? in
            guard case let .searchStarted(id, _, _, _) = event else { return nil }
            return id
        }
        let finalCompletions = events.compactMap { event -> String? in
            guard case let .searchCompleted(id, _, _) = event else { return nil }
            return id
        }
        #expect(finalStarts == [callID])
        #expect(finalCompletions == [callID])
    }

    private func plain(_ value: String, reasoning: Bool) -> StreamData {
        reasoning ? StreamData(reasoning: value) : StreamData(content: value)
    }

    private func text(in data: StreamData, reasoning: Bool) -> String? {
        reasoning ? data.reasoning : data.content
    }
}
