#if os(macOS)
import Foundation
import JavaScriptCore
import Network
import HanlinScriptContracts
import HanlinWidgetCompiler
@testable import HanlinScriptExtensions
@testable import HanlinScriptWidgetOriginal
import Testing

private typealias ExecutionControl = HanlinScriptWidgetOriginal.HanlinScriptWidgetExecutionControl

@Suite("Caller-owned ScriptWidget lifetime", .serialized)
struct HanlinScriptWidgetCallerLifetimeTests {
    @Test func callerLifetimeAllowsRenderingAfterTheHistoricalFiveSeconds() async throws {
        let program = try compiled("""
            export default function render() {
              if ($runtime.limits.executionMilliseconds !== null) throw Error('Unexpected execution deadline');
              if ($runtime.limits.systemDataQueries !== 8) throw Error('The existing query limit changed');
              const until = Date.now() + 5250;
              while (Date.now() < until) {}
              $storage.set('completed', true);
              $render(<text>Caller lifetime</text>);
            }
            """)
        let control = ExecutionControl()
        let cleanup = cleanupTask(control)
        defer { cleanup.cancel(); control.cancel() }
        let started = ContinuousClock.now
        let result = try await control.perform {
            try HanlinScriptWidgetRuntime.shared.run(program: program, values: [:],
                environment: [:], executionControl: control)
        }
        #expect(control.deadline == nil)
        #expect(started.duration(to: .now) >= .seconds(5))
        #expect(result.values["completed"] == .bool(true))
        #expect(result.node.children == [.value(.string("Caller lifetime"))])
    }

    @Test func callerDeadlineInterruptsTheCompilerGuardedSynchronousLoop() async throws {
        let program = try loopProgram()
        let root = try temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let control = ExecutionControl(deadline: .now.advanced(by: .seconds(2)))
        let probe = try LifetimeProbe(root: root, program: program, control: control)
        let cleanup = cleanupTask(control)
        defer { cleanup.cancel(); control.cancel(); probe.close() }
        do {
            try await control.perform { try probe.run() }
            Issue.record("The infinite guarded loop completed")
        } catch let reason as ExecutionControl.Interruption {
            #expect(reason == .deadlineExceeded)
        }
        #expect(probe.didEnter, "The deadline expired before the actual JavaScript loop entered")
    }

    @Test func callerTaskCancellationInterruptsTheActiveJavaScriptLane() async throws {
        let program = try loopProgram()
        let root = try temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let control = ExecutionControl()
        let probe = try LifetimeProbe(root: root, program: program, control: control)
        let cleanupSignal = DispatchSemaphore(value: 0)
        let cleanupDidFire: @Sendable () -> Bool = {
            cleanupSignal.wait(timeout: .now()) == .success
        }
        let cleanup = Task.detached {
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            cleanupSignal.signal()
            control.cancel()
        }
        defer { cleanup.cancel(); control.cancel(); probe.close() }
        let worker = Task { try await control.perform { try probe.run() } }
        let entered = await Task.detached { probe.waitForEntry() }.value
        #expect(entered, "The original JavaScript lane did not enter the guarded loop")
        worker.cancel()
        do {
            try await worker.value
            Issue.record("Cancelled JavaScript execution completed")
        } catch let reason as ExecutionControl.Interruption {
            #expect(reason == .cancelled)
        }
        #expect(probe.didEnter)
        #expect(!cleanupDidFire(), "Emergency cleanup cannot satisfy caller-task cancellation")
    }

