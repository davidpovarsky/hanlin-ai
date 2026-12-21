//
//  ScriptWidgetRunningState.swift
//  ScriptWidget
//
//  Created by everettjf on 2022/4/7.
//
//  Per-execution state — package handle and console logger — that the
//  JS runtime APIs (`$file`, `$console`) need to reach. The state hangs
//  off the owning `JSContext` via an associated object; JSExport
//  callbacks find it by way of `JSContext.current()`. There is no
//  global; concurrent runtimes do not see each other's state.
//

import Foundation
import HanlinPlatformContracts
import JavaScriptCore

enum ScriptWidgetExecutionCancellation: String, Equatable {
    case timeout
    case superseded
    case explicit
    case completed
}

/// One original execution session owns request lifetimes and accounting.
/// Counts are observations, not admission quotas; OS/provider/hardware limits
/// are reported by the actual operation. Cancellation stays authoritative.
final class ScriptWidgetExecutionSession: @unchecked Sendable {
    let id = UUID()
    let limits: HanlinScriptExecutionLimits
    let deadline: ContinuousClock.Instant?
    init(limits: HanlinScriptExecutionLimits = .unbounded) {
        self.limits = limits
        self.deadline = limits.timeoutMilliseconds.map { ContinuousClock.now.advanced(by: .milliseconds($0)) }
    }
    let callbackQueue = DispatchQueue(label: "ScriptWidget.ExecutionCallbacks", qos: .userInitiated)
    private let lock = NSLock()
    private var tasks: [ObjectIdentifier: URLSessionTask] = [:]
    private var serviceNetworkRequests: Set<UUID> = []
    private var cancellationHandlers: [UUID: () -> Void] = [:]
    private final class WeakPromiseDelivery {
        weak var value: ScriptWidgetPromiseDelivery?
        init(_ value: ScriptWidgetPromiseDelivery) { self.value = value }
    }
    private var promiseDeliveries: [ObjectIdentifier: WeakPromiseDelivery] = [:]
    private var dataQueryCount = 0
    private var networkRequestCount = 0
    private var cancellationReason: ScriptWidgetExecutionCancellation?

    var totalDataQueries: Int { lock.withLock { dataQueryCount } }
    var totalNetworkRequests: Int { lock.withLock { networkRequestCount } }
    var cancellation: ScriptWidgetExecutionCancellation? {
        _ = isActive
        return lock.withLock { cancellationReason }
    }
    var isActive: Bool {
        if let deadline, ContinuousClock.now >= deadline { cancel(.timeout) }
        return lock.withLock { cancellationReason == nil }
    }
    var failure: ScriptWidgetError {
        cancellation == .timeout
            ? .resourceLimit("Script exceeded its caller-selected execution time limit")
            : .scriptError("Script execution was cancelled")
    }
    func wait(for semaphore: DispatchSemaphore) -> Bool {
        while isActive {
            if semaphore.wait(timeout: .now() + .milliseconds(10)) == .success { return isActive }
        }
        return false
    }

    func registerDataQuery() -> Bool {
        guard isActive else { return false }
        return lock.withLock {
            guard cancellationReason == nil else { return false }
            dataQueryCount += 1
            return true
        }
    }

    func register(_ task: URLSessionTask) -> Bool {
        guard isActive else { return false }
        return lock.withLock {
            let key = ObjectIdentifier(task)
            guard cancellationReason == nil, tasks[key] == nil else { return false }
            tasks[key] = task
            networkRequestCount += 1
            return true
        }
    }

    func registerServiceNetworkRequest() -> UUID? {
        guard isActive else { return nil }
        return lock.withLock {
            guard cancellationReason == nil else { return nil }
            let id = UUID()
            serviceNetworkRequests.insert(id)
            networkRequestCount += 1
            return id
        }
    }

    func completeServiceNetworkRequest(_ id: UUID) {
        lock.withLock { _ = serviceNetworkRequests.remove(id) }
    }

    func complete(_ task: URLSessionTask) {
        lock.withLock { _ = tasks.removeValue(forKey: ObjectIdentifier(task)) }
    }

