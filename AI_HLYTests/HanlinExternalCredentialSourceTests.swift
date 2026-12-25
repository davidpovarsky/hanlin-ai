import Foundation
import HanlinScriptExtensions
import Security
import SwiftData
import Testing
@testable import AI_Hanlin

/// A stand-in for a host's shared store. Every key is made up.
private final class FakeSharedStore: HanlinExternalCredentialSource, @unchecked Sendable {
    private let lock = NSLock()
    private var _accounts: [HanlinExternalAccount]
    private var _keys: [String: String]
    private var _last: HanlinExternalModelSelection?
    private var _failure: Error?
    private var _listeners: [AsyncStream<Void>.Continuation] = []
    private var _drafts: [HanlinExternalAccountDraft] = []
    private var _addedModels: [String: [String]] = [:]
    let canAddAccounts = true

    init(_ accounts: [HanlinExternalAccount], keys: [String: String], last: HanlinExternalModelSelection? = nil) {
        _accounts = accounts; _keys = keys; _last = last
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }
        return try body()
    }

    var last: HanlinExternalModelSelection? { locked { _last } }
    var drafts: [HanlinExternalAccountDraft] { locked { _drafts } }
    var addedModels: [String: [String]] { locked { _addedModels } }
    func fail(with error: Error?) { locked { _failure = error } }
    func setLast(_ value: HanlinExternalModelSelection?) { locked { _last = value } }
    func set(_ accounts: [HanlinExternalAccount]) { locked { _accounts = accounts } }
    func remove(_ reference: String) {
        locked { _accounts.removeAll { $0.reference == reference }; _keys[reference] = nil }
    }
    func signal() { locked { _listeners }.forEach { $0.yield() } }

    func accounts() async throws -> [HanlinExternalAccount] {
        try locked { if let _failure { throw _failure }; return _accounts }
    }
    func credential(for reference: String, endpoint: URL) throws -> String {
        try locked {
            if let _failure { throw _failure }
            guard let key = _keys[reference] else { throw HanlinExternalCredentialError.accountNotFound }
            guard endpoint.host == "shared.invalid" else { throw HanlinExternalCredentialError.endpointNotApproved }
            return key
        }
    }
    func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in locked { _listeners.append(continuation) } }
    }
    func lastUsedModel() async throws -> HanlinExternalModelSelection? { last }
    func recordLastUsedModel(_ selection: HanlinExternalModelSelection) async throws { setLast(selection) }
    func addAccount(_ draft: HanlinExternalAccountDraft) async throws -> HanlinExternalAccount {
        try locked {
            if let _failure { throw _failure }
            _drafts.append(draft)
            let account = HanlinExternalAccount(reference: "added-\(_drafts.count)", provider: draft.provider ?? "added-provider",
                providerName: draft.displayName, displayName: draft.displayName, endpoint: draft.endpoint, api: draft.api)
            _accounts.append(account); _keys[account.reference] = draft.secret
            return account
        }
    }
    func addModels(_ models: [HanlinExternalModel], to reference: String) async throws {
        locked { _addedModels[reference, default: []] += models.map(\.id) }
    }
}

@MainActor
private final class Fixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shared-accounts-" + UUID().uuidString)
    let suite = "shared-accounts-tests-" + UUID().uuidString
    let service = "hanlin.shared-accounts.tests." + UUID().uuidString
    let defaults: UserDefaults
    let source: FakeSharedStore?
    private(set) var container: ModelContainer!
    private(set) var state: HanlinProviderState!

    var storeURL: URL { directory.appendingPathComponent("Chat.store") }
    var context: ModelContext { container.mainContext }
    var access: HanlinApplicationModelAccess { .init(context: context) }
    var external: HanlinExternalAccounts { state.externalAccounts! }

    init(_ source: FakeSharedStore?) throws {
        self.source = source
        defaults = try #require(UserDefaults(suiteName: suite))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try open()
    }

    /// Opens the same store again, as a new launch does.
    func open() throws {
        let configuration = HanlinApplicationConfiguration(appIdentifier: suite, storage: .file(storeURL),
            credentials: .init(service: service), externalCredentials: source)
        container = try configuration.makeModelContainer()
        state = HanlinProviderState(configuration: configuration, container: container, defaults: defaults)
    }

    @discardableResult
    func provider(_ company: String, key: String = "") throws -> APIKeys {
        let row = APIKeys(name: company, company: company, key: "",
            requestURL: "https://shared.invalid/v1/chat/completions", isHidden: key.isEmpty)
        if key.isEmpty { context.insert(row); try context.save() }
        else { try HanlinAppProviderCredentials.shared.insert(row, value: key, in: context) }
        return row
    }

    @discardableResult
    func model(_ name: String, _ company: String, position: Int = 0) throws -> AllModels {
        let row = AllModels(name: name, displayName: name, position: position, company: company)
        context.insert(row); try context.save()
        return row
    }

    func row(_ company: String) throws -> APIKeys { try access.provider(company) }
    func visibleModels(_ company: String) throws -> Set<String> {
        var names = Set<String>()
        for model in try access.orderedModels() where model.company == company && !model.isHidden {
            names.insert((model.name ?? "").components(separatedBy: "_repeat_")[0])
        }
        return names
    }

    func remove() {
        state = nil; container = nil
        defaults.removePersistentDomain(forName: suite)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        try? FileManager.default.removeItem(at: directory)
    }
}

