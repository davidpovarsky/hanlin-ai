import Foundation

// Test-only Swipterm API boundaries. No Swipterm module, C bridge, guest,
// framework binary, runtime boot, filesystem mount, network or Simulator is used.
private actor Gate {
    private var open = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if open { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func signal() {
        guard !open else { return }
        open = true
        let current = waiters
        waiters.removeAll()
        for waiter in current { waiter.resume() }
    }
}

private final class Ledger: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Int] = [:]
    func add(_ name: String) { lock.withLock { values[name, default: 0] += 1 } }
    func count(_ name: String) -> Int { lock.withLock { values[name, default: 0] } }
}

private final class LinuxTerminal: @unchecked Sendable {
    struct Size: Sendable { let columns: UInt16; let rows: UInt16 }
    let ledger: Ledger
    let started = Gate()
    let finished = Gate()
    let stream: AsyncStream<Data>
    let continuation: AsyncStream<Data>.Continuation

    init(ledger: Ledger) {
        self.ledger = ledger
        let pair = AsyncStream<Data>.makeStream()
        stream = pair.stream
        continuation = pair.continuation
    }

    struct Output: AsyncSequence, Sendable {
        typealias Element = Data
        let terminal: LinuxTerminal
        struct AsyncIterator: AsyncIteratorProtocol {
            var iterator: AsyncStream<Data>.Iterator
            let terminal: LinuxTerminal
            mutating func next() async -> Data? {
                await terminal.started.signal()
                let item = await iterator.next()
                if item == nil {
                    terminal.ledger.add("reader_finished")
                    await terminal.finished.signal()
                }
                return item
            }
        }
        func makeAsyncIterator() -> AsyncIterator {
            AsyncIterator(iterator: terminal.stream.makeAsyncIterator(), terminal: terminal)
        }
    }

    var output: Output { Output(terminal: self) }
    func close() {
        ledger.add("terminal_closed")
        continuation.finish()
    }
}

private final class LinuxProcess: Sendable {
    enum Termination: Equatable, Sendable { case exited(Int32) }
    enum StandardIO: Sendable { case terminal(LinuxTerminal) }
    struct Configuration: Sendable {
        let executablePath: String
        let arguments: [String]
        let environment: [String: String]
        let standardOutput: StandardIO
        let standardError: StandardIO
    }
    let reachedTermination = Gate()
    let releaseTermination = Gate()
    let waitForRelease: Bool
    init(waitForRelease: Bool) { self.waitForRelease = waitForRelease }
    var termination: Termination {
        get async {
            await reachedTermination.signal()
            if waitForRelease { await releaseTermination.wait() }
            return .exited(7)
        }
    }
}

private enum FixtureFailure: Error, Equatable { case terminalCreation; case spawn }
private enum Mode: Sendable { case terminalCreationFailure; case spawnFailure; case spawnCancellation; case drainCancellation; case success }

private final class LinuxRuntime: @unchecked Sendable {
    let mode: Mode
    let ledger = Ledger()
    let terminal: LinuxTerminal
    let process: LinuxProcess
    init(mode: Mode) {
        self.mode = mode
        terminal = LinuxTerminal(ledger: ledger)
        process = LinuxProcess(waitForRelease: mode == .drainCancellation)
    }
    func makeTerminal(size: LinuxTerminal.Size) throws -> LinuxTerminal {
        ledger.add("make_terminal")
        if size.columns == 100 && size.rows == 24 { ledger.add("terminal_size_preserved") }
        if mode == .terminalCreationFailure { throw FixtureFailure.terminalCreation }
        return terminal
    }
    func spawn(_ configuration: LinuxProcess.Configuration) async throws -> LinuxProcess {
        ledger.add("spawn")
        // Force the actual Swift reader Task to enter before the controlled
        // failure; the baseline cannot pass merely because it was not scheduled.
        await terminal.started.wait()
        if configuration.executablePath == "/bin/sh"
            && configuration.arguments == ["-c", "fixture-command"]
            && configuration.environment == ["PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LANG": "C.UTF-8"] {
            ledger.add("command_configuration_preserved")
        }
        if case .terminal(let stdout) = configuration.standardOutput,
           case .terminal(let stderr) = configuration.standardError,
           stdout === terminal, stderr === terminal {
            ledger.add("terminal_identity_preserved")
        }
        if mode == .spawnFailure { throw FixtureFailure.spawn }
        if mode == .spawnCancellation { throw CancellationError() }
        terminal.continuation.yield(Data("FIXTURE_STDOUT\n".utf8))
        return process
    }
}

// ORIGINAL_HELPERS_INSERTION_POINT

