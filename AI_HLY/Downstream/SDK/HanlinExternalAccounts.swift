import Foundation
import HanlinLocalization
import Observation
import SwiftData

enum HanlinExternalAccountText {
    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "SharedAccounts", bundle: HanlinLocalization.bundle)
    }
}

/// The provider state that belongs to one original store. Its context owns it; views and
/// writers that only have a `ModelContext` find it here.
@MainActor
final class HanlinProviderState {
    private final class Entry {
        weak var state: HanlinProviderState?
        init(_ state: HanlinProviderState) { self.state = state }
    }
    private static var entries: [ObjectIdentifier: Entry] = [:]

    let lastUsedModel: HanlinLastUsedModel
    let externalAccounts: HanlinExternalAccounts?
    private weak var container: ModelContainer?

    init(configuration: HanlinApplicationConfiguration, container: ModelContainer,
         defaults: UserDefaults = .standard) {
        self.container = container
        let source = configuration.externalCredentials
        let lastUsedModel = configuration.makeLastUsedModel(container: container, defaults: defaults)
        self.lastUsedModel = lastUsedModel
        externalAccounts = source.map {
            HanlinExternalAccounts(source: $0, container: container, lastUsedModel: lastUsedModel)
        }
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: configuration.credentials,
                                                            external: source)
        Self.entries = Self.entries.filter { $0.value.state != nil }
        Self.entries[ObjectIdentifier(container)] = Entry(self)
    }

    static func current(for container: ModelContainer?) -> HanlinProviderState? {
        guard let container, let state = entries[ObjectIdentifier(container)]?.state,
              state.container === container else { return nil }
        return state
    }
}

/// Shows a host's external accounts in the original provider and model rows. A row keeps
/// the account's reference only; every request reads the key from the source.
@MainActor @Observable
final class HanlinExternalAccounts {
    @ObservationIgnored let source: any HanlinExternalCredentialSource
    @ObservationIgnored private weak var container: ModelContainer?
    @ObservationIgnored private let lastUsedModel: HanlinLastUsedModel
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var refreshing: Task<Void, Error>?
    private(set) var accounts: [HanlinExternalAccount] = []
    /// False until the store was read once: before that a missing account proves nothing.
    private(set) var isLoaded = false
    /// Why the last read failed, or nil after a good one. The providers screen shows it:
    /// without it an unreadable store looks like a store without accounts.
    private(set) var loadFailure: HanlinAppProviderCredentials.Failure?

    init(source: any HanlinExternalCredentialSource, container: ModelContainer, lastUsedModel: HanlinLastUsedModel) {
        self.source = source
        self.container = container
        self.lastUsedModel = lastUsedModel
    }

    deinit { observation?.cancel() }

    static func current(for container: ModelContainer?) -> HanlinExternalAccounts? {
        HanlinProviderState.current(for: container)?.externalAccounts
    }

    func start() {
        guard observation == nil else { return }
        let changes = source.changes()
        observation = Task { [weak self] in
            // Listening starts before the first read, so a change in between is not lost.
            try? await self?.refresh()
            for await _ in changes {
                guard !Task.isCancelled else { return }
                // A failed read keeps the rows as they are; the next change tries again.
                try? await self?.refresh()
            }
        }
    }

    /// One read at a time, so an older answer can never replace a newer one.
    func refresh() async throws {
        let previous = refreshing
        let task = Task { @MainActor [weak self] in
            _ = try? await previous?.value
            guard let self else { return }
            let selection: HanlinExternalModelSelection?
            do {
                let accounts = try await source.accounts()
                selection = try? await source.lastUsedModel()
                try apply(accounts)
                loadFailure = nil
            } catch {
                loadFailure = HanlinAppProviderCredentials.externalFailure(error)
                throw error
            }
            if let selection { lastUsedModel.adopt(selection) }
        }
        refreshing = task
        try await task.value
    }

    func accounts(forProvider identifier: String?) -> [HanlinExternalAccount] {
        guard let identifier else { return [] }
        return accounts.filter { $0.provider == identifier }
    }

