#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original route/controller fixtures. Their supplied operation receipts test
/// ownership, correlation and cancellation; they do not prove native language
/// download, translation quality, SwiftUI presentation or device acceptance.
@MainActor
@Suite("Translation native UI original session lifecycle")
struct HanlinAppleTranslationUITests {
    private func session() -> NativeAppSession {
        .init(appID: HanlinAppleTranslationRoute.appID, presentationStyle: .fullScreen)
    }

    private func controller(_ session: NativeAppSession,
                            operation: HanlinAppleTranslationController.Operation? = nil) throws -> HanlinAppleTranslationController {
        let value = try HanlinAppleTranslationController(context: .init(session: session), installedOperation: operation)
        value.presentationChanged(visible: true, foreground: true)
        return value
    }

    private func request(_ operation: HanlinTranslationOperation = .translateText,
                         mode: HanlinTranslationMode = .interactive) -> HanlinTranslationRequest {
        var value = HanlinTranslationRequest(operation: operation)
        value.mode = mode; value.sourceLanguage = "en"; value.targetLanguage = "fr"
        if operation == .translateText { value.text = "Hello" }
        return value
    }

    private func response(index: Int, input: HanlinAppleTranslationInput, target: String = "Bonjour") throws -> HanlinAppleTranslationResponse {
        var object: [String: Any] = ["requestIndex": index, "sourceLanguage": "en", "targetLanguage": "fr",
            "sourceText": input.text, "targetText": target, "sourceSpans": [], "targetSpans": []]
        if let identifier = input.clientIdentifier { object["clientIdentifier"] = identifier }
        return try JSONDecoder().decode(HanlinAppleTranslationResponse.self,
            from: JSONSerialization.data(withJSONObject: object))
    }

    @Test func routeUsesOnlyCanonicalRequestAndRejectsAuthorityFields() throws {
        var original = request(.translateBatch)
        original.items = [.init(text: "A", clientIdentifier: "same"), .init(text: "B", clientIdentifier: "same")]
        let route = try HanlinAppleTranslationRoute.route(request: original)
        #expect(Set(route.payload.values.keys) == ["request"])
        let routeRequest = try HanlinAppleTranslationRoute.request(from: route)
        let decoded = try #require(routeRequest)
        #expect(decoded.items == original.items && decoded.mode == .interactive)
        #expect(try HanlinAppleTranslationRoute.request(from: HanlinAppleTranslationRoute.route()) == nil)
        for invalid in [
            NativeAppRoute(appID: "foreign", screen: route.screen, payload: route.payload),
            NativeAppRoute(appID: route.appID, screen: "foreign", payload: route.payload),
            NativeAppRoute(appID: route.appID, screen: route.screen,
                payload: .dictionary(["request": route.payload.string("request")!, "owner": "foreign"]))
        ] {
            #expect(throws: HanlinAppleTranslationRoute.Failure.self) { try HanlinAppleTranslationRoute.request(from: invalid) }
        }
        let nullRequest = NativeAppRoute(appID: route.appID, screen: route.screen,
            payload: .dictionary(["request": "{\"operation\":\"translate_text\",\"mode\":\"interactive\",\"text\":null}"]))
        #expect(throws: (any Error).self) { try HanlinAppleTranslationRoute.request(from: nullRequest) }
    }

    @Test func editorUsesCanonicalSpanValidationAndKeepsOperationParametersExact() throws {
        var draft = HanlinAppleTranslationDraft()
        draft.items[0].text = "A😀B"
        draft.items[0].spansJSON = "[{\"utf16Location\":1,\"utf16Length\":1,\"skipsTranslation\":true}]"
        #expect(throws: (any Error).self) { try draft.request(operation: .translateText) }
        draft.items[0].spansJSON = "[{\"utf16Location\":1,\"utf16Length\":2,\"skipsTranslation\":true}]"
        draft.items[0].includesClientIdentifier = true
        draft.items[0].clientIdentifier = ""
        let valid = try draft.request(operation: .translateText)
        #expect(valid.spans?.first?.utf16Length == 2 && valid.clientIdentifier == "")
        let discovery = try draft.request(operation: .supportedLanguages)
        #expect(discovery.text == nil && discovery.spans == nil && discovery.mode == nil && discovery.sourceLanguage == nil)
        draft.mode = .installed
        #expect(throws: (any Error).self) { try draft.request(operation: .translateText) }
        let preparation = try draft.request(operation: .prepareLanguages)
        #expect(preparation.mode == .interactive && preparation.text == nil)
    }

