import Foundation

/// Accounts a host keeps outside the SDK, for example in a store several apps share.
/// The SDK saves only an account's reference. It asks for the key at each request and
/// never writes it to its database, a file, a log or an export.
///
/// Without a source the SDK works with its own provider keys only.
public protocol HanlinExternalCredentialSource: Sendable {
    /// Every account this app may use. Throw when the store cannot be read: an empty
    /// list means that the accounts were removed.
    func accounts() async throws -> [HanlinExternalAccount]

    /// The key, read now. `endpoint` is the address the key will be sent to; refuse one
    /// the account was not approved for. Throw `HanlinExternalCredentialError`: any other
    /// error is reported as `.unavailable`, so that its text cannot reach the screen.
    /// Called on any thread, also while a screen is drawn.
    func credential(for reference: String, endpoint: URL) throws -> String

    /// A value after each change, also one made by another app. It carries no data.
    func changes() -> AsyncStream<Void>

    /// The last model used, or nil when there is none or it is no longer available.
    func lastUsedModel() async throws -> HanlinExternalModelSelection?
    func recordLastUsedModel(_ selection: HanlinExternalModelSelection) async throws

    /// True when people may add accounts to this store from the SDK's screens.
    var canAddAccounts: Bool { get }
    func addAccount(_ draft: HanlinExternalAccountDraft) async throws -> HanlinExternalAccount
    /// Adds to the account's models. It must not remove the ones already there.
    func addModels(_ models: [HanlinExternalModel], to reference: String) async throws
}

public extension HanlinExternalCredentialSource {
    var canAddAccounts: Bool { false }
    func addAccount(_ draft: HanlinExternalAccountDraft) async throws -> HanlinExternalAccount {
        throw HanlinExternalCredentialError.unavailable
    }
    func addModels(_ models: [HanlinExternalModel], to reference: String) async throws {}
}

public enum HanlinExternalCredentialError: Error, Equatable, Sendable {
    /// The account was removed.
    case accountNotFound
    /// The account exists, but not for this server.
    case endpointNotApproved
    /// The account exists, but its key can no longer be used, for example because it expired.
    case accountNotUsable
    /// The store cannot be read now, for example before the first unlock.
    case unavailable
    /// This app has no access to the store at all. Unlocking or waiting does not help, so
    /// people must not be told to try that.
    case accessDenied
}

public struct HanlinExternalModel: Hashable, Sendable {
    /// The identifier the provider expects in a request.
    public var id: String
    public var displayName: String
    public var isEnabled: Bool

    public init(id: String, displayName: String? = nil, isEnabled: Bool = true) {
        self.id = id; self.displayName = displayName ?? id; self.isEnabled = isEnabled
    }
}

public struct HanlinExternalAccount: Identifiable, Hashable, Sendable {
    public var id: String { reference }
    /// Stable, unique among all accounts, and not secret: the SDK saves it.
    public var reference: String
    /// The SDK's provider identifier, such as `OPENAI`, `GOOGLE` or `ANTHROPIC`. Any other
    /// value must be stable: it becomes a custom provider.
    public var provider: String
    /// Shown for a custom provider only.
    public var providerName: String
    public var displayName: String
    /// The full request address, such as `https://example.com/v1/chat/completions`.
    /// Used for a custom provider; the SDK knows the addresses of its own providers.
    public var endpoint: URL?
    public var api: HanlinApplicationProviderAPI
    /// Marks the account to start with when a provider has more than one.
    public var isDefault: Bool
    /// Nil when the store holds no model list for this account.
    public var models: [HanlinExternalModel]?

    public init(reference: String, provider: String, providerName: String, displayName: String,
                endpoint: URL? = nil, api: HanlinApplicationProviderAPI = .openAI,
                isDefault: Bool = false, models: [HanlinExternalModel]? = nil) {
        self.reference = reference; self.provider = provider; self.providerName = providerName
        self.displayName = displayName; self.endpoint = endpoint; self.api = api
        self.isDefault = isDefault; self.models = models
    }
}

public struct HanlinExternalModelSelection: Hashable, Sendable {
    public var reference: String
    public var modelID: String
    public init(reference: String, modelID: String) { self.reference = reference; self.modelID = modelID }
}

/// An account a person entered in the SDK's own form, on its way to the shared store.
/// Printing or reflecting it does not show the key.
public struct HanlinExternalAccountDraft: Sendable, CustomStringConvertible, CustomReflectable {
    /// Nil for a new custom provider: the store chooses its identifier.
    public let provider: String?
    public let displayName: String
    public let endpoint: URL
    public let api: HanlinApplicationProviderAPI
    public let secret: String

    public init(provider: String?, displayName: String, endpoint: URL,
                api: HanlinApplicationProviderAPI, secret: String) {
        self.provider = provider; self.displayName = displayName
        self.endpoint = endpoint; self.api = api; self.secret = secret
    }

    public var description: String { "HanlinExternalAccountDraft(\(provider ?? "custom"))" }
    public var customMirror: Mirror { Mirror(self, children: [("provider", provider ?? "custom")]) }
}
