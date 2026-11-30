#if os(macOS)
import Foundation
import Network
import HanlinScriptContracts
import HanlinWidgetCompiler
@testable import HanlinScriptExtensions
@testable import HanlinScriptWidgetOriginal
import Testing

private typealias CurrentExecutionControl = HanlinScriptWidgetOriginal.HanlinScriptWidgetExecutionControl

/// Original real CONNECT transport. The runtime still validates the public
/// request URL, original timeout/byte/query limits and actual cancellation.
private final class ScriptWidgetTransportTestServer: @unchecked Sendable {
    let root: URL
    private let process: Process
    private let port: UInt16

    static func start() async throws -> ScriptWidgetTransportTestServer {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<ScriptWidgetTransportTestServer, Error>) in
            DispatchQueue.global().async {
                do { continuation.resume(returning: try ScriptWidgetTransportTestServer()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    init() throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "Hanlin-Current-Lifetime-Transport-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-u", "-c", #"""
            import faulthandler, sys
            print('Lifetime HTTP python-entered', flush=True)
            faulthandler.dump_traceback_later(4, file=sys.stderr)
            import http.server, pathlib, socket, socketserver, sys, time, urllib.parse
            print('Lifetime HTTP imports-ready', flush=True)
            root = pathlib.Path(sys.argv[1])
            class LoopbackHTTPServer(http.server.ThreadingHTTPServer):
                def server_bind(self):
                    socketserver.TCPServer.server_bind(self)
                    self.server_name, self.server_port = self.server_address[:2]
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
                    path = urllib.parse.urlsplit(self.path).path
                    allowed = {'/long', '/hold/deadline', '/hold/task', '/signal/queued', '/signal/loop'}
                    if getattr(self, 'tunnel_authority', None) != 'transport.hanlin.invalid:80' or path not in allowed:
                        self.send_error(403); return
                    name = path.rsplit('/', 1)[1]
                    if path == '/hold/task':
                        if self.headers.get('X-Widget-Staged') != 'true':
                            self.send_error(409); return
                        (root / 'staged-task').touch()
                    (root / ('started-' + name)).touch()
                    if path.startswith('/hold/'):
                        self.connection.settimeout(0.05)
                        end = time.monotonic() + 10
                        while time.monotonic() < end:
                            try:
                                if not self.connection.recv(1, socket.MSG_PEEK):
                                    (root / ('cancelled-' + name)).touch(); return
                            except socket.timeout: pass
                            except (BrokenPipeError, ConnectionResetError):
                                (root / ('cancelled-' + name)).touch(); return
                        self.send_error(504); return
                    if path == '/long':
                        started = time.monotonic()
                        time.sleep(5.25)
                        (root / 'elapsed-long').write_text(str(time.monotonic() - started))
                    data = b'{"transport":"verified"}'
                    self.send_response(200)
                    self.send_header('Content-Type', 'application/json')
                    self.send_header('Content-Length', str(len(data)))
                    self.end_headers()
                    try:
                        self.wfile.write(data)
                        self.wfile.flush()
                        (root / ('completed-' + name)).touch()
                    except (BrokenPipeError, ConnectionResetError):
                        (root / ('cancelled-' + name)).touch()
            print('Lifetime HTTP listener-bind-started', flush=True)
            server = LoopbackHTTPServer(('127.0.0.1', 0), Handler)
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

    /// The original prepare call creates its session synchronously on this
    /// thread. Only DEBUG initialization reads this scoped transport override.
    /// No URLSession swizzle, global proxy setting or synthetic response is used.
    func withPreparationTransport<Value>(_ operation: () throws -> Value) throws -> Value {
        let origin = Thread.current
        let dictionary = origin.threadDictionary
        let key = "HanlinScriptWidgetOriginal.fetchManagerForTesting"
        guard dictionary[key] == nil else {
            throw HanlinScriptWidgetError("A transport test binding already exists on this thread")
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy:
            .hostPort(host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port))))]
        dictionary[key] = HanlinScriptWidgetOriginal.ScriptWidgetFetchManager(configuration: configuration)
        defer {
            dictionary.removeObject(forKey: key)
            #expect(Thread.current === origin, "Synchronous preparation changed its transport owner thread")
            #expect(dictionary[key] == nil, "The scoped transport binding leaked past preparation")
        }
        return try operation()
    }

    func hasEvent(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appending(path: name).path)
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

private struct ScriptWidgetCancellationFixture: Sendable {
    let store: HanlinScriptExtensionStore
    let entityID: String