    func account(_ reference: String?) -> HanlinExternalAccount? {
        guard let reference else { return nil }
        return accounts.first { $0.reference == reference }
    }

    func isMissing(_ reference: String) -> Bool { isLoaded && account(reference) == nil }

    // MARK: Rows

    private func apply(_ accounts: [HanlinExternalAccount]) throws {
        guard let context = container?.mainContext else { return }
        // Same rule as the catalog refresh: a failed save must not take host edits with it.
        if context.hasChanges { try context.save() }
        do {
            let rows = Dictionary(grouping: try context.fetch(FetchDescriptor<APIKeys>()), by: { $0.company ?? "" })
            for (provider, candidates) in Dictionary(grouping: accounts, by: \.provider) {
                guard Self.canUseAccounts(provider) else { continue }
                // Several accounts without a default: the person chooses, not the SDK.
                let start = candidates.count == 1 ? candidates[0] : candidates.first(where: \.isDefault)
                if let existing = rows[provider] {
                    guard existing.count == 1, let row = existing.first, let start,
                          row.externalCredentialReference == nil, !row.hasPrivateCredential else { continue }
                    row.externalCredentialReference = start.reference
                    row.isHidden = false
                } else if let start {
                    context.insert(APIKeys(name: start.providerName, company: provider,
                        requestURL: start.endpoint?.absoluteString, isHidden: false,
                        apiType: start.api.original, from: .custom,
                        externalCredentialReference: start.reference))
                }
            }
            let byReference = Dictionary(accounts.map { ($0.reference, $0) }, uniquingKeysWith: { first, _ in first })
            var models = try context.fetch(FetchDescriptor<AllModels>())
            for row in try context.fetch(FetchDescriptor<APIKeys>()) {
                // A row whose account is gone keeps its reference. Clearing it would let
                // another account or an old private key answer in its place.
                guard let account = row.externalCredentialReference.flatMap({ byReference[$0] }) else { continue }
                update(row, from: account, models: &models, in: context)
            }
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
        self.accounts = accounts
        isLoaded = true
    }

    private func update(_ row: APIKeys, from account: HanlinExternalAccount,
                        models: inout [AllModels], in context: ModelContext) {
        // A row that also holds a private key keeps its address: that key belongs to it.
        if row.from == .custom, !row.hasPrivateCredential {
            if row.name != account.providerName { row.name = account.providerName }
            if let endpoint = account.endpoint?.absoluteString, row.requestURL != endpoint { row.requestURL = endpoint }
            if row.apiType != account.api.original { row.apiType = account.api.original }
        }
        guard let shared = account.models, let company = row.company else { return }
        let previous = row.externalModelStates
        let states = Dictionary(shared.map { ($0.id, $0.isEnabled) }, uniquingKeysWith: { first, _ in first })
        guard previous != states else { return }
        var position = (models.compactMap(\.position).max() ?? 0) + 1
        var handled = Set<String>()
        let removed = previous.keys.filter { states[$0] == nil }.map { HanlinExternalModel(id: $0, isEnabled: false) }
        // Only what changed in the store is applied. A model hidden in this app stays hidden.
        for model in shared + removed where handled.insert(model.id).inserted && previous[model.id] != model.isEnabled {
            let existing = models.filter { $0.company == company && $0.identity == "model"
                && restoreBaseModelName(from: $0.name ?? "") == model.id }
            if !existing.isEmpty {
                existing.forEach { $0.isHidden = !model.isEnabled }
            } else if model.isEnabled {
                let imageOnly = ModelRefreshService.isKnownImageOnlyModelID(model.id)
                let added = AllModels(name: model.id + "_repeat_" + company, displayName: model.displayName,
                    position: position, company: company, price: -1,
                    supportsTextGen: !imageOnly, supportsImageGen: imageOnly, systemProvision: false)
                context.insert(added)
                models.append(added)
                position += 1
            }
        }
        row.externalModelStates = states
    }

    private static func canUseAccounts(_ provider: String) -> Bool {
        !["", "LOCAL", "LAN", "APPLE", "HANLIN", "HANLIN_OPEN", HanlinCoreAIModelCatalogAdapter.company.uppercased()]
            .contains(provider.uppercased())
    }

    // MARK: A person's choices

    /// Nil returns to the key stored in this app, which was kept all along.
    func use(_ reference: String?, for row: APIKeys) throws {
        guard let context = row.modelContext, context.container === container else {
            throw HanlinAppProviderCredentials.Failure.staleRecord
        }
        if let reference {
            guard let account = account(reference), account.provider == row.company else {
                throw HanlinAppProviderCredentials.Failure.externalAccountRemoved
            }
        }
        if context.hasChanges { try context.save() }
        row.externalCredentialReference = reference
        row.isHidden = false
        row.timestamp = Date()
        do { try context.save() } catch { context.rollback(); throw error }
        lastUsedModel.providerSwitched(row)
        if context === container?.mainContext { try apply(accounts) }
    }

    /// Saves an account in the shared store and uses it. The key goes to the source only;
    /// after a failure nothing is saved here instead.
    func add(_ draft: HanlinExternalAccountDraft, for row: APIKeys? = nil) async throws {
        let account: HanlinExternalAccount
        do { account = try await source.addAccount(draft) }
        catch { throw HanlinAppProviderCredentials.externalFailure(error) }
        // Applied directly: a failed read here would ask the person to save it twice.
        try apply(accounts.filter { $0.reference != account.reference } + [account])
        if let row, row.externalCredentialReference != account.reference { try use(account.reference, for: row) }
    }

    /// Offers a model added here to the other apps. The local model stays if this fails.
    func share(_ model: AllModels) async {
        guard let context = container?.mainContext,
              let row = try? HanlinApplicationModelAccess(context: context).provider(model.company ?? ""),
              let reference = row.externalCredentialReference, account(reference) != nil else { return }
        let id = restoreBaseModelName(from: model.name ?? "")
        try? await source.addModels([.init(id: id, displayName: model.displayName)], to: reference)
    }
}

/// The last model used, kept between launches for every host. Only identifiers are saved.
@MainActor
final class HanlinLastUsedModel {
    enum Resolution: Equatable {
        case neverUsed
        /// The model or its account is gone. Callers must not choose another one.
        case unavailable(UUID)
        case model(UUID)
    }