    @Test func cancellationRejectsQueuedPreparationBeforeNativeOrStateWrites() async throws {
        let root = try temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root.appending(path: "store", directoryHint: .isDirectory))
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.caller-lifetime"),
            packageID: try .init(validating: "package.caller-lifetime"),
            generation: 1, entrypointID: "widget")
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: "async function $main() { $storage.set('staged', true); $render(ScriptWidget.createElement('text', {}, 'Unexpected')); }",
            actions: [], families: ["systemMedium"])
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: 1)
        let widget = HanlinScriptWidgetSnapshot(identity: identity, displayName: "Caller lifetime",
            validUntil: .distantFuture, engine: .scriptwidget,
            payload: .scriptwidget(.init(script: "", scriptRef: artifact.ref, scriptSHA256: artifact.sha256)),
            root: .init(kind: .text))
        try store.publishWidgetTemplates([widget], intentEntities: [], translationApps: [],
            installedPackageIDs: [identity.installedPackageID])
        let entityID = try #require(try store.load()?.widgetInstances.first?.entityID)
        let control = ExecutionControl()
        let queued = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let worker = Task {
            try await control.perform {
                queued.signal()
                release.wait()
                return HanlinWidgetPreparation.prepare(store: store, entityID: entityID,
                    family: "systemMedium", executionControl: control)
            }
        }
        let admitted: Bool = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: queued.wait(timeout: .now() + 5) == .success)
            }
        }
        #expect(admitted)
        worker.cancel()
        release.signal()
        do {
            _ = try await worker.value
            Issue.record("Cancelled queued preparation completed")
        } catch let reason as ExecutionControl.Interruption {
            #expect(reason == .cancelled)
        }
        #expect(try store.load()?.widgetStates.isEmpty == true)
        #expect(!FileManager.default.fileExists(
            atPath: store.root.appendingPathComponent("ScriptWidgetOriginal/v1").path))
    }

    @Test func callerDeadlineCancelsTheOriginalRealHTTPTransport() async throws {
        let server = try await LifetimeTransportServer.start()
        let control = ExecutionControl(deadline: .now.advanced(by: .seconds(2)))
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: "async function $main() { __lifetimeEntered(); await $http.get('http://transport.hanlin.invalid/hold', {timeoutInterval: 10}); }",
            actions: [], families: ["systemMedium"])
        let probe = try LifetimeProbe(root: server.root.appending(path: "native"),
            program: program, control: control, transport: server.transport())
        let cleanup = cleanupTask(control)
        defer { cleanup.cancel(); control.cancel(); probe.close() }
        do {
            try await control.perform { try probe.run() }
            Issue.record("A pending real HTTP request completed after its caller deadline")
        } catch let reason as ExecutionControl.Interruption {
            #expect(reason == .deadlineExceeded)
        }
        #expect(probe.didEnter)
        try await server.requireEvent("started")
        try await server.requireEvent("cancelled")
    }

    private func compiled(_ source: String) throws -> HanlinWidgetProgram {
        try HanlinWidgetCompiler.preparePresentation(
            .init(engine: .scriptwidget, sourcePath: "native/lifetime.tsx", sourceFormat: "tsx"),
            files: ["native/lifetime.tsx": Data(source.utf8)])
    }

    private func loopProgram() throws -> HanlinWidgetProgram {
        try compiled("""
            export default function render() {
              (globalThis as any).__lifetimeEntered();
              try { while (true) {} }
              catch (_) { while (true) {} }
            }
            """)
    }

    private func temporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "Hanlin-Caller-Lifetime-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func cleanupTask(_ control: ExecutionControl) -> Task<Void, Never> {
        Task.detached {
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            // This is test cleanup only. It produces cancelled, which cannot
            // satisfy either deadline test or the long-operation success test.
            control.cancel()
        }
    }
}

/// Uses the original session, compiler output, JS callback lane and transport.
/// The injected entry callback records execution only; it supplies no result.
private final class LifetimeProbe: @unchecked Sendable {
    private let native: HanlinOriginalScriptWidgetSession
    private let context: JSContext
    private let control: ExecutionControl
    private let program: HanlinWidgetProgram
    private let entry = DispatchSemaphore(value: 0)
    private let finished = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var entered = false
    private var settled = false
    private var failure: String?

