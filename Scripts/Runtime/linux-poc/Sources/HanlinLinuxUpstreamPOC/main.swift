import Foundation
import Darwin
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
    do {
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
    } catch {
        // A failed spawn or cancelled drain still owns the terminal and reader.
        terminal.close()
        reader.cancel()
        await reader.value
        throw error
    }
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
        if args.count > 1 && args[1] == "compatibility" { try await compatibility(args); return }
        if args.count > 1 && args[1] == "pairing-network" { try await pairingNetwork(args); return }
        if args.count > 1 && args[1] == "rehearsal" { try await rehearsal(args); return }
        if args.count > 1 && args[1] == "prepare" { try await prepareBenchmark(args); return }
        if args.count > 1 && args[1] == "benchmark" { try await benchmark(args); return }
        if args.count > 1 && args[1] == "soak" { try await soak(args); return }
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


    private struct SoakResources {
        let rssBytes: UInt64
        let userSeconds: Double
        let systemSeconds: Double
        var cpuSeconds: Double { userSeconds + systemSeconds }
        var values: [String: Any] {
            ["process_rss_bytes": rssBytes, "process_user_seconds": userSeconds,
             "process_system_seconds": systemSeconds, "process_cpu_seconds": cpuSeconds]
        }
    }

    private struct SoakWorker: Sendable {
        let id: String
        let index: Int
        let expectedExit: Int32
        let scriptHash: String
        let expected: String
        let termination: LinuxProcess.Termination
        let text: String
        let elapsed: Double
        var normalized: String { text.replacingOccurrences(of: "\r\n", with: "\n") }
        var passed: Bool { termination == .exited(expectedExit) && normalized == expected }
    }

    private static func soakHash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func soakResources() throws -> SoakResources {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        var usage = rusage()
        try require(status == KERN_SUCCESS && getrusage(RUSAGE_SELF, &usage) == 0, "soak process resource sampling failed")
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
        return SoakResources(rssBytes: UInt64(info.resident_size), userSeconds: user, systemSeconds: system)
    }

    static func soak(_ args: [String]) async throws {
        try require(args.count == 5, "soak requires ROOTFS_ARCHIVE NEW_ROOT_DIRECTORY SECONDS")
        guard let requested = Int(args[4]), (1800...3600).contains(requested) else {
            throw ProbeError.failed("acceptance soak duration must be 1800 through 3600 seconds")
        }
        let archive = URL(fileURLWithPath: args[2])
        let root = URL(fileURLWithPath: args[3], isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "soak root must be a fresh directory")
        let rootfsHash = soakHash(try Data(contentsOf: archive))
        try require(rootfsHash == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "soak rootfs hash mismatch")
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "soak JIT must be disabled and unprepared")
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        try await builder.finish()
        try require(LinuxRootImage.isInstalled(at: root), "soak root installation failed")
        emit("soak_rootfs", "passed", ["rootfs_sha256": rootfsHash, "fresh_root": true])

        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .native(.swipterm),
            hostname: "hanlin-linux-soak",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false]
        )) { _ in }
        let bootSeconds = seconds(bootStarted)
        var shutDown = false
        defer { if !shutDown { runtime.shutdown() } }
        let started = ContinuousClock.now
        let runID = UUID().uuidString
        let maxRSS: UInt64 = 768 * 1024 * 1024
        let initial = try soakResources()
        try require(initial.rssBytes <= maxRSS, "soak initial RSS exceeds fixture safety threshold")
        emit("soak_start", "passed", [
            "run_id": runID, "host_pid": ProcessInfo.processInfo.processIdentifier,
            "requested_runtime_seconds": requested, "boot_seconds": bootSeconds,
            "device_kind": "macOS_host_not_iOS", "kernel_mode": "native",
            "upstream_revision": "3ddefa0506f162e45c7191497f959726c9530334",
            "rootfs_sha256": rootfsHash, "concurrency_sequence": [1, 2, 4],
            "sampled_process_rss_limit_bytes": maxRSS, "cycle_wall_limit_seconds": 30,
            "cycle_cpu_limit_seconds": 20, "cooldown_seconds": 2,
            "functional_command_drain_delay_seconds": 0.1,
            "single_long_lived_runtime": true, "guest_pid": "not_exposed_by_upstream_API",
            "jit_enabled": false, "jit_prepared": false, "resources": initial.values
        ])

        var cycle = 0
        var workersCompleted = 0
        var cancellationsCompleted = 0
        var levels = Set<Int>()
        while seconds(started) < Double(requested) {
            try require(cycle < 2000, "soak cycle bound exceeded")
            let concurrency = [1, 2, 4][cycle % 3]
            levels.insert(concurrency)
            let cycleID = "\(runID)-C\(cycle)"
            let guestDirectory = "/tmp/hanlin-soak-\(cycleID)"
            try await runtime.fileSystem.createDirectory(guestDirectory, withIntermediateDirectories: true)
            let cycleStarted = ContinuousClock.now
            let before = try soakResources()
            emit("soak_cycle_start", "passed", [
                "run_id": runID, "cycle_id": cycleID, "cycle": cycle, "concurrency": concurrency,
                "runtime_live_seconds": seconds(started), "resources": before.values
            ])
            let groupResult = try await withThrowingTaskGroup(of: SoakWorker.self) { group -> ([SoakWorker], Bool) in
                for index in 0..<concurrency {
                    let workerID = "\(cycleID)-W\(index)"
                    let expectedExit: Int32 = index % 2 == 0 ? 7 : 0
                    let expected = "\(workerID)_SUM=50005000_KERNEL=6.12.120-swipterm\n"
                    let script = """
                    set -eu
                    printf 'ready' > \(guestDirectory)/ready-\(index)
                    attempts=0
                    while [ ! -f \(guestDirectory)/release ]; do
                        attempts=$((attempts + 1))
                        if [ "$attempts" -gt 500 ]; then exit 94; fi
                        sleep 0.01
                    done
                    i=1
                    total=0
                    while [ "$i" -le 10000 ]; do
                        total=$((total + i))
                        i=$((i + 1))
                    done
                    kernel=$(uname -r)
                    printf '\(workerID)_SUM=%s_KERNEL=%s\\n' "$total" "$kernel"
                    exit \(expectedExit)
                    """
                    group.addTask {
                        let result = try await command(runtime, script)
                        return SoakWorker(id: workerID, index: index, expectedExit: expectedExit,
                                          scriptHash: soakHash(Data(script.utf8)), expected: expected,
                                          termination: result.0, text: result.1, elapsed: result.2)
                    }
                }
                var ready = 0
                let barrierStarted = ContinuousClock.now
                while seconds(barrierStarted) < 5 {
                    ready = 0
                    for index in 0..<concurrency {
                        if (try? await runtime.fileSystem.contents(of: guestDirectory + "/ready-\(index)")) == Data("ready".utf8) { ready += 1 }
                    }
                    if ready == concurrency { break }
                    try await Task.sleep(for: .milliseconds(10))
                }
                // Release all started workers even if the readiness gate failed, then retain their results.
                try await runtime.fileSystem.writeFile(guestDirectory + "/release", contents: Data("release".utf8))
                var results: [SoakWorker] = []
                for try await result in group { results.append(result) }
                return (results.sorted { $0.index < $1.index }, ready == concurrency)
            }
            for worker in groupResult.0 {
                emit("soak_worker", worker.passed ? "passed" : "failed", [
                    "run_id": runID, "cycle_id": cycleID, "cycle": cycle, "worker_id": worker.id,
                    "worker_index": worker.index, "concurrency": concurrency,
                    "expected_exit_status": Int(worker.expectedExit),
                    "termination": String(describing: worker.termination), "script_sha256": worker.scriptHash,
                    "expected_output_sha256": soakHash(Data(worker.expected.utf8)),
                    "output_text": worker.text, "output_normalized_lf": worker.normalized,
                    "output_text_utf8_sha256": soakHash(Data(worker.text.utf8)),
                    "output_normalized_sha256": soakHash(Data(worker.normalized.utf8)),
                    "output_conversion": "original helper UTF-8 decoding; CRLF to LF only for comparison",
                    "command_and_drain_seconds": worker.elapsed, "fixed_output_drain_seconds": 0.1
                ])
            }
            try require(groupResult.1 && groupResult.0.count == concurrency && groupResult.0.allSatisfy(\.passed),
                        "soak readiness, full output, kernel identity, or expected exit check failed in \(cycleID)")
            workersCompleted += groupResult.0.count

            let cancelID = "\(cycleID)-CANCEL"
            let cancelReady = guestDirectory + "/cancel-ready"
            let sleeper = try await runtime.spawn(.init(
                executablePath: "/bin/sh",
                arguments: ["-c", "printf 'ready' > \(cancelReady); exec /bin/sleep 30"],
                environment: ["PATH": "/bin"]
            ))
            let readyStarted = ContinuousClock.now
            var readyToCancel = false
            while seconds(readyStarted) < 2 {
                if (try? await runtime.fileSystem.contents(of: cancelReady)) == Data("ready".utf8) {
                    readyToCancel = true; break
                }
                try await Task.sleep(for: .milliseconds(10))
            }
            let cancelStarted = ContinuousClock.now
            try sleeper.send(.kill)
            let cancellation = await sleeper.termination
            let cancelPassed = readyToCancel && cancellation == .signaled(.kill)
            emit("soak_cancellation", cancelPassed ? "passed" : "failed", [
                "run_id": runID, "cycle_id": cycleID, "cycle": cycle, "operation_id": cancelID,
                "ready_before_kill": readyToCancel, "termination": String(describing: cancellation),
                "seconds": seconds(cancelStarted), "mechanism": "upstream_process_SIGKILL"
            ])
            try require(cancelPassed, "soak cancellation check failed in \(cycleID)")
            cancellationsCompleted += 1
            let after = try soakResources()
            let cycleSeconds = seconds(cycleStarted)
            let cpuSeconds = after.cpuSeconds - before.cpuSeconds
            let passed = after.rssBytes <= maxRSS && cycleSeconds <= 30 && cpuSeconds <= 20 &&
                         !LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared
            emit("soak_cycle", passed ? "passed" : "failed", [
                "run_id": runID, "cycle_id": cycleID, "cycle": cycle, "concurrency": concurrency,
                "all_ready_before_release": groupResult.1, "worker_count": groupResult.0.count,
                "runtime_live_seconds": seconds(started), "cycle_seconds": cycleSeconds,
                "process_cpu_seconds_in_cycle": cpuSeconds, "resources": after.values,
                "jit_enabled": LinuxRuntime.isJITEnabled, "jit_prepared": LinuxRuntime.isJITPrepared
            ])
            try require(passed, "soak sampled resource threshold, cycle deadline, or JIT invariant failed")
            cycle += 1
            let remaining = Double(requested) - seconds(started)
            if remaining > 0 { try await Task.sleep(for: .seconds(min(2, remaining))) }
        }
        let liveSeconds = seconds(started)
        try require(liveSeconds >= Double(requested) && levels == Set([1, 2, 4]) && cycle >= 3,
                    "soak duration or concurrency coverage incomplete")
        let finalResources = try soakResources()
        let shutdownStarted = ContinuousClock.now
        runtime.shutdown()
        shutDown = true
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "soak JIT state changed at shutdown")
        emit("soak_finish", "passed", [
            "run_id": runID, "runtime_live_seconds": liveSeconds,
            "requested_runtime_seconds": requested, "cycles_completed": cycle,
            "workers_completed": workersCompleted, "cancellations_completed": cancellationsCompleted,
            "concurrency_levels_observed": levels.sorted(), "shutdown_seconds": seconds(shutdownStarted),
            "resources": finalResources.values, "single_long_lived_runtime": true,
            "jit_enabled": LinuxRuntime.isJITEnabled, "jit_prepared": LinuxRuntime.isJITPrepared,
            "physical_device_acceptance": false, "production_integration": false,
            "performance_comparison": false, "g0_accepted": false, "g1_accepted": false
        ])
    }

}

