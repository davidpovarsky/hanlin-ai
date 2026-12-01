import Foundation
import Testing
#if canImport(HanlinScriptWidgetOriginal)
@testable import HanlinScriptWidgetOriginal

@Suite("Original widget execution ownership")
struct HanlinOriginalWidgetSessionTests {
    @Test
    func concurrentNativeAndNetworkAdmissionsHaveNoProductQuota() throws {
        let session = ScriptWidgetExecutionSession()
        let records = WidgetSessionRecords()
        DispatchQueue.concurrentPerform(iterations: 256) { index in
            let data = session.registerDataQuery()
            let request = session.registerServiceNetworkRequest()
            let cancellation = session.registerCancellation { records.recordCancellation(index) }
            records.record(index, data: data, request: request, cancellation: cancellation)
        }
        #expect(records.accepted == 256)
        #expect(session.totalDataQueries == 256)
        #expect(session.totalNetworkRequests == 256)
        for record in records.values where record.index.isMultiple(of: 2) {
            session.completeServiceNetworkRequest(record.request!)
            session.completeCancellation(record.cancellation!)
        }
        session.cancel(.explicit)
        session.cancel(.timeout)
        #expect(records.cancelled == Set((0..<256).filter { !$0.isMultiple(of: 2) }))
        #expect(records.cancellationCalls == 128)
        #expect(!session.isActive && session.cancellation == .explicit)
        #expect(!session.registerDataQuery())
        #expect(session.registerServiceNetworkRequest() == nil)
        #expect(session.registerCancellation({}) == nil)
        #expect(session.totalDataQueries == 256 && session.totalNetworkRequests == 256)
    }

    @Test
    func actualURLSessionTaskOwnershipCountsOnceAndCancelsActiveTasks() throws {
        let session = ScriptWidgetExecutionSession()
        let configuration = URLSessionConfiguration.ephemeral
        let native = URLSession(configuration: configuration)
        defer { native.invalidateAndCancel() }
        let url = try #require(URL(string: "https://example.invalid/never-started"))
        // Tasks remain suspended. This test covers real URLSession task
        // ownership and cancellation, not a fabricated HTTP success or load test.
        let tasks = (0..<64).map { _ in native.dataTask(with: url) }
        for task in tasks { #expect(session.register(task)) }
        #expect(!session.register(tasks[0]), "Duplicate registration must not inflate accounting.")
        #expect(session.totalNetworkRequests == 64)
        session.complete(tasks[0])
        session.cancel(.superseded)
        for task in tasks.dropFirst() { #expect(task.state == .canceling || task.state == .completed) }
        #expect(tasks[0].state == .suspended)
        #expect(session.totalNetworkRequests == 64)
        #expect(!session.register(native.dataTask(with: url)))
    }

    @Test
    func nativeCancellationCanReenterAndCompleteItsOriginalLease() {
        let session = ScriptWidgetExecutionSession()
        let lease = ScriptWidgetQueryCancellation(session: session)
        let records = WidgetSessionRecords()
        let installed = lease.install {
            records.recordCancellation(1)
            #expect(!session.isActive)
            lease.complete()
            #expect(!session.registerDataQuery())
        }
        #expect(installed)
        session.cancel(.explicit)
        lease.complete()
        session.finish()
        #expect(records.cancellationCalls == 1)
    }

    @Test
    func completionBeforeLeaseInstallationDoesNotRegisterAnOrphan() {
        let session = ScriptWidgetExecutionSession()
        let lease = ScriptWidgetQueryCancellation(session: session)
        let records = WidgetSessionRecords()
        lease.complete()
        let installed = lease.install { records.recordCancellation(1) }
        #expect(!installed)
        session.cancel(.explicit)
        #expect(records.cancellationCalls == 0)
    }

    @Test @MainActor
    func consolePreservesCompleteLongUTF8EntriesBeyondFormerRetentionLimit() async {
        let logger = ScriptWidgetConsoleLogger()
        let long = String(repeating: "שלום👨‍👩‍👧‍👦", count: 2_000)
        for index in 0..<600 { logger.addLog("\(index):" + long) }
        let logs: [String] = await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume(returning: logger.logs) }
        }
        #expect(logs.count == 600)
        #expect(logs.first == "0:" + long)
        #expect(logs.last == "599:" + long)
    }
}

private final class WidgetSessionRecords: @unchecked Sendable {
    struct Record { let index: Int; let data: Bool; let request: UUID?; let cancellation: UUID? }
    private let lock = NSLock()
    private var entries: [Record] = []
    private var cancellations: [Int] = []
    var values: [Record] { lock.withLock { entries } }
    var accepted: Int { lock.withLock { entries.filter { $0.data && $0.request != nil && $0.cancellation != nil }.count } }
    var cancelled: Set<Int> { lock.withLock { Set(cancellations) } }
    var cancellationCalls: Int { lock.withLock { cancellations.count } }
    func record(_ index: Int, data: Bool, request: UUID?, cancellation: UUID?) {
        lock.withLock { entries.append(.init(index: index, data: data, request: request, cancellation: cancellation)) }
    }
    func recordCancellation(_ index: Int) { lock.withLock { cancellations.append(index) } }
}
#endif
