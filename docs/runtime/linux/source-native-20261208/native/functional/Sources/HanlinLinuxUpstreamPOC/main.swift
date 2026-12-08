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