extension HanlinLinuxUpstreamPOC {
    // Explicit internal data rehearsal. Historical modes and their root markers
    // remain unchanged. Package identity is verified by the existing runner gates.
    private struct RehearsalFile: Decodable {
        let path: String
        let base64: String
        let sha256: String
        let mode: UInt32
        var bytes: Data {
            get throws {
                guard let value = Data(base64Encoded: base64) else { throw ProbeError.failed("invalid rehearsal fixture encoding") }
                try require(value.count <= 65_536, "fixture exceeds finite bound")
                return value
            }
        }
    }
    private struct RehearsalPlan: Decodable {
        let schema: Int
        let role: String
        let run_id: String
        let root: String
        let input_archive: String
        let input_sha256: String
        let output_archive: String?
        let expected_files: [RehearsalFile]
        let writes: [RehearsalFile]
        let before_archive: String?
        let before_sha256: String?
        let offline_root: String?
        let prior_files: [RehearsalFile]?
    }
    private static let rehearsalDirectory = "/var/lib/hanlin-rehearsal"
    private static let rehearsalNames = ["נתונים-שלום.txt", "binary.dat", "update-count", "generation.txt"]
    private static func rehearsalHash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
    private static func rehearsalQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
    private static func rehearsalArchive(_ path: String, expected: String) throws -> URL {
        let url = URL(fileURLWithPath: path)
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try require(values.isRegularFile == true && values.isSymbolicLink != true &&
                    (values.fileSize ?? 0) > 0 && (values.fileSize ?? 0) <= 67_108_864,
                    "rehearsal archive must be a bounded regular file")
        try require(rehearsalHash(Data(contentsOf: url)) == expected, "rehearsal archive hash changed")
        return url
    }
    private static func rehearsalValidateFiles(_ files: [RehearsalFile], allowEmpty: Bool) throws {
        if allowEmpty && files.isEmpty { return }
        try require(files.count == rehearsalNames.count &&
                    Set(files.map(\.path)) == Set(rehearsalNames.map { rehearsalDirectory + "/" + $0 }),
                    "unexpected rehearsal file inventory")
        for file in files {
            try require([UInt32(0o600), 0o640, 0o644].contains(file.mode), "unexpected fixture permissions")
            try require(rehearsalHash(file.bytes) == file.sha256, "fixture content hash mismatch")
        }
    }
    private static func rehearsalVerify(_ runtime: LinuxRuntime, _ files: [RehearsalFile], stage: String) async throws {
        try rehearsalValidateFiles(files, allowEmpty: false)
        var results: [[String: Any]] = []
        var script = "set -eu\n"
        var expectedMetadata = ""
        for file in files {
            let actual = try await runtime.fileSystem.contents(of: file.path)
            try require(actual == file.bytes && rehearsalHash(actual) == file.sha256, "guest fixture bytes differ: " + file.path)
            script += "stat -c '%a:%u:%g:%s' " + rehearsalQuote(file.path) + "\n"
            expectedMetadata += String(file.mode, radix: 8) + ":0:0:" + String(actual.count) + "\n"
            results.append(["path": file.path, "bytes": actual.count, "sha256": rehearsalHash(actual), "mode": String(file.mode, radix: 8)])
        }
        script += "stat -c '%a:%u:%g' " + rehearsalQuote(rehearsalDirectory) + "\n"
        expectedMetadata += "750:0:0\n"
        script += "test -L " + rehearsalQuote(rehearsalDirectory + "/current") + "\n"
        script += "readlink " + rehearsalQuote(rehearsalDirectory + "/current") + "\n"
        expectedMetadata += rehearsalNames[0] + "\n"
        let metadata = try await command(runtime, script)
        try require(metadata.0 == .exited(0) && metadata.1.replacingOccurrences(of: "\r\n", with: "\n") == expectedMetadata,
                    "guest permissions/ownership/symlink identity differ")
        emit("rehearsal_fixture", "passed", ["stage": stage, "files": results, "metadata": metadata.1,
            "symlink_target": rehearsalNames[0], "directory_mode": "750", "guest_uid": 0, "guest_gid": 0])
    }
    static func rehearsal(_ args: [String]) async throws {
        try require(args.count == 3, "rehearsal requires one frozen phase specification")
        let specURL = URL(fileURLWithPath: args[2])
        let specInfo = try specURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try require(specInfo.isRegularFile == true && specInfo.isSymbolicLink != true &&
                    (specInfo.fileSize ?? 0) > 0 && (specInfo.fileSize ?? 0) <= 65_536, "bounded regular phase specification required")
        let specBytes = try Data(contentsOf: specURL)
        try require(specBytes.count <= 65_536, "phase specification too large")
        let plan = try JSONDecoder().decode(RehearsalPlan.self, from: specBytes)
        try require(plan.schema == 1 && ["baseline-write", "candidate-update", "rollback-read"].contains(plan.role),
                    "unknown explicit rehearsal role")
        try require(!plan.run_id.isEmpty && plan.run_id.count <= 100, "missing owned run identity")
        try rehearsalValidateFiles(plan.expected_files, allowEmpty: plan.role == "baseline-write")
        try rehearsalValidateFiles(plan.writes, allowEmpty: plan.role == "rollback-read")
        try require((plan.role == "baseline-write") == plan.expected_files.isEmpty &&
                    (plan.role == "rollback-read") == plan.writes.isEmpty, "phase read/write policy mismatch")
        let archive = try rehearsalArchive(plan.input_archive, expected: plan.input_sha256)
        let root = URL(fileURLWithPath: plan.root, isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "rehearsal requires a fresh root; no phase replay")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        try Data(plan.run_id.utf8).write(to: root.appendingPathComponent(".hanlin-rehearsal-used"), options: .withoutOverwriting)
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "rehearsal JIT invariant failed")
        emit("rehearsal_start", "passed", ["role": plan.role, "run_id": plan.run_id,
            "phase_spec_sha256": rehearsalHash(specBytes), "input_archive_sha256": plan.input_sha256,
            "fresh_root": true, "jit_enabled": false, "jit_prepared": false,
            "package_identity_source": "runner consumed-package and binary receipts; no hardcoded native revision"])
        do {
            let builder = try LinuxRootImageBuilder(root: root)
            try await builder.add(.archive(at: archive)) { _ in }
            try await builder.finish()
        }
        try require(LinuxRootImage.isInstalled(at: root), "original archive import did not install a root")
        emit("rehearsal_import", "passed", ["role": plan.role, "original_api": "LinuxRootImageBuilder.add(.archive)"])
        let runtime = try await LinuxRuntime.boot(.init(root: root, initMode: .managed, kernel: .native(.swipterm),
            hostname: "hanlin-rollback-fixture",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false])) { _ in }
        var stopped = false
        defer { if !stopped { runtime.shutdown() } }
        if !plan.expected_files.isEmpty { try await rehearsalVerify(runtime, plan.expected_files, stage: "imported-before-any-write") }
        if !plan.writes.isEmpty {
            if plan.role == "baseline-write" {
                let existing = try? await runtime.fileSystem.stat(rehearsalDirectory)
                try require(existing == nil, "baseline fixture already exists")
                try await runtime.fileSystem.createDirectory(rehearsalDirectory, permissions: 0o750, withIntermediateDirectories: true)
            }
            var permissions = "set -eu\nchmod 750 " + rehearsalQuote(rehearsalDirectory) + "\n"
            for file in plan.writes {
                try await runtime.fileSystem.writeFile(file.path, contents: file.bytes, permissions: file.mode)
                permissions += "chmod " + String(file.mode, radix: 8) + " " + rehearsalQuote(file.path) + "\n"
            }
            if plan.role == "baseline-write" {
                permissions += "ln -s " + rehearsalQuote(rehearsalNames[0]) + " " + rehearsalQuote(rehearsalDirectory + "/current") + "\n"
            }
            let changed = try await command(runtime, permissions)
            try require(changed.0 == .exited(0), "fixture metadata write failed")
            try await rehearsalVerify(runtime, plan.writes, stage: "written-once")
        }
        runtime.shutdown(); stopped = true
        emit("rehearsal_shutdown", "passed", ["role": plan.role, "before_export": true])
        if let output = plan.output_archive {
            let target = URL(fileURLWithPath: output)
            try require(!FileManager.default.fileExists(atPath: target.path), "refusing snapshot overwrite")
            try await LinuxRootImage.export(from: root, to: target) { _ in }
            let size = try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            try require(size > 0 && size <= 67_108_864, "export exceeds fixture snapshot bound")
            let bytes = try Data(contentsOf: target)
            try require(!bytes.isEmpty && bytes.count <= 67_108_864, "export exceeds fixture snapshot bound")
            emit("rehearsal_export", "passed", ["role": plan.role, "bytes": bytes.count,
                "sha256": rehearsalHash(bytes), "original_api": "LinuxRootImage.export", "runtime_shutdown_before_export": true])
        }
        if plan.role == "rollback-read" {
            guard let before = plan.before_archive, let hash = plan.before_sha256,
                  let offline = plan.offline_root, let prior = plan.prior_files else {
                throw ProbeError.failed("rollback requires the retained before-update snapshot and offline recovery root")
            }
            try rehearsalValidateFiles(prior, allowEmpty: false)
            let beforeURL = try rehearsalArchive(before, expected: hash)
            let offlineURL = URL(fileURLWithPath: offline, isDirectory: true)
            try require(!FileManager.default.fileExists(atPath: offlineURL.path), "offline recovery root must be fresh")
            do {
                let recovery = try LinuxRootImageBuilder(root: offlineURL)
                try await recovery.add(.archive(at: beforeURL)) { _ in }
                for file in prior {
                    try require(recovery.contents(of: file.path) == file.bytes, "prior snapshot content failed in original builder")
                }
                try await recovery.finish()
            }
            for file in prior {
                try require(LinuxRootImage.contents(of: file.path, at: offlineURL) == file.bytes, "offline prior snapshot read mismatch")
            }
            emit("rehearsal_offline_restore", "passed", ["snapshot_sha256": hash, "restored_files": prior.count,
                "runtime_started": false, "scope": "prior fixture bytes restored independently; mode preservation proven by live import phases"])
        }
        try require(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "rehearsal changed JIT state")
        emit("rehearsal_complete", "passed", ["role": plan.role, "run_id": plan.run_id,
            "fixture_only": true, "automatic_replay": false, "product_acceptance": false,
            "physical_device_acceptance": false, "distribution_allowed": false])
    }
}

