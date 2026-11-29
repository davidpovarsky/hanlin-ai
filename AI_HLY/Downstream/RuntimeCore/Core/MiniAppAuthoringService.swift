import Foundation
import HanlinPlatformContracts
import OSLog
import ZIPFoundation

/// One authoring route for agent tools and import preflight. The original Node compiler
/// and the SDK packaged with this app are shared; there is no independent UI typechecker.
@MainActor
enum MiniAppAuthoringService {
    /// Creates a writable project or edits the retained original source of an imported package.
    /// File writes use Foundation directly; no execution tool or new approval flow is involved.
    static func write(project: URL? = nil, files: [HanlinMiniAppSourceFile]) throws -> HanlinMiniAppSourceWriteReport {
        let manager = FileManager.default
        let requested: URL
        if let project {
            requested = project
        } else {
            let layout = RuntimeFileLayout.default
            try layout.prepareIfNeeded()
            requested = try layout.workspace(client: .agents, identifier: "miniapp-" + UUID().uuidString.lowercased())
        }
        guard requested.isFileURL else { throw RuntimeCoreError.invalidRequest("A local project directory is required.") }
        let root = requested.standardizedFileURL.resolvingSymlinksInPath()
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        let manifest = root.appending(path: "hanlin.authoring.json")
        var sourceRoot = root
        if manager.fileExists(atPath: manifest.path) {
            let object = try JSONSerialization.jsonObject(with: Data(contentsOf: manifest))
            if let source = (object as? [String: Any])?["sourceRoot"] as? String {
                sourceRoot = try relativeURL(source, below: root, allowRoot: true)
            }
        }
        let pending: [(String, URL, Data)] = try files.map { file in
            let destination = try relativeURL(file.path, below: sourceRoot)
            guard (file.content != nil) != (file.base64 != nil) else {
                throw RuntimeCoreError.invalidRequest("Supply exactly one of content or base64 for " + file.path)
            }
            let bytes: Data
            if let content = file.content {
                bytes = Data(content.utf8)
            } else if let encoded = file.base64, let decoded = Data(base64Encoded: encoded) {
                bytes = decoded
            } else {
                throw RuntimeCoreError.invalidRequest("Invalid base64 source resource: " + file.path)
            }
            return (file.path, destination, bytes)
        }
        for (_, destination, bytes) in pending {
            try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: destination, options: .atomic)
        }
        return HanlinMiniAppSourceWriteReport(projectPath: root.path, sourceRoot: sourceRoot.path,
            writtenFiles: pending.map { $0.0 })
    }

    private static func relativeURL(_ path: String, below root: URL, allowRoot: Bool = false) throws -> URL {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\0") else {
            throw RuntimeCoreError.invalidRequest("A relative source path is required: " + path)
        }
        let result = root.appending(path: path).standardizedFileURL.resolvingSymlinksInPath()
        guard result.path.hasPrefix(root.path + "/") || (allowRoot && result.path == root.path) else {
            throw RuntimeCoreError.invalidRequest("Source path leaves its project: " + path)
        }
        return result
    }

    static func sdk(engine: String? = nil, resource: String? = nil) async throws -> RuntimeJSONValue {
        try await AppRuntimeCore.shared.node.miniAppSDK(engine: engine, resource: resource)
    }

    static func validate(project: URL, engine: String,
                         diagnostic: MiniAppImportDiagnostic? = nil) async throws -> HanlinMiniAppAuthoringReport {
        try await AppRuntimeCore.shared.node.authorMiniApp(operation: "validate", engine: engine, project: project,
                                                         diagnostic: diagnostic)
    }

    static func build(project: URL, engine: String, archive: URL? = nil) async throws -> HanlinMiniAppAuthoringReport {
        let report = try await AppRuntimeCore.shared.node.authorMiniApp(operation: "build", engine: engine, project: project)
        guard report.succeeded, let preparedPath = report.preparedPackagePath else { return report }
        let prepared = URL(fileURLWithPath: preparedPath, isDirectory: true)
        let suffix = engine == "nativescript" ? "hanlinNativeScript" : engine == "expo" ? "hanlinExpo" : "zip"
        let destination = archive ?? prepared.deletingLastPathComponent().appending(path: "MiniApp.\(suffix)")
        guard destination.isFileURL, !destination.path.contains("\0"),
              !FileManager.default.fileExists(atPath: destination.path) else {
            throw RuntimeCoreError.invalidRequest("The output archive already exists or its path is invalid. Choose a new output path.")
        }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.zipItem(at: prepared, to: destination, shouldKeepParent: false)
        return report.withArchive(at: destination.path)
    }
}

