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

/// Mounts the original Home view, APIManager factory, Owner, state and native
/// OpenUI controls against an isolated in-memory original App schema. Public
/// UIKit accessibility activation operates the visible controls; no private
/// SwiftUI reflection, replacement Host or production test hook is introduced.
/// Run in the original App's isolated native gate, not against a user store.
@Suite(.serialized)
@MainActor
struct HanlinAgentHomeLiveMountTests {
    enum LocalMode: CaseIterable, Equatable, Sendable { case preview, unbound }
    enum NativeExit: CaseIterable, Equatable, Sendable { case backButton, edgeGesture, contentGesture }

    @MainActor @Observable
    fileprivate final class Fixture {
        let container: ModelContainer
        let row: ChatRecords
        let owner = HanlinAppAgentSessionOwner()
        let conversationID: UUID
        let sceneID = UUID()
        let profile: HanlinAgentProfile
        var shown = true
        var authorized = true
        var sent: [String] = []
        var drafts: [String] = []
        var savedAtContinuation: MessagePresentationSnapshot?
        var continuationReadError: String?
        @ObservationIgnored var composerInputCommit: HanlinComposerInputCommit?
        let localMode: LocalMode?

        init(localMode: LocalMode? = nil) throws {
            self.localMode = localMode
            container = try ModelContainer(for: HanlinApplicationContext.schema,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            row = ChatRecords(name: "Mounted original Home", type: "chat")
            context.insert(row)
            context.insert(UserInfo(useMemory: false, useMap: false, useCalendar: false, useSearch: false,
                useKnowledge: false, useCode: false, useHealth: false, useWeather: false, useCanvas: false))
            try context.save()
            conversationID = try #require(row.id)
            profile = HanlinAgentProfile(name: "Original mounted Home",
                model: .init(provider: "fixture", modelID: "not-acquired"), defaultToolExposure: .disabled,
                home: .init(kind: .openUI, content: .object(["source": .string(Self.source)])))
        }

        var context: HanlinAgentHomeView.LiveContext {
            let frozen = profile
            return .init(owner: owner, conversation: row, conversationID: conversationID,
                sceneID: sceneID, temporary: false, modelContext: container.mainContext,
                requireCurrentProfile: { [weak self] in
                    guard let self, shown, authorized, profile == frozen,
                          row.id == conversationID, row.modelContext === container.mainContext else {
                        throw HanlinHostError.staleContext
                    }
                })
        }

        func savedSnapshot() throws -> MessagePresentationSnapshot? {
            guard let bytes = row.agentSDKRecordData else { return nil }
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
            let key = HanlinAgentHomeStateKey(profileID: profile.id, profileRevision: profile.revision,
                conversationID: conversationID, sceneID: sceneID)
            guard let state = record.agentHomeStates?.first(where: { $0.key == key }) else { return nil }
            try state.validate(conversationID: conversationID)
            return try JSONDecoder().decode(MessagePresentationSnapshot.self, from: state.value.canonicalJSONData())
        }

        func send(_ prompt: String) {
            do { savedAtContinuation = try savedSnapshot() }
            catch { continuationReadError = error.localizedDescription }
            sent.append(prompt)
            // Model the real Chat transition's immediate freshness revocation
            // and unmount. The original SDK must already have submitted success.
            authorized = false
            shown = false
        }

        func inputCommit(_ event: HanlinComposerInputCommitRegistration) {
            switch event {
            case .available(let input): composerInputCommit = input
            case .retired(let id):
                if composerInputCommit?.id == id { composerInputCommit = nil }
            }
        }

        static let source = """
        $draft = "Initial home draft"
        field = Input("homeDraft", "Home draft", "text", null, $draft)
        proceed = Button("Continue original home", @ToAssistant("Continue once from home"))
        root = Stack([field, proceed])
        """
    }

    @MainActor
    private struct Root: View {
        let fixture: Fixture
        var body: some View {
            ScrollView {
                if fixture.shown {
                    if let localMode = fixture.localMode {
                        // This exact old initializer must remain usable and
                        // must never manufacture a live context from profile IDs.
                        HanlinAgentHomeView(profile: fixture.profile,
                            mode: localMode == .preview ? .preview : .live,
                            onDraft: { fixture.drafts.append($0) }, onSend: fixture.send)
                    } else {
                        HanlinAgentHomeView(profile: fixture.profile, conversationID: fixture.conversationID,
                            liveContext: fixture.context,
                            onInputCommit: fixture.inputCommit,
                            onDraft: { fixture.drafts.append($0) }, onSend: fixture.send)
                    }
                }
            }
            .modelContainer(fixture.container)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func saveReloadAndReopenUseTheOriginalNativeFormAndConversationState() async throws {
        let fixture = try Fixture()
        defer { fixture.owner.cancel() }
        let originalContent = fixture.profile.home.content
        let saved = "Hebrew שלום and English saved from the native field"
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view)?.text == "Initial home draft" }
            #expect(try fixture.savedSnapshot() == nil)
            try edit(saved, in: host.view)
            try await activate(identifier: "hanlin-agent-home-save", in: host.view)
            try await eventually { try fixture.savedSnapshot()?.values["$draft"] == .string(saved) }
            let savedRecord = try #require(fixture.row.agentSDKRecordData)
            #expect(fixture.profile.home.content == originalContent)
            #expect(fixture.sent.isEmpty && fixture.drafts.isEmpty)

            let unsaved = "Unsaved replacement טיוטה שטרם נשמרה"
            try edit(unsaved, in: host.view)
            #expect(findField(in: host.view)?.text == unsaved)
            try await activate(identifier: "hanlin-agent-home-reload", in: host.view)
            let discard = NSLocalizedString("Discard changes and reload", tableName: "AgentHomeLive",
                bundle: HanlinLocalization.bundle, comment: "")
            let window = try #require(host.view.window)
            try await activate(label: discard, in: window)
            try await eventually { findField(in: host.view)?.text == saved }
            #expect(fixture.row.agentSDKRecordData == savedRecord,
                    "Explicit Reload must adopt the accepted state without saving the discarded field")

            fixture.shown = false
            try await eventually { findField(in: host.view) == nil }
            fixture.shown = true
            try await eventually { findField(in: host.view)?.text == saved }
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(saved))
            #expect(fixture.sent.isEmpty && fixture.drafts.isEmpty)
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalContinuationSavesPendingInputBeforeItsSingleRevokingSend() async throws {
        let fixture = try Fixture()
        defer { fixture.owner.cancel() }
        let latest = "Last keyboard edit עריכה אחרונה 🙂"
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view)?.text == "Initial home draft" }
            try edit(latest, in: host.view)
            // No explicit Save or state injection: the original native action
            // and its input ACK must persist the current field before onSend.
            try await activate(label: "Continue original home", in: host.view)
            try await eventually { fixture.sent == ["Continue once from home"] }
            #expect(fixture.continuationReadError == nil)
            #expect(fixture.savedAtContinuation?.values["$draft"] == .string(latest))
            #expect(!fixture.shown && !fixture.authorized)
            #expect(fixture.drafts.isEmpty)
            try await eventually { findField(in: host.view) == nil }

            fixture.authorized = true
            fixture.shown = true
            try await eventually { findField(in: host.view)?.text == latest }
            #expect(fixture.sent == ["Continue once from home"], "Reopening must not replay the continuation")
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(latest))
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalComposerCallbackFollowsRealHomeInputAcknowledgementAndPersistence() async throws {
        let fixture = try Fixture()
        let composer = try HanlinComposerInputCommitFixture(row: fixture.row)
        defer { composer.retire(); fixture.owner.cancel() }
        let pendingField = "Save before ordinary send שמור לפני שליחה 🙂"
        let outgoingDraft = "Original Composer draft טיוטת הודעה"
        composer.draft.text = outgoingDraft
        composer.readInputCommit = { [weak fixture] in fixture?.composerInputCommit }
        composer.beforeAcceptedSend = { [weak fixture] in
            guard let fixture else { return }
            do { fixture.savedAtContinuation = try fixture.savedSnapshot() }
            catch { fixture.continuationReadError = error.localizedDescription }
            // The original synchronous send callback may immediately make the
            // Home profile stale. The admitted input commit must already be done.
            fixture.authorized = false
            fixture.shown = false
        }
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually {
                findField(in: host.view)?.text == "Initial home draft" && fixture.composerInputCommit != nil
            }
            try edit(pendingField, in: host.view)
            composer.register()
            composer.bridge.requestSendUser(expectedSessionID: composer.sessionID)
            try await eventually { composer.attempts.count == 1 }
            #expect(composer.attempts[0].text == outgoingDraft)
            #expect(composer.draft.text.isEmpty && composer.isResponding)
            #expect(composer.errors.isEmpty && fixture.continuationReadError == nil)
            #expect(fixture.savedAtContinuation?.values["$draft"] == .string(pendingField))
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(pendingField))
            #expect(fixture.sent.isEmpty && fixture.drafts.isEmpty,
                    "This path uses the original Composer callback, not a second Home action")
            try await eventually { findField(in: host.view) == nil && fixture.composerInputCommit == nil }
            // The fixture records the bridge callback only: it must not create
            // a provider/model row or claim a real conversation-engine run.
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinComposerInputCommit.LeaveChoice.save, .discard])
    func navigationUsesOriginalPersistenceAndReleaseBeforeItsCallback(
        _ choice: HanlinComposerInputCommit.LeaveChoice
    ) async throws {
        let fixture = try Fixture(), composer = try HanlinComposerInputCommitFixture(row: fixture.row)
        defer { composer.retire(); fixture.owner.cancel() }
        composer.readInputCommit = { [weak fixture] in fixture?.composerInputCommit }
        composer.draft.text = "Independent Composer draft stays intact טיוטה"
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view) != nil && fixture.composerInputCommit != nil }
            try edit("Accepted saved baseline", in: host.view)
            try await activate(identifier: "hanlin-agent-home-save", in: host.view)
            try await eventually { try fixture.savedSnapshot()?.values["$draft"] == .string("Accepted saved baseline") }
            let baseline = fixture.row.agentSDKRecordData
            let input = try #require(fixture.composerInputCommit)
            let pending = "Pending at leave עריכה אחרונה 🙂"
            try edit(pending, in: host.view)
            composer.register()
            var routes = 0, failures: [Error] = []
            var snapshotAtRoute: MessagePresentationSnapshot?
            composer.bridge.requestNavigation(expectedSessionID: composer.sessionID, choice: choice,
                validating: { try fixture.context.requireCurrentProfile() }, perform: {
                    do { snapshotAtRoute = try fixture.savedSnapshot() }
                    catch { failures.append(error) }
                    routes += 1
                }, onFailure: { failures.append($0) })
            try await eventually { routes == 1 && fixture.composerInputCommit == nil }
            let expected = choice == .save ? pending : "Accepted saved baseline"
            #expect(snapshotAtRoute?.values["$draft"] == .string(expected))
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(expected))
            if choice == .discard { #expect(fixture.row.agentSDKRecordData == baseline) }
            #expect(composer.draft.text == "Independent Composer draft stays intact טיוטה")
            #expect(composer.attempts.isEmpty && failures.isEmpty && fixture.shown && fixture.authorized)

            // The actual UI context is still current. The previous input must
            // nevertheless be denied by the original, now-released facade.
            var staleContinuations = 0
            do {
                _ = try await input.perform({}, { staleContinuations += 1; return true })
                Issue.record("The released Home still admitted its old input callback")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(staleContinuations == 0)
            fixture.shown = false
            try await eventually { findField(in: host.view) == nil }
            fixture.shown = true
            try await eventually { findField(in: host.view)?.text == expected }
            #expect(routes == 1 && fixture.sent.isEmpty && fixture.drafts.isEmpty)
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func failedOriginalCASPreservesTheFormUntilExplicitDiscardCanLeave() async throws {
        let fixture = try Fixture(), composer = try HanlinComposerInputCommitFixture(row: fixture.row)
        defer { composer.retire(); fixture.owner.cancel() }
        composer.readInputCommit = { [weak fixture] in fixture?.composerInputCommit }
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view) != nil && fixture.composerInputCommit != nil }
            try await activate(identifier: "hanlin-agent-home-save", in: host.view)
            try await eventually { try fixture.savedSnapshot() != nil }
            let bytes = try #require(fixture.row.agentSDKRecordData)
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
            let state = try #require(record.agentHomeStates?.first)
            // A second actual store writer advances the canonical CAS while
            // the mounted facade deliberately retains its preceding revision.
            let store = HanlinAppConversationStore(context: fixture.container.mainContext, conversation: fixture.row,
                namespace: record.namespace, conversationID: fixture.conversationID, temporary: false)
            _ = try store.saveHomeState(state, replacing: record.revision)
            let advancedRecord = fixture.row.agentSDKRecordData
            let inputID = try #require(fixture.composerInputCommit?.id)
            let pending = "Unsaved field after another writer עריכה שמורה במסך"
            try edit(pending, in: host.view)
            composer.register()
            var routes = 0, failures: [Error] = []
            let navigate: (HanlinComposerInputCommit.LeaveChoice) -> Void = { choice in
                composer.bridge.requestNavigation(expectedSessionID: composer.sessionID, choice: choice,
                    validating: { try fixture.context.requireCurrentProfile() }, perform: { routes += 1 },
                    onFailure: { failures.append($0) })
            }
            navigate(.save)
            try await eventually { failures.count == 1 && composer.bridge.navigationPreparationID == nil }
            #expect(failures[0] as? HanlinHostError == .storeConflict)
            #expect(routes == 0 && findField(in: host.view)?.text == pending)
            #expect(fixture.row.agentSDKRecordData == advancedRecord)
            #expect(fixture.composerInputCommit?.id == inputID && composer.bridge.requiresNavigationPreparation)
            navigate(.discard)
            try await eventually { routes == 1 && fixture.composerInputCommit == nil }
            #expect(fixture.row.agentSDKRecordData == advancedRecord && failures.count == 1)
            #expect(composer.attempts.isEmpty && fixture.sent.isEmpty && fixture.drafts.isEmpty)
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: NativeExit.allCases)
    func nativeBackAdmissionSavesTheActualFormBeforePoppingAndRestoresUIKit(
        _ exit: NativeExit
    ) async throws {
        let fixture = try Fixture(), composer = try HanlinComposerInputCommitFixture(row: fixture.row)
        defer { composer.retire(); fixture.owner.cancel() }
        composer.readInputCommit = { [weak fixture] in fixture?.composerInputCommit }
        composer.draft.text = "The Composer draft is independent טיוטה"
        let pending = "Native back commits this field שמירה לפני חזרה 🙂"
        var requests = 0, routes = 0
        var snapshotAtPop: MessagePresentationSnapshot?
        var snapshotError: Error?
        try await withNavigationHost(content: { stack in
            Root(fixture: fixture)
                .background {
                    HanlinPrimaryChatEdgePop(enabled: true, primaryHiddenBack: false,
                        preparesLeave: composer.bridge.requiresNavigationPreparation,
                        shouldPrepareLeave: { composer.bridge.requiresNavigationPreparation },
                        onGuardedBack: { [weak stack] in
                            guard let stack, let destination = stack.topViewController,
                                  stack.viewControllers.count == 2 else { return }
                            requests += 1
                            composer.bridge.requestNavigationWithRecovery(expectedSessionID: composer.sessionID,
                                validating: { [weak stack, weak destination] in
                                    guard let stack, let destination, stack.topViewController === destination,
                                          stack.viewIfLoaded?.window != nil else {
                                        throw HanlinComposerInputCommitError.replaced
                                    }
                                    try fixture.context.requireCurrentProfile()
                                }, perform: { [weak stack] in
                                    do { snapshotAtPop = try fixture.savedSnapshot() }
                                    catch { snapshotError = error }
                                    routes += 1
                                    stack?.popViewController(animated: false)
                                })
                        })
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
        }) { stack, previous, host in
            try await eventually { findField(in: host.view) != nil && fixture.composerInputCommit != nil }
            try edit(pending, in: host.view)
            #expect(try fixture.savedSnapshot() == nil)
            let edge = try #require(stack.interactivePopGestureRecognizer)
            let previousEdgeDelegate = edge.delegate
            let content = stack.interactiveContentPopGestureRecognizer
            let previousContentDelegate = content?.delegate
            let previousBackAction = host.navigationItem.backAction
            composer.register()
            try await eventually { host.navigationItem.backAction != nil }
            let controller = try #require(findBackController(in: host))
            #expect(edge.delegate === controller)
            switch exit {
            case .backButton:
                let retainedAction = try #require(host.navigationItem.backAction)
                // Reinstall the actual mounted controller's lease, then send a
                // retained old action through public UIControl APIs. An old
                // action cannot borrow this still-visible destination again.
                controller.restore()
                controller.installIfVisible()
                let replacementAction = try #require(host.navigationItem.backAction)
                #expect(replacementAction.identifier != retainedAction.identifier)
                let staleSender = UIButton(type: .system)
                staleSender.addAction(retainedAction, for: .touchUpInside)
                staleSender.sendActions(for: .touchUpInside)
                #expect(requests == 0 && routes == 0 && stack.topViewController === host)
                #expect(try fixture.savedSnapshot() == nil)
                try await activate(label: "Original history", in: stack.navigationBar)
            case .edgeGesture, .contentGesture:
                let recognizer: UIGestureRecognizer
                if exit == .edgeGesture {
                    recognizer = edge
                } else {
                    recognizer = try #require(stack.interactiveContentPopGestureRecognizer)
                }
                #expect(recognizer.delegate === controller)
                // Exercise the real installed native delegate's pre-transition
                // admission. This is not a synthesized touch or a swipe PASS.
                #expect(recognizer.delegate?.gestureRecognizerShouldBegin?(recognizer) == false)
                #expect(stack.topViewController === host && routes == 0 && requests == 1)
                #expect(try fixture.savedSnapshot() == nil)
            }
            try await eventually { routes == 1 && stack.topViewController === previous }
            #expect(requests == 1 && snapshotError == nil)
            #expect(snapshotAtPop?.values["$draft"] == .string(pending))
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(pending))
            #expect(composer.bridge.navigationFailure == nil)
            #expect(composer.draft.text == "The Composer draft is independent טיוטה")
            try await eventually {
                host.navigationItem.backAction?.identifier == previousBackAction?.identifier
                    && edge.delegate === previousEdgeDelegate && content?.delegate === previousContentDelegate
                    && fixture.composerInputCommit == nil
            }

            // A genuine native reappearance must prepare from the same saved
            // original Home state; it cannot keep the released disabled mount.
            stack.pushViewController(host, animated: false)
            try await eventually {
                findField(in: host.view)?.text == pending && fixture.composerInputCommit != nil
            }
            #expect(requests == 1 && routes == 1 && fixture.sent.isEmpty && fixture.drafts.isEmpty)
            #expect(composer.attempts.isEmpty)
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func refusedOriginalCreationKeepsSavedHomeAndExplicitRecoveryWithoutDuplicateRecords() async throws {
        let fixture = try Fixture(), composer = try HanlinComposerInputCommitFixture(row: fixture.row)
        defer { composer.retire(); fixture.owner.cancel() }
        composer.readInputCommit = { [weak fixture] in fixture?.composerInputCommit }
        composer.draft.text = "Independent draft after failed New chat טיוטה"
        let pending = "Home is saved even when the destination refuses נשמר"
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view) != nil && fixture.composerInputCommit != nil }
            try edit(pending, in: host.view)
            let originalInput = try #require(fixture.composerInputCommit?.id)
            composer.register()
            var attempts = 0, routes = 0
            composer.bridge.requestNavigationWithRecovery(expectedSessionID: composer.sessionID,
                validating: { try fixture.context.requireCurrentProfile() }, perform: {
                    attempts += 1
                    // This is the real canonical constructor used by ListView.
                    // The isolated original schema has no eligible model, so
                    // it must refuse rather than manufacture a conversation.
                    _ = try HanlinConversationCreation.create(in: fixture.container.mainContext)
                    routes += 1
                })
            try await eventually { composer.bridge.navigationFailure != nil }
            let firstFailure = try #require(composer.bridge.navigationFailure)
            #expect(firstFailure.message == HanlinApplicationError.noChatModelReady.localizedDescription)
            #expect(attempts == 1 && routes == 0 && fixture.shown && fixture.authorized)
            #expect(fixture.composerInputCommit?.id == originalInput && composer.bridge.requiresNavigationPreparation)
            #expect(findField(in: host.view)?.text == pending)
            #expect(try fixture.savedSnapshot()?.values["$draft"] == .string(pending))
            let savedRecord = try #require(fixture.row.agentSDKRecordData)
            #expect(try fixture.container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)

            composer.bridge.retryNavigationFailure(id: firstFailure.id, choice: .save)
            try await eventually { attempts == 2 && composer.bridge.navigationFailure?.id != firstFailure.id }
            let secondFailure = try #require(composer.bridge.navigationFailure)
            #expect(routes == 0 && fixture.row.agentSDKRecordData == savedRecord,
                    "Destination retry cannot repeat the accepted CAS or create a phantom row")
            #expect(try fixture.container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
            #expect(fixture.composerInputCommit?.id == originalInput)

            // Stay closes only the route prompt. The released form is still
            // truthful about recovery; the original explicit Home button owns
            // preparing a fresh facade from the saved state.
            composer.bridge.dismissNavigationFailure()
            try await activate(identifier: "hanlin-agent-home-retry", in: host.view)
            try await eventually {
                guard let input = fixture.composerInputCommit else { return false }
                return input.id != originalInput && findField(in: host.view)?.text == pending
            }
            composer.bridge.retryNavigationFailure(id: secondFailure.id, choice: .discard)
            #expect(attempts == 2 && routes == 0 && composer.bridge.navigationFailure == nil)
            #expect(try fixture.container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
            #expect(fixture.row.agentSDKRecordData == savedRecord)
            #expect(composer.draft.text == "Independent draft after failed New chat טיוטה")
            #expect(composer.attempts.isEmpty && fixture.sent.isEmpty && fixture.drafts.isEmpty)
            try expectNoConversationExecution(fixture)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: LocalMode.allCases)
    func originalPreviewAndUnboundHomeRemainLocal(_ mode: LocalMode) async throws {
        let fixture = try Fixture(localMode: mode)
        defer { fixture.owner.cancel() }
        let before = fixture.row.agentSDKRecordData
        try await withHost(Root(fixture: fixture)) { host in
            try await eventually { findField(in: host.view)?.text == "Initial home draft" }
            try edit("Local preview טיוטה", in: host.view)
            try await activate(label: "Continue original home", in: host.view)
            try await eventually { fixture.drafts == ["Continue once from home"] }
            #expect(fixture.sent.isEmpty)
            #expect(fixture.owner.session == nil, "Unbound UI must not prepare the live APIManager/Owner factory")
            #expect(fixture.row.agentSDKRecordData == before)
            #expect(try fixture.savedSnapshot() == nil)
            #expect(findAccessibilityElement(identifier: "hanlin-agent-home-save", in: host.view) == nil)
            try expectNoConversationExecution(fixture)
        }
    }

    private func expectNoConversationExecution(_ fixture: Fixture) throws {
        #expect(fixture.row.messages?.isEmpty ?? true)
        #expect(fixture.owner.bindings.isEmpty && fixture.owner.session?.isRunning != true)
        #expect(try fixture.container.mainContext.fetch(FetchDescriptor<AllModels>()).isEmpty)
        #expect(try fixture.container.mainContext.fetch(FetchDescriptor<APIKeys>()).isEmpty)
        if let bytes = fixture.row.agentSDKRecordData {
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
            #expect(record.entries.isEmpty)
        }
    }

    private func edit(_ value: String, in view: UIView) throws {
        let field = try #require(findField(in: view))
        #expect(field.becomeFirstResponder())
        field.selectAll(nil)
        field.insertText(value)
        #expect(field.text == value)
    }

    private func findField(in view: UIView) -> UITextField? {
        func fields(in view: UIView) -> [UITextField] {
            if let field = view as? UITextField { return [field] }
            return view.subviews.flatMap { fields(in: $0) }
        }
        // This mounted fixture declares exactly one original native Input.
        // A SwiftUI AX identifier need not become a UIKit view property.
        let matches = fields(in: view)
        return matches.count == 1 ? matches.first : nil
    }

    private func activate(identifier: String? = nil, label: String? = nil, in view: UIView) async throws {
        try await eventually {
            guard let element = findAccessibilityElement(identifier: identifier, label: label, in: view) else { return false }
            return !element.accessibilityTraits.contains(.notEnabled)
        }
        let element = try #require(findAccessibilityElement(identifier: identifier, label: label, in: view))
        #expect(element.accessibilityActivate(), "The actual original control must accept its public accessibility action")
    }

    private func findAccessibilityElement(identifier: String? = nil, label: String? = nil, in view: UIView) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            let matchesID = identifier != nil && (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier == identifier
            let matchesLabel = label != nil && object.accessibilityLabel == label
            if (matchesID || matchesLabel), object.accessibilityTraits.contains(.button) { return object }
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

    private func eventually(_ predicate: @MainActor () throws -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while try !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(try predicate(), "The original mounted Home did not reach its expected state")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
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
        try await operation(host)
    }

    private func findBackController(in parent: UIViewController) -> HanlinPrimaryChatEdgePop.Controller? {
        if let controller = parent as? HanlinPrimaryChatEdgePop.Controller { return controller }
        for child in parent.children { if let found = findBackController(in: child) { return found } }
        return nil
    }

    private func withNavigationHost<Content: View>(
        content: @MainActor (UINavigationController) -> Content,
        operation: @MainActor (UINavigationController, UIViewController, UIHostingController<Content>) async throws -> Void
    ) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), previous = UIViewController()
        previous.navigationItem.title = "Original history"
        previous.navigationItem.backBarButtonItem = UIBarButtonItem(title: "Original history",
            style: .plain, target: nil, action: nil)
        let stack = UINavigationController(rootViewController: previous)
        window.rootViewController = stack
        window.makeKeyAndVisible()
        stack.loadViewIfNeeded(); stack.view.layoutIfNeeded()
        let host = UIHostingController(rootView: content(stack))
        host.navigationItem.title = "Original mounted Home"
        stack.pushViewController(host, animated: false)
        host.loadViewIfNeeded(); host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            stack.setViewControllers([previous], animated: false)
            window.isHidden = true; window.rootViewController = nil
            previousWindow?.makeKey()
        }
        try await operation(stack, previous, host)
    }
}