    var didEnter: Bool {
        lock.lock(); defer { lock.unlock() }
        return entered
    }

    init(root: URL, program: HanlinWidgetProgram, control: ExecutionControl,
         transport: HanlinScriptWidgetOriginal.ScriptWidgetFetchManager? = nil) throws {
        try program.validate(engine: .scriptwidget)
        try HanlinOriginalScriptWidgetSession.validatePreparedJavaScript(program.javaScript)
        let context = try #require(JSContext())
        self.context = context
        self.control = control
        self.program = program
        native = try HanlinOriginalScriptWidgetSession(context: context, root: root,
            identity: UUID().uuidString, preparedJavaScript: program.javaScript,
            files: program.resources, values: [:], environment: [:],
            isUserInitiatedAction: false, executionControl: control)
        try native.onJavaScriptQueue {
            let state = try #require(context.scriptWidgetRunningState)
            state.fetchManagerForTesting = transport
        }
    }

    func waitForEntry() -> Bool { entry.wait(timeout: .now() + 5) == .success }

    func run() throws {
        native.onJavaScriptQueue {
            native.installAPIs()
            let started: @convention(block) () -> Void = { [self] in
                lock.lock(); entered = true; lock.unlock()
                entry.signal()
            }
            let done: @convention(block) () -> Void = { [self] in finish(nil) }
            let failed: @convention(block) (String) -> Void = { [self] message in finish(message) }
            context.setObject(started, forKeyedSubscript: "__lifetimeEntered" as NSString)
            context.setObject(done, forKeyedSubscript: "__lifetimeDone" as NSString)
            context.setObject(failed, forKeyedSubscript: "__lifetimeFailed" as NSString)
            context.setObject("", forKeyedSubscript: "__hanlinAction" as NSString)
            context.setObject(failed, forKeyedSubscript: "$error" as NSString)
            context.exceptionHandler = { _, error in failed(error?.toString() ?? "Original JS exception") }
            context.evaluateScript(program.javaScript)
            context.evaluateScript("$main().then(__lifetimeDone, error => __lifetimeFailed(String(error)));")
        }
        while finished.wait(timeout: .now() + 0.05) != .success {
            try control.checkCancellation()
        }
        try control.checkCancellation()
        lock.lock(); let error = failure; lock.unlock()
        if let error { throw HanlinScriptWidgetError(error) }
    }

    private func finish(_ error: String?) {
        lock.lock()
        guard !settled else { lock.unlock(); return }
        settled = true
        failure = error
        lock.unlock()
        finished.signal()
    }

    func close() {
        native.cancel()
        native.onJavaScriptQueue {
            native.finish()
            context.exceptionHandler = nil
            for key in ["__lifetimeEntered", "__lifetimeDone", "__lifetimeFailed", "__hanlinAction", "$error"] {
                context.setObject(nil, forKeyedSubscript: key as NSString)
            }
        }
    }
}

/// Reuses the selected original transport test's private CONNECT-proxy design.
/// Production URL/domain checks and request/response limits remain enabled.
private final class LifetimeTransportServer: @unchecked Sendable {
    let root: URL
    private let process: Process
    private let port: UInt16