/// Finite, opt-in diagnostics for one original NativeScript lifecycle import.
/// Explicit context passing prevents a retained Node task inheriting a test identity.
struct MiniAppImportDiagnostic: Sendable {
    enum Phase: String, Sendable {
        case importPackage = "import"
        case archiveCopy = "archive-copy"
        case stageAndInspect = "stage-and-inspect"
        case analyze = "analyze"
        case authoringValidate = "authoring-validate"
        case hostResources = "host-resources"
        case nodeExecution = "node-execution"
        case nodeHost = "node-host"
        case nodeSubmission = "node-submission"
        case nodeObservation = "node-observation"
        case decodeReport = "decode-report"
    }

    enum Event: String, Sendable {
        case begin, returned, error, superseded, snapshot
        case ambiguousSubmission = "ambiguous-submission"
        case bootstrapUnavailable = "bootstrap-unavailable"
        case previewReady = "preview-ready"
    }

    private let runID: String
    private let importID: String
    private let startedAt: TimeInterval
    private static let testMethod = "testNativeScriptLiveActivityLifecycleKeepsTwoActualIDsAndSystemViewsIndependent"
    private static let logger = Logger(subsystem: "com.itorah.hanlinminiapps", category: "MiniAppImportDiagnostic")

    private init(runID: String, importID: UUID) {
        self.runID = runID
        self.importID = importID.uuidString.lowercased()
        self.startedAt = ProcessInfo.processInfo.systemUptime
    }

    static func admitted(sourceURL: URL, importID: UUID) -> Self? {
        #if DEBUG || HANLIN_TESTING
        let environment = ProcessInfo.processInfo.environment
        guard Bundle.main.bundleIdentifier == "com.itorah.hanlinminiapps",
              sourceURL.lastPathComponent == "LiveActivityLifecycleNativeScript.hanlinNativeScript",
              environment["HANLIN_MINIAPP_IMPORT_TRACE_CASE"] == testMethod,
              let value = environment["HANLIN_MINIAPP_IMPORT_TRACE_RUN_ID"],
              let uuid = UUID(uuidString: value), uuid.uuidString.lowercased() == value else { return nil }
        return Self(runID: value, importID: importID)
        #else
        return nil
        #endif
    }

    /// A returned event means that this call returned, not that import or execution succeeded.
    func record(_ phase: Phase, _ event: Event, executionID: UUID? = nil,
                exitCode: Int? = nil, exitCodePresent: Bool? = nil, wasCancelled: Bool? = nil,
                succeeded: Bool? = nil, error: (any Error)? = nil,
                observedExecutionID: UUID? = nil, jobState: RuntimeJobState? = nil,
                stdoutBytes: Int64? = nil, stderrBytes: Int64? = nil, snapshotIndex: Int? = nil) {
        #if DEBUG || HANLIN_TESTING
        struct Row: Encodable {
            let schema: Int
            let runID: String
            let importID: String
            let testMethod: String
            let pid: Int32
            let observedAt: TimeInterval
            let elapsed: TimeInterval
            let phase: String
            let event: String
            let executionID: String?
            let exitCode: Int?
            let exitCodePresent: Bool?
            let wasCancelled: Bool?
            let succeeded: Bool?
            let errorType: String?
            let observedExecutionID: String?
            let jobState: String?
            let stdoutBytes: Int64?
            let stderrBytes: Int64?
            let snapshotIndex: Int?
        }
        let row = Row(schema: 1, runID: runID, importID: importID, testMethod: Self.testMethod,
            pid: ProcessInfo.processInfo.processIdentifier, observedAt: Date().timeIntervalSince1970,
            elapsed: ProcessInfo.processInfo.systemUptime - startedAt, phase: phase.rawValue,
            event: event.rawValue, executionID: executionID?.uuidString.lowercased(),
            exitCode: exitCode, exitCodePresent: exitCodePresent, wasCancelled: wasCancelled,
            succeeded: succeeded, errorType: error.map { String(String(reflecting: type(of: $0)).prefix(160)) },
            observedExecutionID: observedExecutionID?.uuidString.lowercased(), jobState: jobState?.rawValue,
            stdoutBytes: stdoutBytes, stderrBytes: stderrBytes, snapshotIndex: snapshotIndex)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(row), let text = String(data: data, encoding: .utf8) else { return }
        Self.logger.notice("miniapp.import.diagnostic \(text, privacy: .public)")
        #endif
    }

    static func measure<T>(_ diagnostic: Self?, _ phase: Phase, _ body: () throws -> T) rethrows -> T {
        diagnostic?.record(phase, .begin)
        do {
            let value = try body()
            diagnostic?.record(phase, .returned)
            return value
        } catch {
            diagnostic?.record(phase, .error, error: error)
            throw error
        }
    }
}
