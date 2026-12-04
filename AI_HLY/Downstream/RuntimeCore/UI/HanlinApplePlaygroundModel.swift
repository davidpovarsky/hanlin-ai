import CryptoKit
import Foundation
import Observation
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices

@MainActor @Observable
final class HanlinApplePlaygroundCatalog {
    let scope: ApplePlaygroundScope?
    private(set) var operations: [HanlinAppleCapabilityDescriptor] = []
    private(set) var isLoading = false
    private(set) var observedAt: Date?
    var error: String?
    var search = ""
    var family = ""
    var consumer = ""
    @ObservationIgnored private var loadID: UUID?

    init(profile: HanlinAgentProfile? = nil) {
        do { scope = try ApplePlaygroundScope(profile: profile) }
        catch { scope = nil; self.error = error.localizedDescription }
    }

    var families: [String] { Array(Set(operations.map(\.family))).sorted() }
    var consumers: [String] { Array(Set(operations.flatMap { $0.exposure.keys })).sorted() }
    var visibleOperations: [HanlinAppleCapabilityDescriptor] {
        operations.filter { descriptor in
            (family.isEmpty || descriptor.family == family) &&
            (consumer.isEmpty || descriptor.exposure[consumer] == "exposed") &&
            (search.isEmpty || ([descriptor.operationID, descriptor.family] + descriptor.frameworks +
                Array(descriptor.title.values) + Array(descriptor.summary.values) + descriptor.keywords)
                .contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    func load() async {
        guard let scope else { return }
        let request = UUID(); loadID = request; isLoading = true
        defer { if loadID == request { isLoading = false } }
        do {
            let context = try scope.context(workspaceIdentifier: "developer-catalog", userGesture: false)
            let json = try await HanlinHostServicesBroker.shared.invokeApple(operation: "apple.catalog",
                payloadJSON: #"{"implementedOnly":false}"#, context: context)
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            let current = try decoder.decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
            try Task.checkCancellation()
            guard loadID == request else { return }
            operations = current.sorted { $0.operationID < $1.operationID }
            observedAt = .now; error = nil
        } catch is CancellationError {
        } catch {
            guard loadID == request, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

enum ApplePlaygroundRunState: String, Codable, Sendable {
    case running, cancellationRequested, completed, validated, failed, interrupted
    var terminal: Bool { self != .running && self != .cancellationRequested }
}

@MainActor @Observable
final class ApplePlaygroundRun: Identifiable {
    let id: UUID
    let startedAt: Date
    let consumer: ApplePlaygroundConsumer
    let operationID: String?
    let sourcePath: String
    let sourceSHA256: String
    private(set) var state: ApplePlaygroundRunState = .running
    private(set) var completedAt: Date?
    private(set) var output = ""
    private(set) var runtimeResult: RuntimeExecutionResult?
    private(set) var failure: String?
    var retentionFailure: String?

    init(id: UUID, consumer: ApplePlaygroundConsumer, operationID: String?,
         sourcePath: String, source: String) {
        self.id = id; self.startedAt = .now; self.consumer = consumer
        self.operationID = operationID; self.sourcePath = sourcePath
        sourceSHA256 = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func requestCancellation() { if !state.terminal { state = .cancellationRequested } }
    func finish(_ state: ApplePlaygroundRunState, output: String = "",
                runtime: RuntimeExecutionResult? = nil, error: String? = nil) {
        self.state = state; self.output = output; runtimeResult = runtime
        failure = error; completedAt = .now
    }

    var receipt: ApplePlaygroundRunReceipt {
        .init(requestID: id, startedAt: startedAt, completedAt: completedAt,
              consumer: consumer.rawValue, operationID: operationID,
              sourcePath: sourcePath, sourceSHA256: sourceSHA256, state: state,
              output: output, runtimeResult: runtimeResult, error: failure)
    }
}

struct ApplePlaygroundRunReceipt: Codable, Sendable {
    let requestID: UUID
    let startedAt: Date
    let completedAt: Date?
    let consumer: String
    let operationID: String?
    let sourcePath: String
    let sourceSHA256: String
    let state: ApplePlaygroundRunState
    let output: String
    let runtimeResult: RuntimeExecutionResult?
    let error: String?
}

/// Read-only history in the original execution workspaces. A retained receipt
/// describes an observed result; it never restores a run or grants host access.
struct ApplePlaygroundSavedRun: Identifiable, Sendable {
    enum Failure: LocalizedError, Equatable {
        case missingReceipt, invalidReceipt, sourceUnavailable, sourceChanged

        var errorDescription: String? {
            switch self {
            case .missingReceipt: ApplePlaygroundText.value("playground.historyMissingReceipt")
            case .invalidReceipt: ApplePlaygroundText.value("playground.historyInvalidReceipt")
            case .sourceUnavailable: ApplePlaygroundText.value("playground.historyMissingSource")
            case .sourceChanged: ApplePlaygroundText.value("playground.historyChangedSource")
            }
        }
    }

    struct Contents: Sendable {
        let receipt: ApplePlaygroundRunReceipt
        let receiptText: String
        let source: String
    }

    let workspace: MiniAppsDeveloperWorkspace
    let directory: String
    let modifiedAt: Date?
    private(set) var receipt: ApplePlaygroundRunReceipt?
    private(set) var failure: String?
    var id: String { workspace.root.appending(path: directory).path }
    var workspaceName: String { workspace.root.lastPathComponent }

    func read() throws -> Contents {
        try Task.checkCancellation()
        let components = directory.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 2, components[0] == "Runs",
              let requestID = UUID(uuidString: String(components[1])) else { throw Failure.invalidReceipt }
        let runURL = try workspace.url(for: directory)
        let receiptPath = directory + "/receipt.json"
        guard FileManager.default.fileExists(atPath: try workspace.url(for: receiptPath).path) else {
            throw Failure.missingReceipt
        }
        let retained = try workspace.read(receiptPath)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let receipt: ApplePlaygroundRunReceipt
        do { receipt = try decoder.decode(ApplePlaygroundRunReceipt.self, from: retained.original) }
        catch { throw Failure.invalidReceipt }
        guard receipt.requestID == requestID,
              ApplePlaygroundConsumer(rawValue: receipt.consumer) != nil,
              receipt.state.terminal, let completedAt = receipt.completedAt,
              completedAt >= receipt.startedAt,
              receipt.sourcePath.hasPrefix(directory + "/"),
              receipt.sourcePath != receiptPath else { throw Failure.invalidReceipt }
        let sourceURL = try workspace.url(for: receipt.sourcePath)
        guard sourceURL.path.hasPrefix(runURL.path + "/") else { throw Failure.invalidReceipt }
        guard FileManager.default.fileExists(atPath: sourceURL.path) else { throw Failure.sourceUnavailable }
        let source = try workspace.read(receipt.sourcePath)
        let digest = SHA256.hash(data: source.original).map { String(format: "%02x", $0) }.joined()
        guard digest == receipt.sourceSHA256 else { throw Failure.sourceChanged }
        try Task.checkCancellation()
        return .init(receipt: receipt, receiptText: retained.text, source: source.text)
    }

    struct WorkspaceReadFailure: LocalizedError, Sendable {
        let workspaceName: String
        let message: String

        var errorDescription: String? { "\(workspaceName): \(message)" }
    }

    struct Listing: Sendable {
        let runs: [ApplePlaygroundSavedRun]
        let failures: [WorkspaceReadFailure]

        var diagnostic: String? {
            failures.isEmpty ? nil : failures.map(\.localizedDescription).joined(separator: "\n")
        }
    }

    /// Preserve the strict reader for callers that cannot display partial results.
    static func list(in root: URL) throws -> [Self] {
        let listing = try scan(in: root)
        if let failure = listing.failures.first { throw failure }
        return listing.runs
    }

    /// Only genuine absence is empty history; access and filesystem errors stay visible.
    private static func directoryExists(at url: URL) throws -> Bool {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                throw MiniAppsDeveloperWorkspace.Failure.invalidPath
            }
            return true
        } catch {
            let value = error as NSError
            let missing = (value.domain == NSCocoaErrorDomain
                && [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(value.code))
                || (value.domain == NSPOSIXErrorDomain && value.code == 2)
            guard missing else { throw error }
            return false
        }
    }

    /// A workspace read failure must not hide verified receipts in other workspaces.
    /// Each source/receipt still passes the original strict path and identity checks.
    static func scan(in root: URL) throws -> Listing {
        try Task.checkCancellation()
        guard try directoryExists(at: root) else {
            return .init(runs: [], failures: [])
        }
        let outer = try MiniAppsDeveloperWorkspace(root: root)
        var runs: [Self] = []
        var failures: [WorkspaceReadFailure] = []
        let names = try FileManager.default.contentsOfDirectory(atPath: outer.root.path)
            .filter { $0.hasPrefix("developer-playground-") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for name in names {
            try Task.checkCancellation()
            do {
                // Enumerating names grants no access: reject links and validate this
                // candidate through the original workspace before reading its history.
                let workspaceURL = try outer.url(for: name)
                guard try directoryExists(at: workspaceURL) else { continue }
                let workspace = try MiniAppsDeveloperWorkspace(root: workspaceURL)
                guard try directoryExists(at: workspace.url(for: "Runs")) else { continue }
                for run in try workspace.entries(in: "Runs") where run.isDirectory {
                    try Task.checkCancellation()
                    let date = try workspace.url(for: run.path)
                        .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                    var saved = Self(workspace: workspace, directory: run.path, modifiedAt: date)
                    do { saved.receipt = try saved.read().receipt }
                    catch is CancellationError { throw CancellationError() }
                    catch { saved.failure = error.localizedDescription }
                    runs.append(saved)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                failures.append(.init(workspaceName: name, message: error.localizedDescription))
            }
        }
        return .init(runs: runs.sorted {
            ($0.receipt?.completedAt ?? $0.modifiedAt ?? .distantPast) >
                ($1.receipt?.completedAt ?? $1.modifiedAt ?? .distantPast)
        }, failures: failures)
    }
}

/// UI state for the original editor and existing Host/Runtime brokers. Each
/// submitted run captures immutable source and an independent real host context.
@MainActor @Observable
final class HanlinApplePlaygroundSession {
    let descriptor: HanlinAppleCapabilityDescriptor?
    let scope: ApplePlaygroundScope
    let workspaceIdentifier = "developer-playground-" + UUID().uuidString.lowercased()
    private(set) var workspace: MiniAppsDeveloperWorkspace?
    private(set) var document: MiniAppsDeveloperWorkspace.Document?
    private(set) var consumer: ApplePlaygroundConsumer
    private(set) var source = ""
    private(set) var version = 0
    var selection = NSRange(location: 0, length: 0)
    var selectedCompletion: String?
    var showsSuggestions = true
    private(set) var inspection: MiniAppsEditorInspection?
    private(set) var inspectionError: String?
    private(set) var conflict = false
    private(set) var runs: [ApplePlaygroundRun] = []
    private(set) var runtimeSnapshot: RuntimeSnapshot?
    var error: String?
    var parameters = "{}"
    private let importedSource: (consumer: ApplePlaygroundConsumer, source: String)?
    @ObservationIgnored private var sourcePaths: [ApplePlaygroundConsumer: String] = [:]
    @ObservationIgnored private var runTasks: [UUID: Task<Void, Never>] = [:]

    init(descriptor: HanlinAppleCapabilityDescriptor?, scope: ApplePlaygroundScope,
         consumer: ApplePlaygroundConsumer = .typeScript, importedSource: String? = nil) {
        self.importedSource = importedSource.map { (consumer, $0) }
        self.descriptor = descriptor; self.scope = scope; self.consumer = consumer
        if let descriptor {
            do { parameters = try ApplePlaygroundSource.defaultParameters(for: descriptor) }
            catch { self.error = error.localizedDescription }
        }
    }

    var isDirty: Bool { document.map { source != $0.text } ?? false }
    var currentInspection: MiniAppsEditorInspection? {
        inspection?.version == version && inspection?.file == document?.path ? inspection : nil
    }
    var canRun: Bool { consumer.runtime != nil || (consumer == .native && descriptor != nil) }
    var canInspect: Bool { [.typeScript, .node, .javaScriptCore].contains(consumer) }

    func prepare() {
        guard workspace == nil else { return }
        do {
            let url = try RuntimeFileLayout.default.workspace(client: .executions, identifier: workspaceIdentifier)
            workspace = try MiniAppsDeveloperWorkspace(root: url)
            try open(consumer)
        } catch { self.error = error.localizedDescription }
    }

    private func initialSource(_ consumer: ApplePlaygroundConsumer) throws -> String {
        if let importedSource, importedSource.consumer == consumer { return importedSource.source }
        if let descriptor { return try ApplePlaygroundSource.snippet(for: descriptor, consumer: consumer, parameters: parameters) }
        switch consumer {
        case .node, .typeScript:
            return "import { apple } from 'hanlin:runtime';\nconst catalog = await apple.catalog();\nconsole.log(JSON.stringify(catalog, null, 2));\nexport default catalog;"
        case .javaScriptCore:
            return "const catalog = apple.catalog();\nconsole.log(JSON.stringify(catalog, null, 2));\ncatalog;"
        case .python:
            return "import json\nfrom hanlin import apple\nprint(json.dumps(apple.catalog(), ensure_ascii=False, indent=2))"
        case .native: return "{}"
        default: return "// " + ApplePlaygroundText.value("playground.chooseOperation")
        }
    }

    private func open(_ consumer: ApplePlaygroundConsumer) throws {
        guard let workspace else { throw RuntimeCoreError.invalidPath }
        let path = sourcePaths[consumer] ?? consumer.fileName
        if !FileManager.default.fileExists(atPath: try workspace.url(for: path).path) {
            try workspace.createFile(path, text: initialSource(consumer))
        }
        let next = try workspace.read(path)
        self.consumer = consumer; document = next; source = next.text
        sourcePaths[consumer] = next.path; selection = .init(location: 0, length: 0)
        inspection = nil; selectedCompletion = nil; conflict = false; version += 1
    }

    func selectConsumer(_ consumer: ApplePlaygroundConsumer) {
        guard self.consumer != consumer else { return }
        do { try save(); try open(consumer) }
        catch { self.error = error.localizedDescription }
    }

    func updateSource(_ value: String) {
        guard source != value else { return }
        source = value; version += 1; selectedCompletion = nil; inspection = nil; showsSuggestions = true
        if consumer == .native { parameters = value }
    }

    func save() throws {
        guard let workspace, let document else { throw RuntimeCoreError.invalidPath }
        do {
            if isDirty { self.document = try workspace.save(source, document: document) }
            else if try workspace.read(document.path).original != document.original {
                throw MiniAppsDeveloperWorkspace.Failure.changedOnDisk
            }
            conflict = false
        } catch MiniAppsDeveloperWorkspace.Failure.changedOnDisk {
            conflict = true
            throw MiniAppsDeveloperWorkspace.Failure.changedOnDisk
        }
    }

    func preserveDraft() {
        guard workspace != nil, document != nil else { return }
        do { try save() }
        catch {
            self.error = error.localizedDescription
            guard isDirty, let workspace else { return }
            do {
                let ext = (consumer.fileName as NSString).pathExtension
                let path = "RecoveredDrafts/" + UUID().uuidString.lowercased() + "." + ext
                try workspace.createFile(path, text: source)
                document = try workspace.read(path); sourcePaths[consumer] = path
                conflict = false; version += 1
                self.error = ApplePlaygroundText.value("playground.draftRecovered") + " " + path
            } catch { self.error = ApplePlaygroundText.value("playground.draftNotSaved") + " " + error.localizedDescription }
        }
    }

    func reload() {
        do {
            guard let workspace, let document else { return }
            self.document = try workspace.read(document.path)
            source = self.document?.text ?? ""; version += 1
            if consumer == .native { parameters = source }
            conflict = false; inspection = nil
        } catch { self.error = error.localizedDescription }
    }

    func saveCopy() {
        do {
            guard let workspace else { return }
            let name = consumer.fileName as NSString
            let path = name.deletingPathExtension + "-" + UUID().uuidString.lowercased() + "." + name.pathExtension
            try workspace.createFile(path, text: source)
            document = try workspace.read(path); sourcePaths[consumer] = path
            conflict = false; version += 1; inspection = nil
        } catch { self.error = error.localizedDescription }
    }

    func useGeneratedSnippet() {
        do { updateSource(try initialSource(consumer)); try save() }
        catch { self.error = error.localizedDescription }
    }

    func inspect() async {
        guard canInspect, let workspace, let document, let runtime = consumer.runtime else {
            inspection = nil; inspectionError = nil; return
        }
        let revision = version, file = document.path, code = source, position = selection.location
        do {
            let context = try scope.context(workspaceIdentifier: workspaceIdentifier, userGesture: false)
            let result = try await HanlinHostCallContext.$current.withValue(context) {
                try await AppRuntimeCore.shared.node.inspectMiniAppSource(project: workspace.root,
                    engine: "nativescript", file: file, source: code, position: position,
                    version: revision, completionName: selectedCompletion, runtimeKind: runtime)
            }
            let decoded = try JSONDecoder().decode(MiniAppsEditorInspection.self, from: JSONEncoder().encode(result))
            try Task.checkCancellation()
            guard version == revision, self.document?.path == file else { return }
            inspection = decoded; inspectionError = nil
        } catch is CancellationError {
        } catch {
            guard version == revision, self.document?.path == file, !Task.isCancelled else { return }
            inspectionError = error.localizedDescription
        }
    }

    func apply(_ completion: MiniAppsEditorInspection.Completion) {
        guard currentInspection != nil else { return }
        let text = source as NSString
        let position = min(max(0, selection.location), text.length)
        let range: NSRange
        if let start = completion.replacementStart, let length = completion.replacementLength,
           start >= 0, length >= 0, start <= text.length, length <= text.length - start {
            range = .init(location: start, length: length)
        } else { range = MiniAppsEditorInspection.completionPrefixRange(in: text, at: position) }
        updateSource(text.replacingCharacters(in: range, with: completion.insertText))
        selection = .init(location: range.location + completion.insertText.utf16.count, length: 0)
        showsSuggestions = false
    }

    func refreshRuntime() async {
        guard let runtime = consumer.runtime else { runtimeSnapshot = nil; return }
        runtimeSnapshot = await AppRuntimeCore.shared.snapshots().first { $0.kind == runtime }
    }

    func run(compileOnly: Bool = false) {
        guard canRun, !compileOnly || consumer == .typeScript else { return }
        do {
            try save()
            guard let workspace else { throw RuntimeCoreError.invalidPath }
            let context = try scope.context(workspaceIdentifier: workspaceIdentifier, userGesture: true)
            let requestID = UUID(), selected = consumer, code = source, operation = descriptor
            let sourcePath = "Runs/\(requestID.uuidString.lowercased())/\(selected.fileName)"
            try workspace.createFile(sourcePath, text: code)
            let run = ApplePlaygroundRun(id: requestID, consumer: selected,
                operationID: selected == .native ? operation?.operationID : nil, sourcePath: sourcePath, source: code)
            runs.insert(run, at: 0)
            runTasks[run.id] = Task {
                defer { runTasks.removeValue(forKey: run.id) }
                do {
                    if compileOnly {
                        let result = try await HanlinRuntimeBroker.shared.compileTypeScript(source: code, context: context)
                        run.finish(result.succeeded ? .validated : .failed,
                            output: try ApplePlaygroundSource.json(result))
                    } else if selected == .native, let operation {
                        let payload: HanlinJSONValue = .object([
                            "operationID": .string(operation.operationID),
                            "schemaRevision": .integer(Int64(operation.schemaRevision)),
                            "parameters": try ApplePlaygroundSource.parameters(code)
                        ])
                        let output = try await HanlinHostServicesBroker.shared.invokeApple(operation: "apple.invoke",
                            payloadJSON: String(decoding: payload.canonicalJSONData(limits: .unbounded), as: UTF8.self),
                            context: context)
                        // Keep an actual returned mutation receipt even if cancellation
                        // was requested after the OS committed it.
                        run.finish(.completed, output: output)
                    } else if let runtime = selected.runtime {
                        let result = try await HanlinHostServicesBroker.shared.executeRuntime(runtime,
                            source: code, context: context)
                        let state: ApplePlaygroundRunState = result.wasCancelled ? .interrupted
                            : (result.didTimeOut || (result.exitCode.map { $0 != 0 } ?? false)) ? .failed : .completed
                        run.finish(state, output: try ApplePlaygroundSource.json(result), runtime: result)
                    }
                } catch is CancellationError {
                    run.finish(.interrupted, error: ApplePlaygroundText.value("playground.noCompletionReceipt"))
                } catch {
                    run.finish(.failed, error: error.localizedDescription)
                }
                do {
                    try workspace.createFile("Runs/\(run.id.uuidString.lowercased())/receipt.json",
                        text: ApplePlaygroundSource.json(run.receipt))
                } catch { run.retentionFailure = error.localizedDescription }
                await refreshRuntime()
            }
        } catch { self.error = error.localizedDescription }
    }

    func cancel(_ run: ApplePlaygroundRun) {
        guard !run.state.terminal else { return }
        run.requestCancellation()
        runTasks[run.id]?.cancel()
    }

    func resultFile(_ run: ApplePlaygroundRun) -> URL? {
        guard let workspace else { return nil }
        let path = "Runs/\(run.id.uuidString.lowercased())/receipt.json"
        guard let url = try? workspace.url(for: path), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}
