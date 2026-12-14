import Foundation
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
}
