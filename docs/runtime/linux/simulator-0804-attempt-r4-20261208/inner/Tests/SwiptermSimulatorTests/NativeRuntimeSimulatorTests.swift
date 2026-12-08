import Foundation
import CryptoKit
import XCTest
import SwiptermKit
import SwiptermKernel

private enum SimulatorProbeError: Error { case failed(String) }
private actor SimulatorOutput {
    private var bytes = Data()
    func append(_ value: Data) { bytes.append(value) }
    func text() -> String { String(decoding: bytes, as: UTF8.self) }
}

@MainActor
final class NativeRuntimeSimulatorTests: XCTestCase {
    private var rows: [[String: Any]] = []

    private func record(_ check: String, _ status: String, _ details: [String: Any] = [:]) {
        var row = details
        row["check"] = check
        row["status"] = status
        row["platform"] = "iOS_Simulator_not_physical"
        row["at"] = ISO8601DateFormatter().string(from: Date())
        rows.append(row)
        if let data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            print("HANLIN_SIM_POC " + text)
        }
    }

    private func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw SimulatorProbeError.failed(message) }
    }

    private func seconds(_ start: ContinuousClock.Instant) -> Double {
        let duration = start.duration(to: .now).components
        return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
    }

    private func command(_ runtime: LinuxRuntime, _ script: String) async throws -> (LinuxProcess.Termination, String) {
        let terminal = try runtime.makeTerminal(size: .init(columns: 100, rows: 24))
        let output = SimulatorOutput()
        let reader = Task {
            for await bytes in terminal.output { await output.append(bytes) }
        }
        let process = try await runtime.spawn(.init(
            executablePath: "/bin/sh", arguments: ["-c", script],
            environment: ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"],
            standardOutput: .terminal(terminal), standardError: .terminal(terminal)
        ))
        let termination = await process.termination
        // Functional output collection only; no performance comparison uses this delay.
        try await Task.sleep(for: .milliseconds(100))
        terminal.close()
        await reader.value
        return (termination, await output.text())
    }

    func testOriginalJITlessNativeRuntime() async throws {
        executionTimeAllowance = 90
        defer {
            if let data = try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .prettyPrinted]) {
                let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                attachment.name = "hanlin-linux-simulator-functional-receipt"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
        do { try await scenario() }
        catch {
            record("simulator_poc", "failed", ["error": String(describing: error)])
            throw error
        }
    }

    private func scenario() async throws {
        #if !targetEnvironment(simulator)
        throw SimulatorProbeError.failed("this gate must execute in an iOS Simulator")
        #endif
        let archiveName = "alpine-minirootfs-3.25.0-aarch64.tar.gz"
        guard let archive = Bundle.module.url(forResource: archiveName, withExtension: nil) else {
            throw SimulatorProbeError.failed("verified rootfs resource is absent")
        }
        let archiveDigest = SHA256.hash(data: try Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
        try require(archiveDigest == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672", "rootfs SHA256 mismatch")
        record("rootfs_hash", "passed", ["sha256": archiveDigest])
        LinuxRuntime.isJITEnabled = false
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "JIT must be disabled and unprepared")
        record("jitless", "passed", ["enabled": false, "prepared": false])

        let owned = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-linux-simulator-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: owned, withIntermediateDirectories: true)
        let root = owned.appendingPathComponent("root", isDirectory: true)
        let started = ContinuousClock.now
        let builder = try LinuxRootImageBuilder(root: root)
        try await builder.add(.archive(at: archive)) { _ in }
        try await builder.finish()
        try require(LinuxRootImage.isInstalled(at: root), "rootfs installation missing")
        record("rootfs_install", "passed", ["seconds": seconds(started)])

        let bootStarted = ContinuousClock.now
        let runtime = try await LinuxRuntime.boot(.init(
            root: root, initMode: .managed, kernel: .native(.swipterm),
            hostname: "hanlin-linux-simulator-poc",
            forwarding: [LinuxPort(.tcp, 38465): false, LinuxPort(.udp, 38465): false]
        )) { _ in }
        defer { runtime.shutdown() }
        record("native_boot", "passed", ["seconds": seconds(bootStarted), "kernel_mode": "native"])

        let shell = try await command(runtime, "printf 'SIM_STDOUT\\n'; printf 'SIM_STDERR\\n' >&2; uname -r; exit 7")
        try require(shell.0 == .exited(7), "guest exit7 not preserved")
        try require(shell.1.contains("SIM_STDOUT") && shell.1.contains("SIM_STDERR") && shell.1.contains("6.12.120-swipterm"), "PTY output or kernel identity missing")
        record("process_pty_exit", "passed", ["termination": String(describing: shell.0), "output": shell.1, "streams": "combined_pty"])

        try await runtime.fileSystem.createDirectory("/tmp/hanlin-sim-poc", withIntermediateDirectories: true)
        let payload = Data("hanlin-owned-fixture-שלום".utf8)
        try await runtime.fileSystem.writeFile("/tmp/hanlin-sim-poc/unicode.txt", contents: payload)
        let recovered = try await runtime.fileSystem.contents(of: "/tmp/hanlin-sim-poc/unicode.txt")
        try require(recovered == payload, "Unicode file roundtrip mismatch")
        record("file_roundtrip", "passed", ["bytes": recovered.count])

        let fixture = owned.appendingPathComponent("host-fixture", isDirectory: true)
        try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: false)
        try Data("SIM_ALLOWED_FIXTURE\n".utf8).write(to: fixture.appendingPathComponent("allowed.txt"))
        let outside = owned.appendingPathComponent("outside-fixture.txt")
        try Data("SIM_OUTSIDE_FIXTURE\n".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: fixture.appendingPathComponent("escape-link"), withDestinationURL: outside)
        try await runtime.mount(fixture, at: "/mnt/host-fixture", readOnly: true)
        let boundary = try await command(runtime, """
        set -eu
        cat /mnt/host-fixture/allowed.txt
        if printf denied > /mnt/host-fixture/allowed.txt 2>/dev/null; then exit 21; fi
        if cat /mnt/host-fixture/escape-link 2>/dev/null; then exit 22; fi
        if cat /mnt/host-fixture/../outside-fixture.txt 2>/dev/null; then exit 23; fi
        printf 'SIM_BOUNDARY_OK\\n'
        """)
        try require(boundary.0 == .exited(0) && boundary.1.contains("SIM_BOUNDARY_OK"), "controlled mount boundary failed")
        record("host_mount_boundary", "passed", ["output": boundary.1])
        try await runtime.unmount(at: "/mnt/host-fixture")

        let process = try await runtime.spawn(.init(executablePath: "/bin/sleep", arguments: ["30"], environment: ["PATH": "/bin"]))
        let cancelStarted = ContinuousClock.now
        try process.send(.kill)
        let termination = await process.termination
        try require(termination == .signaled(.kill), "SIGKILL termination missing")
        record("cancel_process", "passed", ["termination": String(describing: termination), "seconds": seconds(cancelStarted), "mechanism": "upstream_process_signal"])

        runtime.suspend()
        runtime.resume()
        let resumed = try await command(runtime, "printf 'SIM_RESUMED_OK\\n'")
        try require(resumed.0 == .exited(0) && resumed.1.contains("SIM_RESUMED_OK"), "suspend/resume failed")
        record("suspend_resume", "passed")
        let stopStarted = ContinuousClock.now
        runtime.shutdown()
        record("shutdown", "passed", ["seconds": seconds(stopStarted)])
        try require(!LinuxRuntime.isJITPrepared && !LinuxRuntime.isJITEnabled, "JIT state changed")
        record("simulator_poc", "passed", ["physical_device_acceptance": false, "production_integration": false, "g0_accepted": false, "g1_accepted": false])
    }
}
