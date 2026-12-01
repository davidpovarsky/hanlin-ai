import Foundation

/// The native response remains available even when durable storage fails after
/// the OS returns. This is a persistence failure, never evidence of no effect.
struct RuntimeNativeReceiptPersistenceError: LocalizedError, Sendable {
    let executionID: UUID
    let nativeResponseJSON: String
    let receiptDirectory: String
    let persistenceDescription: String
    var errorDescription: String? {
        "The native Host operation returned a response, but its durable receipt could not be saved. Do not repeat it automatically. " +
        persistenceDescription + "\nNative response: " + nativeResponseJSON
    }
}

struct RuntimeCommandRequest: Decodable, Sendable {
    let id: UUID
    let parentExecutionID: UUID
    let command: String
    let arguments: [String]
    let cwd: String
    let environment: [String: String]
    let standardInputPath: String
    let cancellationRequested: Bool
    let engine: String?
    let entryPoint: String?
    var ownerKey: String { parentExecutionID.uuidString + ":" + id.uuidString }
}

/// Reuses AppRuntimeCore's actors. There is no extra engine, HTTP server, OS
/// process emulation or implicit external service behind this adapter.
struct RuntimeCommandDispatcher: Sendable {
    let fileLayout: RuntimeFileLayout
    let python: PythonRuntimeService?
    let shell: ShellRuntimeService?

    func execute(_ request: RuntimeCommandRequest, node: NodeRuntimeService) async throws {
        let directory = fileLayout.root.appending(path: "jobs/node/\(request.parentExecutionID.uuidString.lowercased())/commands/\(request.id.uuidString.lowercased())")
        do {
            let directory = try fileLayout.validatedDescendant(directory, of: fileLayout.root)
            let input = try fileLayout.validatedDescendant(directory.appending(path: "stdin"), of: directory)
            guard input.path == URL(fileURLWithPath: request.standardInputPath).standardizedFileURL.resolvingSymlinksInPath().path else { throw RuntimeCoreError.invalidPath }
            if request.cancellationRequested { throw CancellationError() }
            try Task.checkCancellation()
            let workspace = try fileLayout.validatedWorkspace(URL(fileURLWithPath: request.cwd, isDirectory: true))
            let environment = try RuntimePolicy.validatedEnvironment(request.environment)
            let result: RuntimeExecutionResult
            let engine = request.engine ?? (["node", "nodejs"].contains(request.command) ? "node" : ["python", "python3"].contains(request.command) ? "python" : "shell")
            switch engine {
            case "node", "python":
                if request.entryPoint == nil, ["--version", "-v"].contains(request.arguments.first ?? ""), engine == "node" {
                    result = try await node.executeJavaScript(RuntimeExecutionRequest(source: "console.log('v' + process.versions.node)", workspace: workspace, environment: environment))
                } else if request.entryPoint == nil, request.arguments.first == "--version", engine == "python", let python {
                    result = try await python.execute(RuntimeExecutionRequest(source: "import platform; print('Python ' + platform.python_version())", workspace: workspace, environment: environment))
                } else {
                    let script = request.entryPoint ?? request.arguments.first ?? ""
                    guard !script.isEmpty, !script.hasPrefix("-") else {
                        throw RuntimeCoreError.invalidRequest("This linked CLI adapter currently accepts a script file or --version; the requested CLI mode has not been implemented.")
                    }
                    let entry = URL(fileURLWithPath: script, relativeTo: workspace.appendingPathComponent("", isDirectory: true)).standardizedFileURL
                    let arguments = request.entryPoint == nil ? Array(request.arguments.dropFirst()) : request.arguments
                    if engine == "node" {
                        result = try await node.executeCLI(entryPoint: entry, arguments: arguments, workspace: workspace, environment: environment, standardInput: input)
                    } else if let python {
                        result = try await python.executeCLI(entryPoint: entry, arguments: arguments, workspace: workspace, environment: environment, standardInput: input)
                    } else { throw RuntimeCoreError.runtimeUnavailable(.localPython) }
                }
            case "apple-service", "host-service":
                guard ((request.command == "hanlin-apple" && engine == "apple-service")
                       || (request.command == "hanlin-host" && engine == "host-service")),
                      request.arguments.count == 2,
                      ["apple.invoke", "apple.catalog", "agent.workspace"].contains(request.arguments[0]),
                      let context = HanlinHostCallContext.current else {
                    throw RuntimeCoreError.invalidRequest("Host API calls require their original, live host execution context.")
                }
                _ = try await invokeHost(operation: request.arguments[0], payloadJSON: request.arguments[1],
                    context: context, directory: directory, executionID: request.id)
                return
            case "shell":
                guard let shell else { throw RuntimeCoreError.runtimeUnavailable(.shell) }
                result = try await shell.execute(tokens: [request.command] + request.arguments, workspace: workspace,
                    environment: environment, allowNetwork: true, standardInputURL: input, id: request.id)
            default:
                throw RuntimeCoreError.invalidRequest("No linked command adapter is available for the requested engine.")
            }
            guard let output = result.outputFiles, let stdout = output["stdout"], let stderr = output["stderr"] else {
                throw RuntimeCoreError.runtimeFailure("The command did not retain its output artifacts.")
            }
            try writeResponse(directory: directory, exitCode: result.exitCode ?? 1,
                stdout: stdout.path, stderr: stderr.path, executionID: result.executionID)
        } catch {
            // Synchronous atomic receipt survives observation cancellation. The
            // Host consumes this file; losing an HTTP response never replays work.
            try recordFailure(error, directory: directory)
        }
    }

