#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(TranslationUIProvider)
import Foundation
import HanlinScriptExtensions
import Observation
import Testing
@preconcurrency import TranslationUIProvider
@testable import AI_Hanlin
@testable import HanlinTranslationUI

@MainActor
struct HanlinTranslationOutputLifetimeTests {
    enum Completion: CaseIterable, Sendable {
        case success, failure
    }

    private struct FixtureFailure: Error {}

    @Test(arguments: Completion.allCases)
    func quickToolsRetiresOldCompletionBeforeReplacementPublishes(_ completion: Completion) async {
        let run = QuickTranslationRun()
        let old = TranslationResultGate<AsyncThrowingStream<String, Error>>()
        let current = TranslationResultGate<AsyncThrowingStream<String, Error>>()
        let first = run.start(failureText: "Old error") { try await old.wait() }
        await old.waitUntilStarted()
        let second = run.start(failureText: "Current error") { try await current.wait() }
        await current.waitUntilStarted()
        switch completion {
        case .success: old.resolve(.success(stream("Obsolete translation")))
        case .failure: old.resolve(.failure(FixtureFailure()))
        }
        await first.value
        #expect(first.isCancelled)
        #expect(run.isBusy && run.text.isEmpty)

        current.resolve(.success(stream("Current translation")))
        await second.value
        #expect(!run.isBusy && run.text == "Current translation")
    }

    @Test
    func quickToolsStopsWaitingOnItsOwnedStreamOnCancellation() async {
        let run = QuickTranslationRun()
        let source = AsyncThrowingStream<String, Error>.makeStream()
        let started = AsyncStream<Void>.makeStream()
        let terminated = AsyncStream<Void>.makeStream()
        source.continuation.onTermination = { reason in
            if case .cancelled = reason {
                terminated.continuation.yield(())
            }
            terminated.continuation.finish()
        }
        let work = run.start(failureText: "Obsolete failure") {
            started.continuation.yield(())
            return source.stream
        }
        var start = started.stream.makeAsyncIterator()
        _ = await start.next()
        run.cancel()
        await work.value
        source.continuation.finish()
        var termination = terminated.stream.makeAsyncIterator()
        #expect(await termination.next() != nil)
        #expect(work.isCancelled && !run.isBusy && run.text.isEmpty)
    }

    @Test
    func providerDiscardedTaskCannotPublishAfterCancellation() async {
        let session = makeProviderSession()
        let gate = TranslationResultGate<String>()
        let input = session.sourceText
        let work = Task { await session.translateSelection(input) { _ in try await gate.wait() } }
        await gate.waitUntilStarted()
        #expect(session.isTranslating)
        work.cancel()
        gate.resolve(.success("Obsolete system translation"))
        await work.value
        #expect(!session.isTranslating && session.translatedText.isEmpty)
    }

    @Test
    func providerByteDistinctSourceChangeRetiresOldResultWithoutEndingNewWork() async {
        let session = makeProviderSession()
        let old = TranslationResultGate<String>()
        let current = TranslationResultGate<String>()
        let composed = "café שלום 🌍"
        let decomposed = "cafe\u{0301} שלום 🌍"
        #expect(composed == decomposed)
        session.sourceText = composed
        session.translatedText = "Previous result"
        let first = Task { await session.translateSelection(composed) { _ in try await old.wait() } }
        await old.waitUntilStarted()

        session.updateSourceTextIfNeeded(decomposed)
        #expect(session.sourceText.utf8.elementsEqual(decomposed.utf8))
        #expect(!session.isTranslating && session.translatedText.isEmpty)
        let second = Task { await session.translateSelection(decomposed) { _ in try await current.wait() } }
        await current.waitUntilStarted()
        old.resolve(.success("Obsolete system translation"))
        await first.value
        #expect(session.isTranslating && session.translatedText.isEmpty)

        current.resolve(.success("Current system translation"))
        await second.value
        #expect(!session.isTranslating && session.translatedText == "Current system translation")
    }

    @Test
    func clearingSelectionRetiresResultAndCannotReplaceWithPreviousText() async {
        let context = LocalTranslationContext()
        let session = makeProviderSession(context)
        let gate = TranslationResultGate<String>()
        let input = session.sourceText
        session.translatedText = "Previous translation"
        let work = Task { await session.translateSelection(input) { _ in try await gate.wait() } }
        await gate.waitUntilStarted()
        context.inputText = nil
        session.updateSourceTextIfNeeded("")
        #expect(session.sourceText.isEmpty && session.translatedText.isEmpty && !session.isTranslating)
        gate.resolve(.success("Obsolete result"))
        await work.value
        session.finish()
        #expect(context.finished.count == 1)
        #expect(context.finished.first.flatMap { $0 } == nil)
    }

    @Test
    func finishingProviderSessionRetiresSuspendedResult() async {
        let context = LocalTranslationContext()
        let session = makeProviderSession(context)
        let gate = TranslationResultGate<String>()
        let input = session.sourceText
        let work = Task { await session.translateSelection(input) { _ in try await gate.wait() } }
        await gate.waitUntilStarted()
        session.finish()
        gate.resolve(.success("Obsolete system translation"))
        await work.value
        #expect(context.finished.count == 1)
        #expect(context.finished.first.flatMap { $0 } == nil)
        #expect(!session.isTranslating && session.translatedText.isEmpty)
    }

    private func stream(_ text: String) -> AsyncThrowingStream<String, Error> {
        .init { continuation in
            continuation.yield(text)
            continuation.finish()
        }
    }

    private func makeProviderSession(_ context: LocalTranslationContext = .init()) -> TranslationProviderSession {
        let client = HanlinCompactAgentClient(configurationLoader: { nil })
        return TranslationProviderSession(context: context,
            services: HanlinTranslationHostServices(agentClient: client, loadSnapshot: { nil }))
    }
}

@Observable
private final class LocalTranslationContext: TranslationUIProviderContext {
    var inputText: AttributedString? = AttributedString("Original selected text")
    let allowsReplacement = true
    private(set) var finished: [AttributedString?] = []

    func finish(translation: AttributedString?) { finished.append(translation) }
    func expandSheet() {}
}

@MainActor
private final class TranslationResultGate<Value: Sendable> {
    private let entered = AsyncStream<Void>.makeStream()
    private var pending: CheckedContinuation<Value, Error>?

    func wait() async throws -> Value {
        try await withCheckedThrowingContinuation {
            pending = $0
            entered.continuation.yield(())
        }
    }

    func waitUntilStarted() async {
        var iterator = entered.stream.makeAsyncIterator()
        _ = await iterator.next()
    }

    func resolve(_ result: Result<Value, Error>) {
        let completion = pending
        pending = nil
        completion?.resume(with: result)
    }
}
#endif
