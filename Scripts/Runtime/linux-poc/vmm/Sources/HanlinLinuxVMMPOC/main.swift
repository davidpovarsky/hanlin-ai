import Foundation
import Darwin
import CryptoKit
import SwiptermKit

// A finite, internal consumer of the original public SDK. The engine is unchanged.
private enum ProbeError: Error { case failed(String) }
private let runID: String = {
    let args = CommandLine.arguments
    if args.count >= 3 && args[1] == "benchmark" { return URL(fileURLWithPath: args[2]).lastPathComponent }
    return args.last ?? "missing"
}()
private let kernelRelease = "7.3.8-0-virt"

private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw ProbeError.failed(message) }
}

private func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

private func seconds(_ start: ContinuousClock.Instant) -> Double {
    let parts = start.duration(to: .now).components
    return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
}

private func emit(_ check: String, _ values: [String: Any] = [:], status: String = "passed") {
    var row = values
    row["check"] = check
    row["status"] = status
    row["run_id"] = runID
    row["at"] = ISO8601DateFormatter().string(from: Date())
    let data = try! JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data([10]))
}

private actor Bytes {
    private var value = Data()
    func append(_ data: Data) throws {
        try require(value.count + data.count <= 256 * 1024, "PTY output exceeded the bounded fixture limit")
        value.append(data)
    }
    func snapshot() -> Data { value }
}

private func command(_ runtime: LinuxRuntime, script: String, expected: String,
                     termination expectedTermination: LinuxProcess.Termination = .exited(0)) async throws -> [String: Any] {
    let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
    let output = Bytes()
    let reader = Task {
        for await chunk in terminal.output { try await output.append(chunk) }
    }
    let started = ContinuousClock.now
    let process = try await runtime.spawn(.init(
        executablePath: "/bin/sh", arguments: ["-c", script],
        environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"],
        standardOutput: .terminal(terminal), standardError: .terminal(terminal)
    ))
    let termination = await process.termination
    let drain = ContinuousClock.now
    while String(decoding: await output.snapshot(), as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n") != expected && seconds(drain) < 3 {
        try await Task.sleep(for: .milliseconds(2))
    }
    terminal.close()
    try await reader.value
    let bytes = await output.snapshot()
    let normalized = String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
    try require(termination == expectedTermination && normalized == expected,
                "guest command mismatch: \(termination); output=\(normalized.debugDescription)")
    return ["termination": String(describing: termination), "seconds": seconds(started),
            "raw_output_base64": bytes.base64EncodedString(), "raw_output_sha256": digest(bytes),
            "normalized_output": normalized, "normalized_output_sha256": digest(Data(normalized.utf8)),
            "streams": "combined_pty_not_separate"]
}

@main struct HanlinLinuxVMMPOC {
    static func main() async {
        do { try await run() }
        catch {
            emit("vmm_poc", ["error": String(describing: error)], status: "failed")
            exit(1)
        }
    }

    static func run() async throws {
        let args = CommandLine.arguments
        if args.count > 1 && args[1] == "prepare" { try await prepareBenchmark(args); return }
        if args.count > 1 && args[1] == "benchmark" { try await benchmark(args); return }
        try require(args.count == 6, "expected ROOTFS_ARCHIVE KERNEL_APK NEW_ROOT HOST_FIXTURE RUN_ID")
        let archive = URL(fileURLWithPath: args[1])
        let apk = URL(fileURLWithPath: args[2])
        let root = URL(fileURLWithPath: args[3], isDirectory: true)
        let fixture = URL(fileURLWithPath: args[4], isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "root must be new; no automatic retry")
        try require(digest(Data(contentsOf: archive)) == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "rootfs identity changed")
        try require(digest(Data(contentsOf: apk)) == "367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad", "signed kernel package identity changed")
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "JIT must be disabled and unprepared")
        emit("jitless", ["enabled": false, "prepared": false, "fresh_root": true])

