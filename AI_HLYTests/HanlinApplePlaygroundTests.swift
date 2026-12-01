import Foundation
import Testing
import HanlinPlatformContracts
import HanlinHostContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
@Suite("Original Apple API playground contracts and retained sources")
struct HanlinApplePlaygroundTests {
    @Test func profileScopeIsCapturedWithoutImpersonatingAnAgentRun() throws {
        var profile = HanlinAgentProfile(name: "Scope fixture",
            model: .init(provider: "fixture", modelID: "fixture"))
        profile.freeAPIAccess = false
        profile.appleOperationIDs = ["system.information"]
        let scope = try ApplePlaygroundScope(profile: profile)
        let catalog = try scope.context(workspaceIdentifier: "fixture-workspace", userGesture: false)
        let run = try scope.context(workspaceIdentifier: "fixture-workspace", userGesture: true)
        #expect(catalog.origin == .nativeModule && run.origin == .nativeModule)
        #expect(catalog.storageScope == .system && run.storageScope == .system)
        #expect(!catalog.canPresentUI && !catalog.userGesturePresent)
        #expect(run.canPresentUI && run.userGesturePresent)
        #expect(!run.allowsAppleAPI && !run.allowsAppleFreeCode)
        #expect(run.appleOperationIDs == ["system.information"])
        #expect(catalog.appSessionID == run.appSessionID)
        #expect(catalog.runtimeSessionID != run.runtimeSessionID)
        #expect(run.appID == nil && run.installedPackageID == nil)
        profile.freeAPIAccess = true
        #expect(!scope.freeAPI)
    }

    @Test func parameterDefaultsDoNotInventRequiredNotificationIdentityOrContent() throws {
        let operation = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "notifications.schedule"))
        let source = try ApplePlaygroundSource.defaultParameters(for: operation)
        guard case .object(let parameters) = try ApplePlaygroundSource.parameters(source) else {
            Issue.record("Expected object parameters"); return
        }
        #expect(parameters["id"] == nil && parameters["title"] == nil && parameters["trigger"] == nil)
        #expect(parameters["silent"] == .bool(false))
    }

    @Test func sourceUsesEachOriginalRuntimeAPIAndQuotesPythonJSONAsData() throws {
        let operation = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "system.information"))
        let node = try ApplePlaygroundSource.snippet(for: operation, consumer: .node, parameters: "{}")
        let typescript = try ApplePlaygroundSource.snippet(for: operation, consumer: .typeScript, parameters: "{}")
        #expect(node == typescript && node.contains("from 'hanlin:runtime'") && node.contains("await apple.invoke("))
        let jsc = try ApplePlaygroundSource.snippet(for: operation, consumer: .javaScriptCore, parameters: "{}")
        #expect(jsc.contains("apple.invoke(") && !jsc.contains("await ") && !jsc.contains("import "))
        let python = try ApplePlaygroundSource.snippet(for: operation, consumer: .python,
            parameters: #"{"text":"שלום \"quoted\"\nline","enabled":true,"missing":null}"#)
        #expect(python.contains("from hanlin import apple") && python.contains("json.loads("))
        #expect(python.contains("schema_revision=1") && !python.contains("parameters = {"))
        let expo = try ApplePlaygroundSource.snippet(for: operation, consumer: .expo, parameters: "{}")
        let nativeScript = try ApplePlaygroundSource.snippet(for: operation, consumer: .nativeScript, parameters: "{}")
        #expect(expo.contains("from '@hanlin/expo-ui'") && expo.contains("hostServices.apple.invoke"))
        #expect(nativeScript.contains("from '@hanlin/host-services'") && nativeScript.contains("createHostServices()"))
        let swift = try ApplePlaygroundSource.snippet(for: operation, consumer: .swift, parameters: "{}")
        #expect(swift == operation.examples.first(where: { $0.consumer == "swift" && $0.language == "swift" })?.code)
    }

    @Test func parametersRejectNonObjectsMalformedJSONAndNonfiniteValues() throws {
        for source in ["[]", "null", "true", "123", #"{"x":NaN}"#, #"{"x":1e999}"#] {
            #expect(throws: (any Error).self) { try ApplePlaygroundSource.parameters(source) }
        }
    }

    @Test func sharedWorkspacePreservesAnotherWritersBytesAndListsRecoveredDrafts() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let workspace = try MiniAppsDeveloperWorkspace(root: root.appending(path: "developer-playground-fixture"))
        try workspace.createFile("main.ts", text: "export const original = 1;")
        let opened = try workspace.read("main.ts")
        try Data("export const otherWindow = 2;".utf8).write(to: workspace.url(for: "main.ts"))
        #expect(throws: MiniAppsDeveloperWorkspace.Failure.changedOnDisk) {
            try workspace.save("export const myDraft = 3;", document: opened)
        }
        try workspace.createFile("RecoveredDrafts/draft.ts", text: "export const myDraft = 3;")
        let files = try ApplePlaygroundSavedSource.list(in: root)
        #expect(files.count == 2)
        let current = try #require(files.first { $0.relativePath == "main.ts" })
        let draft = try #require(files.first { $0.relativePath == "RecoveredDrafts/draft.ts" })
        #expect(try current.read() == "export const otherWindow = 2;")
        #expect(try draft.read() == "export const myDraft = 3;")
        #expect(current.consumer == .typeScript && draft.consumer == .typeScript)
    }

    @Test func reusedCompletionPrefixKeepsUTF16AndMixedLanguageSelection() {
        let source = "🙂 שלום apple.catal" as NSString
        let range = MiniAppsEditorInspection.completionPrefixRange(in: source, at: source.length)
        #expect(source.substring(with: range) == "catal")
        let invalid = MiniAppsEditorInspection.completionPrefixRange(in: source, at: -1)
        #expect(invalid == NSRange(location: 0, length: 0))
        let beyond = MiniAppsEditorInspection.completionPrefixRange(in: source, at: Int.max)
        #expect(beyond == range)
    }

    @Test func cancellationRequestNeverReplacesAnActualCompletedReceipt() {
        let run = ApplePlaygroundRun(id: UUID(), consumer: .native, operationID: "notifications.schedule",
            sourcePath: "Runs/request/parameters.json", source: "{}")
        run.requestCancellation()
        #expect(run.state == .cancellationRequested && run.completedAt == nil)
        run.finish(.completed, output: #"{"meaning":"acceptedBySystem","committed":true}"#)
        run.requestCancellation()
        #expect(run.state == .completed && run.completedAt != nil)
        #expect(run.output.contains("acceptedBySystem"))
        let compile = ApplePlaygroundRun(id: UUID(), consumer: .typeScript,
            operationID: nil, sourcePath: "Runs/request/main.ts", source: "export const x = 1;")
        compile.finish(.validated, output: #"{"succeeded":true}"#)
        #expect(compile.state == .validated && compile.runtimeResult == nil)
    }
}
