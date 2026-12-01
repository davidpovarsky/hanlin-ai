#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
import Foundation
import Observation
@preconcurrency import Translation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

@MainActor
@Observable
final class HanlinAppleTranslationController {
    typealias Operation = @MainActor (HanlinTranslationRequest,
        HanlinAppleTranslationService.ProgressHandler?) async throws -> HanlinTranslationResult

    struct Invocation: Identifiable {
        let id = UUID()
        let ownerSessionID: UUID
        let request: HanlinTranslationRequest
        let configuration: TranslationSession.Configuration?
    }

    enum Status: String { case idle, awaitingUI, running, cancelling, completed, partial, cancelled, failed }

    var draft: HanlinAppleTranslationDraft
    private(set) var invocation: Invocation?
    private(set) var status: Status = .idle
    private(set) var stage: String?
    private(set) var completedUnitCount: Int?
    private(set) var totalUnitCount: Int?
    private(set) var responses: [HanlinAppleTranslationResponse] = []
    private(set) var lastRequest: HanlinTranslationRequest?
    private(set) var result: HanlinTranslationResult?
    private(set) var supportedLanguages: [HanlinAppleTranslationLanguage] = []
    private(set) var languagesStrategy: HanlinTranslationStrategy?
    private(set) var errorMessage: String?

    @ObservationIgnored private let nativeAppSession: NativeAppSession
    @ObservationIgnored private let hostContext: HanlinHostCallContext
    @ObservationIgnored private let installedOperation: Operation
    @ObservationIgnored private let initialRequest: HanlinTranslationRequest?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var didOpen = false
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var cancellationRequested = false

    var isWorking: Bool { invocation != nil }
    var canUseUnreturnedItems: Bool {
        guard !isWorking, let lastRequest, lastRequest.operation == .translateBatch,
              let count = lastRequest.items?.count, count > 0 else { return false }
        return Set(responses.map(\.requestIndex)).count < count
    }

    /// Injecting an operation permits lifetime tests without claiming a native
    /// translation or download occurred. Production uses the original adapter.
    init(context: NativeAppContext, installedOperation: Operation? = nil) throws {
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleTranslationRoute.appID else {
            throw HanlinAppleTranslationRoute.Failure.invalidSession
        }
        let platform = context.platform
        let host = platform.hostServices
        guard platform.appID == session.appID, host.context.appID?.rawValue == session.appID,
              host.context.appSessionID.rawValue == session.id.uuidString.lowercased(),
              host.context.canPresentUI else { throw HanlinAppleTranslationRoute.Failure.invalidSession }
        nativeAppSession = session; hostContext = host.context
        initialRequest = try HanlinAppleTranslationRoute.request(from: context.initialRoute)
        draft = .init(request: initialRequest)
        self.installedOperation = installedOperation ?? { request, progress in
            try request.validate()
            let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            let nativeProgress: HanlinSystemServicesBroker.ProgressHandler?
            if let progress {
                nativeProgress = { json in
                    guard let update = try? await Self.decodeProgress(json) else { return }
                    await progress(update)
                }
            } else { nativeProgress = nil }
            let reply = try await host.invokeApple(operationID: "translation." + request.operation.rawValue,
                parametersJSON: json, progress: nativeProgress)
            return try await Self.decodeResult(reply)
        }
    }

    func presentationChanged(visible: Bool, foreground: Bool) {
        isVisible = visible; isForeground = foreground
        if !visible || !foreground { cancel() }
    }

    func open() {
        guard !didOpen else { return }
        didOpen = true
        do {
            // A route is the action the person opened; no second approval flow.
            // An ordinary launch only discovers support, without downloading.
            try start(initialRequest ?? draft.request(operation: .supportedLanguages))
        } catch { errorMessage = error.localizedDescription; status = .failed }
    }

    func submit(_ operation: HanlinTranslationOperation) {
        do { try start(draft.request(operation: operation)) }
        catch { errorMessage = error.localizedDescription }
    }

