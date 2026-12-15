import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinPolishTests {
    private let token = #"data: {"choices":[{"delta":{"content":"corrected"}}]}"#

    private func receive(_ lines: [String]) async throws -> String {
        let source = AsyncStream<String> { continuation in
            for line in lines { continuation.yield(line) }
            continuation.finish()
        }
        var text = ""
        for try await part in HanlinPolish.stream(source) { text += part }
        return text
    }

    @Test func requiresSuccessfulTerminalEvenAfterUsefulTokens() async throws {
        for tail in ["", #"data: {"error":{"message":"failed"}}"#,
                     #"data: {"choices":[{"finish_reason":"length"}]}"#, "data: invalid"] {
            await #expect(throws: URLError.self) { try await receive([token, tail]) }
        }
        let success = #"data: {"choices":[{"finish_reason":"stop"}]}"#
        #expect(try await receive([token, success, "data: invalid"]) == "corrected")
        #expect(try await receive([token, "data: [DONE]"]) == "corrected")
    }

    @Test func partialReplacementCannotSurviveRefusalOrMalformedFrame() async throws {
        for frame in [
            #"data: {"choices":[{"delta":{"refusal":"declined"},"finish_reason":"stop"}]}"#,
            #"data: {"choices":[{"delta":{"content":["missing"]}}]}"#,
            #"data: {"choices":[{"delta":42}]}"#,
            #"data: {"choices":[{"finish_reason":false}]}"#
        ] {
            await #expect(throws: URLError.self) { try await receive([token, frame, "data: [DONE]"]) }
        }
        let role = #"data: {"choices":[{"delta":{"role":"assistant","content":null},"finish_reason":null}]}"#
        let end = #"data: {"choices":[{"delta":{"content":"!","refusal":null},"finish_reason":"stop"}]}"#
        #expect(try await receive([role, token, end]) == "corrected!")
    }

    @Test func cancellingConsumerTerminatesProducer() async {
        let (input, writer) = AsyncStream<String>.makeStream()
        let (events, signal) = AsyncStream<Bool>.makeStream()
        writer.onTermination = { _ in signal.yield(true); signal.finish() }
        let consumer = Task {
            for try await _ in HanlinPolish.stream(input) { }
        }
        consumer.cancel()
        _ = await consumer.result
        let timeout = Task {
            try await Task.sleep(for: .seconds(3))
            signal.yield(false)
        }
        defer { timeout.cancel(); writer.finish() }
        var iterator = events.makeAsyncIterator()
        #expect(await iterator.next() == true)
    }

    @Test func onlyCurrentExplicitResultCanBeConsumedOnce() throws {
        var review = HanlinPolish.Review()
        let first = review.begin()
        let cancelled = try #require(first)
        #expect(review.begin() == nil)
        review.invalidate()
        let second = review.begin()
        let current = try #require(second)
        review.complete(cancelled, output: "late")
        #expect(review.take() == nil)
        review.complete(current, output: "result")
        #expect(review.take() == "result")
        #expect(review.take() == nil)
        let third = review.begin()
        let edited = try #require(third)
        review.complete(edited, output: "edited")
        review.invalidate()
        #expect(review.take() == nil)
    }

    @Test func replacementRequiresOriginalConversationOwnerAndRevision() {
        let owner = UUID(), revision = UUID()
        let request = HanlinPolish.Request(context: "chat", owner: owner, revision: revision,
            text: "A🌍B", selection: NSRange(location: 1, length: 2))
        #expect(request.input == "🌍")
        #expect(request.edit("שלום", context: "chat", owner: owner, revision: revision)?.text == "AשלוםB")
        #expect(request.edit("x", context: "chat", owner: owner, revision: UUID()) == nil)
        #expect(request.edit("x", context: "chat", owner: UUID(), revision: revision) == nil)
        #expect(request.edit("x", context: "other", owner: owner, revision: revision) == nil)
    }

    @Test func explicitApplyReturnsOnlyOnceToTheCurrentDraft() async throws {
        var review = HanlinPolish.Review()
        let owner = UUID(), revision = UUID()
        let request = HanlinPolish.Request(context: "chat", owner: owner, revision: revision,
            text: "original", selection: NSRange(location: 3, length: 0))
        var draft = request.input
        var writes = 0
        let generation = review.begin()
        let id = try #require(generation)
        review.complete(id, output: try await receive([token, "data: [DONE]"]))
        #expect(draft == "original")
        for _ in 0..<2 {
            try review.apply { result in
                let edit = try #require(request.edit(result, context: "chat", owner: owner, revision: revision))
                writes += 1
                draft = edit.text
            }
        }
        #expect(writes == 1)
        #expect(draft == "corrected")
    }
}