private let sharedKey = "made-up-shared-key-7731"
private func account(_ reference: String = "ref-a", provider: String = "OPENAI", isDefault: Bool = false,
                     models: [HanlinExternalModel]? = [.init(id: "shared-model")]) -> HanlinExternalAccount {
    .init(reference: reference, provider: provider, providerName: "Example", displayName: "Account " + reference,
          endpoint: URL(string: "https://shared.invalid/v1/chat/completions"), isDefault: isDefault, models: models)
}

/// The store before this change: the same entity, without the two new columns.
private enum PreviousStore {
    @Model final class APIKeys {
        var name: String? = ""
        var company: String? = ""
        var key: String? = ""
        var requestURL: String? = nil
        var isHidden: Bool = true
        var help: String = ""
        var apiTypeRawValue: String = "OpenAI"
        var fromRawValue: String = "system"
        var timestamp: Date = Date()
        var autoProbeCapabilities: Bool = true
        init(company: String, key: String) { self.company = company; self.key = key; isHidden = false }
    }
}

@MainActor
@Suite("Shared accounts of a host", .serialized)
struct HanlinExternalCredentialSourceTests {
    // MARK: Without a source

    @Test func withoutASourceKeysAndSelectionWorkAsBefore() throws {
        let fixture = try Fixture(nil); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        let first = try fixture.model("first", "OPENAI")
        #expect(fixture.state.externalAccounts == nil)
        #expect(row.externalCredentialReference == nil)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-private")
        // Nothing used yet: the original rule still picks the first model.
        let record = try HanlinConversationCreation.create(in: fixture.context)
        #expect(record.selectedModelID == first.id)
    }

