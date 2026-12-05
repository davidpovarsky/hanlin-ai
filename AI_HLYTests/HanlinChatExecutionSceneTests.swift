import Foundation
import Observation
import SwiftData
import SwiftUI
import Testing
import UIKit
import HanlinAgentCore
import HanlinHostContracts
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
@testable import AI_Hanlin

enum HanlinChatExecutionSceneEntry: Sendable {
    case wrapper, sdkResolver, legacyInitializer
}

/// The original schema, rows and profile writer are used without a provider
/// request. The fixture supplies only inert host identity and native UI events.
@MainActor
final class HanlinChatExecutionSceneFixture {
    let container: ModelContainer
    let row: ChatRecords
    let profile: HanlinAgentProfile
    let conversationID: UUID
    let conversationPersistentID: PersistentIdentifier
    let originalProfileBytes: String?

    init(conversationID: UUID? = nil) throws {
        container = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let base = AllModels(name: "scene-native-form", displayName: "Scene form model", position: 0,
            company: "SCENE_NATIVE_TEST", systemProvision: false)
        context.insert(base)
        context.insert(APIKeys(name: "Scene metadata only", company: "SCENE_NATIVE_TEST",
            requestURL: "https://example.invalid", isHidden: false, from: .custom,
            autoProbeCapabilities: false))
        let requested = HanlinAgentProfile(name: "Original Chat Home",
            model: .init(provider: "SCENE_NATIVE_TEST", modelID: "scene-native-form"),
            defaultToolExposure: .disabled,
            home: .init(kind: .openUI, content: .object(["source": .string(Self.source)])))
        let agent = try HanlinAgentEditorPersistence.makeRow(profile: requested, base: base,
            position: 1, context: context)
        context.insert(agent)
        profile = try #require(try agent.agentProfileSnapshot())
        originalProfileBytes = agent.agentProfileJSON
        row = ChatRecords(name: "Original scene conversation", type: "chat", useModel: 1)
        if let conversationID { row.id = conversationID }
        row.selectedModelID = agent.id
        row.input = "Original composer draft טיוטה"
        context.insert(row)
        context.insert(UserInfo(useMemory: false, useMap: false, useCalendar: false, useSearch: false,
            useKnowledge: false, useCode: false, useHealth: false, useWeather: false, useCanvas: false))
        try context.save()
        self.conversationID = try #require(row.id)
        conversationPersistentID = row.persistentModelID
    }

    func snapshot(sceneID: UUID) throws -> MessagePresentationSnapshot? {
        // A second context must observe the committed Save, not an unsaved
        // mutation of the same @Model object displayed by the native Chat.
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        defer { withExtendedLifetime(reader) {} }
        let identifier: UUID? = conversationID
        var fetch = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == identifier })
        fetch.fetchLimit = 2
        let rows = try reader.fetch(fetch)
        try #require(rows.count == 1)
        let committed = try #require(rows.first)
        try #require(committed.persistentModelID == conversationPersistentID)
        guard let bytes = committed.agentSDKRecordData else { return nil }
        let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
        let key = HanlinAgentHomeStateKey(profileID: profile.id, profileRevision: profile.revision,
            conversationID: conversationID, sceneID: sceneID)
        guard let state = record.agentHomeStates?.first(where: { $0.key == key }) else { return nil }
        try state.validate(conversationID: conversationID)
        return try JSONDecoder().decode(MessagePresentationSnapshot.self, from: state.value.canonicalJSONData())
    }

    func expectNoConversationExecution() throws {
        #expect(row.messages?.isEmpty ?? true)
        let models = try container.mainContext.fetch(FetchDescriptor<AllModels>())
        #expect(models.count == 2)
        #expect(models.first(where: { $0.id == profile.id })?.agentProfileJSON == originalProfileBytes)
        #expect(try container.mainContext.fetch(FetchDescriptor<APIKeys>()).count == 1)
        if let bytes = row.agentSDKRecordData {
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
            #expect(record.entries.isEmpty)
        }
    }

    func expectNoCommittedConversationExecution() throws {
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        defer { withExtendedLifetime(reader) {} }
        let identifier: UUID? = conversationID
        var fetch = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == identifier })
        fetch.fetchLimit = 2
        let rows = try reader.fetch(fetch)
        try #require(rows.count == 1)
        let committed = try #require(rows.first)
        try #require(committed.persistentModelID == conversationPersistentID)
        #expect(committed.messages?.isEmpty ?? true)
        #expect(committed.agentSDKRecordData == nil)
        #expect(try reader.fetchCount(FetchDescriptor<ChatMessages>()) == 0)
    }

    static let source = """
    $draft = "Initial scene home"
    field = Input("sceneDraft", "Scene home draft", "text", null, $draft)
    root = Stack([field])
    """
}

