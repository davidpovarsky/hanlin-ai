import Foundation
import Darwin
import CryptoKit
import Security
import XCTest
import HanlinNodeBridge
import SwiptermKit
import SwiptermKernel

private enum ProbeError: Error { case failed(String) }
private func checked(_ condition: Bool, _ message: String) throws {
    if !condition { throw ProbeError.failed(message) }
}

private actor GuestOutput {
    private var bytes = Data()
    private var overflow = false
    func append(_ value: Data) {
        if bytes.count + value.count > 65_536 { overflow = true; return }
        bytes.append(value)
    }
    func result() throws -> String {
        try checked(!overflow, "Guest output exceeded the owned 64 KiB capture")
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Only descriptors opened by this test are touched. Global FD counts need not
/// return to baseline because the original Node engine is process-lifetime.
private final class OwnedDescriptors {
    private var fds: [Int32] = []
    private var identities: [String] = []
    private let marker = Data("HANLIN_HOST_FD_SENTINEL".utf8)
    init(at file: URL) throws {
        try marker.write(to: file)
        let fd = file.path.withCString { Darwin.open($0, O_RDONLY) }
        try checked(fd >= 0, "Opening owned file failed: \(errno)")
        fds.append(fd)
        var pipeFD = [Int32](repeating: -1, count: 2)
        guard Darwin.pipe(&pipeFD) == 0 else { close(); throw ProbeError.failed("Creating owned pipe failed") }
        fds.append(contentsOf: pipeFD)
        var socketFD = [Int32](repeating: -1, count: 2)
        guard Darwin.socketpair(AF_UNIX, SOCK_STREAM, 0, &socketFD) == 0 else {
            close(); throw ProbeError.failed("Creating owned socketpair failed")
        }
        fds.append(contentsOf: socketFD)
        for fd in fds.dropFirst() {
            let flags = fcntl(fd, F_GETFL)
            guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
                close(); throw ProbeError.failed("Nonblocking owned descriptor setup failed")
            }
        }
        identities = try fds.map(identity)
    }
    deinit { close() }
    private func identity(_ fd: Int32) throws -> String {
        var value = stat()
        try checked(fstat(fd, &value) == 0, "Owned descriptor closed or invalid: \(fd)")
        return "\(value.st_dev):\(value.st_ino):\(value.st_mode)"
    }
    private func exchange(writeFD: Int32, readFD: Int32, value: Data) throws {
        let sent = value.withUnsafeBytes { Darwin.write(writeFD, $0.baseAddress, $0.count) }
        try checked(sent == value.count, "Owned IPC write failed: \(errno)")
        var received = Data(count: value.count)
        let count = received.withUnsafeMutableBytes { Darwin.read(readFD, $0.baseAddress, $0.count) }
        try checked(count == value.count && received == value, "Owned IPC read/content mismatch")
    }
    func verify(stage: String) throws -> [String: Any] {
        try checked(try fds.map(identity) == identities, "Owned FD identity changed")
        try checked(lseek(fds[0], 0, SEEK_SET) == 0, "Owned file seek failed")
        var bytes = Data(count: marker.count)
        let count = bytes.withUnsafeMutableBytes { Darwin.read(fds[0], $0.baseAddress, $0.count) }
        try checked(count == marker.count && bytes == marker, "Owned file contents changed")
        let payload = Data(("HANLIN_IPC_" + stage).utf8)
        try exchange(writeFD: fds[2], readFD: fds[1], value: payload)
        try exchange(writeFD: fds[3], readFD: fds[4], value: payload)
        return ["stage": stage, "descriptors": fds, "identities": identities,
                "file": true, "pipe": true, "unix_socketpair": true]
    }
    func close() {
        for fd in fds { _ = Darwin.close(fd) }
        fds.removeAll()
    }
}

@MainActor
final class OriginalEngineCoexistenceTests: XCTestCase {
    private var rows: [[String: Any]] = []
    private var hostURL: URL?
    private var token = ""
    private let session = URLSession(configuration: .ephemeral)

    private func record(_ check: String, _ status: String, _ details: [String: Any] = [:]) {
        var row = details
        row["check"] = check; row["status"] = status
        row["host_pid"] = getpid()
        row["at"] = ISO8601DateFormatter().string(from: Date())
        row["scope"] = "original_NodeMobile_and_Swipterm_same_process_iOS_Simulator_only"
        rows.append(row)
        if let data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) { print("HANLIN_COEXISTENCE " + text) }
    }

    private func signals(_ stage: String) throws {
        let names: [(String, Int32)] = [("SIGINT", SIGINT), ("SIGTERM", SIGTERM), ("SIGPIPE", SIGPIPE),
            ("SIGSEGV", SIGSEGV), ("SIGBUS", SIGBUS), ("SIGILL", SIGILL), ("SIGFPE", SIGFPE),
            ("SIGUSR1", SIGUSR1), ("SIGUSR2", SIGUSR2), ("SIGALRM", SIGALRM),
            ("SIGCHLD", SIGCHLD), ("SIGPROF", SIGPROF), ("SIGURG", SIGURG)]
        var values: [[String: Any]] = []
        for (name, number) in names {
            var action = sigaction()
            try checked(sigaction(number, nil, &action) == 0, "sigaction read failed")
            let pointer = withUnsafeBytes(of: action.__sigaction_u) { $0.load(as: UInt.self) }
            values.append(["name": name, "number": number, "handler_address": String(pointer, radix: 16),
                           "flags": action.sa_flags, "mask": action.sa_mask])
        }
        record("signal_observation", "observed", ["stage": stage, "signals": values,
            "limitation": "Frameworks are already loaded; this is not a pre-Go-loader baseline. No host signal is delivered or handler replaced."])
    }

    private func request(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> [String: Any] {
        guard let hostURL else { throw ProbeError.failed("Original Node host has no ready endpoint") }
        var request = URLRequest(url: hostURL.appendingPathComponent(path))
        request.httpMethod = method; request.timeoutInterval = 3
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        // A failed POST is never resubmitted. GETs below only observe the same ID.
        let (data, response) = try await session.data(for: request)
        try checked((response as? HTTPURLResponse)?.statusCode == 200 && data.count <= 1_048_576,
                    "Original Node host request failed or exceeded capture bound: \(method) \(path)")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProbeError.failed("Original Node host returned a non-object response")
        }
        return json
    }

    private func submit(_ source: String, workspace: URL, timeout: Int = 30_000) async throws -> String {
        let id = UUID().uuidString.lowercased()
        _ = try await request("POST", "v1/executions", ["executionID": id, "source": source,
            "arguments": [], "workspace": workspace.path, "environment": [:], "moduleKind": "esm",
            "detached": true, "timeoutMilliseconds": timeout, "maximumOutputBytes": 65_536])
        return id
    }

    private func completion(_ id: String, timeout: Double = 15) async throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let snapshot = try await request("GET", "v1/executions/" + id)
            if let result = snapshot["result"] as? [String: Any] { return result }
            if let state = snapshot["state"] as? String, ["failed", "interrupted"].contains(state) {
                throw ProbeError.failed("Original Node job terminated without result: \(state)")
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw ProbeError.failed("Original Node job observation timed out: " + id)
    }

    private func guest(_ runtime: LinuxRuntime, _ source: String) async throws -> (LinuxProcess.Termination, String) {
        let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
        let output = GuestOutput()
        let reader = Task { for await bytes in terminal.output { await output.append(bytes) } }
        let process = try await runtime.spawn(.init(executablePath: "/bin/sh", arguments: ["-c", source],
            environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root"],
            standardOutput: .terminal(terminal), standardError: .terminal(terminal)))
        let result = await process.termination
        try await Task.sleep(for: .milliseconds(100)) // Functional drain; no timing comparison.
        terminal.close(); await reader.value
        return (result, try await output.result())
    }

    func testOriginalNodeAndSwiptermSameProcess() async throws {
        executionTimeAllowance = 120
        defer {
            session.invalidateAndCancel()
            if let data = try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .prettyPrinted]) {
                let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                attachment.name = "original-node-swipterm-coexistence"; attachment.lifetime = .keepAlways; add(attachment)
            }
        }
        do { try await scenario() }
        catch { record("coexistence", "failed", ["error": String(describing: error)]); throw error }
    }

    private func scenario() async throws {
        #if !targetEnvironment(simulator)
        throw ProbeError.failed("Owned iOS Simulator required")
        #endif
        guard let archive = Bundle.module.url(forResource: "alpine-minirootfs-3.25.0-aarch64.tar.gz", withExtension: nil),
              let host = Bundle.module.url(forResource: "host", withExtension: nil),
              let provenance = Bundle.module.url(forResource: "input-provenance.json", withExtension: nil) else {
            throw ProbeError.failed("Qualified original inputs are missing")
        }
        let hash = SHA256.hash(data: try Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
        try checked(hash == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "Rootfs hash mismatch")
        record("input_identity", "verified", ["rootfs_sha256": hash,
            "provenance": try JSONSerialization.jsonObject(with: Data(contentsOf: provenance)),
            "upstream_revision": "9b6bfa2dd81067757c0c2b771ced948a5cda1ec6"])
        LinuxRuntime.isJITEnabled = false
        try checked(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "Swipterm JIT must remain off")
        let owned = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-coexistence-" + UUID().uuidString, isDirectory: true)
        let root = owned.appendingPathComponent("node", isDirectory: true)
        let workspace = root.appendingPathComponent("clients/executions/coexistence", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("logs"), withIntermediateDirectories: true)
        let descriptors = try OwnedDescriptors(at: owned.appendingPathComponent("host-held.bin"))
        defer { descriptors.close() }
        record("host_descriptors", "passed", try descriptors.verify(stage: "before_node"))
        try signals("before_node_after_framework_load")

        var secret = [UInt8](repeating: 0, count: 32)
        try checked(SecRandomCopyBytes(kSecRandomDefault, secret.count, &secret) == errSecSuccess, "Token generation failed")
        token = Data(secret).base64EncodedString()
        let ready = root.appendingPathComponent("ready.json")
        let arguments = ["node", "--jitless", "--wasm-jitless", host.appendingPathComponent("host.mjs").path,
                         root.path, ready.path, token, root.appendingPathComponent("logs/node-runtime.log").path, "0"]
        let argumentJSON = String(decoding: try JSONEncoder().encode(arguments), as: UTF8.self)
        try checked(argumentJSON.withCString(HanlinNodeStart) == 0, "Original NodeRunner rejected its first launch")
        let readyDeadline = Date().addingTimeInterval(20)
        while !FileManager.default.fileExists(atPath: ready.path) {
            try checked(HanlinNodeDidExit() == 0 && Date() < readyDeadline, "Original Node host exited or did not become ready")
            try await Task.sleep(for: .milliseconds(50))
        }
        let readyBytes = try Data(contentsOf: ready)
        try checked(readyBytes.count <= 4096, "Node ready metadata too large")
        guard let readyJSON = try JSONSerialization.jsonObject(with: readyBytes) as? [String: Any],
              let port = readyJSON["port"] as? Int, port > 0, port < 65536,
              readyJSON["nodeVersion"] as? String == "24.5.0",
              readyJSON["protocolVersion"] as? Int == 2,
              readyJSON["modulePolicyHooksAvailable"] as? Bool == true else {
            throw ProbeError.failed("Original Node version/protocol identity mismatch")
        }
        hostURL = URL(string: "http://127.0.0.1:\(port)")
        record("original_node_host", "passed", ["ready": readyJSON, "health": try await request("GET", "health")])
        try signals("after_node_ready")
        record("host_descriptors", "passed", try descriptors.verify(stage: "after_node"))

        let peerSource = #"""
        import fs from 'node:fs';
        import http from 'node:http';
        const count = fs.existsSync('submission-count') ? Number(fs.readFileSync('submission-count', 'utf8')) : 0;
        fs.writeFileSync('submission-count', String(count + 1));
        fs.writeFileSync('node-held.bin', 'ORIGINAL_NODE_FD');
        const fd = fs.openSync('node-held.bin', 'r');
        const server = http.createServer((_request, response) => {
          response.end(JSON.stringify({marker: 'ORIGINAL_NODE_TCP', pid: process.pid}));
        });
        await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
        fs.writeFileSync('peer-ready.json', JSON.stringify({port: server.address().port, pid: process.pid}));
        console.log('ORIGINAL_NODE_PEER_READY');
        const deadline = Date.now() + 45000;
        while (!fs.existsSync('release-peer')) {
          if (Date.now() >= deadline) throw new Error('Owned peer deadline exceeded');
          await new Promise(resolve => setTimeout(resolve, 20));
        }
        const bytes = Buffer.alloc(16);
        const read = fs.readSync(fd, bytes, 0, bytes.length, 0);
        if (bytes.subarray(0, read).toString() !== 'ORIGINAL_NODE_FD') throw new Error('Node FD content changed');
        fs.closeSync(fd);
        await new Promise(resolve => server.close(resolve));
        console.log('ORIGINAL_NODE_PEER_COMPLETE');
        export default {pid: process.pid, fdPreserved: true, submissions: count + 1};
        """#
        let peerID = try await submit(peerSource, workspace: workspace, timeout: 50_000)
        let peerReady = workspace.appendingPathComponent("peer-ready.json")
        let peerDeadline = Date().addingTimeInterval(10)
        while !FileManager.default.fileExists(atPath: peerReady.path) {
            try checked(Date() < peerDeadline, "Node peer did not reach readiness")
            try await Task.sleep(for: .milliseconds(50))
        }
        guard let peer = try JSONSerialization.jsonObject(with: Data(contentsOf: peerReady)) as? [String: Any],
              let peerPort = peer["port"] as? Int, peer["pid"] as? Int == Int(getpid()) else {
            throw ProbeError.failed("Node did not report the same host PID")
        }
        record("same_process_node", "passed", ["node_pid": peer["pid"]!, "execution_id": peerID])

        let guestRoot = owned.appendingPathComponent("guest", isDirectory: true)
        let builder = try LinuxRootImageBuilder(root: guestRoot)
        try await builder.add(.archive(at: archive)) { _ in }; try await builder.finish()
        let runtime = try await LinuxRuntime.boot(.init(root: guestRoot, initMode: .managed,
            kernel: .native(.swipterm), hostname: "hanlin-coexistence-poc",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false])) { _ in }
        var shutdown = false
        defer { if !shutdown { runtime.shutdown() } }
        try signals("after_guest_boot_while_node_peer_active")
        record("host_descriptors", "passed", try descriptors.verify(stage: "guest_booted"))
        let actualGuest = try await guest(runtime, "printf 'ORIGINAL_GUEST_ACTIVE\\n'; uname -r; printf 'GUEST_PID=%s\\n' $$; exit 7")
        try checked(actualGuest.0 == .exited(7) && actualGuest.1.contains("6.12.120-swipterm")
                    && actualGuest.1.contains("ORIGINAL_GUEST_ACTIVE"), "Guest execution/exit identity failed")
        record("guest_during_node", "passed", ["output": actualGuest.1, "termination": String(describing: actualGuest.0),
            "guest_pid_is_guest_namespace": true])
        let guestTCP = try await guest(runtime, """
        set -eu
        printf 'GUEST_LOOPBACK_OK\\n' | busybox nc -l -p 38465 &
        server=$!
        trap 'kill "$server" 2>/dev/null || true' EXIT
        sleep 1
        busybox nc -w 3 127.0.0.1 38465 < /dev/null
        """)
        try checked(guestTCP.0 == .exited(0) && guestTCP.1.contains("GUEST_LOOPBACK_OK"), "Guest TCP failed while Node active")
        record("guest_tcp_during_node", "passed", ["output": guestTCP.1, "host_forwarding_enabled": false])
        var tcpRequest = URLRequest(url: URL(string: "http://127.0.0.1:\(peerPort)/coexistence")!)
        tcpRequest.timeoutInterval = 3
        let (tcpData, tcpResponse) = try await session.data(for: tcpRequest)
        guard let tcp = try JSONSerialization.jsonObject(with: tcpData) as? [String: Any] else {
            throw ProbeError.failed("Node TCP response missing")
        }
        try checked((tcpResponse as? HTTPURLResponse)?.statusCode == 200 && tcp["marker"] as? String == "ORIGINAL_NODE_TCP"
                    && tcp["pid"] as? Int == Int(getpid()), "Node loopback socket failed while guest active")
        record("node_tcp_during_guest", "passed", tcp)

        let sleeper = try await runtime.spawn(.init(executablePath: "/bin/sleep", arguments: ["30"], environment: ["PATH": "/bin"]))
        try sleeper.send(.kill)
        let killed = await sleeper.termination
        try checked(killed == .signaled(.kill), "Guest cancellation did not remain scoped")
        record("guest_cancellation", "passed", ["termination": String(describing: killed), "node_health": try await request("GET", "health")])
        let cancelID = try await submit("console.log('NODE_CANCEL_READY'); await new Promise(() => setInterval(() => {}, 1000));",
                                        workspace: workspace)
        let cancelDeadline = Date().addingTimeInterval(8)
        while true {
            let state = try await request("GET", "v1/executions/" + cancelID)
            if (state["stdoutBytes"] as? Int ?? 0) > 0 { break }
            try checked(Date() < cancelDeadline, "Node cancellation job did not produce real output")
            try await Task.sleep(for: .milliseconds(50))
        }
        _ = try await request("POST", "v1/executions/\(cancelID)/cancel", [:])
        let cancelled = try await completion(cancelID)
        try checked(cancelled["wasCancelled"] as? Bool == true, "Original Node job did not report cancellation")
        let afterCancel = try await guest(runtime, "printf 'GUEST_AFTER_NODE_CANCEL\\n'")
        try checked(afterCancel.0 == .exited(0) && afterCancel.1.contains("GUEST_AFTER_NODE_CANCEL"), "Node cancellation affected guest")
        record("node_cancellation", "passed", ["result": cancelled, "guest_output": afterCancel.1])
        try Data("release".utf8).write(to: workspace.appendingPathComponent("release-peer"))
        let peerResult = try await completion(peerID)
        guard let peerValue = peerResult["value"] as? [String: Any] else { throw ProbeError.failed("Node peer value absent") }
        try checked(peerResult["exitCode"] as? Int == 0 && peerValue["pid"] as? Int == Int(getpid())
                    && peerValue["fdPreserved"] as? Bool == true && peerValue["submissions"] as? Int == 1,
                    "Node peer FD/lifetime/once-only execution failed")
        record("node_peer_completion", "passed", peerResult)
        runtime.shutdown(); shutdown = true
        try signals("after_guest_shutdown")
        record("host_descriptors", "passed", try descriptors.verify(stage: "after_shutdown"))
        let finalID = try await submit("console.log('NODE_AFTER_GUEST_SHUTDOWN'); export default {pid: process.pid};", workspace: workspace)
        let finalResult = try await completion(finalID)
        try checked(finalResult["exitCode"] as? Int == 0 && HanlinNodeDidExit() == 0, "Original Node host failed after guest shutdown")
        record("node_after_guest_shutdown", "passed", finalResult)
        record("coexistence", "passed", ["cpython_executed": false, "runtime_core_acceptance": false,
            "broker_acceptance": false, "product_acceptance": false, "physical_device_acceptance": false,
            "distribution_allowed": false, "node_engine_cleanup": "Original process-lifetime engine remains live until the owned XCTest runner exits.",
            "owned_fixture_retention": "Owned temporary fixtures were created; post-exit retention is verified separately because the Simulator may remove temporary data."])
    }
}