    init(server: ScriptWidgetTransportTestServer, source: String) throws {
        let store = HanlinScriptExtensionStore(root: server.root.appending(path: "store", directoryHint: .isDirectory))
        let identity = HanlinScriptExtensionIdentity(installedPackageID: try .init(validating: "installed.cancellation"),
            packageID: try .init(validating: "package.cancellation"), generation: 1, entrypointID: "widget")
        // Use the genuine compiler-produced entry point and execution guards.
        // The public preparation path supplies the original action/error ABI.
        let program = try HanlinWidgetCompiler.preparePresentation(
            .init(engine: .scriptwidget, sourcePath: "native/lifetime.tsx", sourceFormat: "tsx"),
            files: ["native/lifetime.tsx": Data(source.utf8)])
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program), installedPackageID: identity.installedPackageID, generation: 1)
        let widget = HanlinScriptWidgetSnapshot(identity: identity, displayName: "Cancellation", family: "systemLarge",
            validUntil: .distantFuture, engine: .scriptwidget,
            payload: .scriptwidget(.init(script: "", scriptRef: artifact.ref, scriptSHA256: artifact.sha256)),
            root: .init(kind: .text))
        guard program.families.contains(widget.family) else {
            throw HanlinScriptWidgetError("The lifetime fixture snapshot family does not match its compiled program")
        }
        try store.publishWidgetTemplates([widget], intentEntities: [], translationApps: [], installedPackageIDs: [identity.installedPackageID])
        self.entityID = try #require(try store.load()?.widgetInstances.first?.entityID)
        self.store = store
    }

    func prepare(server: ScriptWidgetTransportTestServer, control: CurrentExecutionControl) throws -> HanlinPreparedWidget {
        try server.withPreparationTransport {
            HanlinWidgetPreparation.prepare(store: store, entityID: entityID,
                family: "systemLarge", executionControl: control)
        }
    }
}

/// Five original lifetime obligations, adapted to the current bounded network
/// contract. Every widget executes through the real preparation/store path.
@Suite("Current ScriptWidget preparation lifetime", .serialized)
struct HanlinScriptWidgetExecutionLifetimeTests {
    @Test func scriptWidgetDefaultLifetimeAllowsHTTPBeyondFiveSeconds() async throws {
        let server = try await ScriptWidgetTransportTestServer.start()
        let fixture = try ScriptWidgetCancellationFixture(server: server, source: """
            export default async function render() {
              if ($runtime.limits.executionMilliseconds !== null) throw Error('Unexpected execution deadline');
              if ($runtime.limits.systemDataQueries !== 8) throw Error('The existing query limit changed');
              await $http.get('http://transport.hanlin.invalid/long', {timeoutInterval: 10});
              $storage.set('completed', true);
              $render(<text>Transport verified</text>);
            }
            """)
        #expect(HanlinScriptWidgetOriginal.ScriptWidgetFetchPolicy.normalizedTimeout(nil) == 5)
        #expect(HanlinScriptWidgetOriginal.ScriptWidgetFetchPolicy.normalizedTimeout(0) == 1)
        #expect(HanlinScriptWidgetOriginal.ScriptWidgetFetchPolicy.normalizedTimeout(20) == 10)
        #expect(HanlinScriptWidgetOriginal.ScriptWidgetFetchPolicy.validationError(
            for: try #require(URL(string: "http://127.0.0.1/long"))) != nil)
        #expect(HanlinScriptWidgetOriginal.ScriptWidgetFetchPolicy.validationError(
            for: try #require(URL(string: "http://transport.hanlin.invalid/long"))) == nil)
        let control = CurrentExecutionControl()
        let cleanup = cleanupTask(control)
        defer { cleanup.cancel(); control.cancel() }
        let started = ContinuousClock.now
        let prepared = try await control.perform { try fixture.prepare(server: server, control: control) }
        #expect(control.deadline == nil)
        #expect(started.duration(to: .now) >= .seconds(5))
        try await server.requireEvent("started-long")
        try await server.requireEvent("completed-long")
        let elapsedText = try String(contentsOf: server.root.appending(path: "elapsed-long"), encoding: .utf8)
        let elapsed = try #require(Double(elapsedText))
        #expect(elapsed >= 5)
        guard case let .scriptwidget(node, _) = prepared else {
            Issue.record("The real request did not produce a prepared native widget: \(prepared)")
            return
        }
        #expect(node.children == [.value(.string("Transport verified"))])
        let snapshot = try #require(try fixture.store.load())
        #expect(snapshot.widgetStates.count == 1)
        #expect(snapshot.widgetStates.first?.values["completed"] == .bool(true))
        #expect(snapshot.widgetLastSuccessfulRenders.count == 1)
    }

    @Test func scriptWidgetCallerDeadlineCancelsRealTransport() async throws {
        let server = try await ScriptWidgetTransportTestServer.start()
        let fixture = try ScriptWidgetCancellationFixture(server: server, source: """
            export default async function render() {
              await $http.get('http://transport.hanlin.invalid/hold/deadline', {timeoutInterval: 10});
              $render(<text>Unexpected completion</text>);
            }
            """)
        let control = CurrentExecutionControl(deadline: .now.advanced(by: .seconds(1)))
        let cleanup = cleanupTask(control)
        defer { cleanup.cancel(); control.cancel() }
        do {
            _ = try await control.perform { try fixture.prepare(server: server, control: control) }
            Issue.record("A caller deadline completed pending HTTP")
        } catch let reason as CurrentExecutionControl.Interruption {
            #expect(reason == .deadlineExceeded)
        }
        try await server.requireEvent("started-deadline")
        try await server.requireEvent("cancelled-deadline")
        #expect(try fixture.store.load()?.widgetStates.isEmpty == true)
    }

