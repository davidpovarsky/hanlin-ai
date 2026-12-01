import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Actual embedded Apple host bindings", .serialized)
struct HanlinEmbeddedAppleBindingTests {
    @Test func originalPythonAndJavaScriptCoreReachNativeCatalogWithIndependentReceipts() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "apple-native-bindings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = RuntimeFileLayout(root: root)
        try layout.prepareIfNeeded()
        let jobs = RuntimeJobStore(fileLayout: layout)
        let jsc = JavaScriptCoreRuntimeService(fileLayout: layout, jobs: jobs)
        let python = PythonRuntimeService(fileLayout: layout, jobs: jobs)
        let jsRequest = RuntimeExecutionRequest(
            source: "apple.catalog({family:'system'})[0].operationID", workspace: root)
        let pyRequest = RuntimeExecutionRequest(
            source: "from hanlin import apple\n__hanlin_result__ = apple.catalog({'family':'system'})[0]['operationID']",
            workspace: root)
        let jsContext = HanlinHostCallContext.forAgent(isFreeCode: true)
        let pyContext = HanlinHostCallContext.forAgent(isFreeCode: true)
        async let js = HanlinHostCallContext.$current.withValue(jsContext) { try await jsc.execute(jsRequest) }
        async let py = HanlinHostCallContext.$current.withValue(pyContext) { try await python.execute(pyRequest) }
        let outputs = try await [js, py]
        for output in outputs {
            #expect(output.exitCode == 0, "\(output.stderr)")
            #expect(output.value == .string("system.information"))
        }
        for (request, kind) in [(jsRequest, RuntimeKind.javaScriptCore), (pyRequest, .localPython)] {
            let commands = jobs.directory(id: request.id, kind: kind).appending(path: "commands")
            let calls = try FileManager.default.contentsOfDirectory(at: commands, includingPropertiesForKeys: nil)
            #expect(calls.count == 1)
            let call = try #require(calls.first)
            let intent = try #require(JSONSerialization.jsonObject(
                with: Data(contentsOf: call.appending(path: "request.json"))) as? [String: Any])
            #expect(intent["parentExecutionID"] as? String == request.id.uuidString.lowercased())
            let receipt = try #require(JSONSerialization.jsonObject(
                with: Data(contentsOf: call.appending(path: "response.json"))) as? [String: Any])
            #expect(receipt["exitCode"] as? Int == 0)
            #expect(FileManager.default.fileExists(atPath: call.appending(path: "apple-stdout.json").path))
        }
    }

    @Test func retainedPythonAppleObjectCannotAdoptTheNextJobsAuthority() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "apple-python-owner-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = RuntimeFileLayout(root: root)
        try layout.prepareIfNeeded()
        let python = PythonRuntimeService(fileLayout: layout)
        let key = "_hanlin_retained_apple_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let first = try await HanlinHostCallContext.$current.withValue(.forAgent(isFreeCode: true)) {
            try await python.execute(.init(source:
                "import builtins\nsetattr(builtins, '\(key)', apple)\nprint('retained original owner')", workspace: root))
        }
        #expect(first.exitCode == 0)
        let secondRoot = root.appending(path: "independent-store")
        let secondLayout = RuntimeFileLayout(root: secondRoot)
        try secondLayout.prepareIfNeeded()
        let nextOwner = PythonRuntimeService(fileLayout: secondLayout)
        let second = try await HanlinHostCallContext.$current.withValue(.forAgent(isFreeCode: true)) {
            try await nextOwner.execute(.init(id: first.executionID, source:
                """
                import builtins
                print(apple.catalog({'family':'system'})[0]['operationID'])
                try:
                    getattr(builtins, '\(key)').catalog({'family':'system'})
                finally:
                    delattr(builtins, '\(key)')
                """, workspace: secondRoot))
        }
        #expect(second.exitCode == 1)
        #expect(second.stdout.contains("system.information"))
        #expect(second.stderr.contains("original Python job was cancelled"))
    }

    @Test func duplicateLivePythonIdentityCannotReplaceAnExistingOwner() throws {
        let id = UUID()
        try PythonRuntimeBridge.register(id: id)
        defer { PythonRuntimeBridge.unregister(id: id) }
        #expect(throws: RuntimeCoreError.self) { try PythonRuntimeBridge.register(id: id) }
    }

    @Test func nativeResponseSurvivesFailureToPersistItsCommandReceipt() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "apple-receipt-failure-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = RuntimeFileLayout(root: root)
        try layout.prepareIfNeeded()
        let directory = root.appending(path: "receipt")
        try FileManager.default.createDirectory(at: directory.appending(path: "apple-stdout.json"),
                                                withIntermediateDirectories: true)
        let id = UUID()
        let dispatcher = RuntimeCommandDispatcher(fileLayout: layout, python: nil, shell: nil)
        do {
            _ = try await dispatcher.invokeApple(operation: "apple.invoke",
                payloadJSON: #"{"operationID":"system.information","parameters":{},"schemaRevision":1}"#,
                context: .forAgent(isFreeCode: true), directory: directory, executionID: id)
            Issue.record("A native receipt unexpectedly replaced a directory.")
        } catch let error as RuntimeNativeReceiptPersistenceError {
            #expect(error.executionID == id)
            #expect(error.receiptDirectory == directory.path)
            #expect((try JSONSerialization.jsonObject(with: Data(error.nativeResponseJSON.utf8))) is [String: Any])
            #expect(error.localizedDescription.contains("Do not repeat it automatically"))
            #expect(error.localizedDescription.contains(error.nativeResponseJSON))
        }
    }

    @Test func unattachedJSCAndPythonRejectNativeExecutionWithoutInventingAResult() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "apple-unattached-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = RuntimeFileLayout(root: root)
        try layout.prepareIfNeeded()
        let js = try await JavaScriptCoreRuntimeService(fileLayout: layout).execute(
            .init(source: "apple.invoke('system.information')", workspace: root))
        let py = try await PythonRuntimeService(fileLayout: layout).execute(
            .init(source: "apple.invoke('system.information')", workspace: root))
        for result in [js, py] {
            #expect(result.exitCode == 1)
            #expect(result.stderr.contains("original live host execution context"))
        }
    }

    @Test func nonfiniteJSAndPythonInputsFailBeforeNativeIntentIsRecorded() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "apple-json-boundary-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = RuntimeFileLayout(root: root)
        try layout.prepareIfNeeded()
        let jobs = RuntimeJobStore(fileLayout: layout)
        let context = HanlinHostCallContext.forAgent(isFreeCode: true)
        let js = try await HanlinHostCallContext.$current.withValue(context) {
            try await JavaScriptCoreRuntimeService(fileLayout: layout, jobs: jobs).execute(
                .init(source: "apple.invoke('notifications.schedule',{trigger:{kind:'timeInterval',seconds:NaN}})", workspace: root))
        }
        let py = try await HanlinHostCallContext.$current.withValue(context) {
            try await PythonRuntimeService(fileLayout: layout, jobs: jobs).execute(
                .init(source: "apple.invoke('notifications.schedule',{'trigger':{'kind':'timeInterval','seconds':float('nan')}})", workspace: root))
        }
        for (result, kind) in [(js, RuntimeKind.javaScriptCore), (py, .localPython)] {
            #expect(result.exitCode == 1)
            #expect(!FileManager.default.fileExists(atPath:
                jobs.directory(id: result.executionID, kind: kind).appending(path: "commands").path))
        }
    }
}