// These are internal declarations so Swift's Observation/Testing macro output
// has the same visibility as the actual argument and fixture types it uses.
@MainActor @Observable
final class HanlinChatExecutionSceneMount {
    let entry: HanlinChatExecutionSceneEntry
    let bridge = HanlinActiveComposerSessionBridge()
    let destination: HanlinConversationDestination
    var sceneID: UUID?
    var shown = true

    init(_ fixture: HanlinChatExecutionSceneFixture, entry: HanlinChatExecutionSceneEntry, sceneID: UUID?) {
        self.entry = entry
        self.sceneID = sceneID
        destination = .init(conversationID: fixture.conversationID)
        bridge.expectedActiveSessionID = fixture.conversationID
    }
}

@MainActor
private struct HanlinChatExecutionSceneRoot: View {
    let fixture: HanlinChatExecutionSceneFixture
    let mount: HanlinChatExecutionSceneMount

    private var legacyConversation: ChatView {
        // Preserve the old initializer as a function reference, not just a
        // trailing call that could silently bind to a new defaulted overload.
        let original: @MainActor (ChatRecords, HanlinConversationSurface, CGFloat?, CGSize?, UUID?) -> ChatView =
            ChatView.init(chatRecord:surface:externalComposerBottomInset:availableComposerWorkspaceSize:matchedMessageID:)
        return original(fixture.row, .full, nil, nil, nil)
    }

    var body: some View {
        NavigationStack {
            if mount.shown {
                Group {
                    switch mount.entry {
                    case .wrapper:
                        ChatViewWrapper(chatRecord: fixture.row, matchedMessageID: nil)
                    case .sdkResolver:
                        HanlinResolvedConversationView(destination: mount.destination)
                    case .legacyInitializer:
                        legacyConversation
                    }
                }
                // This is the exact original provider's optional environment
                // value. A stable modifier keeps hot nil/UUID replacements on
                // the SAME Chat mount; .id(scene) would hide the lifetime bug.
                .environment(\.hanlinAIExecutionSceneID, mount.sceneID)
            }
        }
        .modelContainer(fixture.container)
        .environment(\.hanlinComposerSessionBridge, mount.bridge)
    }
}

/// Observes the original MainActor ModelContext and autosave task. It never
/// writes, resumes, cancels or substitutes either production owner.
@MainActor
private final class HanlinParentDraftCoverProbe {
    let fixture: HanlinChatExecutionSceneFixture
    private var notification: (any NSObjectProtocol)?
    private var expectedText: String?
    private(set) var editedAt: ContinuousClock.Instant?
    private(set) var committedAt: ContinuousClock.Instant?
    private(set) var failures: [String] = []
    private(set) var entered: [UUID] = []
    private(set) var finished: [UUID] = []

    init(_ fixture: HanlinChatExecutionSceneFixture) {
        self.fixture = fixture
        // The exact main context performs every original write on MainActor.
        // Read the committed store synchronously at didSave, not later when a
        // second write could manufacture an earlier timestamp's evidence.
        notification = NotificationCenter.default.addObserver(forName: ModelContext.didSave,
            object: fixture.container.mainContext, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.didSave() }
            }
    }

    func stop() {
        if let notification { NotificationCenter.default.removeObserver(notification) }
        notification = nil
    }

    func observe(_ event: HanlinDraftPersistenceTaskEvent) {
        switch event {
        case .entered(let activationID): entered.append(activationID)
        case .finished(let activationID): finished.append(activationID)
        }
    }

    func arm(for text: String) -> ContinuousClock.Instant {
        expectedText = text
        committedAt = nil
        failures.removeAll()
        let start = ContinuousClock.now
        editedAt = start
        return start
    }

    func committedText() throws -> String {
        let reader = ModelContext(fixture.container)
        reader.autosaveEnabled = false
        defer { withExtendedLifetime(reader) {} }
        let identifier: UUID? = fixture.conversationID
        var fetch = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == identifier })
        fetch.fetchLimit = 2
        let rows = try reader.fetch(fetch)
        try #require(rows.count == 1)
        let committed = try #require(rows.first)
        try #require(committed.persistentModelID == fixture.conversationPersistentID)
        return try #require(committed.input)
    }

    private func didSave() {
        guard let expectedText, committedAt == nil else { return }
        let time = ContinuousClock.now
        do {
            if try committedText().utf8.elementsEqual(expectedText.utf8) { committedAt = time }
        } catch { failures.append(error.localizedDescription) }
    }
}

