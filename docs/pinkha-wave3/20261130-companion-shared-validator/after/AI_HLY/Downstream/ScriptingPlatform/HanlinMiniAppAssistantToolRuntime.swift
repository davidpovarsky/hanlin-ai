import Foundation
import HanlinExpoRuntime
import HanlinMiniAppCore
import HanlinNativeScriptCoreSupport
import HanlinNativeScriptRuntime
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore


/// Executes only a declared assistantTool bundle, only after actual tool dispatch.
/// The original NativeScript and Expo engines remain the execution authorities.
@MainActor
enum HanlinMiniAppAssistantToolRuntime {
    static func execute(
        selection: HanlinMiniAppAssistantToolSelection,
        parameters: HanlinValue
    ) async throws -> HanlinValue {
        try await HanlinScriptingPlatform.shared.withAssistantToolExecution {
            try await executeAdmitted(selection: selection, parameters: parameters)
        }
    }

    private static func executeAdmitted(
        selection: HanlinMiniAppAssistantToolSelection,
        parameters: HanlinValue
    ) async throws -> HanlinValue {
        let platform = HanlinScriptingPlatform.shared
        let package = try selection.currentPackage(in: await platform.assistantToolPackages())
        guard let artifactRoot = platform.activeArtifactURL(for: package) else {
            throw HanlinMiniAppAssistantToolError.staleSelection
        }
        let sourceURL = try dedicatedSourceURL(
            package: package, entrypoint: selection.entrypoint, artifactRoot: artifactRoot)
        try Task.checkCancellation()
        let result: HanlinValue
        switch selection.entrypoint.runtimeProfile {
        case .hanlinNativeScript:
            result = try await executeNativeScript(
                selection: selection, package: package, sourceURL: sourceURL, parameters: parameters)
        case .hanlinExpo:
            result = try await executeExpo(
                selection: selection, package: package, sourceURL: sourceURL, parameters: parameters)
        default:
            throw HanlinMiniAppAssistantToolError.invalidEntrypoint
        }
        // A renderer or later request must never reinterpret an old result using
        // an updated package generation or a replacement installed identity.
        _ = try selection.currentPackage(in: await platform.assistantToolPackages())
        try Task.checkCancellation()
        return result
    }

    /// Runtime constructors load package.json's main. Check that main is exactly
    /// the declared tool source, and that neither the source nor any parent escapes
    /// through a symlink. A distinct filename beside app/index is not sufficient.
    static func dedicatedSourceURL(
        package: HanlinStoredPackageSnapshot,
        entrypoint: HanlinPackageEntrypointDescriptor,
        artifactRoot: URL
    ) throws -> URL {
        try HanlinMiniAppAssistantToolSource.dedicatedSourceURL(
            package: package, entrypoint: entrypoint, artifactRoot: artifactRoot)
    }

    private static func executeNativeScript(
        selection: HanlinMiniAppAssistantToolSelection,
        package: HanlinStoredPackageSnapshot,
        sourceURL: URL,
        parameters: HanlinValue
    ) async throws -> HanlinValue {
        guard HanlinNativeScriptSession.activeSessionIdentifier == nil else {
            throw HanlinMiniAppAssistantToolError.nativeScriptBusy
        }
        let container = try await HanlinMiniAppDataStore(
            root: HanlinMiniAppDataStore.applicationSupportRoot()).container(for: package.appID)
        let current = try selection.currentPackage(in: await HanlinScriptingPlatform.shared.assistantToolPackages())
        try Task.checkCancellation()
        let sessionID = UUID().uuidString.lowercased()
        let adapter = NativeScriptHostServicesAdapter(
            appID: current.appID, installedPackageID: current.record.installedPackageID,
            grantedCapabilities: Set(current.grantedCapabilities.map(\.rawValue)), sessionID: sessionID,
            assistantServiceFactory: HanlinScriptingPlatform.shared.assistantServiceFactory)
        let session = try HanlinNativeScriptSession(
            applicationRoot: sourceURL.deletingLastPathComponent(), environment: [
                "HANLIN_APP_ID": current.appID.rawValue,
                "HANLIN_MINIAPP_DATA_ROOT": container.root.path(percentEncoded: false),
                "HANLIN_MINIAPP_STATE_DIR": container.state.path(percentEncoded: false),
                "HANLIN_MINIAPP_DOCUMENTS_DIR": container.documents.path(percentEncoded: false),
                "HANLIN_MINIAPP_CACHE_DIR": container.cache.path(percentEncoded: false),
                "HANLIN_EXECUTION_MODE": "assistant-tool",
                "HANLIN_ACTION_ID": selection.action.id
            ], sessionID: sessionID)
        HanlinNativeServicesBridge.register(adapter, forSessionID: sessionID)
        defer {
            // Detach JS callback blocks while this session's VM is still alive.
            HanlinNativeServicesBridge.unregisterProvider(forSessionID: sessionID)
            session.shutdown()
        }
        HanlinScriptingPlatform.shared.recordCompiledMiniAppStorageUse()
        try session.start()
        try Task.checkCancellation()
        return try await adapter.invokeRegisteredAction(
            HanlinActionID(validating: selection.action.id),
            capability: HanlinCapabilityID(validating: "assistant-tool"),
            caller: HanlinAppID(validating: "hanlin.host"), payload: parameters)
    }

    private static func executeExpo(
        selection: HanlinMiniAppAssistantToolSelection,
        package: HanlinStoredPackageSnapshot,
        sourceURL: URL,
        parameters: HanlinValue
    ) async throws -> HanlinValue {
        let sessionID = UUID().uuidString.lowercased()
        let adapter = ExpoHostServicesAdapter(
            appID: package.appID, installedPackageID: package.record.installedPackageID,
            grantedCapabilities: Set(package.grantedCapabilities.map(\.rawValue)), sessionID: sessionID,
            assistantServiceFactory: HanlinScriptingPlatform.shared.assistantServiceFactory)
        let session = try HanlinExpoSession(
            applicationRoot: sourceURL.deletingLastPathComponent(), sessionID: sessionID,
            packageID: package.record.packageID.rawValue,
            installedPackageID: package.record.installedPackageID.rawValue,
            packageGeneration: package.record.activeGeneration, isNativeAPIGranted: true)
        HanlinExpoHostServicesBridge.register(provider: adapter, forSessionID: sessionID)
        defer {
            adapter.invalidateAssistantRequests()
            HanlinExpoHostServicesBridge.unregister(sessionID: sessionID)
            session.shutdown()
        }
        do {
            try Task.checkCancellation()
            // This empty, unpresented root belongs to the dedicated tool bundle.
            // It does not import or launch the foreground application.
            HanlinScriptingPlatform.shared.recordCompiledMiniAppStorageUse()
            try session.start(moduleName: "HanlinAssistantTool")
            let value = try await adapter.actionChannel.invoke(
                action: selection.action.id, caller: "hanlin.host", parameters: parameters)
            await adapter.actionChannel.close()
            return value
        } catch {
            await adapter.actionChannel.close()
            throw error
        }
    }
}