    static func start() async throws -> LifetimeTransportServer {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<LifetimeTransportServer, Error>) in
            DispatchQueue.global().async {
                do { continuation.resume(returning: try LifetimeTransportServer()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    init() throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "Hanlin-Lifetime-Transport-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-u", "-c", #"""
            import faulthandler, sys
            print('Lifetime HTTP python-entered', flush=True)
            faulthandler.dump_traceback_later(4, file=sys.stderr)
            import http.server, pathlib, socket, sys, time, urllib.parse
            print('Lifetime HTTP imports-ready', flush=True)
            root = pathlib.Path(sys.argv[1])
            class Handler(http.server.BaseHTTPRequestHandler):
                protocol_version = 'HTTP/1.1'
                def log_message(self, *args): pass
                def do_CONNECT(self):
                    if self.path != 'transport.hanlin.invalid:80':
                        self.send_error(403); return
                    self.tunnel_authority = self.path
                    self.send_response(200, 'Connection Established')
                    self.end_headers()
                    self.close_connection = False
                def do_GET(self):
                    if getattr(self, 'tunnel_authority', None) != 'transport.hanlin.invalid:80' or urllib.parse.urlsplit(self.path).path != '/hold':
                        self.send_error(403); return
                    (root / 'started').touch()
                    self.connection.settimeout(0.05)
                    end = time.monotonic() + 10
                    while time.monotonic() < end:
                        try:
                            if not self.connection.recv(1, socket.MSG_PEEK):
                                (root / 'cancelled').touch(); return
                        except socket.timeout: pass
                        except (BrokenPipeError, ConnectionResetError):
                            (root / 'cancelled').touch(); return
                    self.send_error(504)
            print('Lifetime HTTP listener-bind-started', flush=True)
            server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
            print('Lifetime HTTP listener-bound', flush=True)
            (root / 'port').write_text(str(server.server_port))
            faulthandler.cancel_dump_traceback_later()
            print('Lifetime HTTP port-published', flush=True)
            server.serve_forever()
            """#, root.path]
        let stdoutFile = root.appending(path: "server.stdout")
        let stderrFile = root.appending(path: "server.stderr")
        try Data().write(to: stdoutFile)
        try Data().write(to: stderrFile)
        let serverOutput = try FileHandle(forWritingTo: stdoutFile)
        let serverError = try FileHandle(forWritingTo: stderrFile)
        defer { try? serverOutput.close(); try? serverError.close() }
        process.standardOutput = serverOutput
        process.standardError = serverError
        let startupStarted = ContinuousClock.now
        var launched = false
        do {
            try process.run()
            launched = true
            print("Lifetime HTTP startup launched pid=\(process.processIdentifier)")
            let portFile = root.appending(path: "port")
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while !FileManager.default.fileExists(atPath: portFile.path),
                  process.isRunning, ContinuousClock.now < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            let text = try String(contentsOf: portFile, encoding: .utf8)
            self.port = try #require(UInt16(text))
            self.root = root
            self.process = process
        } catch {
            let runningBeforeCleanup = process.isRunning
            if launched {
                if runningBeforeCleanup { process.terminate() }
                process.waitUntilExit()
            }
            let terminal = launched
                ? "status=\(process.terminationStatus) reason=\(process.terminationReason.rawValue)"
                : "not launched"
            print("Lifetime HTTP startup failed: \(error); elapsed=\(startupStarted.duration(to: .now)); runningBeforeCleanup=\(runningBeforeCleanup); \(terminal); original files retained at \(root.path)")
            for outputFile in [stdoutFile, stderrFile] {
                if let input = try? FileHandle(forReadingFrom: outputFile) {
                    defer { try? input.close() }
                    let prefix = (try? input.read(upToCount: 8192)) ?? Data()
                    print("Lifetime HTTP \(outputFile.lastPathComponent) (at most 8192 original bytes):\n\(String(decoding: prefix, as: UTF8.self))")
                }
            }
            throw error
        }
    }

    func transport() throws -> HanlinScriptWidgetOriginal.ScriptWidgetFetchManager {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy:
            .hostPort(host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port))))]
        return HanlinScriptWidgetOriginal.ScriptWidgetFetchManager(configuration: configuration)
    }

    func requireEvent(_ name: String) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !FileManager.default.fileExists(atPath: root.appending(path: name).path) {
            guard ContinuousClock.now < deadline else {
                throw HanlinScriptWidgetError("The real transport did not record " + name)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    deinit {
        if process.isRunning { process.terminate(); process.waitUntilExit() }
        try? FileManager.default.removeItem(at: root)
    }
}
#endif
