import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftData

/// The original engine's live host ports. A host can supply its own business
/// implementation without replacing the Hanlin conversation owner or renderer.
public struct HanlinApplicationHostServices: Sendable {
    public let host: any HanlinHostIntegration
    public let capabilities: (any HanlinHostCapabilitySource)?
    public let interactions: (any HanlinHostInteractionSource)?
    /// Observers receive the original committed Session events. They do not
    /// replace the app's presentation/store callbacks.
    public let onHostResult: (@MainActor @Sendable (HanlinHostResultEvent) -> Void)?
    public let onHostProgress: (@MainActor @Sendable (HanlinHostProgressEvent) -> Void)?
    public let onRunCompletion: (@MainActor @Sendable (HanlinAgentRunCompletion) -> Void)?
    public let onSessionInvalidated: (@MainActor @Sendable (HanlinHostSession) -> Void)?

    public init(host: any HanlinHostIntegration,
                capabilities: (any HanlinHostCapabilitySource)? = nil,
                interactions: (any HanlinHostInteractionSource)? = nil,
                onHostResult: (@MainActor @Sendable (HanlinHostResultEvent) -> Void)? = nil,
                onHostProgress: (@MainActor @Sendable (HanlinHostProgressEvent) -> Void)? = nil,
                onRunCompletion: (@MainActor @Sendable (HanlinAgentRunCompletion) -> Void)? = nil,
                onSessionInvalidated: (@MainActor @Sendable (HanlinHostSession) -> Void)? = nil) {
        self.onHostResult = onHostResult
        self.onHostProgress = onHostProgress
        self.onRunCompletion = onRunCompletion
        self.onSessionInvalidated = onSessionInvalidated
        self.host = host
        self.capabilities = capabilities
        self.interactions = interactions
    }
}

/// Called for the actual original session, after its conversation and storage
/// owner are bound. Return the supplied services to retain all Hanlin tools, or
/// supply the host's existing authority. The original services remain available
/// to a host adapter that composes its business tools with Hanlin's tools.
public typealias HanlinApplicationHostServicesFactory =
    @MainActor @Sendable (HanlinHostSession, HanlinApplicationHostServices) async throws
    -> HanlinApplicationHostServices

/// Keychain policy belongs to the embedding application, never the SDK package.
public struct HanlinApplicationCredentials: Hashable, Sendable {
    public enum Accessibility: Hashable, Sendable {
        case whenUnlocked, afterFirstUnlock
    }

    public let service: String
    public let accessGroup: String?
    public let synchronizable: Bool
    public let accessibility: Accessibility

    public init(service: String, accessGroup: String? = nil, synchronizable: Bool = false,
                accessibility: Accessibility = .afterFirstUnlock) {
        self.service = service
        self.accessGroup = accessGroup
        self.synchronizable = synchronizable
        self.accessibility = accessibility
    }

    var store: HanlinKeychainCredentialStore {
        .init(service: service, accessGroup: accessGroup, synchronizable: synchronizable,
              accessibility: accessibility == .whenUnlocked ? .whenUnlocked : .afterFirstUnlock)
    }

    static var currentHost: Self {
        .init(service: (Bundle.main.bundleIdentifier ?? "HanlinHost") + ".provider-credentials")
    }
}

/// Configuration for one original Hanlin model container and its conversation
/// namespace. A host chooses storage and service scopes explicitly; importing
/// the package does not opt into Hanlin's CloudKit container or Keychain group.
@MainActor
public struct HanlinApplicationConfiguration {
    public enum Storage {
        /// An isolated SDK store under Application Support, scoped by the exact
        /// app/account/workspace identifiers. CloudKit is disabled.
        case applicationSupport
        case file(URL)
        case inMemory
        /// The original Hanlin app's existing store and CloudKit/test policy.
        /// Use the explicit `.hanlin` configuration when launching Hanlin itself.
        case hanlin
    }

    public let appIdentifier: String
    public let accountIdentifier: String
    public let workspaceIdentifier: String
    public let storage: Storage
    public let credentials: HanlinApplicationCredentials
    /// Accounts shared with other apps. Nil: only the keys saved in this app.
    public let externalCredentials: (any HanlinExternalCredentialSource)?
    public let runtime: HanlinApplicationRuntimeConfiguration
    public let systemIntegrations: HanlinApplicationSystemIntegrations
    /// Catalog and conversation hosts own their scene lifecycle. Opening a
    /// picker must not resume scripts or launch application-wide background jobs.
    public let embeddedHost: Bool
    public let hostServices: HanlinApplicationHostServicesFactory?

