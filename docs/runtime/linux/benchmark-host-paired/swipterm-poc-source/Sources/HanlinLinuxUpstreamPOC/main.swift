import Foundation
import CryptoKit
import SwiptermKit
import SwiptermKernel

private enum ProbeError: Error { case failed(String) }

private func emit(_ check: String, _ status: String, _ values: [String: Any] = [:]) {
    var row = values
    row["check"] = check
    row["status"] = status
    row["at"] = ISO8601DateFormatter().string(from: Date())
    let data = try! JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data([10]))
}
private func require(_ yes: Bool, _ message: String) throws {
    if !yes { throw ProbeError.failed(message) }
}
private func seconds(_ start: ContinuousClock.Instant) -> Double {
    let parts = start.duration(to: .now).components
    return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
}
private actor Bytes {
    var data = Data()
    func append(_ part: Data) { data.append(part) }
    func text() -> String { String(decoding: data, as: UTF8.self) }
    func snapshot() -> Data { data }
}
private func command(_ runtime: LinuxRuntime, _ script: String) async throws -> (LinuxProcess.Termination, String, Double) {
    let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
    let output = Bytes()
    let reader = Task {
        for await chunk in terminal.output { await output.append(chunk) }
    }
    let started = ContinuousClock.now
    let process = try await runtime.spawn(.init(
        executablePath: "/bin/sh",
        arguments: ["-c", script],
        environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"],
        standardOutput: .terminal(terminal), standardError: .terminal(terminal)
    ))
    let termination = await process.termination
    try await Task.sleep(for: .milliseconds(100))
    terminal.close()
    await reader.value
    return (termination, await output.text(), seconds(started))
}

