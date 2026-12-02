#if os(macOS)
import Foundation
import CSQLite
import Darwin
import HanlinHostContracts
import HanlinPersistenceAdapters
import Testing

extension HanlinSharedConversationStoreTests {
    func process(_ arguments: [String]) throws -> (Process, Pipe) {
        let binary = try #require(ProcessInfo.processInfo.environment["HANLIN_SHARED_STORE_PROCESS_HELPER"],
            "Set HANLIN_SHARED_STORE_PROCESS_HELPER to the actual built HanlinSharedStoreProcessProof executable.")
        #expect(FileManager.default.isExecutableFile(atPath: binary))
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments; process.standardOutput = output; process.standardError = output
        try process.run()
        return (process, output)
    }

    func finish(_ process: Process, output: Pipe, seconds: Int = 45) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while process.isRunning && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
            Issue.record("Owned process exceeded its bounded timeout")
        } else { process.waitUntilExit() }
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    @Test func separateOSProcessesAppendWithoutLostMessages() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID()
        _ = try await f.store.createConversation(id: id, title: "Multi-process", createdAt: .now)
        var jobs: [(Process, Pipe)] = []
        defer { for (process, _) in jobs where process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        for worker in 1...4 { jobs.append(try process(["writer", path.path, id.uuidString, String(worker), "20"])) }
        for (index, job) in jobs.enumerated() {
            let output = try await finish(job.0, output: job.1)
            #expect(job.0.terminationReason == .exit && job.0.terminationStatus == 0, "\(output)")
            #expect(output.contains("WRITER_PASS \(index + 1) 20"))
        }
        let page = try await f.store.messages(id, after: nil, limit: 200)
        #expect(page.messages.count == 80)
        #expect(Set(page.messages.map(\.id)).count == 80)
        #expect(Set(page.messages.map(\.text)) == Set((1...4).flatMap { worker in (0..<20).map { "worker-\(worker)-\($0)" } }))
        #expect(try await f.store.conversation(id)?.revision == 80)
        print("P1_A02_MULTIPROCESS writers=4 messages=80 distinct_processes=\(jobs.map { $0.0.processIdentifier })")
    }

    @Test func killedWriterRollsBackWholeTransactionAndFreshProcessCanContinue() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), marker = path.appendingPathComponent("crash-ready")
        _ = try await f.store.createConversation(id: id, title: "Crash", createdAt: .now)
        let job = try process(["crash", path.path, id.uuidString, "7", "120", marker.path])
        defer { if job.0.isRunning { kill(job.0.processIdentifier, SIGKILL) } }
        let deadline = ContinuousClock.now + .seconds(20)
        while !FileManager.default.fileExists(atPath: marker.path) && job.0.isRunning && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(FileManager.default.fileExists(atPath: marker.path))
        var witness: OpaquePointer?
        #expect(sqlite3_open_v2(path.appendingPathComponent("conversations.sqlite3").path, &witness,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK)
        defer { if let witness { sqlite3_close_v2(witness) } }
        var observedWriteLock = false
        while job.0.isRunning && ContinuousClock.now < deadline {
            let result = sqlite3_exec(witness, "BEGIN IMMEDIATE", nil, nil, nil)
            if result == SQLITE_BUSY || result == SQLITE_LOCKED { observedWriteLock = true; break }
            if result == SQLITE_OK { sqlite3_exec(witness, "ROLLBACK", nil, nil, nil) }
            else { Issue.record("Unexpected lock-witness SQLite result \(result)"); break }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(observedWriteLock, "The test must witness the real store's write transaction before killing its process")
        if job.0.isRunning { #expect(kill(job.0.processIdentifier, SIGKILL) == 0) }
        let output = try await finish(job.0, output: job.1)
        #expect(job.0.terminationReason == .uncaughtSignal, "\(output)")
        let reopened = try fixture(path)
        let snapshot = try #require(await reopened.store.conversation(id))
        let page = try await reopened.store.messages(id, after: nil, limit: 200)
        // A kill can race COMMIT. SQLite must expose the whole generation or none, never a prefix.
        #expect(snapshot.messageCount == 0 || snapshot.messageCount == 120)
        #expect(page.messages.count == snapshot.messageCount)
        #expect(snapshot.revision == (snapshot.messageCount == 0 ? 0 : 1))
        let next = try process(["writer", path.path, id.uuidString, "8", "1"])
        let nextOutput = try await finish(next.0, output: next.1)
        #expect(next.0.terminationReason == .exit && next.0.terminationStatus == 0, "\(nextOutput)")
        #expect(try await reopened.store.conversation(id)?.messageCount == snapshot.messageCount + 1)
        print("P1_A02_CRASH witnessed_lock=\(observedWriteLock) signal=\(job.0.terminationStatus) committed_messages=\(snapshot.messageCount)")
    }

    @Test func largeHistoryPagingRecordsActualBaselineAndMainActorProgress() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path)
        var baseline: [HanlinSharedConversationSummary] = []
        for index in 0..<3_000 {
            baseline.append(try await f.store.createConversation(id: UUID(), title: "Conversation \(index)",
                createdAt: Date(timeIntervalSince1970: Double(1_700_000_000 + index))))
        }
        let baselineData = try JSONEncoder().encode(baseline)
        let clock = ContinuousClock()
        let fullStart = clock.now
        let decoded = try JSONDecoder().decode([HanlinSharedConversationSummary].self, from: baselineData)
        let fullTime = fullStart.duration(to: clock.now)
        #expect(decoded.count == 3_000)
        let start = clock.now
        let first = try await f.store.history(.init(limit: 50))
        let pageTime = start.duration(to: clock.now)
        #expect(first.conversations.count == 50 && first.nextCursor != nil)
        let mainStart = clock.now
        let mainActorValue = await MainActor.run { Thread.isMainThread }
        let mainTime = mainStart.duration(to: clock.now)
        #expect(mainActorValue)
        var count = first.conversations.count, cursor = first.nextCursor, ids = Set(first.conversations.map(\.id))
        while let next = cursor {
            let page = try await f.store.history(.init(limit: 200, cursor: next))
            #expect(page.conversations.count <= 200)
            count += page.conversations.count
            for conversation in page.conversations { #expect(ids.insert(conversation.id).inserted) }
            cursor = page.nextCursor
        }
        #expect(count == 3_000)
        print("P1_A11_MEASURED histories=3000 page=50 legacy_json_bytes=\(baselineData.count) legacy_full_decode=\(fullTime) sqlite_page=\(pageTime) main_actor_roundtrip=\(mainTime)")
        // Measured component timing is reported, never promoted to physical-device/UI acceptance.
    }
}
#endif