    public init(appIdentifier: String, accountIdentifier: String = "default",
                workspaceIdentifier: String = "default", storage: Storage = .applicationSupport,
                credentials: HanlinApplicationCredentials? = nil,
                externalCredentials: (any HanlinExternalCredentialSource)? = nil,
                runtime: HanlinApplicationRuntimeConfiguration? = nil,
                systemIntegrations: HanlinApplicationSystemIntegrations = .init(),
                embeddedHost: Bool = false,
                hostServices: HanlinApplicationHostServicesFactory? = nil) {
        self.appIdentifier = appIdentifier
        self.accountIdentifier = accountIdentifier
        self.workspaceIdentifier = workspaceIdentifier
        self.storage = storage
        let credentialScope = SHA256.hash(data: Data((accountIdentifier + "\u{0}" + workspaceIdentifier).utf8))
            .map { String(format: "%02x", $0) }.joined()
        self.credentials = credentials ?? .init(service: appIdentifier + ".provider-credentials." + credentialScope)
        self.externalCredentials = externalCredentials
        self.runtime = runtime ?? .applicationSupport(appIdentifier: appIdentifier)
        self.systemIntegrations = systemIntegrations
        self.embeddedHost = embeddedHost
        self.hostServices = hostServices
    }

    /// Preserves the original app's durable namespace, credentials and runtime.
    public static var hanlin: Self {
        .init(appIdentifier: "hanlin", accountIdentifier: "local-personal-library",
              workspaceIdentifier: "swiftdata", storage: .hanlin,
              credentials: .init(service: "com.itorah.chavrusachat.provider-credentials",
                  accessGroup: "group.com.itorah.chavrusachat", synchronizable: true),
              runtime: .applicationSupport(appIdentifier: "com.itorah.chavrusachat"),
              systemIntegrations: .hanlin)
    }

    func namespace(conversationID: UUID, temporary: Bool) throws -> HanlinConversationNamespace {
        let workspace = temporary
            ? (appIdentifier == "hanlin" && workspaceIdentifier == "swiftdata"
                ? "temporary" : workspaceIdentifier + ".temporary")
            : workspaceIdentifier
        return try .init(app: appIdentifier, account: accountIdentifier, workspace: workspace,
                         space: conversationID.uuidString)
    }

    /// Beside the store in scope, but not in it: which model was used last belongs to this
    /// device, and an original Hanlin store synchronizes through CloudKit.
    func makeLastUsedModel(container: ModelContainer, defaults: UserDefaults) -> HanlinLastUsedModel {
        var defaults: UserDefaults? = defaults
        if case .inMemory = storage { defaults = nil }
        let scope = SHA256.hash(data: Data([appIdentifier, accountIdentifier, workspaceIdentifier]
            .joined(separator: "\u{0}").utf8)).map { String(format: "%02x", $0) }.joined()
        return .init(defaults: defaults, key: "hanlin.lastUsedModel." + scope, container: container,
                     source: externalCredentials)
    }

    func makeModelContainer() throws -> ModelContainer {
        let modelConfiguration: ModelConfiguration
        switch storage {
        case .hanlin:
            return try AppDataManager.makeDefaultModelContainer()
        case .inMemory:
            modelConfiguration = .init(schema: AppDataManager.schema,
                isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        case .file(let url):
            guard url.isFileURL else { throw HanlinApplicationError.invalidStorageURL }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            modelConfiguration = .init(schema: AppDataManager.schema, url: url, cloudKitDatabase: .none)
        case .applicationSupport:
            let identity = try JSONEncoder().encode([appIdentifier, accountIdentifier, workspaceIdentifier])
            let directoryName = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
            let directory = support.appending(path: "HanlinSDK/" + directoryName, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            modelConfiguration = .init(schema: AppDataManager.schema,
                url: directory.appending(path: "Chat.store"), cloudKitDatabase: .none)
        }
        return try ModelContainer(for: AppDataManager.schema, configurations: [modelConfiguration])
    }
}

/// Lock-protected metadata only. No ModelContext or secret is read under this
/// lock. Weak ownership prevents a released container's identity being reused.
final class HanlinApplicationCredentialRegistry: @unchecked Sendable {
    static let shared = HanlinApplicationCredentialRegistry()
    private final class Entry {
        weak var container: ModelContainer?
        let credentials: HanlinApplicationCredentials
        let external: (any HanlinExternalCredentialSource)?
        init(container: ModelContainer, credentials: HanlinApplicationCredentials,
             external: (any HanlinExternalCredentialSource)?) {
            self.container = container
            self.credentials = credentials
            self.external = external
        }
    }
    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]

    func register(_ container: ModelContainer, credentials: HanlinApplicationCredentials,
                  external: (any HanlinExternalCredentialSource)? = nil) {
        lock.lock()
        defer { lock.unlock() }
        entries = entries.filter { $0.value.container != nil }
        entries[ObjectIdentifier(container)] = Entry(container: container, credentials: credentials,
                                                          external: external)
    }

    func externalSource(for container: ModelContainer?) -> (any HanlinExternalCredentialSource)? {
        lock.lock()
        defer { lock.unlock() }
        guard let container, let entry = entries[ObjectIdentifier(container)],
              entry.container === container else { return nil }
        return entry.external
    }

    func credentials(for container: ModelContainer?) -> HanlinApplicationCredentials {
        lock.lock()
        defer { lock.unlock() }
        guard let container, let entry = entries[ObjectIdentifier(container)],
              entry.container === container else { return .currentHost }
        return entry.credentials
    }
}

@MainActor
enum HanlinApplicationContextRegistry {
    private final class Entry {
        weak var context: HanlinApplicationContext?
        init(_ context: HanlinApplicationContext) { self.context = context }
    }
    private static var entries: [ObjectIdentifier: Entry] = [:]
    /// Legacy internal callers in Hanlin itself continue to use its explicit
    /// application configuration after its context has been installed.
    private static var legacyConfiguration: HanlinApplicationConfiguration?

