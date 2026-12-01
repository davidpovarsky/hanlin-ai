import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore

@MainActor
public final class SwiftMiniAppHostServicesAdapter: NSObject, @unchecked Sendable {
    public let context: HanlinHostCallContext
    
    public init(
        appID: HanlinAppID,
        capabilities: Set<String> = [],
        sessionID: HanlinAppSessionID = try! HanlinAppSessionID(validating: UUID().uuidString.lowercased()),
        agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil
    ) {
        self.context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            installedPackageID: nil,
            origin: .system,
            capabilities: capabilities,
            sessionID: sessionID,
            canPresentUI: true,
            agentWorkspaceAccess: agentWorkspaceAccess
        )
        super.init()
    }
    
    /// Call a documented native Apple operation without creating a tool or another runtime.
    public func invokeApple(operationID: String, parametersJSON: String = "{}", schemaRevision: Int = 1,
                            progress: HanlinSystemServicesBroker.ProgressHandler? = nil) async throws -> String {
        try await HanlinHostServicesBroker.shared.systemServices.executeApple(
            operationID: operationID, parametersJSON: parametersJSON,
            schemaRevision: schemaRevision, context: context, progress: progress)
    }

    public func appleCapabilities(queryJSON: String = "{}") async throws -> String {
        try await HanlinHostServicesBroker.shared.invokeApple(
            operation: "apple.catalog", payloadJSON: queryJSON, context: context)
    }

    /// Uses an explicitly issued original SDK handle supplied at this MiniApp's creation.
    public func invokeWorkspace(payloadJSON: String) async throws -> String {
        try await HanlinHostServicesBroker.shared.invokeHost(
            operation: "agent.workspace", payloadJSON: payloadJSON, context: context)
    }

    // Provides runtime, file, sqlite, and network services to compiled Swift mini apps
    func executeRuntime(
        _ kind: RuntimeKind,
        source: String,
        arguments: [String] = [],
        environment: [String: String] = [:],
        limits: RuntimeExecutionLimits? = nil
    ) async throws -> RuntimeExecutionResult {
        return try await HanlinHostServicesBroker.shared.executeRuntime(
            kind,
            source: source,
            context: context,
            arguments: arguments,
            environment: environment,
            limits: limits
        )
    }
    
    public func readFile(path: String, area: HanlinMiniAppDataArea = .data) async throws -> Data {
        let data = try await HanlinHostServicesBroker.shared.readFile(
            virtualPath: path,
            area: area,
            context: context
        )
        return data ?? Data()
    }

    public func writeFile(path: String, data: Data, area: HanlinMiniAppDataArea = .data) async throws {
        try await HanlinHostServicesBroker.shared.writeFile(
            virtualPath: path,
            area: area,
            data: data,
            context: context
        )
    }

    public func executeSQLite(
        handle: String = "default",
        sql: String,
        arguments: [String]? = nil
    ) async throws -> String {
        return try await HanlinSQLiteHostAdapter.shared.fetchAllJSON(
            handle: handle,
            sql: sql,
            arguments: arguments,
            context: context
        )
    }

    public func data(from url: URL) async throws -> (Data, URLResponse) {
        try await HanlinHostServicesBroker.shared.requireCapability("network", context: context)
        return try await URLSession.shared.data(from: url)
    }
}