    @Test func scriptWidgetTaskCancellationStopsTransportWithoutCommittingStorage() async throws {
        let server = try await ScriptWidgetTransportTestServer.start()
        let fixture = try ScriptWidgetCancellationFixture(server: server, source: """
            export default async function render() {
              $storage.set('staged', true);
              if ($storage.get('staged') !== true) throw Error('Storage was not staged');
              await $http.get('http://transport.hanlin.invalid/hold/task', {
                timeoutInterval: 10, headers: {'X-Widget-Staged': String($storage.get('staged'))}
              });
              $render(<text>Unexpected completion</text>);
            }
            """)
        #expect(try fixture.store.load()?.widgetStates.isEmpty == true)
        let control = CurrentExecutionControl()
        let cleanupSignal = DispatchSemaphore(value: 0)
        let cleanupDidFire: @Sendable () -> Bool = {
            cleanupSignal.wait(timeout: .now()) == .success
        }
        let cleanup = cleanupTask(control, fired: cleanupSignal)
        defer { cleanup.cancel(); control.cancel() }
        let worker = Task {
            try await control.perform { try fixture.prepare(server: server, control: control) }
        }
        do {
            try await server.requireEvent("staged-task")
            try await server.requireEvent("started-task")
        } catch {
            worker.cancel()
            _ = try? await worker.value
            throw error
        }
        let cancelledAt = ContinuousClock.now
        worker.cancel()
        do {
            _ = try await worker.value
            Issue.record("Cancelled owner returned a prepared widget")
        } catch let reason as CurrentExecutionControl.Interruption {
            #expect(reason == .cancelled)
        }
        #expect(!cleanupDidFire(), "Emergency cleanup cannot satisfy caller-task cancellation")
        #expect(cancelledAt.duration(to: .now) < .seconds(3),
            "The request must close on caller cancellation, before its ten-second transport timeout")
        try await server.requireEvent("cancelled-task")
        let snapshot = try #require(try fixture.store.load())
        #expect(snapshot.widgetStates.isEmpty, "Cancelled execution committed staged script storage")
        #expect(snapshot.widgetLastSuccessfulRenders.isEmpty, "Cancelled execution published a prepared render")
    }

    @Test func scriptWidgetCancellationRejectsQueuedPreparationBeforeSideEffects() async throws {
        let server = try await ScriptWidgetTransportTestServer.start()
        let fixture = try ScriptWidgetCancellationFixture(server: server, source: """
            export default async function render() {
              $storage.set('staged', true);
              await $http.get('http://transport.hanlin.invalid/signal/queued', {timeoutInterval: 10});
              $render(<text>Unexpected completion</text>);
            }
            """)
        let control = CurrentExecutionControl()
        defer { control.cancel() }
        let queued = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let worker = Task {
            try await control.perform {
                queued.signal()
                release.wait()
                return try fixture.prepare(server: server, control: control)
            }
        }
        let admitted: Bool = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: queued.wait(timeout: .now() + 3) == .success)
            }
        }
        #expect(admitted, "Preparation worker did not enter the queue")
        worker.cancel()
        release.signal()
        do {
            _ = try await worker.value
            Issue.record("Cancelled queued preparation ran")
        } catch let reason as CurrentExecutionControl.Interruption {
            #expect(reason == .cancelled)
        }
        #expect(try fixture.store.load()?.widgetStates.isEmpty == true)
        #expect(!server.hasEvent("started-queued"))
        #expect(!FileManager.default.fileExists(
            atPath: fixture.store.root.appendingPathComponent("ScriptWidgetOriginal/v1").path))
    }

    @Test func scriptWidgetDeadlineInterruptsCompilerGuardedSynchronousLoop() async throws {
        let server = try await ScriptWidgetTransportTestServer.start()
        let fixture = try ScriptWidgetCancellationFixture(server: server, source: """
            export default function render() {
              $http.get('http://transport.hanlin.invalid/signal/loop', {timeoutInterval: 10})
                .then(function () {}, function () {});
              try { while (true) {} }
              catch (_) { while (true) {} }
            }
            """)
        let control = CurrentExecutionControl(deadline: .now.advanced(by: .milliseconds(500)))
        // Independent cleanup emits cancelled, which cannot pass deadlineExceeded.
        let cleanup = cleanupTask(control, delay: .seconds(3))
        defer { cleanup.cancel(); control.cancel() }
        do {
            _ = try await control.perform { try fixture.prepare(server: server, control: control) }
            Issue.record("An infinite guarded loop completed")
        } catch let reason as CurrentExecutionControl.Interruption {
            #expect(reason == .deadlineExceeded)
        }
        try await server.requireEvent("started-loop")
        #expect(try fixture.store.load()?.widgetStates.isEmpty == true)
    }

    private func cleanupTask(_ control: CurrentExecutionControl,
                             fired: DispatchSemaphore? = nil,
                             delay: Duration = .seconds(15)) -> Task<Void, Never> {
        Task.detached {
            do { try await Task.sleep(for: delay) } catch { return }
            fired?.signal()
            control.cancel()
        }
    }
}
#endif
