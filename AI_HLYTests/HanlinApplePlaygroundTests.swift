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

    @Test func retainedReceiptReopensItsExactSourceAsANewEditableCopy() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try retainRun(in: workspace)
        let saved = try #require(try ApplePlaygroundSavedRun.list(in: root).first)
        let contents = try saved.read()
        #expect(contents.receipt.requestID == original.id)
        #expect(contents.receipt.state == .completed)
        #expect(contents.receipt.output == original.output)
        #expect(contents.source == "export default 'retained source';")
        #expect(contents.receiptText == (try workspace.read(saved.directory + "/receipt.json").text))

        let scope = try ApplePlaygroundScope()
        let copy = HanlinApplePlaygroundSession(descriptor: nil, scope: scope,
            consumer: .node, importedSource: contents.source)
        copy.prepare()
        let copiedWorkspace = try #require(copy.workspace)
        defer { try? FileManager.default.removeItem(at: copiedWorkspace.root) }
        #expect(copy.runs.isEmpty && copy.scope.appSessionID == scope.appSessionID)
        #expect(copy.workspaceIdentifier != saved.workspaceName)
        #expect(copy.source == contents.source)
        copy.updateSource("export default 'new draft';")
        try copy.save()
        #expect(try saved.read().source == contents.source)
    }

    @Test func retainedHistoryReportsMissingAndCorruptReceiptsWithoutHidingValidRuns() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let valid = try retainRun(in: workspace)
        let missingID = UUID(), corruptID = UUID()
        let missing = "Runs/" + missingID.uuidString.lowercased()
        let corrupt = "Runs/" + corruptID.uuidString.lowercased()
        try workspace.createFile(missing + "/main-node.js", text: "unfinished source")
        try workspace.createFile(corrupt + "/receipt.json", text: "{invalid JSON")
        let history = try ApplePlaygroundSavedRun.list(in: root)
        #expect(history.count == 3)
        #expect(history.first { $0.receipt?.requestID == valid.id }?.failure == nil)
        let missingRun = try #require(history.first { $0.directory == missing })
        let corruptRun = try #require(history.first { $0.directory == corrupt })
        #expect(missingRun.receipt == nil && missingRun.failure != nil)
        #expect(corruptRun.receipt == nil && corruptRun.failure != nil)
        #expect(throws: ApplePlaygroundSavedRun.Failure.missingReceipt) { try missingRun.read() }
        #expect(throws: ApplePlaygroundSavedRun.Failure.invalidReceipt) { try corruptRun.read() }
    }

    @Test func retainedHistoryRejectsWrongRequestIdentityAndNonterminalReceipts() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        for field in ["requestID", "running", "cancellationRequested", "completedAt"] {
            let run = try retainRun(in: workspace)
            try replaceReceipt(run, in: workspace) { json in
                switch field {
                case "requestID": json["requestID"] = UUID().uuidString
                case "completedAt": json.removeValue(forKey: "completedAt")
                default: json["state"] = field
                }
            }
            let saved = try #require(try ApplePlaygroundSavedRun.list(in: root).first {
                $0.directory == "Runs/" + run.id.uuidString.lowercased()
            })
            #expect(saved.receipt == nil)
            #expect(throws: ApplePlaygroundSavedRun.Failure.invalidReceipt) { try saved.read() }
        }
        try workspace.createFile("Runs/not-a-uuid/receipt.json", text: "{}")
        let malformed = try #require(try ApplePlaygroundSavedRun.list(in: root).first { $0.directory == "Runs/not-a-uuid" })
        #expect(throws: ApplePlaygroundSavedRun.Failure.invalidReceipt) { try malformed.read() }
    }

    @Test func retainedHistoryRejectsSourcesOutsideTheirOwnRun() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let other = try retainRun(in: workspace)
        for path in [other.sourcePath, workspace.root.appending(path: other.sourcePath).path,
                     "Runs/PLACEHOLDER/../" + other.id.uuidString.lowercased() + "/main-node.js"] {
            let run = try retainRun(in: workspace)
            try replaceReceipt(run, in: workspace) { json in
                json["sourcePath"] = path.replacingOccurrences(of: "PLACEHOLDER", with: run.id.uuidString.lowercased())
            }
            let saved = try #require(try ApplePlaygroundSavedRun.list(in: root).first {
                $0.directory == "Runs/" + run.id.uuidString.lowercased()
            })
            #expect(saved.receipt == nil)
            #expect(throws: (any Error).self) { try saved.read() }
        }
    }

    @Test func retainedHistoryRevalidatesSourceHashWhenOpeningAListedRun() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = try retainRun(in: workspace)
        let saved = try #require(try ApplePlaygroundSavedRun.list(in: root).first)
        #expect(saved.receipt?.requestID == run.id)
        let source = try workspace.read(run.sourcePath)
        _ = try workspace.save("export default 'changed source';", document: source)
        #expect(throws: ApplePlaygroundSavedRun.Failure.sourceChanged) { try saved.read() }
        let refreshed = try #require(try ApplePlaygroundSavedRun.list(in: root).first)
        #expect(refreshed.receipt == nil && refreshed.failure != nil)
    }

    @Test func retainedHistoryRejectsMissingSourcesAndSymbolicLinks() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = try retainRun(in: workspace)
        let saved = try #require(try ApplePlaygroundSavedRun.list(in: root).first)
        let sourceURL = try workspace.url(for: run.sourcePath)
        try FileManager.default.removeItem(at: sourceURL)
        #expect(throws: ApplePlaygroundSavedRun.Failure.sourceUnavailable) { try saved.read() }
        let outside = root.appending(path: "outside.js")
        try Data("export default 'retained source';".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: sourceURL, withDestinationURL: outside)
        #expect(throws: MiniAppsDeveloperWorkspace.Failure.symbolicLink) { try saved.read() }
    }

    @Test func retainedCompletedMutationSurvivesLaterCancellationRequest() throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), sourcePath = "Runs/" + id.uuidString.lowercased() + "/parameters.json"
        let run = ApplePlaygroundRun(id: id, consumer: .native, operationID: "notifications.schedule",
            sourcePath: sourcePath, source: "{}")
        try workspace.createFile(sourcePath, text: "{}")
        run.finish(.completed, output: #"{"meaning":"acceptedBySystem","committed":true}"#)
        run.requestCancellation()
        try workspace.createFile("Runs/" + id.uuidString.lowercased() + "/receipt.json",
            text: ApplePlaygroundSource.json(run.receipt))
        let contents = try #require(try ApplePlaygroundSavedRun.list(in: root).first).read()
        #expect(contents.receipt.state == .completed && contents.receipt.completedAt != nil)
        #expect(contents.receipt.operationID == "notifications.schedule")
        #expect(contents.receipt.output == run.output && contents.source == "{}")
    }

    @Test(arguments: ["regularFile", "symbolicLink", "workspaceLink"])
    func partialHistoryKeepsOtherWorkspacesAndRecoversAfterAnExplicitRepair(_ failure: String) throws {
        let (root, workspace) = try historyWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let valid = try retainRun(in: workspace)
        let receiptURL = try workspace.url(for: "Runs/" + valid.id.uuidString.lowercased() + "/receipt.json")
        let originalReceipt = try Data(contentsOf: receiptURL)
        let originalSource = try workspace.read(valid.sourcePath).original

        let empty = try MiniAppsDeveloperWorkspace(root: root.appending(path: "developer-playground-empty"))
        let damaged = try MiniAppsDeveloperWorkspace(root: root.appending(path: "developer-playground-damaged"))
        let unavailable: URL
        if failure == "workspaceLink" {
            unavailable = damaged.root
            try FileManager.default.removeItem(at: unavailable)
        } else {
            unavailable = try damaged.url(for: "Runs")
        }
        let untouched = root.appending(path: "unrelated-original")
        try FileManager.default.createDirectory(at: untouched, withIntermediateDirectories: true)
        let marker = untouched.appending(path: "marker.txt")
        let markerBytes = Data("unrelated original bytes".utf8)
        try markerBytes.write(to: marker)
        let unrelatedLink = root.appending(path: "unrelated-link")
        try FileManager.default.createSymbolicLink(at: unrelatedLink, withDestinationURL: untouched)
        if failure == "regularFile" {
            try markerBytes.write(to: unavailable)
        } else {
            try FileManager.default.createSymbolicLink(at: unavailable, withDestinationURL: untouched)
        }

        let partial = try ApplePlaygroundSavedRun.scan(in: root)
        #expect(partial.runs.count == 1 && partial.failures.count == 1)
        #expect(!FileManager.default.fileExists(atPath: try empty.url(for: "Runs").path))
        #expect(partial.failures.first?.workspaceName == damaged.root.lastPathComponent)
        #expect(partial.failures.first?.message.isEmpty == false)
        #expect(partial.diagnostic?.contains(damaged.root.lastPathComponent) == true)
        let retained = try #require(partial.runs.first)
        #expect(retained.receipt?.requestID == valid.id && retained.failure == nil)
        #expect(try retained.read().receiptText == String(decoding: originalReceipt, as: UTF8.self))
        #expect(try Data(contentsOf: receiptURL) == originalReceipt)
        #expect(try workspace.read(valid.sourcePath).original == originalSource)
        #expect(try Data(contentsOf: marker) == markerBytes)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: unrelatedLink.path) == untouched.path)
        if failure == "regularFile" {
            #expect(try Data(contentsOf: unavailable) == markerBytes)
        } else {
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: unavailable.path) == untouched.path)
        }
        #expect(throws: ApplePlaygroundSavedRun.WorkspaceReadFailure.self) {
            try ApplePlaygroundSavedRun.list(in: root)
        }

        // Only this fixture repair changes the failed path; scanning never repairs it.
        try FileManager.default.removeItem(at: unavailable)
        let recovered = try retainRun(in: damaged)
        let refreshed = try ApplePlaygroundSavedRun.scan(in: root)
        #expect(refreshed.failures.isEmpty && refreshed.diagnostic == nil)
        #expect(Set(refreshed.runs.compactMap { $0.receipt?.requestID }) == [valid.id, recovered.id])
        #expect(try ApplePlaygroundSavedRun.list(in: root).count == 2)
        #expect(try Data(contentsOf: receiptURL) == originalReceipt)
        #expect(try workspace.read(valid.sourcePath).original == originalSource)
        #expect(try Data(contentsOf: marker) == markerBytes)
    }

    private func historyWorkspace() throws -> (URL, MiniAppsDeveloperWorkspace) {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let workspace = try MiniAppsDeveloperWorkspace(root: root.appending(path: "developer-playground-fixture"))
        return (root, workspace)
    }

    private func retainRun(in workspace: MiniAppsDeveloperWorkspace) throws -> ApplePlaygroundRun {
        let id = UUID(), source = "export default 'retained source';"
        let sourcePath = "Runs/" + id.uuidString.lowercased() + "/main-node.js"
        try workspace.createFile(sourcePath, text: source)
        let run = ApplePlaygroundRun(id: id, consumer: .node, operationID: nil,
            sourcePath: sourcePath, source: source)
        run.finish(.completed, output: #"{"recorded":"original result"}"#)
        try workspace.createFile("Runs/" + id.uuidString.lowercased() + "/receipt.json",
            text: ApplePlaygroundSource.json(run.receipt))
        return run
    }

    private func replaceReceipt(_ run: ApplePlaygroundRun, in workspace: MiniAppsDeveloperWorkspace,
                                change: (inout [String: Any]) -> Void) throws {
        let document = try workspace.read("Runs/" + run.id.uuidString.lowercased() + "/receipt.json")
        var json = try #require(JSONSerialization.jsonObject(with: document.original) as? [String: Any])
        change(&json)
        let bytes = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        _ = try workspace.save(String(decoding: bytes, as: UTF8.self), document: document)
    }
}