@main struct HanlinLinuxUpstreamPOC {
    static func main() async {
        do { try await run() }
        catch {
            emit("poc", "failed", ["error": String(describing: error)])
            exit(1)
        }
    }
    static func run() async throws {
        let args = CommandLine.arguments
        if args.count > 1 && args[1] == "prepare" { try await prepareBenchmark(args); return }
        if args.count > 1 && args[1] == "benchmark" { try await benchmark(args); return }
        guard args.count == 4 || args.count == 5 else { throw ProbeError.failed("expected ROOTFS_ARCHIVE ROOT_DIRECTORY HOST_FIXTURE_DIRECTORY") }
        let phase = args.count == 5 ? args[4] : "all"
        try require(["all", "network_and_lifecycle", "network_only", "concurrency_only"].contains(phase), "unknown probe phase")
        let archive = URL(fileURLWithPath: args[1])
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let fixture = URL(fileURLWithPath: args[3], isDirectory: true)
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "JIT must be unprepared and disabled")
        emit("jitless", "passed", ["prepared": LinuxRuntime.isJITPrepared, "enabled": LinuxRuntime.isJITEnabled])
        let prepareStarted = ContinuousClock.now
        if !LinuxRootImage.isInstalled(at: root) {
            let builder = try LinuxRootImageBuilder(root: root)
            try await builder.add(.archive(at: archive)) { _ in }
            try await builder.finish()
        }
        try require(LinuxRootImage.isInstalled(at: root), "root image not installed")
        emit("rootfs", "passed", ["seconds": seconds(prepareStarted)])
        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .native(.swipterm),
            hostname: "hanlin-linux-poc",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false]
        )) { _ in }
        defer { runtime.shutdown() }
        emit("native_boot", "passed", ["seconds": seconds(bootStarted), "kernel_mode": "native", "device_kind": "macOS_host_not_iOS"])
        if phase == "all" || phase == "concurrency_only" {
            let work = "/tmp/hanlin-concurrency-" + UUID().uuidString
            try await runtime.fileSystem.createDirectory(work, withIntermediateDirectories: true)
            let started = ContinuousClock.now
            let outputs = try await withThrowingTaskGroup(of: String.self) { group -> [String] in
                for index in 0..<8 {
                    group.addTask {
                        let result = try await command(runtime, """
                        set -eu
                        printf 'ready' > \(work)/ready-\(index)
                        count=0
                        while [ ! -f \(work)/release ]; do
                            count=$((count + 1))
                            if [ "$count" -gt 300 ]; then exit 94; fi
                            sleep 0.02
                        done
                        printf 'CONCURRENT_\(index)_OK\\n'
                        """)
                        try require(result.0 == .exited(0) && result.1.contains("CONCURRENT_\(index)_OK"), "concurrent child \(index) failed: \(result.0): \(result.1)")
                        return result.1
                    }
                }
                var ready = 0
                for _ in 0..<150 {
                    ready = 0
                    for index in 0..<8 {
                        if (try? await runtime.fileSystem.contents(of: work + "/ready-\(index)")) == Data("ready".utf8) { ready += 1 }
                    }
                    if ready == 8 { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                try require(ready == 8, "not all 8 child processes reached the readiness barrier")
                try await runtime.fileSystem.writeFile(work + "/release", contents: Data("release".utf8))
                var outputs: [String] = []
                for try await output in group { outputs.append(output) }
                return outputs.sorted()
            }
            emit("concurrent_process_barrier", "passed", ["count": 8, "all_ready_before_release": true, "seconds": seconds(started), "output": outputs, "scope": "one_native_runtime_eight_guest_processes"])
        }
        if phase == "all" {
        let shell = try await command(runtime, "printf 'HANLIN_POC_STDOUT\\n'; printf 'HANLIN_POC_STDERR\\n' >&2; uname -r; exit 7")
        try require(shell.0 == .exited(7), "nonzero exit not preserved")
        try require(shell.1.contains("HANLIN_POC_STDOUT") && shell.1.contains("HANLIN_POC_STDERR"), "PTY output missing")
        emit("process_pty_exit", "passed", ["seconds": shell.2, "output": shell.1, "termination": String(describing: shell.0), "streams": "combined_pty_not_separate"])
        try await runtime.fileSystem.createDirectory("/tmp/hanlin-poc", withIntermediateDirectories: true)
        let payload = Data("hanlin-owned-fixture-שלום".utf8)
        try await runtime.fileSystem.writeFile("/tmp/hanlin-poc/unicode.txt", contents: payload)
        let read = try await runtime.fileSystem.contents(of: "/tmp/hanlin-poc/unicode.txt")
        try require(read == payload, "file roundtrip mismatch")
        emit("file_roundtrip", "passed", ["bytes": payload.count])
        try await runtime.mount(fixture, at: "/mnt/host-fixture", readOnly: true)
        let boundaries = try await command(runtime, """
        set -eu
        cat /mnt/host-fixture/allowed.txt
        if printf denied > /mnt/host-fixture/allowed.txt 2>/dev/null; then exit 21; fi
        if cat /mnt/host-fixture/escape-link 2>/dev/null; then exit 22; fi
        if cat /mnt/host-fixture/../outside-fixture.txt 2>/dev/null; then exit 23; fi
        printf 'BOUNDARIES_OK\\n'
        """)
        try require(boundaries.0 == .exited(0) && boundaries.1.contains("BOUNDARIES_OK"), "read-only mount or escape boundary failed: \(boundaries.0): \(boundaries.1)")
        emit("host_mount_boundary", "passed", ["output": boundaries.1])
        try await runtime.unmount(at: "/mnt/host-fixture")
        }
        var networkPassed = true
        if phase != "concurrency_only" {
        let network = try await command(runtime, """
        set -eu
        printf 'LOOPBACK_OK\\n' | busybox nc -l -p 38465 &
        server=$!
        trap 'kill "$server" 2>/dev/null || true' EXIT
        sleep 1
        busybox nc -w 3 127.0.0.1 38465 < /dev/null
        """)
        networkPassed = network.0 == .exited(0) && network.1.contains("LOOPBACK_OK")
        emit("guest_loopback", networkPassed ? "passed" : "failed", ["output": network.1, "termination": String(describing: network.0), "host_forwarding_enabled": false])
        }
        if phase == "all" || phase == "network_and_lifecycle" {
        let cancelProcess = try await runtime.spawn(.init(executablePath: "/bin/sleep", arguments: ["30"], environment: ["PATH": "/bin"]))
        let cancelled = ContinuousClock.now
        try cancelProcess.send(.kill)
        let cancelledTermination = await cancelProcess.termination
        try require(cancelledTermination == .signaled(.kill), "SIGKILL status not preserved")
        emit("cancel_process", "passed", ["seconds": seconds(cancelled), "termination": String(describing: cancelledTermination), "mechanism": "upstream_process_signal_not_task_cancel"])
        let suspended = ContinuousClock.now
        runtime.suspend()
        runtime.resume()
        let resumed = try await command(runtime, "printf 'RESUMED_OK\\n'")
        try require(resumed.0 == .exited(0) && resumed.1.contains("RESUMED_OK"), "resume command failed")
        emit("suspend_resume", "passed", ["seconds": seconds(suspended)])
        }
        let stopped = ContinuousClock.now
        runtime.shutdown()
        emit("shutdown", "passed", ["seconds": seconds(stopped)])
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "JIT state changed")
        try require(networkPassed, "guest loopback failed; independent lifecycle checks executed")
        emit("poc", "passed", ["g0": "blocked_external_license_model", "g1": "incomplete_physical_device_and_rebuild", "not_claimed": ["Hanlin integration","iOS device acceptance","source rebuild reproducibility","performance comparison","separate stdout stderr","outbound network policy"]])
    }
    static func prepareBenchmark(_ args: [String]) async throws {
        try require(args.count == 4, "prepare requires ROOTFS_ARCHIVE NEW_ROOT_DIRECTORY")
        let archive = URL(fileURLWithPath: args[2])
        let root = URL(fileURLWithPath: args[3], isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "prepare root must be a new directory")
        let archiveBytes = try Data(contentsOf: archive)
        let archiveDigest = SHA256.hash(data: archiveBytes).map { String(format: "%02x", $0) }.joined()
        try require(archiveDigest == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "benchmark rootfs hash differs from audited Alpine archive")
        let started = ContinuousClock.now
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        try await builder.finish()
        let origin: [String: String] = [
            "rootfs_sha256": archiveDigest,
            "upstream_revision": "3ddefa0506f162e45c7191497f959726c9530334",
            "purpose": "prepared template; clone into a unique writable root before each invocation"
        ]
        try JSONSerialization.data(withJSONObject: origin, options: [.sortedKeys]).write(
            to: root.appendingPathComponent(".hanlin-benchmark-origin.json"), options: .atomic
        )
        emit("benchmark_prepare", "passed", ["rootfs_sha256": archiveDigest, "seconds": seconds(started), "runtime_started": false])
    }

    static func benchmark(_ args: [String]) async throws {
        try require(args.count == 5, "benchmark requires PREPARED_UNIQUE_ROOT_DIRECTORY SCRIPT_FILE EXPECTED_OUTPUT_FILE")
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let scriptBytes = try Data(contentsOf: URL(fileURLWithPath: args[3]))
        let expectedBytes = try Data(contentsOf: URL(fileURLWithPath: args[4]))
        guard let script = String(data: scriptBytes, encoding: .utf8),
              let expected = String(data: expectedBytes, encoding: .utf8) else {
            throw ProbeError.failed("benchmark fixture must be UTF-8")
        }
        try require(LinuxRootImage.isInstalled(at: root), "benchmark root must already be prepared")
        let originBytes = try Data(contentsOf: root.appendingPathComponent(".hanlin-benchmark-origin.json"))
        let origin = try JSONSerialization.jsonObject(with: originBytes) as? [String: String]
        try require(origin?["rootfs_sha256"] == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "benchmark root origin mismatch")
        // Atomic creation rejects accidental reuse of a previous invocation's writable root.
        try Data(UUID().uuidString.utf8).write(to: root.appendingPathComponent(".hanlin-benchmark-used"), options: .withoutOverwriting)
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "benchmark JIT must remain unprepared and disabled")
        let totalStarted = ContinuousClock.now
        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .native(.swipterm),
            hostname: "hanlin-linux-benchmark",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false]
        )) { _ in }
        let bootSeconds = seconds(bootStarted)
        var shutDown = false
        defer { if !shutDown { runtime.shutdown() } }
        let setupStarted = ContinuousClock.now
        let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
        defer { terminal.close() }
        let output = Bytes()
        let reader = Task {
            for await chunk in terminal.output { await output.append(chunk) }
        }
        let setupSeconds = seconds(setupStarted)
        let processStarted = ContinuousClock.now
        let process = try await runtime.spawn(.init(
            executablePath: "/bin/sh", arguments: ["-c", script],
            environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"],
            workingDirectory: "/",
            standardOutput: .terminal(terminal), standardError: .terminal(terminal)
        ))
        let termination = await process.termination
        // Capture the command interval immediately; output collection is a separate measurement.
        let processSeconds = seconds(processStarted)
        let drainStarted = ContinuousClock.now
        while (await output.text()).replacingOccurrences(of: "\r\n", with: "\n") != expected && seconds(drainStarted) < 2 {
            try await Task.sleep(for: .milliseconds(1))
        }
        terminal.close()
        await reader.value
        let raw = await output.snapshot()
        let normalized = String(decoding: raw, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        let drainSeconds = seconds(drainStarted)
        let shutdownStarted = ContinuousClock.now
        runtime.shutdown()
        shutDown = true
        let shutdownSeconds = seconds(shutdownStarted)
        let totalSeconds = seconds(totalStarted)
        let passed = termination == .exited(0) && normalized == expected && !LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled
        let hash: (Data) -> String = { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
        var values: [String: Any] = [
            "device_kind": "macOS_host_not_iOS", "kernel_mode": "native",
            "upstream_revision": "3ddefa0506f162e45c7191497f959726c9530334",
            "rootfs_sha256": origin?["rootfs_sha256"] ?? "",
            "script_sha256": hash(scriptBytes), "expected_output_sha256": hash(expectedBytes),
            "output_raw_base64": raw.base64EncodedString(), "output_raw_sha256": hash(raw),
            "output_normalized_lf": normalized, "output_normalized_sha256": hash(Data(normalized.utf8)),
            "streams": "combined_pty", "output_normalization": "CRLF to LF only",
            "termination": String(describing: termination),
            "jit_enabled": LinuxRuntime.isJITEnabled, "jit_prepared": LinuxRuntime.isJITPrepared,
            "boot_seconds": bootSeconds, "terminal_setup_seconds": setupSeconds,
            "process_seconds": processSeconds, "output_drain_seconds": drainSeconds,
            "shutdown_seconds": shutdownSeconds, "total_runtime_seconds": totalSeconds,
            "total_scope": "boot through shutdown; excludes image preparation, clone, process launch and JSON serialization",
            "fixed_drain_delay_seconds": 0, "drain_poll_interval_seconds": 0.001,
            "drain_limit_seconds": 2, "unique_writable_root_claimed": true
        ]
        switch termination {
        case .exited(let code): values["guest_exit_status"] = Int(code)
        case .signaled(let signal): values["guest_signal"] = Int(signal.rawValue)
        }
        emit("benchmark", passed ? "passed" : "failed", values)
        try require(passed, "benchmark command status, complete expected output, or JIT invariant failed")
    }

}
