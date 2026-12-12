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
    private var originalDisplayedSource: HanlinWorkspaceLifetimeBinding?
    private var originalDisplayedSession: HanlinHostSession?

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

    /// The authenticated displayed source of this exact original Session. An
    /// omitted source returns nil; a supplied source that retired or was released
    /// throws. Its conversation and scene may differ from a workflow's target.
    @MainActor
    public func originalDisplayedLifetime(for session: HanlinHostSession) throws -> HanlinConversationLifetime? {
        guard let originalDisplayedSource else { return nil }
        guard originalDisplayedSession == session else { throw HanlinHostError.staleContext }
        return try originalDisplayedSource.requireCurrent()
    }

    /// Only the original producer attaches provenance after issuing its Session.
    /// Copying the ports and observers preserves the embedding host's contract.
    @MainActor
    func bindingOriginalDisplayedSource(_ source: HanlinWorkspaceLifetimeBinding,
                                        for session: HanlinHostSession) -> Self {
        var services = self
        services.originalDisplayedSource = source
        services.originalDisplayedSession = session
        return services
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

/// Immutable declaration metadata selected before the original request catalog
/// freezes. This value owns no executable source, registry or permission.
public struct HanlinApplicationToolPreparation: Hashable, Sendable {
    public let declarations: [HanlinHostTool]
    public let replacingNativeToolIDs: Set<HanlinLogicalToolID>

    private struct DeclarationIdentity: Codable, Hashable, Sendable {
        let alias: Data
        let descriptor: Data
        let writeGuarantee: String
        let originalInputSchemaJSON: Data?
    }
    private let identities: [DeclarationIdentity]
    private let declarationRevisions: [String]

    public init(declarations: [HanlinHostTool],
                replacingNativeToolIDs: Set<HanlinLogicalToolID> = []) throws {
        let ordered = declarations.sorted { $0.route.alias.utf8.lexicographicallyPrecedes($1.route.alias.utf8) }
        guard Set(ordered.map(\.route.alias)).count == ordered.count,
              Set(ordered.map(\.route.logicalToolID)).count == ordered.count else {
            throw HanlinHostError.duplicateAlias
        }
        for tool in ordered {
            guard !tool.route.alias.isEmpty, tool.route.alias.utf8.count <= 128,
                  tool.route.logicalToolID == tool.descriptor.logicalID,
                  tool.route.descriptorRevision == tool.descriptor.descriptorRevision,
                  tool.writeGuarantee != .readOnly || [.passive, .read, .sensitiveRead].contains(tool.descriptor.risk)
            else { throw HanlinHostError.invalidArguments }
        }
        self.declarations = ordered
        self.replacingNativeToolIDs = replacingNativeToolIDs
        self.identities = try ordered.map(Self.identity)
        self.declarationRevisions = try ordered.map {
            SHA256.hash(data: try Self.declarationBytes($0)).map { String(format: "%02x", $0) }.joined()
        }
    }

    public static func == (left: Self, right: Self) -> Bool {
        left.identities == right.identities && left.replacingNativeToolIDs == right.replacingNativeToolIDs
    }

    public func hash(into hasher: inout Hasher) {
        // Only local Hashable request identity; public catalog revisions use
        // the original deterministic catalog hash, never this Hasher.
        hasher.combine(identities)
        hasher.combine(replacingNativeToolIDs)
    }

    private static func identity(_ tool: HanlinHostTool) throws -> DeclarationIdentity {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return .init(alias: Data(tool.route.alias.utf8), descriptor: try encoder.encode(tool.descriptor),
                     writeGuarantee: tool.writeGuarantee.rawValue,
                     originalInputSchemaJSON: tool.originalInputSchemaJSON)
    }

    static func declarationBytes(_ tool: HanlinHostTool) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(identity(tool))
    }

    var aliases: Set<String> { Set(declarations.map(\.route.alias)) }

    func requireMatchingDeclarations(_ offered: [HanlinHostTool]) throws {
        guard Set(offered.map(\.route.alias)).count == offered.count else { throw HanlinHostError.duplicateAlias }
        for tool in offered {
            guard let index = declarations.firstIndex(where: { $0.route.alias == tool.route.alias }),
                  try Self.identity(tool) == identities[index] else { throw HanlinHostError.staleContext }
        }
    }

    /// Exact references for original profile, request and composer validation.
    /// Use makeAttachment() on these values; a missing or stale revision is refused.
    @MainActor
    public var capabilityDeclarations: [HanlinComposerCapabilityDescriptor] {
        zip(declarations, declarationRevisions).map { tool, revision in
            // A schema/effect change also changes the exact selection revision.
            return HanlinComposerCapabilityDescriptor(reference: .init(
                kind: UUID(uuidString: tool.route.logicalToolID.providerInstanceID.rawValue) == nil ? .tool : .mcp,
                sourceID: tool.route.logicalToolID.providerInstanceID.rawValue,
                capabilityID: tool.route.logicalToolID.localToolID.rawValue, revision: revision),
                title: tool.descriptor.title.preferredValue(),
                summary: tool.descriptor.summary.preferredValue(),
                systemImage: tool.descriptor.presentation.executionPresentation?.systemImage ?? "wrench.and.screwdriver")
        }
    }

    @MainActor
    var capabilityCatalog: [HanlinComposerCapabilityDescriptor] {
        HanlinComposerCapabilities.catalog(replacingToolIDs: replacingNativeToolIDs, adding: capabilityDeclarations)
    }
}