@main
private struct CommandLifecycleFixture {
    static func exercise(_ name: String, _ mode: Mode) async -> [String: Any] {
        let runtime = LinuxRuntime(mode: mode)
        var returned: (LinuxProcess.Termination, String, Double)?
        var failure: (any Error)?
        do {
            if mode == .drainCancellation {
                let task = Task { try await command(runtime, "fixture-command") }
                await runtime.process.reachedTermination.wait()
                task.cancel()
                await runtime.process.releaseTermination.signal()
                returned = try await task.value
            } else {
                returned = try await command(runtime, "fixture-command")
            }
        } catch {
            failure = error
        }

        var failures: [String] = []
        if runtime.ledger.count("make_terminal") != 1 { failures.append("terminal creation count") }
        if runtime.ledger.count("terminal_size_preserved") != 1 { failures.append("terminal size changed") }
        let hasReader = mode != .terminalCreationFailure
        let expectedClose = hasReader ? 1 : 0
        let expectedFinished = hasReader ? 1 : 0
        let closedBeforeFixtureCleanup = runtime.ledger.count("terminal_closed")
        let finishedBeforeFixtureCleanup = runtime.ledger.count("reader_finished")
        if closedBeforeFixtureCleanup != expectedClose { failures.append("owned terminal was not closed exactly once before return") }
        if finishedBeforeFixtureCleanup != expectedFinished { failures.append("owned reader was not joined before return") }

        switch mode {
        case .terminalCreationFailure:
            if failure as? FixtureFailure != .terminalCreation { failures.append("terminal creation error changed") }
            if runtime.ledger.count("spawn") != 0 { failures.append("spawn attempted after terminal creation failure") }
        case .spawnFailure:
            if failure as? FixtureFailure != .spawn { failures.append("spawn error changed") }
        case .spawnCancellation, .drainCancellation:
            if !(failure is CancellationError) { failures.append("cancellation error changed") }
        case .success:
            if failure != nil || returned?.0 != .exited(7) || returned?.1 != "FIXTURE_STDOUT\n" || (returned?.2 ?? -1) < 0 {
                failures.append("successful result, nonzero exit or output changed")
            }
        }
        if hasReader {
            if runtime.ledger.count("command_configuration_preserved") != 1 { failures.append("command configuration changed") }
            if runtime.ledger.count("terminal_identity_preserved") != 1 { failures.append("terminal identity changed") }
        }

        // The known failing baseline is cleaned up by its own fixture before
        // the next case. This is separate from the behavior under assertion.
        let neededFixtureCleanup = hasReader && closedBeforeFixtureCleanup == 0
        if neededFixtureCleanup {
            runtime.terminal.close()
            await runtime.terminal.finished.wait()
        }

        return [
            "case": name,
            "passed": failures.isEmpty,
            "failures": failures,
            "terminal_close_count_before_fixture_cleanup": closedBeforeFixtureCleanup,
            "reader_finished_count_before_fixture_cleanup": finishedBeforeFixtureCleanup,
            "fixture_cleanup_needed": neededFixtureCleanup,
            "fixture_reader_finished_after_cleanup": runtime.ledger.count("reader_finished"),
            "original_error_kind": failure.map { String(reflecting: type(of: $0)) } ?? "none",
            "scope": "Real Swift Task control-flow with explicit synthetic Swipterm API boundaries; no engine acceptance"
        ]
    }

    static func main() async {
        var cases: [[String: Any]] = []
        for (name, mode): (String, Mode) in [
            ("terminal_creation_failure", .terminalCreationFailure),
            ("spawn_failure", .spawnFailure),
            ("spawn_cancellation", .spawnCancellation),
            ("drain_cancellation", .drainCancellation),
            ("successful_output_and_nonzero_exit", .success)
        ] {
            cases.append(await exercise(name, mode))
        }
        let passed = cases.filter { $0["passed"] as? Bool == true }.count
        let report: [String: Any] = [
            "scope": "Original command helper and real Swift Tasks, synthetic LinuxRuntime/terminal boundary",
            "cases": cases, "passed": passed, "failed": cases.count - passed,
            "engine_booted": false, "native_guest_checks_run": 0,
            "fixture_cleanup_complete": cases.allSatisfy {
                let expected = $0["case"] as? String == "terminal_creation_failure" ? 0 : 1
                return $0["fixture_reader_finished_after_cleanup"] as? Int == expected
            }
        ]
        let bytes = try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        FileHandle.standardOutput.write(bytes)
        FileHandle.standardOutput.write(Data([10]))
        exit(passed == cases.count ? 0 : 1)
    }
}