    struct Choice: Codable, Equatable {
        var modelRecordID: UUID?
        var provider: String?
        var modelID: String
        /// Nil for a model that used a key of this app, or no key.
        var externalReference: String?
        /// Until the shared store accepted this choice, its older value must not replace it.
        var isConfirmed = false
    }

    private let defaults: UserDefaults?
    private let key: String
    private weak var container: ModelContainer?
    private let source: (any HanlinExternalCredentialSource)?
    private(set) var choice: Choice?

    /// Nil defaults keep the choice in memory, for a store that is itself in memory.
    init(defaults: UserDefaults?, key: String, container: ModelContainer,
         source: (any HanlinExternalCredentialSource)?) {
        self.defaults = defaults; self.key = key; self.container = container; self.source = source
        choice = defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(Choice.self, from: $0) }
    }

    static func current(for container: ModelContainer?) -> HanlinLastUsedModel? {
        HanlinProviderState.current(for: container)?.lastUsedModel
    }

    private func store(_ value: Choice) {
        guard choice != value else { return }
        choice = value
        if let data = try? JSONEncoder().encode(value) { defaults?.set(data, forKey: key) }
    }

    func record(_ model: AllModels) {
        guard model.identity == nil || model.identity == "model", model.supportsTextGen, let name = model.name,
              let context = container?.mainContext else { return }
        let provider = try? HanlinApplicationModelAccess(context: context).provider(model.company ?? "")
        let value = Choice(modelRecordID: model.id, provider: model.company,
            modelID: restoreBaseModelName(from: name), externalReference: provider?.externalCredentialReference)
        store(value)
        guard let source, let reference = value.externalReference else { return }
        Task { [weak self] in
            try? await source.recordLastUsedModel(.init(reference: reference, modelID: value.modelID))
            // A later choice may have been made meanwhile.
            guard let self, choice == value, (try? await source.lastUsedModel())
                == HanlinExternalModelSelection(reference: reference, modelID: value.modelID), choice == value else { return }
            var confirmed = value
            confirmed.isConfirmed = true
            store(confirmed)
        }
    }