    /// Native reads share this execution's real cancellation lifetime.
    func registerCancellation(_ handler: @escaping () -> Void) -> UUID? {
        guard isActive else { return nil }
        return lock.withLock {
            guard cancellationReason == nil else { return nil }
            let id = UUID()
            cancellationHandlers[id] = handler
            return id
        }
    }

    func completeCancellation(_ id: UUID) {
        lock.withLock { _ = cancellationHandlers.removeValue(forKey: id) }
    }

    func registerPromiseDelivery(_ delivery: ScriptWidgetPromiseDelivery) -> Bool {
        guard isActive else { return false }
        return lock.withLock {
            guard cancellationReason == nil else { return false }
            promiseDeliveries[ObjectIdentifier(delivery)] = WeakPromiseDelivery(delivery)
            return true
        }
    }

    func completePromiseDelivery(_ delivery: ScriptWidgetPromiseDelivery) {
        lock.withLock { _ = promiseDeliveries.removeValue(forKey: ObjectIdentifier(delivery)) }
    }

    func cancel(_ reason: ScriptWidgetExecutionCancellation) {
        lock.lock()
        guard cancellationReason == nil else { lock.unlock(); return }
        cancellationReason = reason
        let activeTasks = Array(tasks.values)
        let handlers = Array(cancellationHandlers.values)
        let deliveries = promiseDeliveries.values.compactMap(\.value)
        tasks.removeAll()
        serviceNetworkRequests.removeAll()
        cancellationHandlers.removeAll()
        promiseDeliveries.removeAll()
        lock.unlock()
        // Callbacks may re-enter the original session, so none runs under lock.
        deliveries.forEach { $0.cancel() }
        activeTasks.forEach { $0.cancel() }
        handlers.forEach { $0() }
    }

    func finish() { cancel(.completed) }
}

/// Handles a query completing while its cancellation registration is installed.
final class ScriptWidgetQueryCancellation {
    private let session: ScriptWidgetExecutionSession
    private let lock = NSLock()
    private var registration: UUID?
    private var finished = false
    private var installed = false

    init(session: ScriptWidgetExecutionSession) { self.session = session }

    func install(_ cancel: @escaping () -> Void) -> Bool {
        lock.lock()
        guard !finished, !installed else { lock.unlock(); return false }
        installed = true
        lock.unlock()
        guard let id = session.registerCancellation(cancel) else { return false }
        lock.lock()
        if finished { lock.unlock(); session.completeCancellation(id); return false }
        registration = id
        lock.unlock()
        return true
    }

    func complete() {
        lock.lock()
        finished = true
        let id = registration
        registration = nil
        lock.unlock()
        if let id { session.completeCancellation(id) }
    }
}


/// Public JavaScriptCore APIs only. Compiled scripts call the immutable guard
/// at loop iterations, function entry and exception handlers. Cancellation is
/// sticky, so a script cannot catch a timeout and resume another guarded loop.
/// Dynamic source is compiled through the same guard while native direct eval
/// keeps its caller scope. Constructors continue to create global-scope functions.
enum ScriptWidgetExecutionGuard {
    static let identifier = "__scriptWidgetCheckExecution"