// Internal fixture mode. It uses the unchanged upstream network and native runtime.
// Host/guest byte acceptance is decided by pairing_driver from both raw endpoints.
private struct PairingNetworkCase: Decodable {
    let case_id: String
    let kind: String
    let port: UInt16
    let request_hex: String
    let greeting_hex: String
}

private struct PairingNetworkPlan: Decodable {
    let schema: Int
    let purpose: String
    let run_id: String
    let source_revision: String
    let source_receipt_sha256: String
    let blocks_device_pairing: Bool
    let rootfs: String
    let rootfs_sha256: String
    let root: String
    let cases: [PairingNetworkCase]
}

extension HanlinLinuxUpstreamPOC {
    private static func pairingBytes(_ hex: String) throws -> Data {
        try require(hex.count.isMultiple(of: 2) && hex.count <= 8192,
                    "pairing byte capture must be bounded even-length hex")
        let characters = Array(hex.utf8)
        var data = Data()
        for index in stride(from: 0, to: characters.count, by: 2) {
            let token = String(decoding: characters[index ..< index + 2], as: UTF8.self)
            guard token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  let byte = UInt8(token, radix: 16) else {
                throw ProbeError.failed("invalid pairing hex")
            }
            data.append(byte)
        }
        return data
    }

    private static func pairingCapture(_ text: String, label: String) throws -> Data {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let begin = "HANLIN_\(label)_BEGIN\n"
        let end = "HANLIN_\(label)_END"
        try require(normalized.components(separatedBy: begin).count == 2 &&
                    normalized.components(separatedBy: end).count == 2,
                    "pairing capture boundaries missing or repeated")
        guard let start = normalized.range(of: begin),
              let finish = normalized.range(of: end, range: start.upperBound..<normalized.endIndex) else {
            throw ProbeError.failed("pairing capture boundaries out of order")
        }
        let parts = normalized[start.upperBound..<finish.lowerBound].split(whereSeparator: { $0.isWhitespace })
        try require(parts.allSatisfy({ $0.count == 2 }), "invalid od byte token")
        return try pairingBytes(parts.joined())
    }