    func start(_ request: HanlinTranslationRequest) throws {
        guard !isWorking else { throw HanlinAppleTranslationRoute.Failure.operationInProgress }
        try requirePresentation()
        try request.validate()
        let interactive = request.operation.usesSession && request.effectiveMode == .interactive
        let configuration = interactive ? try HanlinAppleTranslationService.interactiveConfiguration(for: request) : nil
        let next = Invocation(ownerSessionID: nativeAppSession.id, request: request, configuration: configuration)
        lastRequest = request; result = nil; responses = []
        completedUnitCount = nil; totalUnitCount = nil; stage = nil; errorMessage = nil
        cancellationRequested = false; invocation = next
        status = interactive ? .awaitingUI : .running
        if !interactive { _ = launch(next, operation: installedOperation) }
    }

    /// Called only from the original scene's translationTask. The session stays
    /// on MainActor and is never stored in a registry, detached task or route.
    func executeInteractive(_ id: UUID, session: TranslationSession) async {
        let context = hostContext
        await executeInvocation(id) { request, progress in
            try await HanlinHostServicesBroker.shared.systemServices.executeTranslation(request,
                session: session, context: context, progress: progress)
        }
    }

    /// The common lifecycle is also exercised by controller fixtures. Native
    /// acquisition, downloads and actual translated text need device acceptance.
    func executeInvocation(_ id: UUID, operation: @escaping Operation) async {
        guard let invocation, invocation.id == id, invocation.configuration != nil,
              work == nil, !cancellationRequested else { return }
        do { try requirePresentation() }
        catch { finishWithoutStarting(id, error: error); return }
        status = .running
        let task = launch(invocation, operation: operation)
        await withTaskCancellationHandler {
            await task.value
        } onCancel: { task.cancel() }
    }

    func cancel() {
        guard let invocation else { return }
        cancellationRequested = true
        if let work {
            status = .cancelling
            work.cancel()
            // Keep this invocation mounted until its own task returns. In
            // particular, language preparation can return a real installation
            // acknowledgement after cancellation. It must not be replayed.
        } else {
            finishWithoutStarting(invocation.id, error: CancellationError())
        }
    }

    func useUnreturnedItems() {
        guard canUseUnreturnedItems, let lastRequest else { return }
        draft.useUnreturnedInputs(from: lastRequest, responses: responses)
    }

    func waitForCurrentOperation() async { await work?.value }