/// These cases mount the original Chat constructors, not a direct Home fixture.
/// They do not claim OS SceneStorage restoration, producer drain, a physical
/// swipe, public SDK artifact ABI, or a real provider request.
@Suite(.serialized)
@MainActor
struct HanlinChatExecutionSceneTests {
    enum Replacement: Sendable { case otherScene, absent }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinChatExecutionSceneEntry.wrapper, .sdkResolver])
    func savedHomeSurvivesActualChatLeaveAndRemountInTheSameHostScene(entry: HanlinChatExecutionSceneEntry) async throws {
        let fixture = try HanlinChatExecutionSceneFixture(), sceneID = UUID()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: entry, sceneID: sceneID)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await ready(mount, in: host.view)
            let firstField = try #require(homeField(in: host.view))
            let firstInput = try #require(mount.bridge.activeEndpoint?.readInputCommit?())
            let saved = "Saved in the actual Chat נשמר 🙂"
            try editHome(saved, in: host.view)
            try await activate("hanlin-agent-home-save", in: host.view)
            try await eventually { try fixture.snapshot(sceneID: sceneID)?.values["$draft"] == .string(saved) }
            let composerDraft = "Keep this draft across Chat remount שמור טיוטה"
            try editComposer(composerDraft, in: host.view)
            #expect(mount.bridge.activeEndpoint?.currentMessage == composerDraft)

            // The original bridge commits native input and joins Home release
            // before this actual containing route removes Chat from the tree.
            try await leave(fixture, mount: mount, in: host.view)
            var staleContinuations = 0
            do {
                _ = try await firstInput.perform({}, { staleContinuations += 1; return true })
                Issue.record("A retained input callback from the removed Chat was admitted")
            } catch let error as HanlinHostError { #expect(error == .staleContext) }
            #expect(staleContinuations == 0)

            mount.shown = true
            try await ready(mount, in: host.view, expectedHome: saved)
            let secondField = try #require(homeField(in: host.view))
            #expect(secondField !== firstField, "The real native Home field must have been recreated")
            let secondInput = try #require(mount.bridge.activeEndpoint?.readInputCommit?())
            #expect(secondInput.id != firstInput.id)
            #expect(mount.bridge.activeEndpoint?.currentMessage == composerDraft)
            #expect(composerField(in: host.view)?.text == composerDraft)
            let restored = try #require(try fixture.snapshot(sceneID: sceneID))
            #expect(restored.values["$draft"] == .string(saved))
            try fixture.expectNoConversationExecution()
            try await leave(fixture, mount: mount, in: host.view)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func twoNativeWindowsKeepDistinctOriginalHomeKeysForTheSameConversation() async throws {
        let fixture = try HanlinChatExecutionSceneFixture(), firstScene = UUID(), secondScene = UUID()
        let first = HanlinChatExecutionSceneMount(fixture, entry: .wrapper, sceneID: firstScene)
        let second = HanlinChatExecutionSceneMount(fixture, entry: .sdkResolver, sceneID: secondScene)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: first)) { firstHost in
            try await ready(first, in: firstHost.view)
            try editHome("First window חלון ראשון", in: firstHost.view)
            try await activate("hanlin-agent-home-save", in: firstHost.view)
            try await eventually { try fixture.snapshot(sceneID: firstScene)?.values["$draft"] == .string("First window חלון ראשון") }
            try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: second)) { secondHost in
                #expect(firstHost.view.window !== secondHost.view.window)
                try await ready(second, in: secondHost.view)
                #expect(try fixture.snapshot(sceneID: secondScene) == nil)
                try editHome("Second window חלון שני", in: secondHost.view)
                try await activate("hanlin-agent-home-save", in: secondHost.view)
                try await eventually { try fixture.snapshot(sceneID: secondScene)?.values["$draft"] == .string("Second window חלון שני") }
                let firstState = try #require(try fixture.snapshot(sceneID: firstScene))
                let secondState = try #require(try fixture.snapshot(sceneID: secondScene))
                #expect(firstState.values["$draft"] == .string("First window חלון ראשון"))
                #expect(secondState.values["$draft"] == .string("Second window חלון שני"))
                #expect(homeField(in: firstHost.view)?.text == "First window חלון ראשון")
                try fixture.expectNoConversationExecution()
                try await leave(fixture, mount: second, in: secondHost.view)
            }
            // The other window advanced the record CAS. Do not turn teardown
            // into a stale save; explicit discard releases the original facade.
            try await leave(fixture, mount: first, in: firstHost.view, choice: .discard)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinChatExecutionSceneEntry.legacyInitializer, .sdkResolver])
    func absentHostScopeKeepsTheOrdinaryEndpointButDoesNotAdmitRestorableHome(entry: HanlinChatExecutionSceneEntry) async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: entry, sceneID: nil)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                mount.bridge.activeEndpoint?.isReadyToSend == true &&
                accessibilityElement("hanlin-agent-home-unavailable", in: host.view) != nil
            }
            let endpoint = try #require(mount.bridge.activeEndpoint)
            try endpoint.validateInputOwner?()
            #expect(endpoint.readInputCommit?() == nil)
            #expect(accessibilityElement("hanlin-agent-home-save", in: host.view) == nil)
            #expect(accessibilityElement("hanlin-chat-execution-scene-unavailable", in: host.view) == nil)
            #expect(endpoint.currentMessage == "Original composer draft טיוטה")
            #expect(fixture.row.agentSDKRecordData == nil)
            try fixture.expectNoConversationExecution()
            // This proves ordinary endpoint admission, not a provider Send.
            try await leave(fixture, mount: mount, in: host.view)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [Replacement.otherScene, .absent])
    func changedHostScopeRetiresOriginalInputAndSendCallbacksWithoutReplacingTheDraft(replacement: Replacement) async throws {
        let fixture = try HanlinChatExecutionSceneFixture(), originalScene = UUID(), changedScene = UUID()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: .sdkResolver, sceneID: originalScene)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await ready(mount, in: host.view)
            try editHome("Saved before scope change נשמר", in: host.view)
            try await activate("hanlin-agent-home-save", in: host.view)
            try await eventually { try fixture.snapshot(sceneID: originalScene)?.values["$draft"] == .string("Saved before scope change נשמר") }
            let originalField = try #require(homeField(in: host.view))
            let unsaved = "Keep the actual uncommitted field ללא שמירה"
            try editHome(unsaved, in: host.view)
            try editComposer("Retain this exact draft שמור 🙂", in: host.view)
            let originalEndpoint = try #require(mount.bridge.activeEndpoint)
            let originalInput = try #require(originalEndpoint.readInputCommit?())
            mount.sceneID = replacement == .otherScene ? changedScene : nil
            try await eventually {
                guard let current = mount.bridge.activeEndpoint else { return false }
                return !current.isReadyToSend && current.registrationToken != originalEndpoint.registrationToken &&
                    accessibilityElement("hanlin-chat-execution-scene-unavailable", in: host.view) != nil
            }
            let retiredEndpoint = try #require(mount.bridge.activeEndpoint)
            #expect(retiredEndpoint.sessionID == fixture.conversationID)
            #expect(retiredEndpoint.chatRecord === fixture.row)
            #expect(retiredEndpoint.currentMessage == "Retain this exact draft שמור 🙂")
            #expect(composerField(in: host.view)?.text == "Retain this exact draft שמור 🙂")
            #expect(mount.bridge.homeMessage.isEmpty, "The compact Home draft is not a replacement for this Chat draft")
            #expect(retiredEndpoint.readInputCommit?()?.id == originalInput.id,
                    "The original form barrier must survive withdrawal until its release and accepted departure")
            try await eventually { homeField(in: host.view) === originalField }
            #expect(originalField.text == unsaved)
            do {
                try originalEndpoint.validateInputOwner?()
                Issue.record("The old registration remained valid after the host scope changed")
            } catch let error as HanlinComposerInputCommitError { #expect(error == .replaced) }
            var continuations = 0
            do {
                _ = try await originalInput.perform({}, { continuations += 1; return true })
                Issue.record("The old Home input admitted a continuation in a replaced scene")
            } catch let error as HanlinHostError { #expect(error == .staleContext) }
            #expect(continuations == 0)
            originalEndpoint.onSendUser()
            originalEndpoint.onSendObserve()
            try fixture.expectNoConversationExecution()
            let saved = try #require(try fixture.snapshot(sceneID: originalScene))
            #expect(saved.values["$draft"] == .string("Saved before scope change נשמר"))
            #expect(try fixture.snapshot(sceneID: changedScene) == nil)

            // Returning the original UUID cannot revive a retired mount. A
            // real producer retirement/join remains an independent prerequisite.
            mount.sceneID = originalScene
            try await eventually { accessibilityElement("hanlin-chat-execution-scene-unavailable", in: host.view) != nil }
            #expect(mount.bridge.activeEndpoint?.isReadyToSend == false)
            do {
                try #require(mount.bridge.activeEndpoint).validateInputOwner?()
                Issue.record("Changing the UUID back revived a retired endpoint")
            } catch let error as HanlinComposerInputCommitError { #expect(error == .replaced) }
            try fixture.expectNoConversationExecution()

            // Normal navigation first attempts the original Save, which must
            // fail after revocation. Only the same explicit Discard may leave,
            // after the real Home's retained release has completed.
            var routes = 0
            let requestedScene = mount.sceneID
            mount.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.conversationID,
                validating: {
                    guard mount.shown, mount.sceneID == requestedScene else { throw HanlinHostError.staleContext }
                }, perform: { routes += 1; mount.shown = false })
            try await eventually { mount.bridge.navigationFailure != nil }
            let failure = try #require(mount.bridge.navigationFailure)
            #expect(failure.message == HanlinHostError.staleContext.localizedDescription)
            #expect(routes == 0 && mount.shown && mount.bridge.requiresNavigationPreparation)
            #expect(mount.bridge.activeEndpoint?.readInputCommit?()?.id == originalInput.id)
            #expect(homeField(in: host.view) === originalField && originalField.text == unsaved)
            #expect(try fixture.snapshot(sceneID: originalScene)?.values["$draft"] == .string("Saved before scope change נשמר"))
            mount.bridge.retryNavigationFailure(id: failure.id, choice: .discard)
            try await eventually { routes == 1 && mount.bridge.activeEndpoint == nil && homeField(in: host.view) == nil }
            #expect(!mount.shown && mount.bridge.navigationFailure == nil)
            #expect(try fixture.snapshot(sceneID: originalScene)?.values["$draft"] == .string("Saved before scope change נשמר"))
            #expect(try fixture.snapshot(sceneID: changedScene) == nil)
            try fixture.expectNoConversationExecution()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func addingScopeToAnAlreadyMountedLegacyHostRequiresRetirementBeforeLiveHome() async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: .sdkResolver, sceneID: nil)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await eventually { mount.bridge.activeEndpoint?.isReadyToSend == true }
            let original = try #require(mount.bridge.activeEndpoint)
            let supplied = UUID()
            mount.sceneID = supplied
            try await eventually {
                mount.bridge.activeEndpoint?.isReadyToSend == false &&
                accessibilityElement("hanlin-chat-execution-scene-unavailable", in: host.view) != nil
            }
            #expect(mount.bridge.activeEndpoint?.readInputCommit?() == nil)
            #expect(mount.bridge.activeEndpoint?.currentMessage == original.currentMessage)
            #expect(try fixture.snapshot(sceneID: supplied) == nil)
            do {
                try original.validateInputOwner?()
                Issue.record("The retained legacy endpoint survived a hot scope installation")
            } catch let error as HanlinComposerInputCommitError { #expect(error == .replaced) }
            try fixture.expectNoConversationExecution()

            // No mounted Home exists to join its rowless operation. Ordinary
            // isResponding == false cannot certify the original producer join.
            var routes = 0
            mount.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.conversationID,
                validating: {}, perform: { routes += 1 })
            let failure = try #require(mount.bridge.navigationFailure)
            #expect(failure.message == HanlinComposerInputCommitError.replaced.localizedDescription)
            mount.bridge.retryNavigationFailure(id: failure.id, choice: .discard)
            let retried = try #require(mount.bridge.navigationFailure)
            #expect(retried.id != failure.id && routes == 0 && mount.shown)
            #expect(mount.bridge.activeEndpoint?.currentMessage == original.currentMessage)
            #expect(mount.bridge.activeEndpoint?.readInputCommit?() == nil)
            // Explicit fixture teardown is not a claim that product leave or
            // hot replacement has acquired the still-pending producer contract.
            mount.shown = false
            try await eventually { mount.bridge.activeEndpoint == nil }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aCurrentOriginalCancelWithoutARunDoesNotCreateAnInterruptionReceipt() async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: .legacyInitializer, sceneID: nil)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                mount.bridge.activeEndpoint?.isReadyToSend == true &&
                accessibilityElement("hanlin-agent-home-unavailable", in: host.view) != nil &&
                composerField(in: host.view) != nil
            }
            let original = try #require(mount.bridge.activeEndpoint)
            let editor = try #require(composerField(in: host.view))
            let validateOwner = try #require(original.validateInputOwner)
            try validateOwner()
            try #require(original.readInputCommit?() == nil && !original.isResponding.wrappedValue)
            try #require(original.chatTemps.wrappedValue.isEmpty)
            try fixture.expectNoCommittedConversationExecution()

            let draft = "Keep the actual no-run draft ללא ריצה"
            try editComposer(draft, in: host.view)
            let feedback = original.isFeedBack.wrappedValue
            original.onCancel()

            // This actual State binding is the positive witness that the
            // original current callback ran; an inert replacement closure
            // would not satisfy it. No model/provider request was started.
            #expect(original.isFeedBack.wrappedValue == !feedback)
            #expect(original.chatTemps.wrappedValue.isEmpty)
            #expect(original.currentMessage == draft && editor.text == draft)
            #expect(composerField(in: host.view) === editor)
            #expect(mount.bridge.activeEndpoint?.registrationToken == original.registrationToken)
            try fixture.expectNoConversationExecution()
            try fixture.expectNoCommittedConversationExecution()
            try await leave(fixture, mount: mount, in: host.view)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aRetainedCancelCannotActAfterTheSameChatRetiresItsRegistration() async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let mount = HanlinChatExecutionSceneMount(fixture, entry: .sdkResolver, sceneID: nil)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                mount.bridge.activeEndpoint?.isReadyToSend == true &&
                accessibilityElement("hanlin-agent-home-unavailable", in: host.view) != nil &&
                composerField(in: host.view) != nil
            }
            let original = try #require(mount.bridge.activeEndpoint)
            let editor = try #require(composerField(in: host.view))
            let draft = "Retain this exact cancellation draft שמור 🙂"
            try editComposer(draft, in: host.view)
            try #require(original.readInputCommit?() == nil && !original.isResponding.wrappedValue)

            mount.sceneID = UUID()
            try await eventually {
                guard let current = mount.bridge.activeEndpoint else { return false }
                return current.registrationToken != original.registrationToken && !current.isReadyToSend &&
                    accessibilityElement("hanlin-chat-execution-scene-unavailable", in: host.view) != nil
            }
            let current = try #require(mount.bridge.activeEndpoint)
            try #require(composerField(in: host.view) === editor)
            try #require(editor.window === host.view.window)
            try #require(current.chatRecord === fixture.row && current.sessionID == fixture.conversationID)
            let feedback = current.isFeedBack.wrappedValue

            original.onCancel()

            // Observe the live original State through both endpoint values.
            // A removed persistence fallback alone cannot satisfy this guard:
            // an admitted stale callback would still toggle feedback.
            #expect(current.isFeedBack.wrappedValue == feedback)
            #expect(original.isFeedBack.wrappedValue == feedback)
            #expect(mount.bridge.activeEndpoint?.registrationToken == current.registrationToken)
            #expect(current.currentMessage == draft && editor.text == draft)
            #expect(current.chatTemps.wrappedValue.isEmpty)
            #expect(composerField(in: host.view) === editor)
            try fixture.expectNoConversationExecution()
            try fixture.expectNoCommittedConversationExecution()

            // No form owns a completed producer join after this hot retirement.
            // This is fixture teardown, not successful product navigation.
            mount.shown = false
            try await eventually { mount.bridge.activeEndpoint == nil }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aRetainedCancelCannotBorrowAnUnchangedTokenAfterSameUUIDOriginReplacement() async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let replacement = try HanlinChatExecutionSceneFixture(conversationID: fixture.conversationID)
        try #require(replacement.row !== fixture.row)
        try #require(replacement.container.mainContext !== fixture.container.mainContext)
        try #require(replacement.conversationID == fixture.conversationID)
        let mount = HanlinChatExecutionSceneMount(fixture, entry: .wrapper, sceneID: nil)
        try await withHost(HanlinChatExecutionSceneRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                mount.bridge.activeEndpoint?.isReadyToSend == true &&
                accessibilityElement("hanlin-agent-home-unavailable", in: host.view) != nil &&
                composerField(in: host.view) != nil
            }
            let original = try #require(mount.bridge.activeEndpoint)
            let editor = try #require(composerField(in: host.view))
            let bridge = mount.bridge
            let draft = "Same mounted draft, different original row אותו מזהה"
            try editComposer(draft, in: host.view)
            try #require(presentedAlert(in: host) == nil)
            try #require(original.readInputCommit?() == nil && !original.isResponding.wrappedValue)

            // Replace only real inputs of the same original root/View type.
            // There is no .id, second Chat or replacement endpoint owner.
            host.rootView = HanlinChatExecutionSceneRoot(fixture: replacement, mount: mount)
            let unavailable = String(localized: "execution_scene_retired_message",
                table: "ExecutionScene", bundle: HanlinLocalization.bundle)
            let saveFailure = String(localized: "chat_save_failed_title",
                table: "ConversationPersistence", bundle: HanlinLocalization.bundle)
            try await eventually {
                guard let alert = presentedAlert(in: host) else { return false }
                return alert.title == saveFailure && alert.message == unavailable
            }
            // The actual parent's source observer has now retired its writer.
            // Require unchanged native and registration identities, so a
            // remount/token rotation cannot masquerade as this specific case.
            try #require(composerField(in: host.view) === editor)
            try #require(editor.window === host.view.window)
            let current = try #require(mount.bridge.activeEndpoint)
            try #require(host.rootView.mount === mount && mount.bridge === bridge)
            try #require(current.registrationToken == original.registrationToken)
            let validateOldRegistration = try #require(original.validateInputOwner)
            try validateOldRegistration()
            let feedback = current.isFeedBack.wrappedValue

            original.onCancel()

            #expect(current.isFeedBack.wrappedValue == feedback)
            #expect(original.isFeedBack.wrappedValue == feedback)
            #expect(mount.bridge.activeEndpoint?.registrationToken == original.registrationToken)
            #expect(original.currentMessage == draft && editor.text == draft)
            #expect(original.chatTemps.wrappedValue.isEmpty)
            #expect(presentedAlert(in: host)?.title == saveFailure)
            #expect(presentedAlert(in: host)?.message == unavailable)
            try fixture.expectNoConversationExecution()
            try replacement.expectNoConversationExecution()
            try fixture.expectNoCommittedConversationExecution()
            try replacement.expectNoCommittedConversationExecution()

            // Source retirement is not a hot-rebind/producer-drain acceptance.
            mount.shown = false
            try await eventually { mount.bridge.activeEndpoint == nil }
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func mainTabSettingsCoverFlushesRecentDraftAndResumesSameComposer(leaveEmpty: Bool) async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let context = fixture.container.mainContext
        context.autosaveEnabled = false
        let probe = HanlinParentDraftCoverProbe(fixture)
        defer { probe.stop() }
        let originalText = try #require(fixture.row.input)
        let coverText = leaveEmpty ? "" : "Recent native draft שלום e\u{301} 👩🏽‍💻"
        let resumedText = leaveEmpty ? "After intentionally empty draft — חזרה" : "After Settings — saved again e\u{301}"
        let content = MainTabView(deepLinkTarget: .constant(nil))
            .modelContainer(fixture.container)
            // Ordinary legacy Chat remains usable without a live Home scope.
            .environment(\.hanlinAIExecutionSceneID, nil)
            .environment(\.hanlinDraftPersistenceTaskObserver, { probe.observe($0) })
        try await withHost(content) { host in
            let window = try #require(host.view.window)
            try #require(UIDevice.current.userInterfaceIdiom == .pad,
                "This original parent-cover case belongs to the iPad App gate")
            // A real UIWindow/hosting hierarchy at a wide fixture viewport,
            // not an OS rotation or Windowed Apps acceptance claim.
            window.frame = CGRect(origin: window.frame.origin, size: CGSize(width: 1024, height: 768))
            host.view.frame = window.bounds
            host.view.layoutIfNeeded()
            try await eventually {
                composerField(in: host.view)?.text == originalText &&
                accessibilityElement("hanlin-chat-transcript", in: host.view) != nil &&
                accessibilityElement("hanlin-settings-tab", in: host.view) != nil &&
                probe.entered.last.map { probe.finished.contains($0) } == true
            }
            let originalEditor = try #require(composerField(in: host.view))
            let settings = try #require(accessibilityElement("hanlin-settings-tab", in: host.view))
            try #require(settings.accessibilityTraits.contains(.button) &&
                !settings.accessibilityTraits.contains(.notEnabled))
            let priorActivations = Set(probe.entered)
            try #require(!priorActivations.isEmpty)
            try #require(!context.autosaveEnabled)
            try #require(originalEditor.becomeFirstResponder())
            originalEditor.selectAll(nil)
            try #require(originalEditor.selectedRange == NSRange(location: 0, length: originalText.utf16.count))
            let editedAt = probe.arm(for: coverText)
            if leaveEmpty { originalEditor.deleteBackward() } else { originalEditor.insertText(coverText) }
            try #require(originalEditor.text.utf8.elementsEqual(coverText.utf8))
            // No suspension or manual save separates the actual native edit
            // from the actual original Settings action.
            try #require(settings.accessibilityActivate())
            let requestedAt = ContinuousClock.now
            #expect(editedAt.duration(to: requestedAt) < .milliseconds(500))
            try await eventually { probe.committedAt != nil || !probe.failures.isEmpty }
            #expect(probe.failures.isEmpty)
            let committedAt = try #require(probe.committedAt)
            #expect(editedAt.duration(to: committedAt) < .milliseconds(500),
                "A later debounce save is not proof that departure flushed the recent edit")
            try await eventually {
                presentedController(containing: "hanlin-settings-list", in: host) != nil
            }
            let settingsController = try #require(presentedController(containing: "hanlin-settings-list", in: host))
            try #require(settingsController.presentingViewController != nil && settingsController.view.window === window)
            #expect(!context.autosaveEnabled)
            #expect(try probe.committedText().utf8.elementsEqual(coverText.utf8))
            #expect(presentedAlert(in: host) == nil)
            try fixture.expectNoCommittedConversationExecution()

            try await activate("hanlin-profile-done", in: settingsController.view)
            try await eventually {
                presentedController(containing: "hanlin-settings-list", in: host) == nil &&
                composerField(in: host.view) === originalEditor &&
                probe.entered.last.map { !priorActivations.contains($0) } == true
            }
            try #require(originalEditor.text.utf8.elementsEqual(coverText.utf8),
                "An intentionally empty draft must not be restored from the earlier disk value")
            let resumedActivation = try #require(probe.entered.last)
            #expect(!priorActivations.contains(resumedActivation))
            #expect(window.isKeyWindow && !window.isHidden && host.view.window === window)
            #expect(presentedAlert(in: host) == nil)

            try #require(originalEditor.becomeFirstResponder())
            originalEditor.selectAll(nil)
            try #require(originalEditor.selectedRange == NSRange(location: 0, length: coverText.utf16.count))
            let resumedAt = probe.arm(for: resumedText)
            originalEditor.insertText(resumedText)
            try #require(originalEditor.text.utf8.elementsEqual(resumedText.utf8))
            // The parent is still mounted and uncovered. Only its original
            // SwiftUI autosave task is allowed to commit this next native edit.
            try await eventually { probe.committedAt != nil || !probe.failures.isEmpty }
            #expect(probe.failures.isEmpty)
            let resumedCommit = try #require(probe.committedAt)
            #expect(resumedAt.duration(to: resumedCommit) >= .milliseconds(500))
            try await eventually { probe.finished.contains(resumedActivation) }
            #expect(composerField(in: host.view) === originalEditor)
            #expect(try probe.committedText().utf8.elementsEqual(resumedText.utf8))
            #expect(!context.autosaveEnabled)
            #expect(presentedAlert(in: host) == nil)
            try fixture.expectNoConversationExecution()
            try fixture.expectNoCommittedConversationExecution()
        }
    }

    private func presentedController(containing identifier: String, in controller: UIViewController) -> UIViewController? {
        if let presented = controller.presentedViewController {
            if let view = presented.viewIfLoaded, accessibilityElement(identifier, in: view) != nil { return presented }
            if let found = presentedController(containing: identifier, in: presented) { return found }
        }
        for child in controller.children {
            if let found = presentedController(containing: identifier, in: child) { return found }
        }
        return nil
    }

    private func ready(_ mount: HanlinChatExecutionSceneMount, in view: UIView,
                       expectedHome: String = "Initial scene home") async throws {
        try await eventually {
            mount.bridge.activeEndpoint?.isReadyToSend == true &&
            mount.bridge.activeEndpoint?.readInputCommit?() != nil && homeField(in: view)?.text == expectedHome
        }
    }

    private func leave(_ fixture: HanlinChatExecutionSceneFixture, mount: HanlinChatExecutionSceneMount,
                       in view: UIView, choice: HanlinComposerInputCommit.LeaveChoice = .save) async throws {
        let originalScene = mount.sceneID
        var routes = 0
        var failures: [String] = []
        mount.bridge.requestNavigation(expectedSessionID: fixture.conversationID, choice: choice, validating: {
            guard mount.shown, mount.sceneID == originalScene else { throw HanlinHostError.staleContext }
        }, perform: {
            routes += 1
            mount.shown = false
        }, onFailure: { failures.append($0.localizedDescription) })
        try await eventually { routes == 1 || !failures.isEmpty }
        #expect(failures.isEmpty)
        #expect(routes == 1)
        try await eventually { mount.bridge.activeEndpoint == nil && homeField(in: view) == nil }
    }

    private func editHome(_ text: String, in view: UIView) throws {
        let field = try #require(homeField(in: view))
        #expect(field.becomeFirstResponder())
        field.selectAll(nil)
        field.insertText(text)
        #expect(field.text == text)
    }

    private func editComposer(_ text: String, in view: UIView) throws {
        let field = try #require(composerField(in: view))
        #expect(field.becomeFirstResponder())
        field.selectAll(nil)
        field.insertText(text)
        #expect(field.text == text)
    }

    private func homeField(in view: UIView) -> UITextField? {
        let fields: [UITextField] = descendants(in: view)
        return fields.count == 1 ? fields.first : nil
    }

    private func composerField(in view: UIView) -> UITextView? {
        let fields: [UITextView] = descendants(in: view)
        let editors = fields.filter { $0.isEditable && !$0.isHidden && $0.bounds.height > 0 }
        return editors.count == 1 ? editors.first : nil
    }

    private func descendants<T: UIView>(in view: UIView) -> [T] {
        (view as? T).map { [$0] } ?? view.subviews.flatMap { descendants(in: $0) }
    }

    private func activate(_ identifier: String, in view: UIView) async throws {
        try await eventually {
            guard let element = accessibilityElement(identifier, in: view) else { return false }
            return element.accessibilityTraits.contains(.button) && !element.accessibilityTraits.contains(.notEnabled)
        }
        let element = try #require(accessibilityElement(identifier, in: view))
        #expect(element.accessibilityActivate())
    }

    private func accessibilityElement(_ identifier: String, in view: UIView) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier == identifier { return object }
            if let view = object as? UIView {
                for child in view.subviews { if let found = find(child) { return found } }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let found = find(child) { return found }
                }
            }
            return nil
        }
        return find(view)
    }

    private func presentedAlert(in controller: UIViewController) -> UIAlertController? {
        if let alert = controller as? UIAlertController { return alert }
        if let presented = controller.presentedViewController,
           let alert = presentedAlert(in: presented) { return alert }
        for child in controller.children {
            if let alert = presentedAlert(in: child) { return alert }
        }
        return nil
    }

    private func eventually(_ predicate: @MainActor () throws -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while try !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(try predicate(), "The original Chat/Scene mount did not reach its expected native state")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded(); host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true; window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window,
            "The original Chat must be mounted in the actual foreground native window")
        try await operation(host)
    }
}