    private static func pairingReturnCode(_ text: String, label: String) throws -> Int {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n")
        let prefix = "HANLIN_\(label)="
        let matches = lines.filter { $0.hasPrefix(prefix) }
        try require(matches.count == 1, "pairing return code missing or repeated")
        guard let code = Int(matches[0].dropFirst(prefix.count)), (0...255).contains(code) else {
            throw ProbeError.failed("invalid pairing return code")
        }
        return code
    }

    static func pairingNetwork(_ args: [String]) async throws {
        try require(args.count == 3, "pairing-network requires one frozen specification")
        let specification = URL(fileURLWithPath: args[2])
        let info = try specification.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try require(info.isRegularFile == true && info.isSymbolicLink != true &&
                    (info.fileSize ?? 0) > 0 && (info.fileSize ?? 0) <= 65536,
                    "pairing specification must be a bounded regular file")
        let specBytes = try Data(contentsOf: specification)
        let plan = try JSONDecoder().decode(PairingNetworkPlan.self, from: specBytes)
        try require(plan.schema == 1 && plan.purpose == "internal-original0804-pairing-network",
                    "pairing purpose mismatch")
        try require(plan.source_revision == "3e36254af48c34214e739f5b5a0c09ae220a49ca" &&
                    plan.source_receipt_sha256 == "630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09",
                    "pairing original local-source identity mismatch")
        try require(plan.run_id.range(of: "^[a-z0-9_-]{8,80}$", options: .regularExpression) != nil,
                    "pairing run ID is not a bounded safe identifier")
        try require(plan.cases.count == 4 && plan.cases.map(\.kind) == ["low-forward", "high-forward", "high-reverse", "high-normal"] &&
                    plan.cases.map(\.port) == [49151, 49152, 49152, 49152],
                    "pairing cases or loopback gateway ports changed")
        let archive = URL(fileURLWithPath: plan.rootfs)
        let archiveBytes = try Data(contentsOf: archive)
        try require(archiveBytes.count == 4043683 && plan.rootfs_sha256 == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672" &&
                    rehearsalHash(archiveBytes) == plan.rootfs_sha256,
                    "pairing rootfs differs from the existing authenticated archive")
        let root = URL(fileURLWithPath: plan.root, isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "pairing requires a fresh root; no replay")
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "pairing JIT must remain disabled and unprepared")
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        try await builder.finish()
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .native(.swipterm), hostname: "hanlin-pairing-fixture",
            forwarding: [:], blocksDevicePairing: plan.blocks_device_pairing
        )) { _ in }
        defer { runtime.shutdown() }
        emit("pairing_start", "observed", ["run_id": plan.run_id,
            "source_revision": plan.source_revision, "source_receipt_sha256": plan.source_receipt_sha256,
            "phase_spec_sha256": rehearsalHash(specBytes), "blocks_device_pairing": plan.blocks_device_pairing,
            "kernel_mode": "native", "jit_enabled": LinuxRuntime.isJITEnabled,
            "jit_prepared": LinuxRuntime.isJITPrepared, "fresh_root": true,
            "fixture_destination": "100.115.92.1", "scope": "macOS owned host-loopback fixture only"])
        for (index, item) in plan.cases.enumerated() {
            try require(item.case_id.range(of: "^[a-z0-9_-]{8,100}$", options: .regularExpression) != nil,
                        "pairing case ID is not a bounded safe identifier")
            let request = try pairingBytes(item.request_hex)
            let greeting = try pairingBytes(item.greeting_hex)
            try require(!request.isEmpty && request.count <= 512, "pairing request is empty or too large")
            try require(greeting.count <= 256 && item.kind.hasSuffix("forward") == !greeting.isEmpty,
                        "pairing greeting does not match the forward-only barrier")
            let escaped = request.map { String(format: "\\%03o", Int($0)) }.joined()
            // The FIFO delays the forward signature until the exact case greeting
            // is visible. Reverse/normal controls deliberately have no greeting.
            // Original nc -vv distinguishes its zero-exit timeout from EOF/reset.
            let script = """
            set -u
            export LC_ALL=C LANG=C
            out=/tmp/hanlin-pairing-\(index).out
            err=/tmp/hanlin-pairing-\(index).err
            fifo=/tmp/hanlin-pairing-\(index).fifo
            network_pid=''
            cleanup() {
                if [ -n "$network_pid" ]; then
                    kill "$network_pid" 2>/dev/null || :
                    wait "$network_pid" 2>/dev/null || :
                fi
                rm -f "$fifo"
            }
            trap cleanup EXIT
            trap 'exit 97' HUP INT TERM
            rm -f "$fifo"
            : > "$out"
            : > "$err"
            busybox mkfifo "$fifo" || exit 90
            busybox nc -n -vv -w 2 100.115.92.1 \(item.port) < "$fifo" > "$out" 2> "$err" &
            network_pid=$!
            exec 3> "$fifo"
            greeting_ready=0
            if [ -n '\(item.greeting_hex)' ]; then
                remaining=100
                while [ "$remaining" -gt 0 ]; do
                    observed=$(busybox od -An -v -tx1 "$out" | busybox tr -d ' \\n')
                    if [ "$observed" = '\(item.greeting_hex)' ]; then
                        greeting_ready=1
                        break
                    fi
                    kill -0 "$network_pid" 2>/dev/null || break
                    sleep 0.02
                    remaining=$((remaining - 1))
                done
                if [ "$greeting_ready" -ne 1 ]; then
                    printf 'HANLIN_GREETING_BARRIER_FAILED\\n'
                    busybox od -An -v -tx1 "$out"
                    busybox od -An -v -tx1 "$err"
                    exit 94
                fi
            fi
            printf '\(escaped)' >&3
            wrote=$?
            exec 3>&-
            wait "$network_pid"
            network_rc=$?
            network_pid=''
            printf 'HANLIN_NETWORK_RC=%s\\n' "$network_rc"
            printf 'HANLIN_WRITER_RC=%s\\n' "$wrote"
            printf 'HANLIN_GREETING_READY=%s\\n' "$greeting_ready"
            printf 'HANLIN_DATA_BEGIN\\n'
            busybox od -An -v -tx1 "$out" || exit 92
            printf 'HANLIN_DATA_END\\n'
            printf 'HANLIN_ERROR_BEGIN\\n'
            busybox od -An -v -tx1 "$err" || exit 93
            printf 'HANLIN_ERROR_END\\n'
            """
            let result = try await command(runtime, script)
            emit("pairing_guest_command", "observed", ["run_id": plan.run_id, "case_id": item.case_id,
                "kind": item.kind, "port": item.port, "blocks_device_pairing": plan.blocks_device_pairing,
                "guest_script_sha256": rehearsalHash(Data(script.utf8)), "raw_output": result.1,
                "termination": String(describing: result.0), "command_and_drain_seconds": result.2])
            try require(result.0 == .exited(0), "pairing guest capture command failed")
            let captured = try pairingCapture(result.1, label: "DATA")
            let errors = try pairingCapture(result.1, label: "ERROR")
            let networkCode = try pairingReturnCode(result.1, label: "NETWORK_RC")
            let writerCode = try pairingReturnCode(result.1, label: "WRITER_RC")
            let greetingReady = try pairingReturnCode(result.1, label: "GREETING_READY")
            try require(writerCode == 0, "pairing client feeder did not write the complete input to netcat")
            try require(greetingReady == (greeting.isEmpty ? 0 : 1), "pairing greeting barrier failed")
            emit("pairing_case", "observed", ["run_id": plan.run_id, "case_id": item.case_id,
                "kind": item.kind, "port": item.port, "blocks_device_pairing": plan.blocks_device_pairing,
                "request_hex": item.request_hex, "request_sha256": rehearsalHash(request),
                "greeting_ready": greetingReady == 1, "greeting_sha256": rehearsalHash(greeting),
                "received_hex": captured.map { String(format: "%02x", Int($0)) }.joined(),
                "received_sha256": rehearsalHash(captured),
                "stderr_hex": errors.map { String(format: "%02x", Int($0)) }.joined(),
                "stderr_sha256": rehearsalHash(errors), "netcat_exit": networkCode, "writer_exit": writerCode,
                "acceptance_pending_host_byte_validation": true])
        }
        try require(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "pairing changed JIT state")
        emit("pairing_finish", "completed", ["run_id": plan.run_id,
            "blocks_device_pairing": plan.blocks_device_pairing, "case_count": plan.cases.count,
            "host_acceptance_pending": true, "scope": "synthetic owned loopback TCP only",
            "security_clearance": false, "product_acceptance": false, "physical_device_acceptance": false,
            "distribution_allowed": false])
    }
}