    private func launch(_ invocation: Invocation, operation: @escaping Operation) -> Task<Void, Never> {
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.invocation?.id == invocation.id {
                    if let registration = self.taskRegistration { self.nativeAppSession.finishTask(registration) }
                    self.taskRegistration = nil; self.work = nil; self.invocation = nil
                }
            }
            do {
                try self.requireCurrent(invocation, checkCancellation: true)
                let invocationID = invocation.id
                let progress: HanlinAppleTranslationService.ProgressHandler = { [weak self] value in
                    await self?.receive(value, invocation: invocationID)
                }
                let result = try await operation(invocation.request, progress)
                // A successful preparation is a persistent native effect. The
                // shared service deliberately preserves that receipt on late
                // cancellation; pure translations still reject late completion.
                try self.requireCurrent(invocation,
                    checkCancellation: invocation.request.operation != .prepareLanguages)
                try Self.validate(result.responses, for: invocation.request)
                guard result.operation == invocation.request.operation,
                      ["completed", "partial"].contains(result.completionStatus) else {
                    throw HanlinAppleTranslationRoute.Failure.invalidResponse
                }
                let expectedCount = invocation.request.operation == .translateBatch
                    ? invocation.request.items?.count ?? 0
                    : (invocation.request.operation == .translateText ? 1 : 0)
                guard result.completionStatus != "completed" || result.responses.count == expectedCount,
                      result.completionStatus != "partial" ||
                        (invocation.request.operation == .translateBatch && !result.responses.isEmpty) else {
                    throw HanlinAppleTranslationRoute.Failure.invalidResponse
                }
                self.result = result; self.responses = result.responses.sorted { $0.requestIndex < $1.requestIndex }
                self.completedUnitCount = result.completedUnitCount; self.totalUnitCount = result.totalUnitCount
                self.status = result.completionStatus == "partial" ? .partial : .completed
                if let languages = result.supportedLanguages {
                    self.supportedLanguages = languages
                    self.languagesStrategy = invocation.request.preferredStrategy
                }
                self.errorMessage = result.failure?.description
            } catch {
                guard self.invocation?.id == invocation.id else { return }
                if error is CancellationError {
                    self.status = .cancelled
                } else if !self.nativeAppSession.isClosed, self.isVisible, self.isForeground {
                    self.status = .failed; self.errorMessage = error.localizedDescription
                } else { self.status = .cancelled }
            }
        }
        work = task; taskRegistration = nativeAppSession.track(task)
        return task
    }

    private func receive(_ value: HanlinAppleTranslationProgress, invocation id: UUID) {
        guard let invocation, invocation.id == id, !cancellationRequested,
              !Task.isCancelled, !nativeAppSession.isClosed, isVisible, isForeground else { return }
        stage = value.stage
        if let response = value.response {
            do {
                try Self.validate([response], for: invocation.request)
                guard !responses.contains(where: { $0.requestIndex == response.requestIndex }) else {
                    throw HanlinAppleTranslationRoute.Failure.invalidResponse
                }
                responses.append(response); responses.sort { $0.requestIndex < $1.requestIndex }
            } catch { errorMessage = error.localizedDescription; cancel(); return }
        }
        // These are units explicitly supplied by the native service. Preparing
        // language assets never turns stages into a fictional percentage.
        completedUnitCount = value.completedUnitCount; totalUnitCount = value.totalUnitCount
    }

    private func requirePresentation() throws {
        guard !nativeAppSession.isClosed, isVisible, isForeground,
              hostContext.appSessionID.rawValue == nativeAppSession.id.uuidString.lowercased() else {
            throw HanlinAppleTranslationRoute.Failure.endedSession
        }
    }

    private func requireCurrent(_ work: Invocation, checkCancellation: Bool) throws {
        if checkCancellation { try Task.checkCancellation() }
        try requirePresentation()
        guard work.ownerSessionID == nativeAppSession.id, invocation?.id == work.id,
              !checkCancellation || !cancellationRequested else { throw CancellationError() }
    }

    private func finishWithoutStarting(_ id: UUID, error: any Error) {
        guard invocation?.id == id else { return }
        invocation = nil
        status = error is CancellationError ? .cancelled : .failed
        if !(error is CancellationError) { errorMessage = error.localizedDescription }
    }

    private static func validate(_ responses: [HanlinAppleTranslationResponse],
                                 for request: HanlinTranslationRequest) throws {
        let inputs: [HanlinAppleTranslationInput]
        if request.operation == .translateBatch { inputs = request.items ?? [] }
        else if request.operation == .translateText, let text = request.text {
            inputs = [.init(text: text, clientIdentifier: request.clientIdentifier, spans: request.spans)]
        } else { inputs = [] }
        var seen: Set<Int> = []
        for response in responses {
            guard inputs.indices.contains(response.requestIndex), seen.insert(response.requestIndex).inserted,
                  response.clientIdentifier == inputs[response.requestIndex].clientIdentifier else {
                throw HanlinAppleTranslationRoute.Failure.invalidResponse
            }
        }
    }

    @concurrent
    private static func decodeProgress(_ json: String) async throws -> HanlinAppleTranslationProgress {
        try Task.checkCancellation()
        let value = try JSONDecoder().decode(HanlinAppleTranslationProgress.self, from: Data(json.utf8))
        try Task.checkCancellation()
        return value
    }

    @concurrent
    private static func decodeResult(_ json: String) async throws -> HanlinTranslationResult {
        try Task.checkCancellation()
        let result = try JSONDecoder().decode(HanlinTranslationResult.self, from: Data(json.utf8))
        try Task.checkCancellation()
        return result
    }
}
#endif
