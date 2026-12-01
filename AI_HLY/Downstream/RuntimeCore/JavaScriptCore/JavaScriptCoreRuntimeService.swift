@preconcurrency import JavaScriptCore
import Foundation

actor JavaScriptCoreRuntimeService {
    private static let executionQueue = DispatchQueue(label: "hanlin.javascriptcore.execution", qos: .userInitiated)
    private typealias Pending = RuntimeQueuedExecution<URL, RuntimeExecutionResult>
    private let environmentStore: RuntimeEnvironmentStore?
    private let jobs: RuntimeJobStore
    private struct ActiveExecution: Sendable {
        let pending: Pending
        let apple: HanlinRuntimeAppleBinding
    }
    private let fileLayout: RuntimeFileLayout
    private var active: [UUID: ActiveExecution] = [:]
    private var stopGeneration: UInt64 = 0
    private var stopRequested = false
    init(environment: RuntimeEnvironmentStore? = nil, fileLayout: RuntimeFileLayout = .default, jobs: RuntimeJobStore? = nil) {
        self.environmentStore = environment
        self.fileLayout = fileLayout
        self.jobs = jobs ?? RuntimeJobStore(fileLayout: fileLayout)
    }
    private var snapshotValue = RuntimeSnapshot.stopped(.javaScriptCore)

    func snapshot() -> RuntimeSnapshot { snapshotValue }

    func healthCheck() throws -> RuntimeSnapshot {
        guard let context = JSContext(), context.evaluateScript("1 + 2")?.toInt32() == 3 else {
            snapshotValue.state = .failed
            throw RuntimeCoreError.runtimeUnavailable(.javaScriptCore)
        }
        snapshotValue.state = active.isEmpty ? .ready : .executing
        snapshotValue.version = "Apple JavaScriptCore"
        snapshotValue.source = "Apple JavaScriptCore.framework"
        snapshotValue.lastHealthCheck = .now
        snapshotValue.lastErrorCode = nil
        return snapshotValue
    }

    func stop() async -> RuntimeSnapshot {
        stopGeneration &+= 1
        stopRequested = true
        for id in Array(active.keys) { try? await cancel(id: id) }
        if active.isEmpty { snapshotValue = .stopped(.javaScriptCore) }
        else { snapshotValue.lastDiagnostic = "Stop requested. Queued JavaScript is skipped; running JavaScriptCore must return naturally. Use Node workers for interruptible work." }
        return snapshotValue
    }

    func cancel(id: UUID) async throws {
        active[id]?.pending.cancelBeforeStarting()
        active[id]?.apple.cancel()
        try await jobs.requestCancellation(id: id, kind: .javaScriptCore)
    }

    func execute(_ request: RuntimeExecutionRequest) async throws -> RuntimeExecutionResult {
        guard request.limits.timeout == nil else {
            throw RuntimeCoreError.invalidRequest("JavaScriptCore cannot safely enforce a running-code deadline. Select Node workers for explicit deadlines; no source was executed.")
        }
        let generation = stopGeneration
        let owner = RuntimeUserOperation.current
        try owner?.checkInterruption()
        try Task.checkCancellation()
        let environment = try await environmentStore?.resolved(scopes: [.shared, .javaScriptCore, .execution(request.id)], overrides: request.environment)
            ?? RuntimePolicy.validatedEnvironment(request.environment)
        guard generation == stopGeneration else { throw CancellationError() }
        try owner?.checkInterruption()
        try Task.checkCancellation()
        let initial = try await jobs.create(id: request.id, kind: .javaScriptCore)
        let pending = Pending()
        let directory = jobs.directory(id: request.id, kind: .javaScriptCore)
        let apple = HanlinRuntimeAppleBinding(context: HanlinHostCallContext.current,
            owner: owner, request: request, directory: directory, fileLayout: fileLayout)
        active[request.id] = .init(pending: pending, apple: apple)
        let jobs = self.jobs
        let interruption = owner?.registerInterruption { reason in
            pending.cancelBeforeStarting()
            apple.cancel()
            Task { try? await jobs.requestInterruption(id: request.id, kind: .javaScriptCore, reason: reason) }
        }
        defer { if let interruption { owner?.unregisterInterruption(interruption) } }
        if generation != stopGeneration || Task.isCancelled { pending.cancelBeforeStarting() }
        stopRequested = generation != stopGeneration
        snapshotValue.state = .executing
        snapshotValue.activeExecutionCount = active.count
        defer {
            apple.cancel()
            active.removeValue(forKey: request.id)
            snapshotValue.activeExecutionCount = active.count
            if active.isEmpty { snapshotValue.state = stopRequested ? .stopped : .ready }
        }
        let observer = RuntimeJobProgress.reporter
        let progress = Task {
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .milliseconds(500))
                    if let record = try await jobs.refresh(id: request.id, kind: .javaScriptCore), let observer { await observer(record) }
                } catch { return }
            }
        }
        defer { progress.cancel() }
        if let observer { await observer(initial) }
        do {
            let output = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<RuntimeExecutionResult, any Error>) in
                    guard pending.bind(continuation, input: directory) else { return }
                    Self.executionQueue.async {
                        guard let directory = pending.takeForRunning() else { return }
                        do {
                            try owner?.checkInterruption()
                            Task { try? await jobs.markRunning(id: request.id, kind: .javaScriptCore) }
                            pending.complete(.success(try Self.evaluate(request, environment: environment, directory: directory, apple: apple)))
                        } catch { pending.complete(.failure(error)) }
                    }
                }
            } onCancel: {
                pending.cancelBeforeStarting()
                apple.cancel()
                Task { try? await jobs.requestCancellation(id: request.id, kind: .javaScriptCore) }
            }
            let result = output.recordingCancellation(Task.isCancelled)
            owner?.recordJobOutput(id: request.id, stdout: result.outputFiles?["stdout"]?.bytes ?? 0, stderr: result.outputFiles?["stderr"]?.bytes ?? 0)
            let completed = try await jobs.complete(result, kind: .javaScriptCore)
            if let observer, let record = try await jobs.snapshot(id: request.id, kind: .javaScriptCore) { await observer(record) }
            return completed
        } catch {
            try? await jobs.fail(id: request.id, kind: .javaScriptCore, error: error)
            throw error
        }
    }

    /// Contexts/callbacks stay on the synchronous execution queue. Public JSC
    /// APIs cannot safely kill running code; the actor stays responsive meanwhile.
    private static func evaluate(_ request: RuntimeExecutionRequest, environment: [String: String], directory: URL,
                                 apple: HanlinRuntimeAppleBinding) throws -> RuntimeExecutionResult {
        let started = ContinuousClock.now
        guard let context = JSContext() else { throw RuntimeCoreError.runtimeUnavailable(.javaScriptCore) }
        let capture = try JavaScriptCoreOutputCapture(directory: directory)
        defer { capture.close() }
        let append: @convention(block) (String, Bool) -> Void = { [weak context] text, isError in
            do { try capture.append(text + "\n", isError: isError) }
            catch {
                capture.failure = capture.failure ?? error
                context?.exception = JSValue(newErrorFromMessage: error.localizedDescription, in: context)
            }
        }
        context.setObject(append, forKeyedSubscript: "__hanlinConsole" as NSString)
        let invokeApple: @convention(block) (String, String) -> String = { operation, payload in
            apple.transport(operation: operation, payloadJSON: payload)
        }
        context.setObject(invokeApple, forKeyedSubscript: "__hanlinApple" as NSString)
        context.evaluateScript(appleBootstrap)
        defer {
            context.exceptionHandler = nil
            context.setObject(nil, forKeyedSubscript: "__hanlinConsole" as NSString)
            context.setObject(nil, forKeyedSubscript: "__hanlinApple" as NSString)
        }
        context.evaluateScript("""
            globalThis.console = {
              log: (...values) => __hanlinConsole(values.map(value => typeof value === 'string' ? value : JSON.stringify(value)).join(' '), false),
              info: (...values) => __hanlinConsole(values.map(value => typeof value === 'string' ? value : JSON.stringify(value)).join(' '), false),
              warn: (...values) => __hanlinConsole(values.map(value => typeof value === 'string' ? value : JSON.stringify(value)).join(' '), true),
              error: (...values) => __hanlinConsole(values.map(value => typeof value === 'string' ? value : JSON.stringify(value)).join(' '), true)
            };
            """)
        context.setObject(request.arguments, forKeyedSubscript: "arguments" as NSString)
        context.setObject(environment, forKeyedSubscript: "environment" as NSString)
        var exception: String?
        context.exceptionHandler = { _, value in exception = value?.toString() }
        let value = context.evaluateScript(request.source)
        if let exception { try capture.append(exception + "\n", isError: true) }
        if let error = capture.failure { throw error }
        let jsonValue = value.flatMap(Self.convert)
        let duration = started.duration(to: .now)
        let milliseconds = duration.components.seconds * 1_000 + duration.components.attoseconds / 1_000_000_000_000_000
        return try capture.result(id: request.id, value: jsonValue, exitCode: exception == nil ? 0 : 1,
            milliseconds: milliseconds, previewBytes: request.limits.maximumOutputBytes)
    }

    /// JavaScriptCore has a synchronous public execution API. These thin calls
    /// synchronously await the same native service on its dedicated queue; no
    /// browser event loop, network transport or extra runtime is fabricated.
    private static let appleBootstrap = """
    (() => {
      function validate(value, ancestors = new Set()) {
        if (value === null || typeof value === 'string' || typeof value === 'boolean') return;
        if (typeof value === 'number' && Number.isFinite(value)) return;
        if (typeof value !== 'object' || ancestors.has(value)) throw new TypeError('Apple API parameters must be finite, acyclic JSON values.');
        const prototype = Object.getPrototypeOf(value);
        if (!Array.isArray(value) && prototype !== Object.prototype && prototype !== null) throw new TypeError('Apple API objects must be ordinary JSON objects.');
        ancestors.add(value);
        if (Array.isArray(value)) {
          for (const item of value) validate(item, ancestors);
        } else {
          for (const key of Reflect.ownKeys(value)) {
            if (typeof key !== 'string') throw new TypeError('Apple API keys must be strings.');
            validate(value[key], ancestors);
          }
        }
        ancestors.delete(value);
      }
      function call(operation, payload) {
        validate(payload);
        const response = JSON.parse(__hanlinApple(operation, JSON.stringify(payload)));
        if (typeof response.error === 'string') {
          const error = new Error(response.error);
          error.name = response.errorType || 'AppleAPIError';
          if (typeof response.nativeResponseJSON === 'string') error.nativeResult = JSON.parse(response.nativeResponseJSON);
          error.requiresReconciliation = response.requiresReconciliation === true;
          error.commandID = response.commandID; error.receiptDirectory = response.receiptDirectory;
          throw error;
        }
        return JSON.parse(response.resultJSON);
      }
      Object.defineProperty(globalThis, 'apple', { value: Object.freeze({
        invoke(operationID, parameters = {}, schemaRevision = 1) {
          if (typeof operationID !== 'string' || !operationID.trim() || parameters === null || typeof parameters !== 'object' || Array.isArray(parameters) || !Number.isSafeInteger(schemaRevision) || schemaRevision < 1) throw new TypeError('Select an operationID, a parameters object and a positive schema revision.');
          return call('apple.invoke', { operationID, parameters, schemaRevision });
        },
        catalog(query = {}) {
          if (query === null || typeof query !== 'object' || Array.isArray(query)) throw new TypeError('Apple catalog query must be an object.');
          return call('apple.catalog', query);
        }
      }), writable: false, configurable: false });
      Object.defineProperty(globalThis, 'workspace', { value: Object.freeze({
        invoke(command) {
          if (command === null || typeof command !== 'object' || Array.isArray(command))
            throw new TypeError('Workspace command must be a JSON object.');
          return call('agent.workspace', command);
        }
      }), writable: false, configurable: false });
    })();
    """

    private static func convert(_ value: JSValue) -> RuntimeJSONValue? {
        if value.isUndefined || value.isNull { return .null }
        if value.isBoolean { return .boolean(value.toBool()) }
        if value.isNumber { return .number(value.toDouble()) }
        if value.isString { return .string(value.toString()) }
        guard let object = value.toObject(), JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return .string(value.toString()) }
        return try? JSONDecoder().decode(RuntimeJSONValue.self, from: data)
    }
}