    @Test func aRowWithAReferenceAndNoSourceNeverUsesItsPrivateKey() throws {
        let fixture = try Fixture(nil); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        row.externalCredentialReference = "ref-a"
        #expect(throws: HanlinAppProviderCredentials.Failure.externalSourceMissing) {
            try HanlinAppProviderCredentials.shared.resolve(row)
        }
        #expect(!row.preservesCredentialSelection)
    }

    // MARK: Accounts and models

    @Test func anAccountFillsAnEmptyProviderAndAddsItsModels() async throws {
        let source = FakeSharedStore([account(models: [.init(id: "on"), .init(id: "off", isEnabled: false)])],
                                     keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == "ref-a")
        #expect(!row.isHidden && !row.hasPrivateCredential)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == sharedKey)
        #expect(try fixture.visibleModels("OPENAI") == ["on"])
        #expect(HanlinApplicationProvider(row).externalCredentialReference == "ref-a")
    }

    @Test func anUnknownProviderBecomesACustomOne() async throws {
        let source = FakeSharedStore([account(provider: "custom-1")], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        try await fixture.external.refresh()
        let row = try fixture.row("custom-1")
        #expect(row.from == .custom && row.name == "Example")
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == sharedKey)
    }

    @Test func severalAccountsWithoutADefaultAreLeftToThePerson() async throws {
        let source = FakeSharedStore([account("ref-a"), account("ref-b")], keys: ["ref-a": "one", "ref-b": "two"])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == nil)
        source.set([account("ref-a"), account("ref-b", isDefault: true)])
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == "ref-b")
    }

    @Test func aPrivateKeyStaysInUseUntilThePersonSwitchesAndIsKeptAfterwards() async throws {
        let source = FakeSharedStore([account()], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        let stored = row.key
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == nil)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-private")

        try fixture.external.use("ref-a", for: row)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == sharedKey)
        #expect(row.key == stored)
        try fixture.external.use(nil, for: row)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-private")
    }

    @Test func aRemovedAccountIsAClearErrorAndNoOtherKeyAnswers() async throws {
        let source = FakeSharedStore([account("ref-a"), account("ref-b")], keys: ["ref-a": sharedKey, "ref-b": "other-account"])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        let model = try fixture.model("shared-model", "OPENAI")
        try await fixture.external.refresh()
        try fixture.external.use("ref-a", for: row)

        source.remove("ref-a")
        // Fails at once, before the list was read again.
        #expect(throws: HanlinAppProviderCredentials.Failure.externalAccountRemoved) {
            try HanlinAppProviderCredentials.shared.resolve(row)
        }
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == "ref-a")
        #expect(row.resolvedKey == nil)
        #expect(throws: HanlinAppProviderCredentials.Failure.externalAccountRemoved) {
            try fixture.access.requireSelectable(model)
        }
        let message = HanlinAppProviderCredentials.userMessage(for: HanlinAppProviderCredentials.Failure.externalAccountRemoved)
        #expect(!message.isEmpty && !message.contains("error."))
    }

    @Test func anUnapprovedAddressAndAnUnreadableStoreFailWithoutTheirDetails() async throws {
        let source = FakeSharedStore([account()], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        #expect(throws: HanlinAppProviderCredentials.Failure.externalEndpointNotApproved) {
            try HanlinAppProviderCredentials.shared.resolve(row, destination: URL(string: "https://elsewhere.invalid/tts"))
        }
        struct Leaky: Error { let value = sharedKey }
        source.fail(with: Leaky())
        #expect(throws: HanlinAppProviderCredentials.Failure.externalSourceUnavailable) {
            try HanlinAppProviderCredentials.shared.resolve(row)
        }
        // A locked store must not look like removed accounts.
        #expect(row.preservesCredentialSelection)
        await #expect(throws: Leaky.self) { try await fixture.external.refresh() }
        #expect(row.externalCredentialReference == "ref-a" && !fixture.external.isMissing("ref-a"))
    }

    @Test func aChangeFromAnotherAppUpdatesTheLists() async throws {
        let source = FakeSharedStore([account(models: [.init(id: "one"), .init(id: "two")])], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        try fixture.provider("OPENAI")
        fixture.external.start()
        try await expect { try fixture.visibleModels("OPENAI") == ["one", "two"] }
        // Hidden here only: a later change to another model must not show it again.
        try #require(fixture.access.orderedModels().first { $0.displayName == "two" }).isHidden = true
        source.set([account(models: [.init(id: "one", isEnabled: false), .init(id: "two"), .init(id: "three")])])
        source.signal()
        try await expect { try fixture.visibleModels("OPENAI") == ["three"] }
        source.set([account(models: [.init(id: "one"), .init(id: "two")])])
        source.signal()
        try await expect { try fixture.visibleModels("OPENAI") == ["one"] }
    }

    private func expect(_ condition: () throws -> Bool) async throws {
        for _ in 0..<200 where try !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(try condition())
    }

    // MARK: Adding

    @Test func anAccountAddedHereGoesToTheSharedStoreOnly() async throws {
        let source = FakeSharedStore([], keys: [:])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let endpoint = try #require(URL(string: "https://shared.invalid/v1/chat/completions"))
        let draft = HanlinExternalAccountDraft(provider: nil, displayName: "Mine", endpoint: endpoint, api: .openAI, secret: sharedKey)
        #expect(!"\(draft)".contains(sharedKey) && !String(reflecting: draft).contains(sharedKey))
        try await fixture.external.add(draft)
        let row = try fixture.row("added-provider")
        #expect(row.externalCredentialReference == "added-1" && !row.hasPrivateCredential)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == sharedKey)

        let added = try fixture.access.createModel(modelID: "typed", displayName: "Typed", provider: "added-provider",
                                                   capabilities: .init(), isHidden: false)
        await fixture.external.share(try fixture.access.model(added.id))
        #expect(source.addedModels == ["added-1": ["typed"]])
    }

    @Test func aFailedAddSavesNothingHere() async throws {
        let source = FakeSharedStore([], keys: [:])
        let fixture = try Fixture(source); defer { fixture.remove() }
        source.fail(with: HanlinExternalCredentialError.unavailable)
        let endpoint = try #require(URL(string: "https://shared.invalid/v1/chat/completions"))
        await #expect(throws: HanlinAppProviderCredentials.Failure.externalSourceUnavailable) {
            try await fixture.external.add(.init(provider: nil, displayName: "Mine", endpoint: endpoint, api: .openAI, secret: sharedKey))
        }
        #expect(try fixture.context.fetch(FetchDescriptor<APIKeys>()).isEmpty)
    }

    @Test func aStoreThatCannotBeReadSaysSoAndKeepsTheRows() async throws {
        let source = FakeSharedStore([account()], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        #expect(fixture.external.loadFailure == nil)
        for (error, failure) in [(HanlinExternalCredentialError.accessDenied, HanlinAppProviderCredentials.Failure.externalSourceDenied),
                                 (.unavailable, .externalSourceUnavailable)] {
            source.fail(with: error)
            try? await fixture.external.refresh()
            #expect(fixture.external.loadFailure == failure && failure.errorDescription?.isEmpty == false)
            #expect(row.externalCredentialReference == "ref-a" && !row.isHidden && row.preservesCredentialSelection)
            #expect(throws: failure) { try HanlinAppProviderCredentials.shared.resolve(row) }
        }
        source.fail(with: nil)
        try await fixture.external.refresh()
        #expect(fixture.external.loadFailure == nil)
    }

    @Test func copyingAPrivateKeyKeepsIt() async throws {
        let source = FakeSharedStore([], keys: [:])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        try await fixture.external.refresh()
        #expect(source.drafts.isEmpty, "Nothing is copied before a person asks")
        try await fixture.external.add(.init(provider: "OPENAI", displayName: "OpenAI", endpoint: #require(row.credentialEndpoint),
                                             api: .openAI, secret: "made-up-private"), for: row)
        #expect(row.externalCredentialReference == "added-1" && row.hasPrivateCredential)
        try fixture.external.use(nil, for: row)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-private")
    }

    // MARK: The key stays outside

    @Test func theSharedKeyReachesNoFileEditorOrExport() async throws {
        let source = FakeSharedStore([account()], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI", key: "made-up-private")
        try await fixture.external.refresh()
        try fixture.external.use("ref-a", for: row)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == sharedKey)

        var draft = HanlinCredentialEditDraft()
        try draft.load(row)
        #expect(draft.text.isEmpty && draft.isReadyToSave && !draft.canMigrate(row))
        let stored = row.key
        try draft.save(to: row, in: fixture.context)
        #expect(row.key == stored && row.externalCredentialReference == "ref-a")

        // The extension's file carries keys. It gets neither the shared key nor the unused private one.
        let file = fixture.directory.appendingPathComponent("compact.json")
        let store = HanlinCompactAgentConfigStore(customURL: file)
        try HanlinScriptingPlatformAIIntegration(modelContext: fixture.context, compactConfigStore: store).publishCompactAgentConfig()
        #expect(try store.load() == nil)

        let saved = try HanlinConversationCreation.create(in: fixture.context, modelID: fixture.access.orderedModels()[0].id)
        #expect(saved.selectedModelID != nil)
        for name in try FileManager.default.subpathsOfDirectory(atPath: fixture.directory.path) {
            let url = fixture.directory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url) else { continue }
            #expect(data.range(of: Data(sharedKey.utf8)) == nil, "\(name)")
            #expect(data.range(of: Data(sharedKey.utf16.flatMap { [UInt8($0 & 0xff), UInt8($0 >> 8)] })) == nil, "\(name)")
        }
        #expect(!"\(fixture.defaults.persistentDomain(forName: fixture.suite) ?? [:])".contains(sharedKey))
    }

    @Test func typingAPrivateKeyIsASwitchAwayFromTheSharedAccount() async throws {
        let source = FakeSharedStore([account()], keys: ["ref-a": sharedKey])
        let fixture = try Fixture(source); defer { fixture.remove() }
        let row = try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        var draft = HanlinCredentialEditDraft()
        try draft.load(row)
        draft.replaceText("made-up-typed")
        try draft.save(to: row, in: fixture.context)
        #expect(row.externalCredentialReference == nil)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-typed")
        try await fixture.external.refresh()
        #expect(row.externalCredentialReference == nil)
    }

    // MARK: Last model

    @Test func theLastModelSurvivesARelaunchWithoutASource() throws {
        let fixture = try Fixture(nil); defer { fixture.remove() }
        try fixture.provider("OPENAI", key: "made-up-private")
        try fixture.model("first", "OPENAI", position: 0)
        let second = try fixture.model("second", "OPENAI", position: 1).id
        let chat = try HanlinConversationCreation.create(in: fixture.context)
        #expect(chat.selectedModelID != second)
        try fixture.access.selectModel(second, for: chat)
        try fixture.open()
        #expect(fixture.state.lastUsedModel.resolve() == .model(second))
        #expect(try HanlinConversationCreation.create(in: fixture.context).selectedModelID == second)
    }

    @Test func aLastModelThatIsGoneLeavesNoSelection() throws {
        let fixture = try Fixture(nil); defer { fixture.remove() }
        try fixture.provider("OPENAI", key: "made-up-private")
        try fixture.model("first", "OPENAI", position: 0)
        let second = try fixture.model("second", "OPENAI", position: 1)
        fixture.state.lastUsedModel.record(second)
        let id = second.id
        fixture.context.delete(second); try fixture.context.save()
        #expect(fixture.state.lastUsedModel.resolve() == .unavailable(id))
        let chat = try HanlinConversationCreation.create(in: fixture.context)
        #expect(chat.useModel == nil)
        #expect(throws: (any Error).self) { try fixture.access.selectedModel(for: chat) }
        let models = try fixture.access.orderedModels()
        let providers = try fixture.context.fetch(FetchDescriptor<APIKeys>())
        #expect(HanlinConversationCreation.initialModelIndex(models: models, providers: providers, container: fixture.container) == -1)
    }

    @Test func theSharedLastModelIsUsedAndWrittenBack() async throws {
        let source = FakeSharedStore([account(models: [.init(id: "one"), .init(id: "two")])], keys: ["ref-a": sharedKey],
                                     last: .init(reference: "ref-a", modelID: "two"))
        let fixture = try Fixture(source); defer { fixture.remove() }
        try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        let models = try fixture.access.orderedModels()
        let one = try #require(models.first { $0.displayName == "one" })
        let two = try #require(models.first { $0.displayName == "two" })
        #expect(fixture.state.lastUsedModel.resolve() == .model(two.id))

        fixture.state.lastUsedModel.record(one)
        try await expect { source.last?.modelID == "one" && fixture.state.lastUsedModel.choice?.isConfirmed == true }
        source.setLast(.init(reference: "ref-a", modelID: "two"))
        try await fixture.external.refresh()
        #expect(fixture.state.lastUsedModel.resolve() == .model(two.id))
    }

    @Test func theLastModelNeverMovesToAnotherAccount() async throws {
        let source = FakeSharedStore([account("ref-a", isDefault: true), account("ref-b")],
                                     keys: ["ref-a": sharedKey, "ref-b": "other-account"],
                                     last: .init(reference: "ref-a", modelID: "shared-model"))
        let fixture = try Fixture(source); defer { fixture.remove() }
        try fixture.provider("OPENAI")
        try await fixture.external.refresh()
        guard case .model = fixture.state.lastUsedModel.resolve() else { Issue.record("The last model is missing"); return }
        source.remove("ref-a"); source.setLast(nil)
        try await fixture.external.refresh()
        guard case .unavailable = fixture.state.lastUsedModel.resolve() else { Issue.record("Another account was used"); return }
        #expect(try fixture.row("OPENAI").externalCredentialReference == "ref-a")
    }

    // MARK: Existing stores

    @Test func aStoreFromBeforeThisChangeOpensWithItsKeys() throws {
        let fixture = try Fixture(nil); defer { fixture.remove() }
        let url = fixture.directory.appendingPathComponent("Previous.store")
        do {
            let old = try ModelContainer(for: PreviousStore.APIKeys.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            old.mainContext.insert(PreviousStore.APIKeys(company: "OPENAI", key: "made-up-legacy"))
            try old.mainContext.save()
        }
        let container = try HanlinApplicationConfiguration(appIdentifier: fixture.suite, storage: .file(url)).makeModelContainer()
        let row = try #require(container.mainContext.fetch(FetchDescriptor<APIKeys>()).first)
        #expect(row.company == "OPENAI" && row.key == "made-up-legacy" && !row.isHidden)
        #expect(row.externalCredentialReference == nil && row.externalModelStates.isEmpty)
        #expect(try HanlinAppProviderCredentials.shared.resolve(row) == "made-up-legacy")
    }
}