    @Test func distinctOriginalNativeSessionsCannotBorrowAClosedOwner() throws {
        let first = session(), second = session()
        let a = NativeAppContext(session: first), b = NativeAppContext(session: second)
        #expect(a.platform.hostServices.context.appSessionID != b.platform.hostServices.context.appSessionID)
        _ = try controller(first)
        first.close()
        #expect(throws: HanlinAppleTranslationRoute.Failure.self) { try controller(first) }
        #expect(throws: HanlinAppleTranslationRoute.Failure.self) { try HanlinAppleTranslationController(context: .init()) }
        _ = try controller(second)
    }

    @Test func outOfOrderBatchResponsesUseIndexAndAllowRepeatedCallerIdentifiers() async throws {
        let value = try controller(session()), gate = SuspendedTranslationUIOperation()
        var original = request(.translateBatch)
        let inputs = [HanlinAppleTranslationInput(text: "first", clientIdentifier: "duplicate"),
            HanlinAppleTranslationInput(text: "second", clientIdentifier: "duplicate")]
        original.items = inputs
        try value.start(original)
        let id = try #require(value.invocation?.id)
        let runner = Task { await value.executeInvocation(id, operation: gate.invoke) }
        await gate.waitUntilStarted()
        let second = try response(index: 1, input: inputs[1]), first = try response(index: 0, input: inputs[0])
        await gate.emit(.init(stage: "translated", completedUnitCount: 1, totalUnitCount: 2, response: second))
        await gate.emit(.init(stage: "translated", completedUnitCount: 2, totalUnitCount: 2, response: first))
        #expect(value.responses.map(\.requestIndex) == [0, 1])
        var result = HanlinTranslationResult(operation: .translateBatch)
        result.responses = [second, first]; result.completedUnitCount = 2; result.totalUnitCount = 2
        gate.finish(result)
        await runner.value
        #expect(value.status == .completed && !value.isWorking)
        #expect(value.responses.map(\.clientIdentifier) == ["duplicate", "duplicate"])
    }

    @Test func cancellationDiscardsLateTranslationAndNextInvocationHasFreshIdentity() async throws {
        let value = try controller(session()), gate = SuspendedTranslationUIOperation()
        try value.start(request())
        let firstID = try #require(value.invocation?.id)
        let runner = Task { await value.executeInvocation(firstID, operation: gate.invoke) }
        await gate.waitUntilStarted()
        value.cancel()
        #expect(value.status == .cancelling)
        var late = HanlinTranslationResult(operation: .translateText)
        late.responses = [try response(index: 0, input: .init(text: "Hello"))]
        gate.finish(late); await runner.value
        #expect(value.status == .cancelled && value.result == nil && value.responses.isEmpty)
        try value.start(request())
        #expect(value.invocation?.id != firstID && value.status == .awaitingUI)
        value.cancel()
        #expect(!value.isWorking && value.status == .cancelled)
    }

    @Test func acknowledgedPreparationSurvivesLateCancelWithoutFictionalProgress() async throws {
        let value = try controller(session()), gate = SuspendedTranslationUIOperation()
        try value.start(request(.prepareLanguages))
        let id = try #require(value.invocation?.id)
        let runner = Task { await value.executeInvocation(id, operation: gate.invoke) }
        await gate.waitUntilStarted()
        await gate.emit(.init(stage: "preparingLanguages"))
        #expect(value.completedUnitCount == nil && value.totalUnitCount == nil)
        value.cancel()
        var acknowledgement = HanlinTranslationResult(operation: .prepareLanguages)
        acknowledgement.isReady = true
        acknowledgement.warnings = ["Native preparation completed before cancellation was observed."]
        gate.finish(acknowledgement); await runner.value
        #expect(value.status == .completed && value.result?.isReady == true)
        #expect(value.result?.warnings == acknowledgement.warnings && !value.isWorking)
    }