    /// The store's value replaces a shared choice, but not a model this app used last with
    /// its own key: that is this app's own choice, and the store cannot describe it.
    func adopt(_ selection: HanlinExternalModelSelection) {
        if let choice, choice.externalReference == nil || !choice.isConfirmed { return }
        guard choice?.externalReference != selection.reference || choice?.modelID != selection.modelID else { return }
        store(.init(modelRecordID: nil, provider: nil, modelID: selection.modelID,
                    externalReference: selection.reference, isConfirmed: true))
    }

    /// The person moved this provider to another key. The same model stays the last one.
    func providerSwitched(_ row: APIKeys) {
        guard let choice, let id = choice.modelRecordID, choice.provider == row.company,
              let context = container?.mainContext,
              let model = try? HanlinApplicationModelAccess(context: context).model(id) else { return }
        record(model)
    }

    func resolve() -> Resolution {
        guard let choice, let context = container?.mainContext else { return .neverUsed }
        let access = HanlinApplicationModelAccess(context: context)
        let missing = Resolution.unavailable(choice.modelRecordID ?? UUID())
        let model: AllModels
        if let id = choice.modelRecordID {
            guard let row = try? access.model(id) else { return missing }
            model = row
        } else {
            guard let reference = choice.externalReference,
                  let rows = try? context.fetch(FetchDescriptor<APIKeys>()),
                  let company = rows.first(where: { $0.externalCredentialReference == reference })?.company,
                  let match = try? access.orderedModels().first(where: { $0.company == company
                      && $0.identity == "model" && restoreBaseModelName(from: $0.name ?? "") == choice.modelID })
            else { return missing }
            model = match
        }
        // The provider may use another account now, and that is not the one chosen here.
        guard (try? access.requireSelectable(model)) != nil,
              (try? access.provider(model.company ?? ""))?.externalCredentialReference == choice.externalReference
        else { return .unavailable(model.id) }
        return .model(model.id)
    }
}

public extension HanlinApplicationContext {
    /// The accounts of the host's source, as last read. Empty without a source.
    var sharedAccounts: [HanlinExternalAccount] { providerState.externalAccounts?.accounts ?? [] }

    /// What people are told when the host's source could not be read, or nil when it was.
    var sharedAccountsFailure: String? { providerState.externalAccounts?.loadFailure?.errorDescription }

    /// Reads the host's source now. Changes are followed without calling this.
    func refreshExternalAccounts() async throws {
        guard let externalAccounts = providerState.externalAccounts else { return }
        dataManager.preloadDataIfNeeded()
        try await externalAccounts.refresh()
    }

    /// Moves a provider to an external account, or with nil back to this app's own key.
    func useExternalAccount(_ reference: String?, forProvider identifier: String) throws {
        guard let externalAccounts = providerState.externalAccounts else { throw HanlinAppProviderCredentials.Failure.externalSourceMissing }
        try externalAccounts.use(reference,
            for: HanlinApplicationModelAccess(context: modelContainer.mainContext).provider(identifier))
    }

    /// The model a new conversation starts with. Nil when none was used yet, or when it
    /// or its account is no longer available.
    var lastUsedModelID: UUID? {
        guard case .model(let id) = providerState.lastUsedModel.resolve() else { return nil }
        return id
    }

    /// For a host with its own model picker. The SDK's screens record their own choices.
    func recordLastUsedModel(_ id: UUID) throws {
        providerState.lastUsedModel.record(try HanlinApplicationModelAccess(context: modelContainer.mainContext).model(id))
    }
}
