import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore

/// Top-level host services facade routing all caller requests through
/// unified capability checks, workspace derivation, and service dispatch.
actor HanlinHostServicesBroker {
    static let shared = HanlinHostServicesBroker()

    nonisolated let capabilityAuthority = HanlinHostCapabilityAuthority.shared
    nonisolated let runtimeBroker = HanlinRuntimeBroker.shared
    nonisolated let availability = RuntimeAvailabilityStore.shared
    nonisolated let systemServices = HanlinSystemServicesBroker()

    /// The existing host transport is shared by all Apple API consumers.
    func invokeApple(operation: String, payloadJSON: String, context: HanlinHostCallContext) async throws -> String {
        try await systemServices.invokeApple(operation: operation, payloadJSON: payloadJSON, context: context)
    }

    /// Extends the original facade. Wire data never selects or reconstructs a workspace owner.
    func invokeHost(operation: String, payloadJSON: String, context: HanlinHostCallContext) async throws -> String {
        switch operation {
        case "apple.invoke", "apple.catalog":
            return try await invokeApple(operation: operation, payloadJSON: payloadJSON, context: context)
        case "files.read", "files.write", "files.delete", "files.list":
            return try await invokeFiles(operation: operation, payloadJSON: payloadJSON, context: context)
        case "agent.workspace":
            guard let access = context.agentWorkspaceAccess else {
                throw HanlinHostServiceError.invalidRequest("Workspace access requires an original SDK or active Session handle.")
            }
            if let owner = context.agentWorkspace, !owner.isSameWorkspace(as: access.identity) {
                throw HanlinHostServiceError.invalidRequest("The issued workspace handle belongs to another original execution.")
            }
            return try await access.invokeWorkspace(payloadJSON: payloadJSON)
        default:
            throw HanlinHostServiceError.invalidRequest("The requested Host operation is not supported.")
        }
    }

    /// Original file wire shared by Expo and NativeScript. Identity and scope
    /// come only from the captured native context, never from JSON fields.
    private func invokeFiles(operation: String, payloadJSON: String, context: HanlinHostCallContext) async throws -> String {
        try Task.checkCancellation()
        guard let payloadData = payloadJSON.data(using: .utf8) else {
            throw HanlinHostServiceError.invalidRequest("Invalid UTF-8 payload")
        }
        switch operation {
        case "files.read":
            let request = try JSONDecoder().decode(HostFileRequest.self, from: payloadData)
            let data = try await readFile(
                virtualPath: request.path, area: try Self.fileArea(request.area), context: context)
            return try Self.encodeFileResult(["base64": data?.base64EncodedString()])
        case "files.write":
            let request = try JSONDecoder().decode(HostFileWriteRequest.self, from: payloadData)
            guard let data = Data(base64Encoded: request.base64) else {
                throw HanlinHostServiceError.invalidRequest("files.write requires valid base64 data")
            }
            try await writeFile(
                virtualPath: request.path, area: try Self.fileArea(request.area), data: data, context: context)
            return "{\"ok\":true}"
        case "files.delete":
            let request = try JSONDecoder().decode(HostFileRequest.self, from: payloadData)
            try await deleteFile(
                virtualPath: request.path, area: try Self.fileArea(request.area), context: context)
            return "{\"ok\":true}"
        case "files.list":
            let request = try JSONDecoder().decode(HostFileListRequest.self, from: payloadData)
            let files = try await listFiles(area: try Self.fileArea(request.area), context: context)
            return try Self.encodeFileResult(["files": files])
        default:
            throw HanlinHostServiceError.invalidRequest("The requested Host operation is not supported.")
        }
    }

    private static func fileArea(_ value: String) throws -> HanlinMiniAppDataArea {
        switch value.lowercased() {
        case "data": .data
        case "documents": .documents
        case "state": .state
        case "cache": .cache
        default: throw HanlinHostServiceError.invalidRequest("Unknown MiniApp data area: \(value)")
        }
    }

    private static func encodeFileResult<T: Encodable>(_ value: T) throws -> String {
        let data = try JSONEncoder().encode(value)
        guard let result = String(data: data, encoding: .utf8) else {
            throw HanlinHostServiceError.invalidRequest("Host Services produced invalid UTF-8 JSON")
        }
        return result
    }

    private init() {}

    // MARK: - Capability Checks

    func requireCapability(_ capabilityID: String, context: HanlinHostCallContext) async throws {
        let canonical = HanlinHostCapabilityAuthority.canonicalCapabilityID(capabilityID)
        let result = await capabilityAuthority.authorize(capability: canonical, context: context)
        guard result == .allowed else {
            throw HanlinHostServiceError.capabilityNotGranted(canonical)
        }
    }

    // MARK: - Runtime Operations

    func executeRuntime(
        _ kind: RuntimeKind,
        source: String,
        context: HanlinHostCallContext,
        arguments: [String] = [],
        environment: [String: String] = [:],
        limits: RuntimeExecutionLimits? = nil
    ) async throws -> RuntimeExecutionResult {
        try await runtimeBroker.execute(
            kind: kind,
            source: source,
            context: context,
            arguments: arguments,
            environment: environment,
            limits: limits
        )
    }

    // MARK: - File Operations

    /// Resolve the canonical data store for file operations.
    /// `HanlinMiniAppHost.shared` is `@MainActor`, so we access it accordingly.
    @MainActor
    private static var _dataStore: HanlinMiniAppDataStore {
        HanlinMiniAppHost.shared.dataStore
    }

    private func resolveDataStore() async -> HanlinMiniAppDataStore {
        await Self._dataStore
    }

    func readFile(
        virtualPath: String,
        area: HanlinMiniAppDataArea,
        context: HanlinHostCallContext
    ) async throws -> Data? {
        try await requireCapability("files", context: context)
        try Task.checkCancellation()
        let fileURL = try await HanlinFileService.physicalURL(
            for: virtualPath,
            area: area,
            scope: context.storageScope,
            context: context
        )
        try Task.checkCancellation()
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return nil
        }
        return try Data(contentsOf: fileURL)
    }

    func writeFile(
        virtualPath: String,
        area: HanlinMiniAppDataArea,
        data: Data,
        context: HanlinHostCallContext
    ) async throws {
        try await requireCapability("files", context: context)
        try Task.checkCancellation()
        let fileURL = try await HanlinFileService.physicalURL(
            for: virtualPath,
            area: area,
            scope: context.storageScope,
            context: context
        )
        try Task.checkCancellation()
        let parent = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    func deleteFile(
        virtualPath: String,
        area: HanlinMiniAppDataArea,
        context: HanlinHostCallContext
    ) async throws {
        try await requireCapability("files", context: context)
        try Task.checkCancellation()
        let fileURL = try await HanlinFileService.physicalURL(
            for: virtualPath,
            area: area,
            scope: context.storageScope,
            context: context
        )
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    func listFiles(
        area: HanlinMiniAppDataArea,
        context: HanlinHostCallContext
    ) async throws -> [String] {
        try await requireCapability("files", context: context)
        try Task.checkCancellation()
        if case .app(let appID) = context.storageScope {
            let store = await resolveDataStore()
            try Task.checkCancellation()
            return try await store.list(appID: appID, area: area)
        }
        let areaDir = try await HanlinFileService.physicalURL(
            for: "temp-probe",
            area: area,
            scope: context.storageScope,
            context: context
        ).deletingLastPathComponent()
        try Task.checkCancellation()
        let fm = FileManager.default
        guard fm.fileExists(atPath: areaDir.path(percentEncoded: false)) else {
            return []
        }
        return try fm.contentsOfDirectory(atPath: areaDir.path(percentEncoded: false))
    }
}

private struct HostFileRequest: Decodable {
    let path: String
    let area: String
}

private struct HostFileWriteRequest: Decodable {
    let path: String
    let area: String
    let base64: String
}

private struct HostFileListRequest: Decodable {
    let area: String
}