    static func install(on context: JSContext, session: ScriptWidgetExecutionSession) {
        let active: @convention(block) () -> Bool = { session.isActive }
        context["__scriptWidgetExecutionActive"] = unsafeBitCast(active, to: JSValue.self)
        let compileDynamic: @convention(block) (String) -> NSDictionary = { source in
            guard session.isActive else { return ["error": "Script execution cancelled or timed out"] }
            if let error = ScriptWidgetRuntimeContract.validateSource(source, limits: session.limits) { return ["error": error.displayMessage] }
            let key = ScriptWidgetTranspileCache.key(for: source, babelFingerprint: ScriptWidgetCompiler.fingerprint)
            if let cached = ScriptWidgetTranspileCache.get(key) {
                if let error = ScriptWidgetRuntimeContract.validateTranspiled(cached, limits: session.limits) { return ["error": error.displayMessage] }
                return ["code": cached]
            }
            guard let babel = ScriptManager.readBundleFile(bundle: "support", fileName: "core.js") else {
                return ["error": "Compiler resources are unavailable"]
            }
            switch ScriptWidgetCompiler.compile(source, babelContent: babel, limits: session.limits, isActive: { session.isActive }) {
            case .success(let output):
                ScriptWidgetTranspileCache.set(key, output)
                return ["code": output]
            case .failure(let error): return ["error": error.displayMessage]
            }
        }
        context["__scriptWidgetCompileDynamic"] = unsafeBitCast(compileDynamic, to: JSValue.self)
        context.evaluateScript("""
            (function(active, compile, nativeEval) {
                const timeout = Object.freeze(new Error('Script execution cancelled or timed out'));
                const check = function() { if (!active()) throw timeout; };
                const prepare = function(source, evaluator = nativeEval) {
                    check();
                    if (evaluator !== nativeEval) return source;
                    if (typeof source !== 'string') return source;
                    const result = compile(source);
                    check();
                    if (result.error) throw new SyntaxError(result.error);
                    return result.code;
                };
                const install = function(name, value) {
                    Object.defineProperty(globalThis, name, {value, writable: false, configurable: false});
                };
                install('__scriptWidgetCheckExecution', check);
                install('__scriptWidgetPrepareEval', prepare);
                const indirect = function(source) { return nativeEval(prepare(source)); };
                install('__scriptWidgetIndirectEval', indirect);
                install('__scriptWidgetResolveEval', function(evaluator) { return evaluator === nativeEval ? indirect : evaluator; });
                delete globalThis.__scriptWidgetExecutionActive;
                delete globalThis.__scriptWidgetCompileDynamic;
                // Keep the intrinsic eval intact: replacing it would turn direct
                // eval into an indirect call and lose access to caller variables.
                const constructors = [
                    [Function, ''], [(async function(){}).constructor, 'async '],
                    [(function*(){}).constructor, 'generator'], [(async function*(){}).constructor, 'async generator']
                ];
                for (const [original, kind] of constructors) {
                    const build = function(args, newTarget) {
                        check();
                        const strings = args.map(value => String(value));
                        const body = strings.length ? strings.pop() : '';
                        const prefix = kind === 'generator' ? 'function*' : kind === 'async generator' ? 'async function*' : kind + 'function';
                        // Let the native constructor validate parameter/body syntax
                        // separately before compiling, including subclass semantics.
                        Reflect.apply(original, undefined, [...strings, body]);
                        const fn = nativeEval(prepare('(' + prefix + ' anonymous(' + strings.join(',') + '\\n){\\n' + body + '\\n})'));
                        if (newTarget && newTarget !== proxy) {
                            const prototype = newTarget.prototype;
                            if (prototype !== null && (typeof prototype === 'object' || typeof prototype === 'function')) Object.setPrototypeOf(fn, prototype);
                        }
                        return fn;
                    };
                    const proxy = new Proxy(original, {
                        apply(target, receiver, args) { return build(args); },
                        construct(target, args, newTarget) { return build(args, newTarget); }
                    });
                    Object.defineProperty(original.prototype, 'constructor', {value: proxy, writable: true, configurable: true});
                    if (kind === '') globalThis.Function = proxy;
                }
            })(__scriptWidgetExecutionActive, __scriptWidgetCompileDynamic, eval);
            """)
    }
}


class ScriptWidgetConsoleLogger {
    var logs: [String] = []

    func addLog(_ log: String) {
        DispatchQueue.main.async {
            self.logs.append(log)
        }
    }

    func clear() {
        DispatchQueue.main.async {
            self.logs.removeAll()
        }
    }
}


class ScriptWidgetRunningState {

    var logger: ScriptWidgetConsoleLogger
    private(set) var package: ScriptWidgetPackage
    let executionSession: ScriptWidgetExecutionSession
    let musicReadCache = ScriptWidgetMusicReadCache()

    #if DEBUG
    var storageContainerForTesting: URL?
    var storageDefaultsForTesting: UserDefaults?
    var fetchManagerForTesting: ScriptWidgetFetchManager?
    var expandedHealthProviderForTesting: (any ScriptWidgetExpandedHealthProviding)?
    var calendarProviderForTesting: ScriptWidgetCalendarProvider?
    var musicProviderForTesting: (any ScriptWidgetMusicProviding)?
    var bluetoothProviderForTesting: (any ScriptWidgetBluetoothProviding)?
    var serviceConnectionsForTesting: ScriptWidgetServiceConnections?
    var serviceReaderForTesting: ScriptWidgetServiceReader?
    var photosProviderForTesting: (any ScriptWidgetPhotosProviding)?
    var remindersProviderForTesting: (any ScriptWidgetRemindersProviding)?
    #endif

