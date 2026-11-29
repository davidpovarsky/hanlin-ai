import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore
import HanlinNativeScriptCoreSupport

/// Session-bound host provider implementing `HanlinNativeServicesProvider` for NativeScript.
///
/// Security & Architectural Rules:
/// 1. Caller identity is strictly HOST-BOUND to the session context (`context.appID`).
///    Untrusted scripts cannot supply or spoof their caller identity.
/// 2. All privileged operations (Node, Python, JavaScript, Shell, Network, Inter-App)
///    are capability-gated through `HanlinHostCapabilityAuthority` dynamically.
/// 3. Zero reliance on process-global mutable activeAppID / activeGrantedCapabilities.
public final class NativeScriptHostServicesAdapter: NSObject, @unchecked Sendable, HanlinNativeServicesProvider {
    public let sessionID: String
    public let context: HanlinHostCallContext
    private let isolatesWindowStorage: Bool
    private let externalMiniAppOperation: HanlinMiniAppExternalOperation?
    private let assistantService: (any HanlinMiniAppAssistantService)?

    private struct RegisteredActionHandler {
        typealias InvokeFn = (String, String, @escaping (String?, String?) -> Void) -> Void
        let capability: HanlinCapabilityID
        let invoke: InvokeFn
    }

    private let lock = NSLock()
    private var registeredActionIDs: Set<HanlinActionID> = []
    private var registeredActionHandlers: [HanlinActionID: RegisteredActionHandler] = [:]
    private var runtimeRequests: [String: Task<Void, Never>] = [:]
    private var runtimeRequestsInvalidated = false
    private var preparedActionCompletions: [UUID: HanlinMiniAppActionCompletion] = [:]
    private var actionInvocations: [UUID: HanlinMiniAppActionCompletion] = [:]