    @Test func closedSessionLateAcknowledgementCannotPopulateAnotherScreen() async throws {
        let firstSession = session(), secondSession = session(), gate = SuspendedTranslationUIOperation()
        let old = try controller(firstSession), current = try controller(secondSession)
        try old.start(request(.prepareLanguages))
        let id = try #require(old.invocation?.id)
        let runner = Task { await old.executeInvocation(id, operation: gate.invoke) }
        await gate.waitUntilStarted(); firstSession.close()
        var acknowledged = HanlinTranslationResult(operation: .prepareLanguages); acknowledged.isReady = true
        gate.finish(acknowledged); await runner.value
        #expect(old.result == nil && old.status == .cancelled)
        #expect(current.result == nil && current.status == .idle)
    }

    @Test func unreturnedItemsComeFromFrozenRequestAndNeverAutomaticallyReplay() async throws {
        let value = try controller(session()), gate = SuspendedTranslationUIOperation()
        var original = request(.translateBatch)
        original.items = [.init(text: "original A"), .init(text: "original B")]
        try value.start(original)
        let id = try #require(value.invocation?.id)
        let runner = Task { await value.executeInvocation(id, operation: gate.invoke) }
        await gate.waitUntilStarted()
        value.draft.items = [.init(.init(text: "new draft"))]
        var partial = HanlinTranslationResult(operation: .translateBatch)
        partial.completionStatus = "partial"
        partial.responses = [try response(index: 1, input: original.items![1])]
        gate.finish(partial); await runner.value
        #expect(value.status == .partial && value.canUseUnreturnedItems)
        value.useUnreturnedItems()
        #expect(value.draft.items.map(\.text) == ["original A"])
        #expect(value.invocation?.id == nil && value.result?.responses.count == 1)
    }

    @Test func malformedCompletedBatchCannotClaimAllItemsFinished() async throws {
        var original = request(.translateBatch, mode: .installed)
        original.items = [.init(text: "first"), .init(text: "second")]
        var malformed = HanlinTranslationResult(operation: .translateBatch)
        malformed.responses = [try response(index: 0, input: original.items![0])]
        let frozen = malformed
        let value = try controller(session()) { _, _ in frozen }
        try value.start(original)
        await value.waitForCurrentOperation()
        #expect(value.status == .failed && value.result == nil && value.responses.isEmpty)
        #expect(value.errorMessage != nil)
    }

    @Test func originalCatalogHasOneTranslationSurfaceAndExistingCapabilityProjection() throws {
        BuiltinCanonicalRegistrations.ensureRegistered()
        let id = try HanlinAppID(validating: HanlinAppleTranslationRoute.appID)
        let module = try #require(NativeAppRegistry.shared.module(id: id.rawValue))
        let provider = try #require(HanlinCompiledMiniAppRegistry.shared.provider(for: id))
        try provider.descriptor.validate()
        #expect(module.canonicalRegistration?.appID == provider.appID)
        #expect(provider.descriptor.tools.isEmpty)
        let projection = module.capabilityProjection(context: .init())
        #expect(!projection.hasUnsupportedCapabilities)
        #expect(Set(projection.supportedRequests.map(\.capability)) == [.translation])
    }
}

@MainActor
private final class SuspendedTranslationUIOperation {
    private var started = false
    private var continuation: CheckedContinuation<HanlinTranslationResult, Never>?
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var progress: HanlinAppleTranslationService.ProgressHandler?

    func invoke(_ request: HanlinTranslationRequest,
                progress: HanlinAppleTranslationService.ProgressHandler?) async throws -> HanlinTranslationResult {
        started = true; self.progress = progress
        startWaiter?.resume(); startWaiter = nil
        // A completion already issued by a native effect can arrive after the
        // caller cancels. Only preparation may preserve that acknowledgement.
        return await withCheckedContinuation { continuation = $0 }
    }
    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }
    func emit(_ value: HanlinAppleTranslationProgress) async { await progress?(value) }
    func finish(_ result: HanlinTranslationResult) { continuation?.resume(returning: result); continuation = nil }
}
#endif