    static func register(_ context: HanlinApplicationContext) throws {
        entries = entries.filter { $0.value.context != nil }
        let id = ObjectIdentifier(context.modelContainer)
        guard entries[id]?.context == nil else { throw HanlinApplicationError.containerAlreadyRegistered }
        entries[id] = Entry(context)
        if case .hanlin = context.configuration.storage {
            legacyConfiguration = context.configuration
        }
    }

    static func context(for container: ModelContainer) -> HanlinApplicationContext? {
        guard let context = entries[ObjectIdentifier(container)]?.context,
              context.modelContainer === container else { return nil }
        return context
    }

    /// OS callbacks without an explicit host route must not guess among accounts.
    static func soleContext() -> HanlinApplicationContext? {
        let active = entries.values.compactMap(\.context)
        return active.count == 1 ? active[0] : nil
    }

    static func configuration(for container: ModelContainer) -> HanlinApplicationConfiguration {
        if let context = entries[ObjectIdentifier(container)]?.context,
           context.modelContainer === container { return context.configuration }
        // Existing internal test/data contexts have no public facade. Preserve
        // the installed original app policy; unrelated hosts never inherit it.
        if let legacyConfiguration { return legacyConfiguration }
        return .init(appIdentifier: Bundle.main.bundleIdentifier ?? "HanlinHost")
    }

    /// The namespace a chat's history is stored under. An open hosted chat uses
    /// its host's, not the application's. Clearing it or opening one of its files
    /// failed while each caller asked the configuration on its own.
    static func namespace(for container: ModelContainer, conversationID: UUID,
                          temporary: Bool) throws -> HanlinConversationNamespace {
        if let mount = context(for: container)?.hostedConversations[conversationID] {
            guard !temporary else { throw HanlinHostError.staleContext }
            try mount.validate()
            return mount.session.context.namespace
        }
        return try configuration(for: container).namespace(conversationID: conversationID, temporary: temporary)
    }
}

public extension HanlinApplicationHostServices {
    /// Retain the original runtime, skill preparation, inline interactions and
    /// approvals. The embedding host contributes only its own validated tools.
    @MainActor
    func addingHost(_ host: any HanlinHostIntegration, session: HanlinHostSession,
                    onHostResult observer: @escaping @MainActor @Sendable (HanlinHostResultEvent) -> Void)
        -> HanlinApplicationHostServices {
        let router = HanlinEmbeddedToolRouter(original: self, editor: host, session: session)
        return .init(host: router, capabilities: router, interactions: interactions,
            onHostResult: { event in
                self.onHostResult?(event)
                if event.call.session == session { observer(event) }
            }, onHostProgress: onHostProgress, onRunCompletion: onRunCompletion,
            onSessionInvalidated: onSessionInvalidated)
    }
}

@MainActor
private final class HanlinEmbeddedToolRouter: HanlinHostCancellationDrainSource, HanlinHostAgentProfileSource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
    private let original: HanlinApplicationHostServices
    private let editor: any HanlinHostIntegration
    private let identity: HanlinHostSession
    private var dispatched: [HanlinToolInvocationID: any HanlinHostIntegration] = [:]