/// Configuration for one original Hanlin model container and its conversation
/// namespace. A host chooses storage and service scopes explicitly; importing
/// the package does not opt into Hanlin's CloudKit container or Keychain group.
@MainActor
public struct HanlinApplicationConfiguration {
    /// Controls inbound Bridge hosting only. Outbound MCP clients remain available in both roles.
    public enum ExternalAIRole: Sendable, Equatable {
        case client
        case host
    }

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
    public let externalAIRole: ExternalAIRole
    public let storage: Storage
    public let credentials: HanlinApplicationCredentials
    public let runtime: HanlinApplicationRuntimeConfiguration
    public let systemIntegrations: HanlinApplicationSystemIntegrations
    public let hostServices: HanlinApplicationHostServicesFactory?
    /// Nil preserves native preparation; an explicit choice never falls back to it.
    public let toolPreparation: HanlinApplicationToolPreparation?
    /// Optional original PR29 writer participation. Non-nil closes managed
    /// writes until an exact original source/store/access admission succeeds.
    public let legacyWriteAuthority: HanlinApplicationLegacyWriteAuthority?

    public init(appIdentifier: String, accountIdentifier: String = "default",
                workspaceIdentifier: String = "default", storage: Storage = .applicationSupport,
                externalAIRole: ExternalAIRole = .host,
                credentials: HanlinApplicationCredentials? = nil,
                runtime: HanlinApplicationRuntimeConfiguration? = nil,
                systemIntegrations: HanlinApplicationSystemIntegrations = .init(),
                hostServices: HanlinApplicationHostServicesFactory? = nil,
                legacyWriteAuthority: HanlinApplicationLegacyWriteAuthority? = nil,
                toolPreparation: HanlinApplicationToolPreparation? = nil) {
        self.appIdentifier = appIdentifier
        self.accountIdentifier = accountIdentifier
        self.workspaceIdentifier = workspaceIdentifier
        self.externalAIRole = externalAIRole
        self.storage = storage
        let credentialScope = SHA256.hash(data: Data((accountIdentifier + "\u{0}" + workspaceIdentifier).utf8))
            .map { String(format: "%02x", $0) }.joined()
        self.credentials = credentials ?? .init(service: appIdentifier + ".provider-credentials." + credentialScope)
        self.runtime = runtime ?? .applicationSupport(appIdentifier: appIdentifier)
        self.systemIntegrations = systemIntegrations
        self.hostServices = hostServices
        self.toolPreparation = toolPreparation
        self.legacyWriteAuthority = legacyWriteAuthority
    }

    /// Preserves the original app's durable namespace, credentials and runtime.
    public static var hanlin: Self {
        .init(appIdentifier: "hanlin", accountIdentifier: "local-personal-library",
              workspaceIdentifier: "swiftdata", storage: .hanlin, externalAIRole: .client,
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
        init(container: ModelContainer, credentials: HanlinApplicationCredentials) {
            self.container = container
            self.credentials = credentials
        }
    }
    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]

    func register(_ container: ModelContainer, credentials: HanlinApplicationCredentials) {
        lock.lock()
        defer { lock.unlock() }
        entries = entries.filter { $0.value.container != nil }
        entries[ObjectIdentifier(container)] = Entry(container: container, credentials: credentials)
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
}
