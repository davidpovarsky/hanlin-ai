import Foundation
import Testing
@preconcurrency import Translation
import HanlinScriptDeviceServices

/// Real native-model acceptance fixtures. Missing installed languages fail the
/// prerequisite explicitly; these tests neither skip nor silently download.
@MainActor
struct HanlinAppleTranslationNativeFixtures {
    private func requireInstalledPair() async throws {
        let native = LanguageAvailability()
        let state = await native.status(from: .init(identifier: "en"), to: .init(identifier: "es"))
        try #require(state == .installed, "Install English and Spanish through the real system translation interface before running this fixture.")
    }

    @Test
    func actualInstalledTextAndBatchTranslationPreserveIdentityAndFormatting() async throws {
        try await requireInstalledPair()
        guard #available(iOS 26.4, *) else {
            Issue.record("Native attributed translation requires iOS26.4 or later.")
            return
        }
        let progress = HanlinTranslationFixtureProgress()
        var single = HanlinTranslationRequest(operation: .translateText)
        single.sourceLanguage = "en"; single.targetLanguage = "es"
        single.text = "Hello"; single.clientIdentifier = "greeting"
        var batch = HanlinTranslationRequest(operation: .translateBatch)
        batch.sourceLanguage = "en"; batch.targetLanguage = "es"
        batch.items = [
            .init(text: "Thank you.", clientIdentifier: "duplicate"),
            .init(text: "I am reading a book.", clientIdentifier: "duplicate"),
            .init(text: "The product is HanlinFIXTURE_Alpha.", clientIdentifier: "formatted", spans: [
                .init(utf16Location: 15, utf16Length: 19, inlineIntents: [.stronglyEmphasized], skipsTranslation: true)
            ])
        ]
        async let firstResult = HanlinAppleTranslationService().execute(single)
        async let batchResult = HanlinAppleTranslationService().execute(batch, progress: { event in await progress.append(event) })
        let (first, grouped) = try await (firstResult, batchResult)
        #expect(first.completionStatus == "completed" && first.failure == nil)
        let translated = try #require(first.responses.first)
        #expect(translated.sourceText == "Hello" && translated.clientIdentifier == "greeting")
        #expect(translated.targetText.localizedCaseInsensitiveContains("hola"))
        #expect(Locale.Language(identifier: translated.targetLanguage).languageCode?.identifier == "es")
        #expect(grouped.completionStatus == "completed" && grouped.failure == nil)
        #expect(grouped.responses.map(\.requestIndex) == [0, 1, 2])
        #expect(grouped.responses.map(\.clientIdentifier) == ["duplicate", "duplicate", "formatted"])
        #expect(grouped.responses.count == 3)
        guard grouped.responses.count == 3 else { return }
        #expect(grouped.responses[0].targetText.localizedCaseInsensitiveContains("gracias"))
        #expect(grouped.responses[1].targetText.localizedCaseInsensitiveContains("libro"))
        let formatted = grouped.responses[2]
        #expect(formatted.targetText.contains("HanlinFIXTURE_Alpha"))
        var preservedToken = false
        for span in formatted.targetSpans where span.skipsTranslation == true {
            let range = try span.range(in: formatted.targetText)
            if formatted.targetText[range].contains("HanlinFIXTURE_Alpha") {
                preservedToken = true
                #expect(span.inlineIntents?.contains(.stronglyEmphasized) == true)
            }
        }
        #expect(preservedToken)
        let events = await progress.events
        #expect(events.compactMap(\.response).count == 3)
        #expect(events.last?.stage == "finished")
        #expect(events.last?.completedUnitCount == 3)
        #expect(events.last?.totalUnitCount == 3)
        #expect(grouped.canRequestDownloads == false)
    }

    @Test
    func cancellationAfterActualNativeBatchResponseSuppressesCompletion() async throws {
        try await requireInstalledPair()
        let barrier = HanlinTranslationFixtureBarrier()
        var request = HanlinTranslationRequest(operation: .translateBatch)
        request.sourceLanguage = "en"; request.targetLanguage = "es"
        request.items = (0..<24).map { .init(text: "This is the actual translation fixture number \($0).", clientIdentifier: String($0)) }
        let task = Task {
            do {
                return try await HanlinAppleTranslationService().execute(request, progress: { event in
                    if let response = event.response { await barrier.pauseOnce(response) }
                })
            } catch {
                await barrier.failBeforeResponse(error.localizedDescription)
                throw error
            }
        }
        let failure = await barrier.waitForResponse()
        if let failure {
            Issue.record("Native translation failed before a cancellation boundary: \(failure)")
            _ = try? await task.value
            return
        }
        let observed = await barrier.firstResponse
        let actual = try #require(observed)
        #expect(!actual.targetText.isEmpty)
        #expect(actual.sourceText.contains("actual translation fixture"))
        task.cancel()
        await barrier.release()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

private actor HanlinTranslationFixtureProgress {
    var events: [HanlinAppleTranslationProgress] = []
    func append(_ event: HanlinAppleTranslationProgress) { events.append(event) }
}
private actor HanlinTranslationFixtureBarrier {
    private(set) var firstResponse: HanlinAppleTranslationResponse?
    private var failure: String?
    private var waiter: CheckedContinuation<String?, Never>?
    private var paused: CheckedContinuation<Void, Never>?
    private var released = false

    func waitForResponse() async -> String? {
        if firstResponse != nil { return nil }
        if let failure { return failure }
        return await withCheckedContinuation { waiter = $0 }
    }
    func pauseOnce(_ response: HanlinAppleTranslationResponse) async {
        guard firstResponse == nil else { return }
        firstResponse = response
        waiter?.resume(returning: nil); waiter = nil
        guard !released else { return }
        await withCheckedContinuation { paused = $0 }
    }
    func failBeforeResponse(_ description: String) {
        guard firstResponse == nil else { return }
        failure = description
        waiter?.resume(returning: description); waiter = nil
    }
    func release() {
        released = true
        paused?.resume(); paused = nil
    }
}
