import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
private final class WorkspaceBridgeAuthority {
    let context: HanlinHostCallContext
    var active = true
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        return context
    }
}

@Suite("Original workspace host bridges", .serialized)
@MainActor
struct HanlinWorkspaceHostBridgeTests {
    private func fixture() throws -> (HanlinHostSession, WorkspaceBridgeAuthority, ToolResultStore, HanlinAgentWorkspaceAccess) {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "workspace-bridge-tests", account: UUID().uuidString,
                workspace: "native", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let store = ToolResultStore(workspace: try #require(context.agentWorkspace))
        let authority = WorkspaceBridgeAuthority(context)
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { try authority.resolve() }
        return (session, authority, store, access)
    }

    @Test func realEmbeddedPythonAndJSCMutateOneOriginalStoreThroughIndependentReceipts() async throws {
        let (session, _, store, access) = try fixture()
        let root = FileManager.default.temporaryDirectory.appending(path: "workspace-embedded-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: store.directory) }
        let layout = RuntimeFileLayout(root: root); try layout.prepareIfNeeded()
        let jobs = RuntimeJobStore(fileLayout: layout)
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true,
            isFreeCode: true, agentWorkspaceAccess: access)
        let jsc = JavaScriptCoreRuntimeService(fileLayout: layout, jobs: jobs)
        let python = PythonRuntimeService(fileLayout: layout, jobs: jobs)
        let jsRequest = RuntimeExecutionRequest(source:
            "workspace.invoke({operation:'create',title:'JSC שלום',text:'JSC original bytes'}).result.referenceID", workspace: root)
        let pyRequest = RuntimeExecutionRequest(source:
            "from hanlin import workspace\n__hanlin_result__ = workspace.invoke({'operation':'create','title':'Python 🙂','text':'Python original bytes'})['result']['referenceID']", workspace: root)
        async let js = HanlinHostCallContext.$current.withValue(context) { try await jsc.execute(jsRequest) }
        async let py = HanlinHostCallContext.$current.withValue(context) { try await python.execute(pyRequest) }
        let outputs = try await [js, py]
        for output in outputs { #expect(output.exitCode == 0, "\(output.stderr)") }
        let artifacts = try access.artifacts()
        #expect(Set(artifacts.map(\.title)) == ["JSC שלום", "Python 🙂"])
        #expect(Set(artifacts.map(\.referenceID)).count == 2)
        for (request, kind) in [(jsRequest, RuntimeKind.javaScriptCore), (pyRequest, .localPython)] {
            let calls = try FileManager.default.contentsOfDirectory(
                at: jobs.directory(id: request.id, kind: kind).appending(path: "commands"), includingPropertiesForKeys: nil)
            #expect(calls.count == 1)
            let directory = try #require(calls.first)
            let intent = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appending(path: "request.json"))) as? [String: Any])
            #expect(intent["parentExecutionID"] as? String == request.id.uuidString.lowercased())
            #expect(intent["command"] as? String == "hanlin-host")
            let response = try JSONDecoder().decode(HanlinAgentWorkspaceResponse.self,
                from: Data(contentsOf: directory.appending(path: "host-stdout.json")))
            #expect(response.effectState == .confirmedCommitted)
        }
    }

    @Test func swiftExpoAndNativeScriptUseTheIssuedHandleAndCannotKeepRevokedAuthority() async throws {
        let (session, authority, store, access) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let app = try HanlinAppID(validating: "workspace-fixture-\(UUID().uuidString.lowercased())")
        let swift = SwiftMiniAppHostServicesAdapter(appID: app, agentWorkspaceAccess: access)
        let expo = ExpoHostServicesAdapter(appID: app, grantedCapabilities: [], agentWorkspaceAccess: access)
        let native = NativeScriptHostServicesAdapter(appID: app, grantedCapabilities: [], agentWorkspaceAccess: access)
        let made = try await swift.invokeWorkspace(payloadJSON: #"{"operation":"create","title":"Original","text":"shared original bytes"}"#)
        let create = try JSONDecoder().decode(HanlinAgentWorkspaceResponse.self, from: Data(made.utf8))
        #expect(create.effectState == .confirmedCommitted)
        let listed = try await expo.invoke(operation: "agent.workspace", payloadJSON: #"{"operation":"list"}"#)
        #expect(listed.contains("Original"))
        let nativeListed: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "agent.workspace", capability: "agent.workspace",
                payloadJSON: #"{"operation":"list"}"#) { response, error in
                if let response { continuation.resume(returning: response) }
                else { continuation.resume(throwing: NSError(domain: "NativeScriptWorkspaceFixture", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "No original response"])) }
            }
        }
        #expect(nativeListed.contains("Original"))
        #expect(try access.artifacts().count == 1)
        authority.active = false
        do { _ = try await expo.invoke(operation: "agent.workspace", payloadJSON: #"{"operation":"list"}"#)
            Issue.record("A retained MiniApp acquired a revoked workspace") }
        catch HanlinHostError.staleContext {}
        authority.active = true
        let foreign = HanlinHostSession(conversationID: UUID(), context: session.context)
        let mismatched = HanlinHostCallContext.forAgent(session: foreign, profileID: nil, temporary: true,
            agentWorkspaceAccess: access)
        do { _ = try await HanlinHostServicesBroker.shared.invokeHost(operation: "agent.workspace",
            payloadJSON: #"{"operation":"list"}"#, context: mismatched)
            Issue.record("A foreign original execution adopted the issued handle") }
        catch is HanlinHostServiceError {}
    }
}
