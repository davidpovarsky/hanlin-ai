import Foundation
import HanlinExtensionContracts
import HanlinScriptExtensions

/// Identity includes the product namespace. Installation IDs and generations
/// are intentionally local to a product, not globally interchangeable.
public enum HanlinTranslationCatalogSource: String, Hashable, Sendable {
    case primary, companion
}

public struct HanlinTranslationCatalogEntry: Hashable, Sendable, Identifiable {
    public let source: HanlinTranslationCatalogSource
    public let app: HanlinScriptTranslationUISnapshot
    public var id: String { source.rawValue + ":" + app.id }

    public init(source: HanlinTranslationCatalogSource, app: HanlinScriptTranslationUISnapshot) {
        self.source = source
        self.app = app
    }
}


/// Host-owned storage and credentials feed the original extension session.
/// The original compact client and shared chat engine still perform generation.
public struct HanlinTranslationHostServices: Sendable {
    public let agentClient: HanlinCompactAgentClient
    public let loadSnapshot: @Sendable () throws -> HanlinScriptExtensionSnapshot?
    public let loadStore: @Sendable () throws -> HanlinScriptExtensionStore
    private let companionStore: (@Sendable () throws -> HanlinScriptExtensionStore)?

    public init(agentClient: HanlinCompactAgentClient,
                loadSnapshot: @escaping @Sendable () throws -> HanlinScriptExtensionSnapshot?,
                loadStore: @escaping @Sendable () throws -> HanlinScriptExtensionStore = { try .init() },
                companionStore: (@Sendable () throws -> HanlinScriptExtensionStore)? = nil) {
        self.agentClient = agentClient
        self.loadSnapshot = loadSnapshot
        self.loadStore = loadStore
        self.companionStore = companionStore
    }

    /// Re-read the host's model selection and resolve credentials on every turn.
    public init(configuration: HanlinExtensionHostConfiguration,
                credentialResolver: (@Sendable (String) throws -> String)? = nil) {
        self.agentClient = HanlinCompactAgentClient(configurationLoader: {
            try HanlinCompactAgentConfigStore(
                appGroupIdentifier: configuration.requireAppGroupIdentifier()).load()
        }, credentialResolver: credentialResolver)
        self.loadSnapshot = {
            try HanlinScriptExtensionStore(hostConfiguration: configuration).load()
        }
        self.loadStore = { try HanlinScriptExtensionStore(hostConfiguration: configuration) }
        // Explicit product allowlist, never inferred from a package or URL.
        // Other SDK consumers retain their original host-only policy.
        if configuration == .hanlin {
            self.companionStore = { @Sendable in
                try HanlinScriptExtensionStore(hostConfiguration: .miniapps)
            }
        } else {
            self.companionStore = nil
        }
    }

    public func store(for source: HanlinTranslationCatalogSource) throws -> HanlinScriptExtensionStore {
        switch source {
        case .primary: return try loadStore()
        case .companion:
            guard let companionStore else { throw HanlinScriptExtensionStoreError.appGroupUnavailable }
            return try companionStore()
        }
    }

    /// Discover independently. A missing sibling installation or temporary
    /// publication failure cannot hide the primary product's valid apps.
    public func availableApps() -> [HanlinTranslationCatalogEntry] {
        let primary = try? loadSnapshot()
        let companion = try? companionStore?().loadReadOnly()
        return Self.catalog(primary: primary, companion: companion)
    }

    public static func catalog(primary: HanlinScriptExtensionSnapshot?,
                               companion: HanlinScriptExtensionSnapshot?) -> [HanlinTranslationCatalogEntry] {
        var seen = Set<String>()
        var result: [HanlinTranslationCatalogEntry] = []
        for (source, snapshot) in [(HanlinTranslationCatalogSource.primary, primary), (.companion, companion)] {
            guard let snapshot else { continue }
            for app in snapshot.translationApps {
                guard !snapshot.inactiveWidgetInstallations.contains(app.identity.installedPackageID.rawValue) else { continue }
                // Foreground AppIntent delivery is bound to the executable's
                // own product. Do not expose a sibling legacy action under
                // the wrong owner. Native programs use the explicit store
                // below, with original generation/artifact verification.
                if source == .companion {
                    guard let native = app.nativePresentation, native.engine != .legacy else { continue }
                }
                guard seen.insert(app.id).inserted else { continue }
                result.append(.init(source: source, app: app))
            }
        }
        return result
    }
}
