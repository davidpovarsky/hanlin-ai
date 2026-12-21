import Foundation
import Testing
#if canImport(HanlinScriptWidgetOriginal)
import HanlinPlatformContracts
import JavaScriptCore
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
    @Test
    func originalSettingsAreLazyAndReadOnlyWithoutLosingXMLSessionLimits() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HanlinWidgetSettings-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let context = try #require(JSContext())
        let manifest = Data("""
        {
          "formatVersion": 2, "id": "local.settingsregression", "name": "Settings regression",
          "version": "1.0.0", "runtimeVersion": "1.0", "minimumRuntimeVersion": "1.7",
          "entry": "main.jsx", "supportedFamilies": ["systemSmall"],
          "permissions": ["storage"], "networkDomains": [],
          "settings": [
            {"key": "greeting", "type": "text", "title": "Greeting", "default": "Default"},
            {"key": "enabled", "type": "toggle", "title": "Enabled", "default": true},
            {"key": "home", "type": "place", "title": "Home"}
          ]
        }
        """.utf8)
        let session = try HanlinOriginalScriptWidgetSession(
            context: context, root: root, identity: UUID().uuidString,
            preparedJavaScript: "void 0;", files: ["widget.json": manifest],
            values: ["settings.v1": ["formatVersion": 1, "values": ["greeting": "Before installation"]]],
            environment: [:], isUserInitiatedAction: false,
            limits: HanlinScriptExecutionLimits(maximumSourceBytes: 64))
        defer { session.finish() }
        try session.onJavaScriptQueue {
            session.installAPIs()
            #expect(context.exception == nil)
            #expect(HanlinOriginalScriptWidgetSession.globalAPIs.contains("$settings"))
            #expect(HanlinOriginalScriptWidgetSession.globalAPIs.contains("$bluetooth"))
            #expect(context.evaluateScript("typeof $bluetooth !== 'undefined'")?.toBool() == true)
            #expect(context.evaluateScript("""
                (function () {
                  const descriptor = Object.getOwnPropertyDescriptor(globalThis, "$settings");
                  return !!descriptor && typeof descriptor.get === "function" &&
                    descriptor.set === undefined && !descriptor.configurable && !descriptor.enumerable;
                })()
                """)?.toBool() == true)

            // The original namespaced record changes before first access, so
            // resolving eagerly during installAPIs would return the wrong value.
            try session.setValue([
                "formatVersion": 1,
                "values": [
                    "greeting": "After installation שלום",
                    "enabled": "not a toggle",
                    "home": ["name": "Home", "latitude": 31.5, "longitude": 35.0],
                    "undeclared": "must not escape"
                ]
            ], forKey: "settings.v1")
            let settings = try #require(context.evaluateScript("$settings"))
            try #require(settings.isObject)
            #expect(settings.forProperty("greeting")?.toString() == "After installation שלום")
            #expect(settings.forProperty("enabled")?.toBool() == true)
            #expect(settings.forProperty("home")?.forProperty("latitude")?.toDouble() == 31.5)
            #expect(settings.forProperty("undeclared")?.isUndefined == true)
            #expect(context.evaluateScript("""
                Object.isFrozen($settings) && Object.isFrozen($settings.home) &&
                !Object.prototype.hasOwnProperty.call(globalThis, "$settings_resolve")
                """)?.toBool() == true)
            #expect(context.evaluateScript("""
                (function () {
                  "use strict";
                  try { $settings.greeting = "mutated"; return false; }
                  catch (error) { return error instanceof TypeError; }
                })()
                """)?.toBool() == true)
            try session.setValue(["formatVersion": 1, "values": ["greeting": "Later record"]],
                                 forKey: "settings.v1")
            #expect(context.evaluateScript("$settings.greeting")?.toString() == "After installation שלום")

            #expect(context.evaluateScript("JSON.parse($xml_parse('<root/>')).ok")?.toBool() == true)
            let oversizedXML = try #require(context.evaluateScript(
                "JSON.parse($xml_parse('<root>' + 'x'.repeat(64) + '</root>'))"))
            #expect(oversizedXML.forProperty("ok")?.toBool() == false)
            #expect(oversizedXML.forProperty("error")?.toString() ==
                    "XML exceeds the caller-selected source byte limit")
            #expect(context.exception == nil)
        }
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