    init(original: HanlinApplicationHostServices, editor: any HanlinHostIntegration, session: HanlinHostSession) {
        self.original = original
        self.editor = editor
        self.identity = session
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        guard session == identity, try await original.host.context(for: session) == session.context,
              try await editor.context(for: session) == session.context else { throw HanlinHostError.staleContext }
        return session.context
    }

    private func routes(_ scope: HanlinHostContext) async throws
        -> (all: HanlinHostCatalog, sdk: HanlinHostCatalog, native: HanlinHostCatalog) {
        guard scope == identity.context else { throw HanlinHostError.staleContext }
        let sdk = try await original.host.catalog(for: scope)
        let native = try await editor.catalog(for: scope)
        try sdk.validate()
        try native.validate()
        guard sdk.context == scope, native.context == scope else { throw HanlinHostError.staleContext }
        let tools = sdk.tools + native.tools
        let revisionParts = [String(sdk.revision.rawValue), String(native.revision.rawValue)]
            + tools.map { $0.route.alias }
        let digest = SHA256.hash(data: try JSONEncoder().encode(revisionParts))
        let revision = digest.prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        let all = HanlinHostCatalog(apiVersion: apiVersion, revision: .init(revision), context: scope, tools: tools)
        try all.validate()
        return (all, sdk, native)
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try await routes(context).all
    }

    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        _ = try await context(for: session)
        let prepared = try await original.capabilities?.prepareStep(step, session: session)
        let native = try await routes(session.context).native
        return .init(activeAliases: (prepared?.activeAliases ?? []) + native.tools.map(\.route.alias),
            skillIDs: prepared?.skillIDs ?? [], instructions: prepared?.instructions ?? [])
    }

    func prepareAgentProfile(_ profile: HanlinAgentProfile, session: HanlinHostSession) async throws -> HanlinAgentToolScope {
        _ = try await context(for: session)
        guard let source = original.capabilities as? any HanlinHostAgentProfileSource else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        // A profile's existing grants never implicitly include editor tools.
        return try await source.prepareAgentProfile(profile, session: session)
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        _ = try await context(for: invocation.session)
        let catalogs = try await routes(identity.context)
        let request = invocation.request
        guard request.routingTableRevision == catalogs.all.revision,
              let entry = catalogs.all.tools.first(where: { $0.route.logicalToolID == request.logicalToolID }),
              entry.route.alias.utf8.elementsEqual(request.aliasUsed.utf8),
              entry.route.descriptorRevision == request.descriptorRevision,
              entry.writeGuarantee == invocation.writeGuarantee else { throw HanlinHostError.unknownTool }
        let isNative = catalogs.native.tools.contains { $0.route.logicalToolID == request.logicalToolID }
        let authority = isNative ? editor : original.host
        // Only the routing revision is translated, after validating the exact
        // combined revision. Both underlying hosts revalidate their own routes.
        let scoped = HanlinToolInvocationRequest(id: request.id, logicalToolID: request.logicalToolID,
            aliasUsed: request.aliasUsed, descriptorRevision: request.descriptorRevision,
            routingTableRevision: isNative ? catalogs.native.revision : catalogs.sdk.revision,
            arguments: request.arguments, origin: request.origin, appSessionID: request.appSessionID,
            runtimeSessionID: request.runtimeSessionID, grantIDs: request.grantIDs,
            idempotencyKey: request.idempotencyKey, deadline: request.deadline, limits: request.limits)
        try Task.checkCancellation()
        guard dispatched[request.id] == nil else { throw HanlinHostError.duplicateInvocation }
        dispatched[request.id] = authority
        return try await authority.execute(.init(request: scoped, session: identity, runID: invocation.runID,
            step: invocation.step, providerCallID: invocation.providerCallID, writeGuarantee: invocation.writeGuarantee,
            expectedRevision: invocation.expectedRevision, originalArgumentsJSON: invocation.originalArgumentsJSON,
            resultID: invocation.resultID), progress: progress)
    }

    func cancel(_ invocation: HanlinToolInvocationID) async {
        await dispatched[invocation]?.cancel(invocation)
    }

    func drainCancelledInvocation(_ invocation: HanlinToolInvocationID) async -> HanlinHostExecutionResult? {
        guard let source = dispatched[invocation] as? any HanlinHostCancellationDrainSource else { return nil }
        return await source.drainCancelledInvocation(invocation)
    }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        guard destination.context == identity.context else { throw HanlinHostError.staleContext }
        return try await editor.open(destination)
    }
}