    /// Native action dispatch authority; never derived from script environments.
    let isUserInitiatedAction: Bool
    let isDarkMode: Bool?
    let isTimelineProjection: Bool
    let isLiveActivityPresentation: Bool
    private(set) var executionSnapshot: ScriptWidgetExecutionSnapshot?
    let previewStorage: ScriptWidgetPreviewStorageBackend?

    var storageNamespace: String { executionSnapshot?.storageNamespace ?? "script.\(package.name)." }

    var fetchManager: ScriptWidgetFetchManager {
        #if DEBUG
        if let fetchManagerForTesting { return fetchManagerForTesting }
        #endif
        return sharedFetchManager
    }

    init(package: ScriptWidgetPackage, isDarkMode: Bool? = nil, isTimelineProjection: Bool = false, isLiveActivityPresentation: Bool = false, executionSnapshot: ScriptWidgetExecutionSnapshot? = nil, isUserInitiatedAction: Bool = false,
         limits: HanlinScriptExecutionLimits = .unbounded) {
        self.isUserInitiatedAction = isUserInitiatedAction
        self.isDarkMode = isDarkMode
        self.isTimelineProjection = isTimelineProjection
        self.isLiveActivityPresentation = isLiveActivityPresentation
        self.executionSnapshot = executionSnapshot
        self.previewStorage = package.readonly && executionSnapshot == nil ? ScriptWidgetPreviewStorageBackend(namespace: "script.\(package.name).") : nil
        self.logger = ScriptWidgetConsoleLogger()
        self.package = package
        self.executionSession = ScriptWidgetExecutionSession(limits: limits)
        #if DEBUG
        if executionSnapshot == nil, package.managedScope == nil, ScriptManager.usesIsolatedUnitTestBuildCache {
            storageContainerForTesting = ScriptManager.localFallbackDirectoryURL("__Build").deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: storageContainerForTesting!, withIntermediateDirectories: true)
        }
        #endif
    }

    /// Capture managed editor/renderer input before JavaScript starts while
    /// retaining the same cancellation session installed in the JS guard.
    func captureManagedEntry(_ source: String) throws {
        guard executionSnapshot == nil, let scope = package.managedScope else { return }
        try scope.validate(name: package.name)
        guard previewStorage == nil, executionSession.isActive,
              package.path.standardizedFileURL.resolvingSymlinksInPath() == scope.context.libraryRoot.appendingPathComponent(package.name) else {
            throw ScriptWidgetStorageNamespaceError.conflict
        }
        let snapshot = try ScriptWidgetExecutionSnapshot(name: package.name, role: scope.role, context: scope.context, entryOverride: source, executionLimits: executionSession.limits)
        package = snapshot.package
        executionSnapshot = snapshot
    }

    func validateExecutionSnapshot() throws {
        do {
            if let executionSnapshot { try executionSnapshot.validateIdentity() }
            else if previewStorage == nil {
                #if DEBUG
                let root = storageContainerForTesting ?? HanlinOriginalScriptWidgetEnvironment.containerURL
                #else
                let root = HanlinOriginalScriptWidgetEnvironment.containerURL
                #endif
                try ScriptWidgetStorageProfiles.validateLegacyExecution(container: root)
            }
        } catch { executionSession.cancel(.superseded); throw error }
    }

    var isCurrentExecution: Bool {
        guard executionSession.isActive else { return false }
        do { try validateExecutionSnapshot(); return executionSession.isActive }
        catch { return false }
    }
}

private var scriptWidgetRunningStateAssociationKey: UInt8 = 0

extension JSContext {
    /// Per-runtime running state. Read inside JSExport callbacks via
    /// `JSContext.current()?.scriptWidgetRunningState`.
    var scriptWidgetRunningState: ScriptWidgetRunningState? {
        get {
            objc_getAssociatedObject(self, &scriptWidgetRunningStateAssociationKey) as? ScriptWidgetRunningState
        }
        set {
            objc_setAssociatedObject(
                self,
                &scriptWidgetRunningStateAssociationKey,
                newValue,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }
    }
}