    public init(
        appID: HanlinAppID,
        installedPackageID: HanlinInstalledPackageID? = nil,
        grantedCapabilities: Set<String>,
        sessionID: String = UUID().uuidString.lowercased(),
        isolatesWindowStorage: Bool = false,
        canPresentUI: Bool = true,
        externalMiniAppOperation: HanlinMiniAppExternalOperation? = nil,
        assistantServiceFactory: HanlinMiniAppAssistantServiceFactory? = nil
    ) {
        self.isolatesWindowStorage = isolatesWindowStorage
        self.sessionID = sessionID
        self.externalMiniAppOperation = externalMiniAppOperation
        let appSession = try! HanlinAppSessionID(validating: sessionID)
        self.context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            installedPackageID: installedPackageID,
            origin: .nativeModule,
            capabilities: grantedCapabilities,
            sessionID: appSession,
            canPresentUI: canPresentUI
        )
        self.assistantService = assistantServiceFactory?(self.context)
        super.init()
    }

    deinit { assistantService?.invalidate() }

    // MARK: - Directory Resolution

    /// Compute app container paths using the same layout as HanlinMiniAppDataStore,
    /// without requiring actor isolation. This is safe because the layout is fixed
    /// (applicationSupport/Hanlin/MiniApps/{appID}/{area}) and directories are
    /// created lazily by the store on first actual read/write.
    private func containerPath(for appID: HanlinAppID, area: String) -> String? {
        guard let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        var dir = support
            .appending(path: "Hanlin/MiniApps", directoryHint: .isDirectory)
            .appending(path: appID.rawValue, directoryHint: .isDirectory)
        if isolatesWindowStorage {
            // A simultaneous invocation cannot overwrite the other window's
            // files using equal relative paths. The original package container
            // remains available to legacy single-application sessions.
            dir = dir.appending(path: "Windows", directoryHint: .isDirectory)
                .appending(path: sessionID, directoryHint: .isDirectory)
        }
        dir = dir.appending(path: area, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.path(percentEncoded: false)
    }

    @objc(dataRootDirectory)
    public func dataRootDirectory() -> String? {
        guard let appID = context.appID else { return nil }
        return containerPath(for: appID, area: "Data")
    }

    @objc(stateDirectory)
    public func stateDirectory() -> String? {
        guard let appID = context.appID else { return nil }
        return containerPath(for: appID, area: "State")
    }

    @objc(documentsDirectory)
    public func documentsDirectory() -> String? {
        guard let appID = context.appID else { return nil }
        return containerPath(for: appID, area: "Documents")
    }

    @objc(cacheDirectory)
    public func cacheDirectory() -> String? {
        guard let appID = context.appID else { return nil }
        return containerPath(for: appID, area: "Cache")
    }

    // MARK: - Runtime Execution

    /// Returns a host-issued cancellation handle, not a caller-selected job or
    /// workspace identity. The callback carries the entire canonical receipt.
    @objc(executeRuntime:completion:)
    public func executeRuntime(_ payloadJSON: String, completion: @escaping (String?, String?) -> Void) -> String? {
        nonisolated(unsafe) let safeCompletion = completion
        let requestID = UUID().uuidString.lowercased()
        let accepted = lock.withLock {
            guard !runtimeRequestsInvalidated else { return false }
            runtimeRequests[requestID] = Task { [self] in
                defer { _ = lock.withLock { runtimeRequests.removeValue(forKey: requestID) } }
                do {
                    let result = try await HanlinRuntimeWireProtocol.execute(payloadJSON, context: context)
                    await MainActor.run { safeCompletion(result, nil) }
                } catch is CancellationError {
                    await MainActor.run { safeCompletion(nil, "Runtime request cancelled.") }
                } catch {
                    // Tool/source/stderr diagnostics belong to the structured
                    // receipt. Do not copy arbitrary backend errors to JS logs.
                    await MainActor.run { safeCompletion(nil, "Runtime request failed; inspect the runtime job diagnostics.") }
                }
            }
            return true
        }
        if !accepted { completion(nil, "NativeScript Host Services session is no longer active.") }
        return accepted ? requestID : nil
    }

    @objc(cancelRuntime:)
    public func cancelRuntime(_ requestID: String) -> Bool {
        let task = lock.withLock { runtimeRequests[requestID] }
        task?.cancel()
        return task != nil
    }

    @objc(invalidateRuntimeRequests)
    public func invalidateRuntimeRequests() {
        assistantService?.invalidate()
        let retired = lock.withLock {
            runtimeRequestsInvalidated = true
            let handlers = registeredActionHandlers
            registeredActionHandlers.removeAll()
            registeredActionIDs.removeAll()
            let invocations = Array(actionInvocations.values)
            actionInvocations.removeAll()
            let completions = Array(preparedActionCompletions.values)
            preparedActionCompletions.removeAll()
            return (tasks: Array(runtimeRequests.values), handlers: handlers, invocations: invocations,
                    completions: completions)
        }
        for task in retired.tasks { task.cancel() }
        for reply in retired.invocations { reply.resolve(.failure(CancellationError())) }
        for completion in retired.completions { completion.resolve(.failure(CancellationError())) }
        // Release JS-owned handler blocks outside the lock, before the caller
        // tears down its VM. Runtime tasks retain their existing cancellation
        // and completion behavior; the installed Host router remains untouched.
        withExtendedLifetime(retired.handlers) {}
    }

    public func executeJavaScript(
        _ source: String,
        completion: @escaping (String?, String?) -> Void
    ) {
        let ctx = context
        nonisolated(unsafe) let safeCompletion = completion
        Task {
            do {
                let result = try await HanlinRuntimeBroker.shared.execute(
                    kind: .javaScriptCore,
                    source: source,
                    context: ctx
                )
                var output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                if output.isEmpty, let val = result.value {
                    switch val {
                    case let .string(s): output = s
                    case let .number(n): output = n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(n)) : String(n)
                    case let .boolean(b): output = String(b)
                    case .null: output = "null"
                    default: break
                    }
                }
                safeCompletion(output.isEmpty ? "OK" : output, nil)
            } catch {
                safeCompletion(nil, error.localizedDescription)
            }
        }
    }

    public func executeNode(
        _ source: String,
        completion: @escaping (String?, String?) -> Void
    ) {
        let ctx = context
        nonisolated(unsafe) let safeCompletion = completion
        Task {
            do {
                let result = try await HanlinRuntimeBroker.shared.execute(
                    kind: .node,
                    source: source,
                    context: ctx
                )
                var output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                if output.isEmpty, let val = result.value {
                    switch val {
                    case let .string(s): output = s
                    case let .number(n): output = n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(n)) : String(n)
                    case let .boolean(b): output = String(b)
                    case .null: output = "null"
                    default: break
                    }
                }
                safeCompletion(output, nil)
            } catch {
                safeCompletion(nil, error.localizedDescription)
            }
        }
    }

    @objc(nodeHealthCheckWithCompletion:)
    public func nodeHealthCheck(
        completion: @escaping (Bool, String?) -> Void
    ) {
        nonisolated(unsafe) let safeCompletion = completion
        Task {
            do {
                let snapshot = try await AppRuntimeCore.shared.node.healthCheck()
                safeCompletion(snapshot.state == .ready, nil)
            } catch {
                safeCompletion(false, error.localizedDescription)
            }
        }
    }

    public func executePython(
        _ source: String,
        completion: @escaping (String?, String?) -> Void
    ) {
        let ctx = context
        nonisolated(unsafe) let safeCompletion = completion
        Task {
            do {
                let result = try await HanlinRuntimeBroker.shared.execute(
                    kind: .localPython,
                    source: source,
                    context: ctx
                )
                var output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                if output.isEmpty, let val = result.value {
                    switch val {
                    case let .string(s): output = s
                    case let .number(n): output = n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(n)) : String(n)
                    case let .boolean(b): output = String(b)
                    case .null: output = "null"
                    default: break
                    }
                }
                safeCompletion(output, nil)
            } catch {
                safeCompletion(nil, error.localizedDescription)
            }
        }
    }

    @objc(pythonVersion)
    public func pythonVersion() -> String? {
        try? PythonRuntimeBridge.version()
    }

    public func fetchURL(
        _ urlString: String,
        completion: @escaping (String?, String?) -> Void
    ) {
        let ctx = context
        nonisolated(unsafe) let safeCompletion = completion
        Task {
            do {
                try await HanlinHostServicesBroker.shared.requireCapability("network", context: ctx)
                guard let url = URL(string: urlString), url.scheme?.lowercased() == "https" else {
                    safeCompletion(nil, "Invalid or non-HTTPS URL: \(urlString)")
                    return
                }
                var request = URLRequest(url: url)
                request.timeoutInterval = 15
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    safeCompletion(nil, "Invalid server response.")
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    safeCompletion(nil, "HTTP \(http.statusCode) error")
                    return
                }
                safeCompletion("HTTPS \(http.statusCode), \(data.count) bytes", nil)
            } catch {
                safeCompletion(nil, error.localizedDescription)
            }
        }
    }

    // MARK: - JSON Value Bridging

    private static func decodeJSONPayload(_ payloadJSON: String) throws -> HanlinValue {
        let trimmed = payloadJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "{}" {
            return .object([:])
        }
        guard let data = trimmed.data(using: .utf8) else {
            return .object([:])
        }
        // First try standard untagged JSON via HanlinJSONValue
        if let jsonVal = try? HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded),
           let hanlinVal = try? HanlinValue(jsonValue: jsonVal) {
            return hanlinVal
        }
        // Then try tagged JSON representation
        if let taggedVal = try? HanlinValue.decodeCanonicalJSON(data, limits: .unbounded) {
            return taggedVal
        }
        if let decodedVal = try? JSONDecoder().decode(HanlinValue.self, from: data) {
            return decodedVal
        }
        // Fall back to attempting parse with full diagnostic throw
        let jsonVal = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        return try HanlinValue(jsonValue: jsonVal)
    }

    private static func serializeUntaggedJSON(_ value: HanlinValue) throws -> String {
        if let jsonVal = try? value.jsonValue() {
            let data = try jsonVal.canonicalJSONData(limits: .unbounded)
            if let str = String(data: data, encoding: .utf8) {
                return str
            }
        }
        let fallbackData = try value.canonicalJSONData(limits: .unbounded)
        return String(data: fallbackData, encoding: .utf8) ?? "{}"
    }

    public func sendRequest(
        _ targetID: String,
        action: String,
        capability: String,
        payloadJSON: String,
        completion: @escaping (String?, String?) -> Void
    ) {
        nonisolated(unsafe) let safeCompletion = completion
        if targetID == "hanlin.host-services", action.hasPrefix("assistant.") {
            guard let assistantService else {
                safeCompletion(nil, "Assistant services are unavailable in this host.")
                return
            }
            let requestID = UUID().uuidString.lowercased()
            let accepted = lock.withLock {
                guard !runtimeRequestsInvalidated else { return false }
                runtimeRequests[requestID] = Task { @MainActor [weak self] in
                    guard let self else { return }
                    defer { _ = self.lock.withLock { self.runtimeRequests.removeValue(forKey: requestID) } }
                    do {
                        try Task.checkCancellation()
                        let response = try await assistantService.invoke(operation: action, payloadJSON: payloadJSON)
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(response, nil)
                    } catch {
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(nil, error.localizedDescription)
                    }
                }
                return true
            }
            if !accepted { safeCompletion(nil, "NativeScript Host Services session is no longer active.") }
            return
        }
        if targetID == "hanlin.host-services", action.hasPrefix("liveActivities.") {
            let ctx = context
            let requestID = UUID().uuidString.lowercased()
            let accepted = lock.withLock {
                guard !runtimeRequestsInvalidated else { return false }
                runtimeRequests[requestID] = Task { @MainActor [weak self] in
                    guard let self else { return }
                    defer { _ = self.lock.withLock { self.runtimeRequests.removeValue(forKey: requestID) } }
                    do {
                        try Task.checkCancellation()
                        let response = try await HanlinScriptingPlatform.shared.invokeLiveActivity(
                            operation: action, payloadJSON: payloadJSON, context: ctx)
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(response, nil)
                    } catch {
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(nil, error.localizedDescription)
                    }
                }
                return true
            }
            if !accepted { safeCompletion(nil, "NativeScript Host Services session is no longer active.") }
            return
        }
        if targetID == "hanlin.cross-app", let externalMiniAppOperation {
            let requestID = UUID().uuidString.lowercased()
            _ = lock.withLock {
                guard !runtimeRequestsInvalidated else { return false }
                runtimeRequests[requestID] = Task { @MainActor [weak self] in
                    guard let self else { return }
                    defer { _ = self.lock.withLock { self.runtimeRequests.removeValue(forKey: requestID) } }
                    do {
                        let response = try await externalMiniAppOperation(action, payloadJSON)
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(response, nil)
                    } catch {
                        guard !Task.isCancelled,
                              self.lock.withLock({ !self.runtimeRequestsInvalidated }) else { return }
                        safeCompletion(nil, error.localizedDescription)
                    }
                }
                return true
            }
            return
        }
        guard let caller = context.appID else {
            safeCompletion(nil, "Unauthorized: No active Mini App session context.")
            return
        }
        let ctx = context
        Task {
            do {
                let canonical = HanlinHostCapabilityAuthority.canonicalCapabilityID(capability)
                let auth = await HanlinHostCapabilityAuthority.shared.authorize(capability: canonical, context: ctx)
                guard auth == .allowed else {
                    safeCompletion(nil, "Permission denied: Mini App does not have '\(capability)' capability.")
                    return
                }
                let target = try HanlinAppID(validating: targetID)
                let actionID = try HanlinActionID(validating: action)
                let capabilityID = try HanlinCapabilityID(validating: canonical)
                let payload = try Self.decodeJSONPayload(payloadJSON)

                // When target is the caller itself, handle directly via locally registered actions.
                // An unregistered action MUST fail closed with routeNotFound (never synthesize a self-echo!).
                if target == caller {
                    guard self.hasRegisteredAction(actionID) else {
                        throw HanlinMiniAppRequestError.routeNotFound
                    }
                    let responseValue = try await self.invokeRegisteredAction(
                        actionID,
                        capability: capabilityID,
                        caller: caller,
                        payload: payload
                    )
                    let responseString = try Self.serializeUntaggedJSON(responseValue)
                    safeCompletion(responseString, nil)
                    return
                }

                let broker = await MainActor.run { HanlinMiniAppHost.shared.requestBroker }
                let request = HanlinMiniAppRequest(
                    caller: caller,
                    target: target,
                    action: actionID,
                    capability: capabilityID,
                    payload: payload
                )
                let response = try await broker.request(request)
                let responseString = try Self.serializeUntaggedJSON(response.value)
                safeCompletion(responseString, nil)
            } catch {
                safeCompletion(nil, error.localizedDescription)
            }
        }
    }

    public func registerRequestHandler(
        _ action: String,
        capability: String,
        handler: @escaping (String, String, @escaping (String?, String?) -> Void) -> Void
    ) {
        guard let actionID = try? HanlinActionID(validating: action),
              let capabilityID = try? HanlinCapabilityID(validating: capability) else {
            return
        }
        // NSLock.withLock{} guards the dictionary mutation.
        // nonisolated(unsafe) suppresses Swift 6 Sendable warning on the closure capture;
        // the lock ensures no concurrent access to registeredActionHandlers.
        nonisolated(unsafe) let safeHandler = handler
        lock.withLock {
            guard !runtimeRequestsInvalidated else { return }
            registeredActionIDs.insert(actionID)
            registeredActionHandlers[actionID] = RegisteredActionHandler(
                capability: capabilityID,
                invoke: safeHandler
            )
        }
        // Keep the Host's installed-action route authoritative. Replacing it
        // with a session closure bypasses future generation/admission checks
        // and leaves a dead route after the headless VM is destroyed. Local
        // self-calls and Host dispatch invoke this session dictionary directly.
    }

    public func hasRegisteredAction(_ action: HanlinActionID) -> Bool {
        lock.withLock { registeredActionIDs.contains(action) }
    }

    public var allRegisteredActionIDs: Set<HanlinActionID> {
        lock.withLock { registeredActionIDs }
    }

    @MainActor
    public func invokeRegisteredAction(
        _ action: HanlinActionID,
        capability: HanlinCapabilityID,
        caller: HanlinAppID,
        payload: HanlinValue
    ) async throws -> HanlinValue {
        let payloadJSON = try Self.serializeUntaggedJSON(payload)
        let invocationID = UUID()
        let reply = HanlinMiniAppActionCompletion()
        let admitted = lock.withLock {
            guard !runtimeRequestsInvalidated else { return false }
            actionInvocations[invocationID] = reply
            return true
        }
        guard admitted else { throw HanlinMiniAppRequestError.routeNotFound }
        defer { _ = lock.withLock { actionInvocations.removeValue(forKey: invocationID) } }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                guard reply.install(continuation) else { return }
                do {
                    // Resolve the JS-owned block synchronously on the main actor.
                    // No callback block is retained by a suspended Swift frame.
                    let invokeHandler: RegisteredActionHandler.InvokeFn = try lock.withLock {
                        guard !runtimeRequestsInvalidated,
                              let registration = registeredActionHandlers[action] else {
                            throw HanlinMiniAppRequestError.routeNotFound
                        }
                        guard registration.capability == capability else {
                            throw HanlinMiniAppRequestError.capabilityMismatch
                        }
                        return registration.invoke
                    }
                    try Task.checkCancellation()
                    invokeHandler(caller.rawValue, payloadJSON) { responseJSON, errorString in
                        if let errorString {
                            reply.resolve(.failure(NSError(
                                domain: "HanlinMiniAppRequest", code: 1,
                                userInfo: [NSLocalizedDescriptionKey: errorString])))
                        } else if let responseJSON {
                            do {
                                reply.resolve(.success(try Self.decodeJSONPayload(responseJSON)))
                            } catch {
                                reply.resolve(.failure(error))
                            }
                        } else {
                            reply.resolve(.success(.null))
                        }
                    }
                } catch {
                    reply.resolve(.failure(error))
                }
            }
        } onCancel: {
            reply.resolve(.failure(CancellationError()))
        }

    }
    /// Dedicated assistant calls require a real, valid JavaScript reply.
    /// The completion arbitrates late callbacks, cancellation and session teardown.
    @MainActor
    public func invokePreparedAssistantAction(
        _ action: HanlinActionID,
        capability: HanlinCapabilityID,
        caller: HanlinAppID,
        payload: HanlinValue
    ) async throws -> HanlinValue {
        let payloadJSON = try Self.serializeUntaggedJSON(payload)
        let requestID = UUID()
        let completion = HanlinMiniAppActionCompletion()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                guard completion.install(continuation) else { return }
                do {
                    try Task.checkCancellation()
                    let invokeHandler: RegisteredActionHandler.InvokeFn = try lock.withLock {
                        guard !runtimeRequestsInvalidated,
                              let registration = registeredActionHandlers[action] else {
                            throw HanlinMiniAppRequestError.routeNotFound
                        }
                        guard registration.capability == capability else {
                            throw HanlinMiniAppRequestError.capabilityMismatch
                        }
                        preparedActionCompletions[requestID] = completion
                        return registration.invoke
                    }
                    try Task.checkCancellation()
                    invokeHandler(caller.rawValue, payloadJSON) { [weak self] responseJSON, errorString in
                        let result: Result<HanlinValue, any Error>
                        if let errorString {
                            result = .failure(NSError(domain: "HanlinMiniAppRequest", code: 1,
                                userInfo: [NSLocalizedDescriptionKey: errorString]))
                        } else if let responseJSON {
                            result = Result { try Self.decodeJSONPayload(responseJSON) }
                        } else {
                            result = .failure(NSError(domain: "HanlinMiniAppRequest", code: 2,
                                userInfo: [NSLocalizedDescriptionKey:
                                    "The registered assistant handler did not return a JSON result."]))
                        }
                        self?.retirePreparedAction(requestID)
                        completion.resolve(result)
                    }
                } catch {
                    retirePreparedAction(requestID)
                    completion.resolve(.failure(error))
                }
            }
        } onCancel: {
            completion.resolve(.failure(CancellationError()))
            self.retirePreparedAction(requestID)
        }
    }

    private func retirePreparedAction(_ requestID: UUID) {
        _ = lock.withLock { preparedActionCompletions.removeValue(forKey: requestID) }
    }

}
