#if os(iOS) && !targetEnvironment(macCatalyst)
import Foundation
import Observation
import Testing
import HanlinChatCore
@testable import HanlinScriptExtensions
import HanlinTranslationUI
@preconcurrency import TranslationUIProvider

@Observable
private final class CompactTranslationContext: TranslationUIProviderContext {
    var inputText: AttributedString? = AttributedString("Original selected context")
    let allowsReplacement = true
    private(set) var finished: [AttributedString?] = []
    private(set) var expansions = 0
    func finish(translation: AttributedString?) { finished.append(translation) }
    func expandSheet() { expansions += 1 }
}

private final class TranslationHTTPState: @unchecked Sendable {
    private let lock = NSLock()
    private var captured: [URLRequest] = []
    private var stopped: [String] = []
    func reset() { lock.withLock { captured = []; stopped = [] } }
    func record(_ request: URLRequest) { lock.withLock { captured.append(request) } }
    func stop(_ prompt: String) { lock.withLock { stopped.append(prompt) } }
    var requests: [URLRequest] { lock.withLock { captured } }
    func stopCount(_ prompt: String) -> Int { lock.withLock { stopped.filter { $0 == prompt }.count } }
}

private final class TranslationHTTPProtocol: URLProtocol, @unchecked Sendable {
    static let state = TranslationHTTPState()
    private var prompt = ""
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "translation-fixture.invalid"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var request = request
        var body = request.httpBody ?? Data()
        if body.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&bytes, maxLength: bytes.count)
                if count <= 0 { break }
                body.append(contentsOf: bytes.prefix(count))
            }
        }
        request.httpBody = body
        Self.state.record(request)
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        prompt = (json["messages"] as? [[String: Any]])?.last { $0["role"] as? String == "user" }?["content"] as? String ?? ""
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream", "x-request-id": "translation-original-fixture"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        event(["choices": [["index": 0, "delta": ["content": "partial-" + prompt]]]])
        if prompt == "old" {
            // Buffered while the first consumer callback replaces its run. The
            // old task must not publish this frame into either visible response.
            event(["choices": [["index": 0, "delta": ["content": "-stale-buffered-frame"]]]])
        }
        if prompt == "complete" {
            event(["choices": [["index": 0, "delta": [:], "finish_reason": "stop"]],
                   "usage": ["prompt_tokens": 4, "completion_tokens": 2, "total_tokens": 6]])
            client?.urlProtocol(self, didLoad: Data("data: [DONE]\n\n".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        // All other real URLSession requests stay open until cancellation.
    }
    private func event(_ value: [String: Any]) {
        guard let bytes = try? JSONSerialization.data(withJSONObject: value) else { return }
        var frame = Data("data: ".utf8)
        frame.append(bytes)
        frame.append(Data("\n\n".utf8))
        client?.urlProtocol(self, didLoad: frame)
    }
    override func stopLoading() { Self.state.stop(prompt) }
}

@MainActor
private final class TranslationEventProbe {
    var ids: [UUID] = []
    var replaced = false
    var previous: UUID?
    var replacement: UUID?
}

@Suite("Original Translation session run ownership", .serialized)
@MainActor
struct HanlinTranslationProviderSessionTests {
    private func makeSession(_ context: CompactTranslationContext) -> TranslationProviderSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TranslationHTTPProtocol.self]
        let model = HanlinCompactAgentConfiguration(
            endpoint: URL(string: "https://translation-fixture.invalid/v1/chat/completions")!,
            apiKey: "fixture-only", modelID: "fixture-model", company: "OpenAI", apiType: "OpenAI")
        let client = HanlinCompactAgentClient(configurationLoader: { model },
            engine: HanlinChatEngine(sessionConfiguration: configuration))
        return TranslationProviderSession(context: context,
            services: HanlinTranslationHostServices(agentClient: client, loadSnapshot: { nil }))
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test
    func cancellationAndReplacementKeepPartialTextAndRejectStaleOriginalEvents() async throws {
        TranslationHTTPProtocol.state.reset()
        let context = CompactTranslationContext()
        let session = makeSession(context)
        let probe = TranslationEventProbe()
        session.onChatEvent = { [weak session] id, event in
            probe.ids.append(id)
            if event.content == "partial-old", !probe.replaced {
                probe.replaced = true
                probe.previous = id
                session?.cancelChat()
                session?.sourceText = "Replacement selected context"
                session?.sendChatMessage("new")
                probe.replacement = session?.chatRunID
            }
        }
        session.sendChatMessage("old")
        let initialID = try #require(session.chatRunID)
        defer { session.cancelChat() }
        try await waitUntil { session.chatMessages.last?.content == "partial-new" }
        let replacementID = try #require(probe.replacement)
        #expect(probe.previous == initialID && initialID != replacementID)
        #expect(session.chatRunID == replacementID && session.isChatStreaming)
        #expect(session.chatMessages.map(\.content) == ["old", "partial-old", "new", "partial-new"])
        #expect(session.chatError == nil && session.chatTokenUsage == nil && session.chatFinishReason == nil)
        #expect(Set(probe.ids) == [initialID, replacementID])
        try await waitUntil { TranslationHTTPProtocol.state.stopCount("old") > 0 }
        #expect(TranslationHTTPProtocol.state.stopCount("new") == 0)
        let requests = TranslationHTTPProtocol.state.requests
        try #require(requests.count == 2)
        let first = String(decoding: try #require(requests[0].httpBody), as: UTF8.self)
        let second = String(decoding: try #require(requests[1].httpBody), as: UTF8.self)
        #expect(first.contains("Original selected context") && !first.contains("Replacement selected context"))
        #expect(second.contains("Replacement selected context") && second.contains("partial-old"))
        #expect(!second.contains("stale-buffered-frame"))
        session.cancelChat()
        try await waitUntil { TranslationHTTPProtocol.state.stopCount("new") > 0 }
        #expect(session.chatRunID == nil && !session.isChatStreaming)
        #expect(session.chatMessages.last?.content == "partial-new")
    }

    @Test
    func finishKeepsTheOriginalContextResultAndStopsItsProducer() async throws {
        TranslationHTTPProtocol.state.reset()
        let context = CompactTranslationContext()
        let session = makeSession(context)
        session.sendChatMessage("finish")
        try await waitUntil { session.chatMessages.last?.content == "partial-finish" }
        session.translatedText = "Selected translation"
        session.finish()
        try #require(context.finished.count == 1)
        let translation = try #require(context.finished[0])
        #expect(String(translation.characters) == "Selected translation")
        #expect(session.chatRunID == nil && !session.isChatStreaming && session.chatError == nil)
        #expect(session.chatMessages.last?.content == "partial-finish")
        try await waitUntil { TranslationHTTPProtocol.state.stopCount("finish") > 0 }
    }

    @Test
    func releasingTheSessionCancelsTheActualOriginalRequest() async throws {
        TranslationHTTPProtocol.state.reset()
        let context = CompactTranslationContext()
        var owner: TranslationProviderSession? = makeSession(context)
        weak var released = owner
        owner?.sendChatMessage("release")
        try await waitUntil { owner?.chatMessages.last?.content == "partial-release" }
        owner = nil
        try await waitUntil { released == nil && TranslationHTTPProtocol.state.stopCount("release") > 0 }
        #expect(context.finished.isEmpty, "Deinitialization does not fabricate a context.finish result.")
    }

    @Test
    func completionKeepsOnlyObservedUsageMetadataAndCorrelatedEvents() async throws {
        TranslationHTTPProtocol.state.reset()
        let session = makeSession(CompactTranslationContext())
        let probe = TranslationEventProbe()
        session.onChatEvent = { id, _ in probe.ids.append(id) }
        session.sendChatMessage("complete")
        let runID = try #require(session.chatRunID)
        try await waitUntil { !session.isChatStreaming }
        #expect(session.chatRunID == nil && session.chatError == nil)
        #expect(session.chatMessages.last?.content == "partial-complete")
        #expect(session.chatTokenUsage?.inputTokens == 4 && session.chatTokenUsage?.outputTokens == 2)
        #expect(session.chatFinishReason == "stop")
        #expect(session.chatResponseMetadata?.providerRequestID == "translation-original-fixture")
        #expect(!probe.ids.isEmpty && Set(probe.ids) == [runID])
    }
}

@Suite("Translation product catalog ownership")
struct HanlinTranslationProductCatalogTests {
    private func app(_ name: String, generation: UInt64 = 1, native: Bool = true) throws -> HanlinScriptTranslationUISnapshot {
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "install-" + name),
            packageID: try .init(validating: name), generation: generation, entrypointID: "translation")
        return .init(identity: identity, appID: name, displayName: name, entrypointID: "translation",
            nativePresentation: native ? .init(engine: .scriptwidget,
                programRef: "program.json", programSHA256: String(repeating: "a", count: 64)) : nil)
    }

    @Test func discoveryPreservesProductOwnershipAndSuppressesDuplicateOrInactiveEntries() throws {
        let own = try app("fixture.own")
        let same = try app("fixture.own", generation: 2)
        let sibling = try app("fixture.sibling")
        let inactive = try app("fixture.inactive")
        let legacy = try app("fixture.legacy", native: false)
        let primary = HanlinScriptExtensionSnapshot(generatedAt: .now, translationApps: [own])
        let companion = HanlinScriptExtensionSnapshot(generatedAt: .now,
            translationApps: [same, sibling, inactive, legacy],
            inactiveWidgetInstallations: [inactive.identity.installedPackageID.rawValue])
        let entries = HanlinTranslationHostServices.catalog(primary: primary, companion: companion)
        #expect(entries == [
            .init(source: .primary, app: own), .init(source: .companion, app: sibling)
        ])
        #expect(HanlinTranslationHostServices.catalog(primary: nil, companion: companion) ==
            [.init(source: .companion, app: same), .init(source: .companion, app: sibling)])
    }

    @Test func nativeLookupUsesExplicitOwnerStoreAndDoesNotFallBack() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let primary = HanlinScriptExtensionStore(root: root.appending(path: "primary"))
        let companion = HanlinScriptExtensionStore(root: root.appending(path: "companion"))
        let primaryApp = try app("fixture.primary")
        let companionApp = try app("fixture.companion")
        try primary.save(.init(generatedAt: .now, translationApps: [primaryApp]))
        try companion.save(.init(generatedAt: .now, translationApps: [companionApp]))

        let client = HanlinCompactAgentClient(configurationLoader: { nil })
        let services = HanlinTranslationHostServices(agentClient: client, loadSnapshot: { try primary.load() },
            loadStore: { primary }, companionStore: { companion })
        let entries = services.availableApps()
        try #require(entries == [.init(source: .primary, app: primaryApp), .init(source: .companion, app: companionApp)])
        #expect(try services.store(for: entries[0].source).root == primary.root)
        #expect(try services.store(for: entries[1].source).root == companion.root)
        for entry in entries {
            let request = HanlinNativePresentationRequest(identity: entry.app.identity, kind: .translationUI)
            let store = try services.store(for: entry.source)
            let snapshot = try #require(try store.loadReadOnly())
            let descriptor = try #require(entry.app.nativePresentation)
            #expect(try HanlinNativePresentationExecutor.descriptor(for: request, in: snapshot) == descriptor)
        }

        let onlyPrimary = HanlinTranslationHostServices(agentClient: client,
            loadSnapshot: { try primary.load() }, loadStore: { primary })
        #expect(onlyPrimary.availableApps() == [.init(source: .primary, app: primaryApp)])
        #expect(throws: HanlinScriptExtensionStoreError.appGroupUnavailable) {
            try onlyPrimary.store(for: .companion)
        }
        let unavailablePrimary = HanlinTranslationHostServices(agentClient: client,
            loadSnapshot: { throw HanlinScriptExtensionStoreError.storageBusy },
            loadStore: { throw HanlinScriptExtensionStoreError.storageBusy }, companionStore: { companion })
        #expect(unavailablePrimary.availableApps() == [.init(source: .companion, app: companionApp)])
        #expect(throws: HanlinScriptExtensionStoreError.storageBusy) {
            try unavailablePrimary.store(for: .primary)
        }
    }
}
#endif