// Ordinary package/tool fixture only. Original apk solves and installs packages.
// Six fixed host-side evidence gates have no arbitrary-command or service API.
private struct CompatibilityCommand: Codable {
    let id: String
    let argv: [String]
    let timeout_seconds: Int
}
private struct CompatibilityFixture: Decodable {
    let bytes: Int
    let sha256: String
}
private struct CompatibilityPlan: Decodable {
    let schema: Int
    let purpose: String
    let run_id: String
    let source_revision: String
    let source_receipt_sha256: String
    let rootfs: String
    let rootfs_sha256: String
    let root: String
    let work: String
    let limits: [String: Int]
    let commands: [CompatibilityCommand]
    let fixtures: [String: CompatibilityFixture]
    let trusted_keys: [String]
    let tool_order: [String]
    let environment: [String: String]
}
private actor CompatibilityTimer {
    private var expired = false
    func mark() { expired = true }
    func didExpire() -> Bool { expired }
}

extension HanlinLinuxUpstreamPOC {
    private static func compatibilitySave(_ value: [String: Any], to url: URL) throws {
        try require(!FileManager.default.fileExists(atPath: url.path), "compatibility receipt already exists")
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .prettyPrinted])
        try data.write(to: url, options: .atomic)
    }

    private static func compatibilityCopy(_ runtime: LinuxRuntime, guest: String, label: String,
                                          work: URL, maximum: Int) async throws -> [String: Any] {
        try require(label.range(of: "^[A-Za-z0-9_+.-]{1,140}$", options: .regularExpression) != nil,
                    "unsafe compatibility file label")
        guard case .regular = try await runtime.fileSystem.stat(guest) else {
            throw ProbeError.failed("compatibility evidence is not a regular guest file")
        }
        // Original filesystem stat gives only a type. Original BusyBox supplies
        // a bounded decimal size before the SDK's whole-file contents API reads.
        let sizeResult = try await command(runtime, "/bin/busybox wc -c < " + rehearsalQuote(guest))
        let sizeText = sizeResult.1.trimmingCharacters(in: .whitespacesAndNewlines)
        guard sizeResult.0 == .exited(0), let count = Int(sizeText), count >= 0, count <= maximum else {
            throw ProbeError.failed("compatibility guest evidence size is unavailable or exceeds bound")
        }
        let data = try await runtime.fileSystem.contents(of: guest)
        try require(data.count == count, "compatibility guest evidence changed during capture")
        let relative = "raw/" + label
        let target = work.appendingPathComponent(relative)
        try require(!FileManager.default.fileExists(atPath: target.path), "compatibility evidence overwrite")
        try data.write(to: target, options: .atomic)
        return ["path": relative, "guest_path": guest, "bytes": data.count, "sha256": rehearsalHash(data)]
    }

    private static func compatibilityCommand(_ runtime: LinuxRuntime, _ item: CompatibilityCommand,
                                             plan: CompatibilityPlan, work: URL) async throws {
        try require(item.id.range(of: "^[a-z0-9-]{1,60}$", options: .regularExpression) != nil &&
                    !item.argv.isEmpty && item.argv.count <= 90 && (1...90).contains(item.timeout_seconds),
                    "compatibility command shape is outside bounds")
        // Original apk.c usage() returns1, and applet.c scopes help by applet.
        // Only these exact read-only commands have a nonzero expected status.
        let helpCommands: [String: [String]] = [
            "apk-help": ["/sbin/apk", "--help"],
            "apk-help-add": ["/sbin/apk", "add", "--help"],
            "apk-help-query": ["/sbin/apk", "query", "--help"],
            "apk-help-fetch": ["/sbin/apk", "fetch", "--help"],
            "apk-help-verify": ["/sbin/apk", "verify", "--help"]]
        var expectedExit: Int32 = 0
        if let argv = helpCommands[item.id] {
            try require(item.argv == argv, "help exception requires exact known argv")
            expectedExit = 1
        } else {
            try require(!item.id.hasPrefix("apk-help"), "unknown help command is not qualified")
        }
        let prefix = "/work/hanlin-compat/logs/" + item.id
        let script = """
        set +e
        "$@" > \(rehearsalQuote(prefix + ".stdout")) 2> \(rehearsalQuote(prefix + ".stderr"))
        code=$?
        printf '%s\\n' "$code" > \(rehearsalQuote(prefix + ".exit"))
        exit "$code"
        """
        let started = ContinuousClock.now
        let process = try await runtime.spawn(.init(executablePath: "/bin/sh",
            arguments: ["-c", script, "hanlin-compat-command"] + item.argv,
            environment: plan.environment,
            workingDirectory: "/work/hanlin-compat", standardInput: .null,
            standardOutput: .null, standardError: .null))
        let timerState = CompatibilityTimer()
        let timer = Task {
            do { try await Task.sleep(for: .seconds(item.timeout_seconds)) }
            catch { return }
            await timerState.mark()
            try? process.send(.kill)
        }
        let termination = await process.termination
        timer.cancel()
        let didExpire = await timerState.didExpire()
        let duration = seconds(started)
        let encodedCommand = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item))
        var receipt: [String: Any] = ["run_id": plan.run_id, "command": encodedCommand, "environment": plan.environment,
            "seconds": duration, "termination": String(describing: termination), "timed_out": didExpire,
            "status_scope": "original shell wait status for the named tool; not a reinterpreted child signal"]
        var captureError: Error?
        do {
            receipt["stdout"] = try await compatibilityCopy(runtime, guest: prefix + ".stdout",
                label: item.id + ".stdout", work: work, maximum: 4 * 1024 * 1024)
            receipt["stderr"] = try await compatibilityCopy(runtime, guest: prefix + ".stderr",
                label: item.id + ".stderr", work: work, maximum: 4 * 1024 * 1024)
            let exitData = try await runtime.fileSystem.contents(of: prefix + ".exit")
            try require(exitData.count <= 16, "compatibility shell exit capture exceeds bound")
            guard let code = Int(String(decoding: exitData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
                  (0...255).contains(code) else { throw ProbeError.failed("invalid compatibility shell exit") }
            receipt["shell_exit"] = code
        } catch {
            receipt["capture_error"] = String(describing: error)
            captureError = error
        }
        try compatibilitySave(receipt, to: work.appendingPathComponent("raw/" + item.id + ".command.json"))
        emit("compatibility_command", "observed", ["run_id": plan.run_id, "command_id": item.id,
            "termination": String(describing: termination), "timed_out": didExpire, "seconds": duration])
        if let captureError { throw captureError }
        try require(!didExpire && termination == .exited(expectedExit) && receipt["shell_exit"] as? Int == Int(expectedExit),
                    "ordinary compatibility command failed; no retry")
    }

    private static func compatibilityIndexes(_ runtime: LinuxRuntime, stage: String,
                                             work: URL) async throws -> [[String: Any]] {
        // The cache is created empty in the fresh guest. Enumerate actual names;
        // no guessed apk cache key or cache filename implementation is used.
        let listing = try await command(runtime,
            "/bin/busybox find /work/hanlin-compat/cache -type f -print")
        try require(listing.0 == .exited(0) && listing.1.utf8.count <= 8192, "cannot enumerate bounded apk cache")
        let paths = listing.1.split(whereSeparator: { $0.isNewline }).map { String($0).trimmingCharacters(in: .whitespaces) }
        try require((2...66).contains(paths.count) && Set(paths).count == paths.count,
                    "apk cache file inventory is outside bounds")
        var records = [[String: Any]]()
        for (index, path) in paths.sorted().enumerated() {
            let isIndex = URL(fileURLWithPath: path).lastPathComponent.hasPrefix("APKINDEX.") && path.hasSuffix(".tar.gz")
            try require(path.hasPrefix("/work/hanlin-compat/cache/") && (isIndex || path.hasSuffix(".apk")) &&
                        !path.contains("..") && !path.contains("\n"), "unexpected apk cache file")
            records.append(try await compatibilityCopy(runtime, guest: path, label: "cache-\(stage)-\(index).bin",
                work: work, maximum: (isIndex ? 8 : 100) * 1024 * 1024))
        }
        return records
    }

    private static func compatibilityGate(_ stage: String, values: [String: Any],
                                          plan: CompatibilityPlan, work: URL, phaseHash: String) async throws -> [String: Any] {
        var request = values
        request.merge(["schema": 1, "stage": stage, "run_id": plan.run_id,
                       "phase_spec_sha256": phaseHash]) { _, right in right }
        let requestPath = work.appendingPathComponent("gates/" + stage + ".request.json")
        try compatibilitySave(request, to: requestPath)
        let requestHash = rehearsalHash(try Data(contentsOf: requestPath))
        let admissionPath = work.appendingPathComponent("gates/" + stage + ".admission.json")
        let waitStart = ContinuousClock.now
        while !FileManager.default.fileExists(atPath: admissionPath.path) {
            try require(seconds(waitStart) <= 30, "ordinary compatibility admission was not produced")
            try await Task.sleep(for: .milliseconds(100))
        }
        let info = try admissionPath.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try require(info.isRegularFile == true && info.isSymbolicLink != true && (info.fileSize ?? 0) <= 131072,
                    "invalid compatibility admission file")
        let data = try Data(contentsOf: admissionPath)
        guard let admission = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProbeError.failed("invalid compatibility admission JSON")
        }
        try require(admission["stage"] as? String == stage && admission["status"] as? String == "ADMITTED" &&
                    admission["run_id"] as? String == plan.run_id && admission["request_sha256"] as? String == requestHash &&
                    admission["phase_spec_sha256"] as? String == phaseHash,
                    "compatibility admission is stale, partial, or bound to another request")
        emit("compatibility_admission", "observed", ["run_id": plan.run_id, "stage": stage,
            "request_sha256": requestHash, "admission_sha256": rehearsalHash(data)])
        return admission
    }

    static func compatibility(_ args: [String]) async throws {
        try require(args.count == 3, "compatibility requires one frozen phase specification")
        let specification = URL(fileURLWithPath: args[2])
        let info = try specification.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try require(info.isRegularFile == true && info.isSymbolicLink != true && (info.fileSize ?? 0) <= 65536,
                    "bounded regular compatibility specification required")
        let phaseBytes = try Data(contentsOf: specification)
        let plan = try JSONDecoder().decode(CompatibilityPlan.self, from: phaseBytes)
        let phaseHash = rehearsalHash(phaseBytes)
        try require(plan.schema == 1 && plan.purpose == "internal-original0804-ordinary-compatibility" &&
                    plan.source_revision == "3e36254af48c34214e739f5b5a0c09ae220a49ca" &&
                    plan.source_receipt_sha256 == "630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09" &&
                    plan.run_id.range(of: "^[a-z0-9_-]{8,80}$", options: .regularExpression) != nil,
                    "compatibility original source/run identity differs")
        try require(plan.tool_order == ["sh", "git", "bash", "python", "node", "npm", "pip"] &&
                    plan.fixtures.count == 11 && plan.commands.count == 17 &&
                    plan.environment["APK_CONFIG"] == "/work/hanlin-compat/apk.conf" &&
                    plan.limits["root_and_boot_seconds"] == 45 && plan.limits["package_seconds"] == 180 &&
                    plan.limits["tools_seconds"] == 90, "compatibility phases or bounds differ")
        let work = URL(fileURLWithPath: plan.work, isDirectory: true)
        let root = URL(fileURLWithPath: plan.root, isDirectory: true)
        try require(specification.deletingLastPathComponent().standardizedFileURL == work.standardizedFileURL &&
                    root.deletingLastPathComponent().standardizedFileURL == work.standardizedFileURL &&
                    !FileManager.default.fileExists(atPath: root.path), "compatibility requires one fresh owned root")
        let archive = URL(fileURLWithPath: plan.rootfs)
        let rootfs = try Data(contentsOf: archive)
        try require(rootfs.count == 4043683 && plan.rootfs_sha256 == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672" &&
                    rehearsalHash(rootfs) == plan.rootfs_sha256, "compatibility original rootfs differs")
        var commands = [String: CompatibilityCommand]()
        for item in plan.commands {
            try require(commands[item.id] == nil, "duplicate compatibility command")
            commands[item.id] = item
        }
        func runCommand(_ id: String, runtime: LinuxRuntime) async throws {
            guard let item = commands[id] else { throw ProbeError.failed("missing fixed compatibility command") }
            try await compatibilityCommand(runtime, item, plan: plan, work: work)
        }
        func addCommands(_ admission: [String: Any]) throws {
            guard let rows = admission["commands"] as? [[String: Any]] else { throw ProbeError.failed("missing admitted commands") }
            let decoded = try JSONDecoder().decode([CompatibilityCommand].self,
                from: JSONSerialization.data(withJSONObject: rows))
            for item in decoded {
                try require(["apk-fetch", "apk-verify", "apk-simulate-local", "apk-install", "apk-installed"].contains(item.id) &&
                            commands[item.id] == nil && item.argv.first == "/sbin/apk", "invalid dynamically admitted apk command")
                commands[item.id] = item
            }
        }
        func markPhase(_ name: String) throws {
            try compatibilitySave(["run_id": plan.run_id, "phase_spec_sha256": phaseHash, "phase": name],
                to: work.appendingPathComponent("gates/" + name + ".phase.json"))
        }
        try markPhase("boot")
        let bootStart = ContinuousClock.now
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "compatibility backend JIT must be disabled")
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        try await builder.finish()
        let runtime = try await LinuxRuntime.boot(.init(root: root, initMode: .managed,
            kernel: .native(.swipterm), hostname: "hanlin-compat-fixture", forwarding: [:])) { _ in }
        defer { runtime.shutdown() }
        try require(seconds(bootStart) <= 45, "compatibility boot exceeded bound")
        emit("compatibility_start", "observed", ["run_id": plan.run_id, "phase_spec_sha256": phaseHash,
            "source_revision": plan.source_revision, "source_receipt_sha256": plan.source_receipt_sha256,
            "fresh_root": true, "rootfs_sha256": plan.rootfs_sha256, "kernel_mode": "native",
            "jit_enabled": false, "jit_prepared": false, "scope": "internal macOS ordinary guest compatibility"])
        try markPhase("package")
        let packageStart = ContinuousClock.now
        for directory in ["", "fixtures", "fixtures/npm-package", "out", "logs", "cache", "payload", "home", "npm-cache"] {
            try await runtime.fileSystem.createDirectory("/work/hanlin-compat/" + directory,
                permissions: 0o750, withIntermediateDirectories: true)
        }
        for (name, expected) in plan.fixtures {
            try require(!name.hasPrefix("/") && !name.contains(".."), "unsafe compatibility fixture path")
            let input = work.appendingPathComponent("fixtures/" + name)
            let data = try Data(contentsOf: input)
            try require(data.count == expected.bytes && data.count <= 65536 && rehearsalHash(data) == expected.sha256,
                        "owned fixture bytes changed")
            try await runtime.fileSystem.writeFile("/work/hanlin-compat/fixtures/" + name, contents: data, permissions: 0o644)
        }
        try await runtime.fileSystem.writeFile("/work/hanlin-compat/apk.conf", contents: Data())
        try await runtime.fileSystem.writeFile("/work/hanlin-compat/repositories", contents: Data(
            "v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/main\nv2 https://dl-cdn.alpinelinux.org/alpine/v3.25/community\n".utf8))
        var initial = [String: Any]()
        initial["initial-db"] = try await compatibilityCopy(runtime, guest: "/lib/apk/db/installed", label: "initial-db", work: work, maximum: 65536)
        initial["initial-world"] = try await compatibilityCopy(runtime, guest: "/etc/apk/world", label: "initial-world", work: work, maximum: 65536)
        initial["apk"] = try await compatibilityCopy(runtime, guest: "/sbin/apk", label: "original-apk", work: work, maximum: 256 * 1024)
        initial["apk-config"] = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/apk.conf", label: "apk-config", work: work, maximum: 4096)
        initial["repositories"] = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/repositories", label: "repositories", work: work, maximum: 4096)
        for key in plan.trusted_keys {
            initial[key] = try await compatibilityCopy(runtime, guest: "/etc/apk/keys/" + key, label: "key-" + key.replacingOccurrences(of: "@", with: "-"), work: work, maximum: 2048)
        }
        for id in ["apk-version", "apk-help", "apk-help-add", "apk-help-query", "apk-help-fetch", "apk-help-verify"] { try await runCommand(id, runtime: runtime) }
        _ = try await compatibilityGate("cli", values: ["files": initial], plan: plan, work: work, phaseHash: phaseHash)
        try await runCommand("apk-update", runtime: runtime)
        _ = try await compatibilityGate("indexes", values: ["indexes": try await compatibilityIndexes(runtime, stage: "update", work: work)], plan: plan, work: work, phaseHash: phaseHash)
        try await runCommand("apk-installed-before", runtime: runtime)
        try await runCommand("apk-query", runtime: runtime)
        try await runCommand("apk-simulate", runtime: runtime)
        let simulatedDB = try await compatibilityCopy(runtime, guest: "/lib/apk/db/installed", label: "simulated-db", work: work, maximum: 65536)
        let simulatedWorld = try await compatibilityCopy(runtime, guest: "/etc/apk/world", label: "simulated-world", work: work, maximum: 65536)
        let fetchRepositories = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/repositories", label: "fetch-repositories", work: work, maximum: 4096)
        let fetchAPKConfig = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/apk.conf", label: "fetch-apk-config", work: work, maximum: 4096)
        let payloadBefore = try await command(runtime, "/bin/busybox find /work/hanlin-compat/payload -type f -print")
        try require(payloadBefore.0 == .exited(0) && payloadBefore.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "payload files appeared before original solver admission")
        let fetch = try await compatibilityGate("fetch", values: ["indexes": try await compatibilityIndexes(runtime, stage: "before-fetch", work: work),
            "files": ["simulated-db": simulatedDB, "simulated-world": simulatedWorld,
                      "fetch-repositories": fetchRepositories, "fetch-apk-config": fetchAPKConfig], "payload_files_before_fetch": [String]()],
            plan: plan, work: work, phaseHash: phaseHash)
        try addCommands(fetch)
        try await runCommand("apk-fetch", runtime: runtime)
        try await runCommand("apk-verify", runtime: runtime)
        try await runCommand("apk-simulate-local", runtime: runtime)
        guard let packages = fetch["packages"] as? [[String: Any]], (1...64).contains(packages.count) else { throw ProbeError.failed("missing admitted package closure") }
        var payloads = [[String: Any]]()
        for (index, package) in packages.enumerated() {
            guard let name = package["name"] as? String, let version = package["version"] as? String,
                  let size = package["bytes"] as? Int,
                  (name + version).range(of: "^[A-Za-z0-9_+.-]+$", options: .regularExpression) != nil else {
                throw ProbeError.failed("invalid admitted package filename")
            }
            payloads.append(try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/payload/" + name + "-" + version + ".apk",
                label: "package-\(index).apk", work: work, maximum: size))
        }
        let install = try await compatibilityGate("install", values: ["payloads": payloads,
            "indexes": try await compatibilityIndexes(runtime, stage: "before-install", work: work)], plan: plan, work: work, phaseHash: phaseHash)
        try addCommands(install)
        try await runCommand("apk-install", runtime: runtime)
        try await runCommand("apk-installed", runtime: runtime)
        let installedDB = try await compatibilityCopy(runtime, guest: "/lib/apk/db/installed", label: "installed-db", work: work, maximum: 8 * 1024 * 1024)
        _ = try await compatibilityCopy(runtime, guest: "/etc/apk/world", label: "installed-world", work: work, maximum: 65536)
        _ = try await compatibilityGate("tools", values: ["files": ["installed-db": installedDB],
            "indexes": try await compatibilityIndexes(runtime, stage: "installed", work: work)], plan: plan, work: work, phaseHash: phaseHash)
        try require(seconds(packageStart) <= 180, "original package transaction exceeded bound")
        try markPhase("tools")
        let toolsStart = ContinuousClock.now
        var outputs = [String: Any]()
        for tool in plan.tool_order {
            try await runCommand("tool-" + tool, runtime: runtime)
            outputs[tool] = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/out/" + tool + ".txt", label: "tool-output-" + tool, work: work, maximum: 65536)
        }
        let finalDB = try await compatibilityCopy(runtime, guest: "/lib/apk/db/installed", label: "final-db", work: work, maximum: 8 * 1024 * 1024)
        _ = try await compatibilityCopy(runtime, guest: "/etc/apk/world", label: "final-world", work: work, maximum: 65536)
        _ = try await compatibilityGate("complete", values: ["outputs": outputs, "files": ["final-db": finalDB],
            "indexes": try await compatibilityIndexes(runtime, stage: "final", work: work)], plan: plan, work: work, phaseHash: phaseHash)
        try require(seconds(toolsStart) <= 90 && !LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared,
                    "ordinary tool budget or original backend JIT state changed")
        runtime.shutdown()
        emit("compatibility_finish", "completed", ["run_id": plan.run_id, "phase_spec_sha256": phaseHash,
            "tool_count": 7, "original_apk_solver": true, "runtime_shutdown_requested": true,
            "package_seconds": seconds(packageStart) - seconds(toolsStart), "tools_seconds": seconds(toolsStart),
            "registry_downloads": false, "product_acceptance": false, "physical_device_acceptance": false,
            "distribution_allowed": false, "scope": "bounded ordinary package/tool fixture; no product integration"])
    }
}
