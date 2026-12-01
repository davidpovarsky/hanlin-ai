import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import SwiftUI

@MainActor
public final class HanlinEmbeddedResultResolver {
    public static let shared = HanlinEmbeddedResultResolver()

    // Injected engine resolvers for unit/integration testing. A capability probe
    // is separate: checking an expansion must never create and abandon a VM.
    public var customSwiftResolver: (@MainActor (HanlinAppID, String, HanlinEmbeddedResultPayload?) -> (any HanlinEmbeddedResultSession)?)?
    public var customScriptUIResolver: (@MainActor (HanlinPackageID, String, HanlinEmbeddedResultPayload?) -> (any HanlinEmbeddedResultSession)?)?
    public var customNativeScriptResolver: (@MainActor (HanlinPackageID, String, HanlinEmbeddedResultPayload?) -> (any HanlinEmbeddedResultSession)?)?
    public var customExpoResolver: (@MainActor (HanlinPackageID, String, HanlinEmbeddedResultPayload?) -> (any HanlinEmbeddedResultSession)?)?
    public var customCanResolve: (@MainActor (String, String, HanlinEmbeddedResultPayload?) -> Bool)?

    public init() {}

    struct InstalledSelection {
        let package: HanlinStoredPackageSnapshot
        let entrypoint: HanlinPackageEntrypointDescriptor
        let artifactRoot: URL
        let entrypointURL: URL
    }

    /// Existing installed catalog only. It has no compiler, VM, action channel,
    /// host bridge registration or process side effects.
    static func installedSelection(packageID: HanlinPackageID, handler: String,
                                   payload: HanlinEmbeddedResultPayload?, runtime: HanlinRuntimeProfile) -> InstalledSelection? {
        let platform = HanlinScriptingPlatform.shared
        guard !platform.isTransferringProductData,
              let package = platform.installedPackages.first(where: {
                  $0.record.packageID == packageID || $0.appID.rawValue == packageID.rawValue
              }), package.enabled else { return nil }
        if let metadata = payload?.metadata,
           metadata["installedPackageID"] != nil || metadata["generation"] != nil {
            guard metadata["installedPackageID"] == package.record.installedPackageID.rawValue,
                  metadata["generation"] == String(package.record.activeGeneration) else { return nil }
        }
        guard let entrypoint = package.entrypoints.first(where: {
            $0.id == handler && $0.kind == .embeddedResult && $0.runtimeProfile == runtime
        }), let root = platform.activeArtifactURL(for: package) else { return nil }
        let url = root.appending(path: entrypoint.sourcePath, directoryHint: .notDirectory)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        return .init(package: package, entrypoint: entrypoint, artifactRoot: root, entrypointURL: url)
    }

    static func compiledProvider(appID: HanlinAppID, handler: String) -> (any HanlinCompiledEmbeddedResultProvider)? {
        guard !HanlinScriptingPlatform.shared.isTransferringProductData else { return nil }
        guard let provider = HanlinCompiledMiniAppRegistry.shared.provider(for: appID) as? any HanlinCompiledEmbeddedResultProvider,
              provider.descriptor.entryPoints.contains(where: { $0.kind == .embeddedResult && $0.handler == handler }) else {
            return nil
        }
        return provider
    }

    enum RendererRevision: Hashable, Sendable {
        case unavailable
        case injected
        case compiled(HanlinAppDescriptor)
        case installed(HanlinStoredPackageSnapshot)
    }

    func rendererRevision(handler: String, ownerID: String?, payload: HanlinEmbeddedResultPayload?) -> RendererRevision {
        guard let (owner, handler) = Self.selection(handler: handler, ownerID: ownerID, payload: payload) else { return .unavailable }
        if customCanResolve?(owner, handler, payload) == true { return .injected }
        if let appID = try? HanlinAppID(validating: owner), let provider = Self.compiledProvider(appID: appID, handler: handler) {
            return .compiled(provider.descriptor)
        }
        if let packageID = try? HanlinPackageID(validating: owner) {
            for runtime in [HanlinRuntimeProfile.scriptingJSC, .hanlinNativeScript, .hanlinExpo] {
                if let original = Self.installedSelection(packageID: packageID, handler: handler, payload: payload, runtime: runtime) {
                    return .installed(original.package)
                }
            }
        }
        return .unavailable
    }

    public func canResolve(handler: String, ownerID: String? = nil,
                           payload: HanlinEmbeddedResultPayload? = nil) -> Bool {
        rendererRevision(handler: handler, ownerID: ownerID, payload: payload) != .unavailable
    }

    /// Renderer owner selects an installed/compiled handler, not a workspace.
    /// The optional workspace is a sealed, non-Codable capability supplied by the
    /// original historical row. It never comes from payload, props or toolName.
    public func resolve(
        handler: String,
        ownerID: String? = nil,
        toolName: String? = nil,
        payload: HanlinEmbeddedResultPayload? = nil,
        agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil
    ) -> (any HanlinEmbeddedResultSession)? {
        guard let (owner, handler) = Self.selection(handler: handler, ownerID: ownerID, payload: payload) else { return nil }
        if let appID = try? HanlinAppID(validating: owner) {
            if let custom = customSwiftResolver?(appID, handler, payload) { return custom }
            if let session = SwiftEmbeddedResultAdapter.resolve(appID: appID, handler: handler, payload: payload) { return session }
        }
        if let packageID = try? HanlinPackageID(validating: owner) {
            if let custom = customScriptUIResolver?(packageID, handler, payload) { return custom }
            if let custom = customNativeScriptResolver?(packageID, handler, payload) { return custom }
            if let custom = customExpoResolver?(packageID, handler, payload) { return custom }
            if let session = ScriptUIEmbeddedResultAdapter.resolve(packageID: packageID, handler: handler, payload: payload) { return session }
            if let session = NativeScriptEmbeddedResultAdapter.resolve(packageID: packageID, handler: handler,
                payload: payload, agentWorkspaceAccess: agentWorkspaceAccess) { return session }
            if let session = ExpoEmbeddedResultAdapter.resolve(packageID: packageID, handler: handler,
                payload: payload, agentWorkspaceAccess: agentWorkspaceAccess) { return session }
        }
        return nil
    }

    private static func selection(handler: String, ownerID: String?, payload: HanlinEmbeddedResultPayload?) -> (String, String)? {
        let handler = handler.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !handler.isEmpty else { return nil }
        let explicitOwner = (ownerID ?? payload?.ownerID)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let owner: String, entrypoint: String
        if let explicitOwner, !explicitOwner.isEmpty {
            owner = explicitOwner
            entrypoint = handler.hasPrefix(owner + ":") ? String(handler.dropFirst(owner.count + 1)) : handler
        } else {
            let parts = handler.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            owner = parts[0]; entrypoint = parts[1]
        }
        guard !owner.isEmpty, !entrypoint.isEmpty else { return nil }
        return (owner, entrypoint)
    }
}