        let prepared = ContinuousClock.now
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        let package = try await builder.addPackage(at: apk) { _ in }
        try await builder.finish()
        try require(LinuxRootImage.isInstalled(at: root), "original builder did not finish the image")
        let kernels = try LinuxRootImage.installedKernels(at: root)
        try require(kernels == [kernelRelease], "installed kernel resolver returned unexpected releases: \(kernels)")
        let image = try LinuxRootImage.contents(of: "/boot/vmlinuz-virt", at: root)
        try require(image.map(digest) == "d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea", "original importer changed the packaged boot image")
        emit("rootfs_kernel_import", ["seconds": seconds(prepared), "installed_kernels": kernels,
             "package_entry_count": package.entries.count, "kernel_apk_sha256": "367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad",
             "rootfs_sha256": "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672",
             "imported_kernel_image_sha256": image.map(digest) ?? "missing",
             "metadata_writer": "original_LinuxRootImageBuilder_finish", "apk_database_registration": false])

        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .release(kernelRelease), hostname: "hanlin-vmm-poc",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false],
            blocksDevicePairing: true
        )) { _ in }
        var stopped = false
        defer { if !stopped { runtime.shutdown() } }
        emit("vmm_boot", ["seconds": seconds(bootStarted), "selection": "release", "release": kernelRelease,
             "route": "original_VMM", "platform": "macOS_host_not_iOS", "jit_enabled": LinuxRuntime.isJITEnabled,
             "jit_prepared": LinuxRuntime.isJITPrepared, "blocks_device_pairing": true])

        let identity = try await command(runtime,
            script: "printf 'VMM_STDOUT\\n'; printf 'VMM_STDERR\\n' >&2; uname -r; cat /etc/alpine-release; exit 7",
            expected: "VMM_STDOUT\nVMM_STDERR\n7.3.8-0-virt\n3.25.0\n", termination: .exited(7))
        emit("guest_identity_exit", identity)

        let payload = Data("VMM-owned-fixture-שלום\u{0000}🍎".utf8)
        try await runtime.fileSystem.createDirectory("/tmp/hanlin-vmm", withIntermediateDirectories: true)
        try await runtime.fileSystem.writeFile("/tmp/hanlin-vmm/unicode.bin", contents: payload)
        let read = try await runtime.fileSystem.contents(of: "/tmp/hanlin-vmm/unicode.bin")
        try require(read == payload, "original file API roundtrip failed")
        emit("file_roundtrip", ["bytes": payload.count, "sha256": digest(payload)])

        let barrier = "/tmp/hanlin-vmm/barrier"
        try await runtime.fileSystem.createDirectory(barrier, withIntermediateDirectories: true)
        let workerEvidence = Bytes()
        let concurrent = try await withThrowingTaskGroup(of: Int.self) { group -> [Int] in
            for index in 0..<8 {
                group.addTask {
                    var result = try await command(runtime, script: """
                    set -eu
                    printf ready > \(barrier)/ready-\(index)
                    count=0
                    while [ ! -f \(barrier)/release ]; do
                        count=$((count + 1))
                        if [ "$count" -gt 500 ]; then exit 94; fi
                        sleep 0.02
                    done
                    printf 'VMM_CONCURRENT_\(index)_OK\\n'
                    """, expected: "VMM_CONCURRENT_\(index)_OK\n")
                    result["index"] = index
                    var encoded = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
                    encoded.append(10)
                    try await workerEvidence.append(encoded)
                    return index
                }
            }
            let waiting = ContinuousClock.now
            var ready = 0
            repeat {
                ready = 0
                for index in 0..<8 {
                    if (try? await runtime.fileSystem.contents(of: barrier + "/ready-\(index)")) == Data("ready".utf8) { ready += 1 }
                }
                if ready == 8 { break }
                try await Task.sleep(for: .milliseconds(20))
            } while seconds(waiting) < 10
            try require(ready == 8, "eight guest processes did not all reach the readiness barrier")
            try await runtime.fileSystem.writeFile(barrier + "/release", contents: Data("release".utf8))
            var indices: [Int] = []
            for try await index in group { indices.append(index) }
            return indices.sorted()
        }
        try require(concurrent == Array(0..<8), "guest process indices are missing or duplicated")
        let workerBytes = await workerEvidence.snapshot()
        emit("concurrent_process_barrier", ["count": 8, "all_ready_before_release": true, "indices": concurrent,
             "workers_jsonl_base64": workerBytes.base64EncodedString(), "workers_jsonl_sha256": digest(workerBytes)])

        try await runtime.mount(fixture, at: "/mnt/host-fixture", readOnly: true)
        let boundary = try await command(runtime, script: """
        set -eu
        cat /mnt/host-fixture/allowed.txt
        if printf denied 2>/dev/null > /mnt/host-fixture/allowed.txt; then exit 21; fi
        if cat /mnt/host-fixture/escape-link 2>/dev/null; then exit 22; fi
        if cat /mnt/host-fixture/../outside-fixture.txt 2>/dev/null; then exit 23; fi
        printf 'VMM_BOUNDARIES_OK\\n'
        """, expected: "HANLIN_ALLOWED_FIXTURE\nVMM_BOUNDARIES_OK\n")
        try await runtime.unmount(at: "/mnt/host-fixture")
        emit("host_mount_boundary", boundary)

        let network = try await command(runtime, script: """
        set -eu
        printf 'VMM_LOOPBACK_OK\\n' | busybox nc -l -p 38465 &
        server=$!
        trap 'kill "$server" 2>/dev/null || true' EXIT
        sleep 1
        busybox nc -w 3 127.0.0.1 38465 < /dev/null
        """, expected: "VMM_LOOPBACK_OK\n")
        emit("guest_loopback", network.merging(["fixture_port_forwarding_enabled": false, "fixture_port": 38465,
             "fixture_port_transports": ["tcp", "udp"], "external_network_requested": false,
             "network_confinement_proven": false]) { first, _ in first })

        let process = try await runtime.spawn(.init(executablePath: "/bin/sh",
            arguments: ["-c", "printf ready > /tmp/hanlin-vmm/cancel-ready; exec sleep 30"], environment: ["PATH": "/bin"]))
        let waiting = ContinuousClock.now
        while (try? await runtime.fileSystem.contents(of: "/tmp/hanlin-vmm/cancel-ready")) != Data("ready".utf8) && seconds(waiting) < 10 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try require((try? await runtime.fileSystem.contents(of: "/tmp/hanlin-vmm/cancel-ready")) == Data("ready".utf8), "cancel target never became ready")
        try process.send(.kill)
        let termination = await process.termination
        try require(termination == .signaled(.kill), "original SIGKILL result was not preserved")
        emit("cancel_process", ["termination": String(describing: termination), "termination_kind": "signaled",
             "signal": Int(SIGKILL), "readiness_observed": true])

        runtime.suspend()
        runtime.resume()
        emit("suspend_resume", try await command(runtime, script: "printf 'VMM_RESUMED_OK\\n'", expected: "VMM_RESUMED_OK\n"))
        let shutdown = ContinuousClock.now
        runtime.shutdown()
        stopped = true
        emit("shutdown", ["seconds": seconds(shutdown)])
        try require(!LinuxRuntime.isJITEnabled && !LinuxRuntime.isJITPrepared, "JIT state changed")
        emit("vmm_poc", ["route": "original_VMM", "jit_enabled": false, "jit_prepared": false,
             "product_acceptance": false, "physical_device_acceptance": false, "distribution_allowed": false,
             "license_accepted": false, "security_accepted": false, "performance_comparison": false,
             "automatic_replay": false, "rootfs_kernel_package_manager_integration": false])
    }

    // The workload and phase boundaries are the existing native benchmark's.
    // Only the original kernel route and its authenticated prepare inputs differ.
    static func prepareBenchmark(_ args: [String]) async throws {
        try require(args.count == 5, "prepare requires ROOTFS_ARCHIVE KERNEL_APK NEW_TEMPLATE_DIRECTORY")
        let archive = URL(fileURLWithPath: args[2])
        let apk = URL(fileURLWithPath: args[3])
        let root = URL(fileURLWithPath: args[4], isDirectory: true)
        try require(!FileManager.default.fileExists(atPath: root.path), "prepare template must be new")
        let rootfsHash = digest(try Data(contentsOf: archive))
        let apkHash = digest(try Data(contentsOf: apk))
        try require(rootfsHash == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "rootfs identity differs")
        try require(apkHash == "367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad", "signed kernel APK identity differs")
        let started = ContinuousClock.now
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        _ = try await builder.addPackage(at: apk) { _ in }
        try await builder.finish()
        try require(try LinuxRootImage.installedKernels(at: root) == [kernelRelease], "installed release differs")
        let image = try LinuxRootImage.contents(of: "/boot/vmlinuz-virt", at: root)
        try require(image.map(digest) == "d2d937d4a37ba0684f91a39432440c29e750eff4057fafe17985388820a114ea", "imported image differs")
        let origin = ["rootfs_sha256": rootfsHash, "kernel_apk_sha256": apkHash,
                      "upstream_revision": "12384d711b95fce50da5ec43acba78e3be45c0b6",
                      "kernel_release": kernelRelease, "purpose": "prepare-only VMM template; clone before each invocation"]
        try JSONSerialization.data(withJSONObject: origin, options: [.sortedKeys]).write(
            to: root.appendingPathComponent(".hanlin-benchmark-origin.json"), options: .withoutOverwriting)
        emit("benchmark_prepare", ["rootfs_sha256": rootfsHash, "kernel_apk_sha256": apkHash,
             "kernel_release": kernelRelease, "seconds": seconds(started), "runtime_started": false])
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
        try require(LinuxRootImage.isInstalled(at: root), "benchmark root must be prepared")
        let originBytes = try Data(contentsOf: root.appendingPathComponent(".hanlin-benchmark-origin.json"))
        let origin = try JSONSerialization.jsonObject(with: originBytes) as? [String: String]
        try require(origin?["rootfs_sha256"] == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672" &&
                    origin?["kernel_apk_sha256"] == "367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad" &&
                    origin?["upstream_revision"] == "12384d711b95fce50da5ec43acba78e3be45c0b6" &&
                    origin?["kernel_release"] == kernelRelease, "VMM benchmark origin mismatch")
        try require(!FileManager.default.fileExists(atPath: root.appendingPathComponent(".preboot_snapshot").path),
                    "benchmark must not inherit a prior runtime snapshot")
        try Data(UUID().uuidString.utf8).write(to: root.appendingPathComponent(".hanlin-benchmark-used"), options: .withoutOverwriting)
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "benchmark JIT invariant")
        let totalStarted = ContinuousClock.now
        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .release(kernelRelease), hostname: "hanlin-linux-benchmark",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false],
            blocksDevicePairing: false
        )) { _ in }
        let bootSeconds = seconds(bootStarted)
        var shutDown = false
        defer { if !shutDown { runtime.shutdown() } }
        let setupStarted = ContinuousClock.now
        let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
        defer { terminal.close() }
        let output = Bytes()
        let reader = Task { for await chunk in terminal.output { try await output.append(chunk) } }
        let setupSeconds = seconds(setupStarted)
        let processStarted = ContinuousClock.now
        let process = try await runtime.spawn(.init(
            executablePath: "/bin/sh", arguments: ["-c", script],
            environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"],
            workingDirectory: "/", standardOutput: .terminal(terminal), standardError: .terminal(terminal)
        ))
        let termination = await process.termination
        let processSeconds = seconds(processStarted)
        let drainStarted = ContinuousClock.now
        while String(decoding: await output.snapshot(), as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n") != expected && seconds(drainStarted) < 2 {
            try await Task.sleep(for: .milliseconds(1))
        }
        terminal.close()
        try await reader.value
        let raw = await output.snapshot()
        let normalized = String(decoding: raw, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        let drainSeconds = seconds(drainStarted)
        let shutdownStarted = ContinuousClock.now
        runtime.shutdown()
        shutDown = true
        let shutdownSeconds = seconds(shutdownStarted)
        let totalSeconds = seconds(totalStarted)
        let passed = termination == .exited(0) && normalized == expected && !LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled
        var values: [String: Any] = [
            "device_kind": "macOS_host_not_iOS", "kernel_mode": "vmm", "kernel_release": kernelRelease,
            "upstream_revision": "12384d711b95fce50da5ec43acba78e3be45c0b6",
            "rootfs_sha256": origin?["rootfs_sha256"] ?? "", "kernel_apk_sha256": origin?["kernel_apk_sha256"] ?? "",
            "script_sha256": digest(scriptBytes), "expected_output_sha256": digest(expectedBytes),
            "output_raw_base64": raw.base64EncodedString(), "output_raw_sha256": digest(raw),
            "output_normalized_lf": normalized, "output_normalized_sha256": digest(Data(normalized.utf8)),
            "streams": "combined_pty", "output_normalization": "CRLF to LF only", "termination": String(describing: termination),
            "jit_enabled": LinuxRuntime.isJITEnabled, "jit_prepared": LinuxRuntime.isJITPrepared,
            "boot_seconds": bootSeconds, "terminal_setup_seconds": setupSeconds,
            "process_seconds": processSeconds, "output_drain_seconds": drainSeconds,
            "shutdown_seconds": shutdownSeconds, "total_runtime_seconds": totalSeconds,
            "total_scope": "boot through shutdown; excludes image preparation, clone, process launch and JSON serialization",
            "fixed_drain_delay_seconds": 0, "drain_poll_interval_seconds": 0.001, "drain_limit_seconds": 2,
            "unique_writable_root_claimed": true, "blocks_device_pairing": false,
            "fixture_port_forwarding_enabled": false, "fixture_port": 38465, "network_confinement_proven": false]
        switch termination {
        case .exited(let code): values["guest_exit_status"] = Int(code)
        case .signaled(let signal): values["guest_signal"] = Int(signal.rawValue)
        }
        emit("benchmark", values, status: passed ? "passed" : "failed")
        try require(passed, "benchmark output/exit/JIT invariant failed")
    }
}