    /// The same native command and durable response protocol serves all
    /// embedded language adapters; only their calling conventions differ.
    func invokeHost(operation: String, payloadJSON: String, context: HanlinHostCallContext,
                     directory: URL, executionID: UUID) async throws -> String {
        let directory = try fileLayout.validatedDescendant(directory, of: fileLayout.root)
        try Task.checkCancellation()
        // The original Node command port transfers arguments through this file.
        // Once consumed, retain only a sanitized intent; live parameters remain
        // in this call, and unfinished work is never replayed from diagnostics.
        let intentURL = directory.appending(path: "request.json")
        if FileManager.default.fileExists(atPath: intentURL.path) {
            let intent = try JSONSerialization.jsonObject(with: Data(contentsOf: intentURL))
            let sanitized = AgentDiagnosticsRedactor.sanitizeJSONObject(intent)
            try JSONSerialization.data(withJSONObject: sanitized, options: .sortedKeys)
                .write(to: intentURL, options: .atomic)
        }
        let output = try await HanlinHostServicesBroker.shared.invokeHost(
            operation: operation, payloadJSON: payloadJSON, context: context)
        let prefix = operation.hasPrefix("apple.") ? "apple" : "host"
        let stdout = directory.appending(path: "\(prefix)-stdout.json")
        let stderr = directory.appending(path: "\(prefix)-stderr.log")
        // No cancellation check after an acknowledged native mutation.
        do {
            try Data(output.utf8).write(to: stdout, options: .atomic)
            try Data().write(to: stderr, options: .atomic)
            try writeResponse(directory: directory, exitCode: 0,
                stdout: stdout.path, stderr: stderr.path, executionID: executionID)
        } catch {
            throw RuntimeNativeReceiptPersistenceError(executionID: executionID,
                nativeResponseJSON: output, receiptDirectory: directory.path,
                persistenceDescription: error.localizedDescription)
        }
        return output
    }

    func recordFailure(_ error: any Error, directory: URL) throws {
        let directory = try fileLayout.validatedDescendant(directory, of: fileLayout.root)
        let stdout = directory.appending(path: "adapter-stdout.log")
        let stderr = directory.appending(path: "adapter-stderr.log")
        let retained = error as? RuntimeNativeReceiptPersistenceError
        do {
            try Data((retained?.nativeResponseJSON ?? "").utf8).write(to: stdout, options: .atomic)
            let cancelled = error is CancellationError
            try Data((cancelled ? "Command cancelled.\n" : error.localizedDescription + "\n").utf8).write(to: stderr, options: .atomic)
            try writeResponse(directory: directory, exitCode: cancelled ? 130 : 127,
                stdout: stdout.path, stderr: stderr.path, executionID: retained?.executionID,
                requiresReconciliation: retained != nil)
        } catch {
            // Preserve the actual native response in the propagated error even
            // when the filesystem cannot retain a second failure receipt.
            if let retained { throw retained }
            throw error
        }
    }

    private func writeResponse(directory: URL, exitCode: Int, stdout: String, stderr: String,
                               executionID: UUID?, requiresReconciliation: Bool = false) throws {
        var response: [String: Any] = ["exitCode": exitCode, "stdoutPath": stdout, "stderrPath": stderr]
        if let executionID { response["executionID"] = executionID.uuidString.lowercased() }
        if requiresReconciliation { response["requiresReconciliation"] = true }
        try JSONSerialization.data(withJSONObject: response).write(to: directory.appending(path: "response.json"), options: .atomic)
    }
}
