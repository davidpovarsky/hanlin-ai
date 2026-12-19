import Foundation
import Observation
import SwiftData
import SwiftUI
import Testing
import UIKit
import HanlinHostContracts
import HanlinPresentationKit
@testable import AI_Hanlin

enum HanlinWorkspaceLayoutLanguage: Sendable {
    case english, hebrew
    var direction: LayoutDirection { self == .hebrew ? .rightToLeft : .leftToRight }
    var locale: Locale { Locale(identifier: self == .hebrew ? "he_IL" : "en_US") }
}

@MainActor @Observable
final class HanlinWorkspaceLayoutMount {
    let bridge = HanlinActiveComposerSessionBridge()
    let sceneID = UUID()
    let language: HanlinWorkspaceLayoutLanguage
    var size: CGSize
    var shown = true
    var dynamicType: DynamicTypeSize = .large

    init(language: HanlinWorkspaceLayoutLanguage, startsCompact: Bool = false) {
        self.language = language
        size = CGSize(width: startsCompact ? 560 : 800, height: 900)
    }
}

@MainActor
private struct HanlinWorkspaceLayoutRoot: View {
    let fixture: HanlinChatExecutionSceneFixture
    let mount: HanlinWorkspaceLayoutMount

    var body: some View {
        Group {
            if mount.shown {
                // The real original ListView owns its column transition and
                // original navigation. No alternate Chat or test-only router.
                ListView(sessionBridge: mount.bridge)
                    .frame(width: mount.size.width, height: mount.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .modelContainer(fixture.container)
        .environment(\.hanlinAIExecutionSceneID, mount.sceneID)
        .environment(\.layoutDirection, mount.language.direction)
        .environment(\.locale, mount.language.locale)
        .dynamicTypeSize(mount.dynamicType)
    }
}

/// Actual ListView/native-field continuity in one foreground host. Resizing this
/// host is not an OS rotation/Stage Manager gesture, a physical keyboard gate,
/// or proof of the process's localized Bundle. Original XCUI obligations remain.
@Suite(.serialized)
@MainActor
struct HanlinWorkspaceLayoutContinuityTests {
    enum Focus: Sendable { case home, composer }

    @Test(.timeLimit(.minutes(1)))
    func privateToolbarDraftStaysDetachedUntilExplicitReturn() async throws {
        let app = try #require(HanlinApplicationContextRegistry.soleContext())
        let context = app.modelContainer.mainContext
        let original = HanlinComposerDraft(text: "Original input")
        let input = HanlinPrivateInput(text: original.text, capabilities: [], images: [],
            documents: [], urls: [], prompts: [], modelID: nil)
        let session = try HanlinPrivateChatSession(application: app, input: input, restore: { value in
            original.text = value.text
            return true
        })
        let owner = session.owner
        let id = owner.conversationID
        #expect(session.state.agentSessionOwner === owner.sessionOwner)
        #expect(owner.record.modelContext == nil)
        #expect(session.state.composerDraft.text == original.text)
        session.state.composerDraft.text = "Private edit"
        #expect(original.text == "Original input")
        #expect(try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })).isEmpty)
        let returned = HanlinPrivateInput(text: session.state.composerDraft.text, capabilities: [],
            images: [], documents: [], urls: [], prompts: [], modelID: nil)
        #expect(session.restore(returned))
        #expect(original.text == "Private edit")
        try await app.closeTemporaryConversation(id)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func threeWorkspaceTurnsRetainTheirOwnProjectionAndStopOnlyOne() async throws {
        let app = try #require(HanlinApplicationContextRegistry.soleContext())
        let context = app.modelContainer.mainContext
        let bridge = HanlinActiveComposerSessionBridge()
        let scene = UUID()
        let selection = HanlinWorkspaceChatSelection()
        let rows = (0..<3).map { ChatRecords(id: UUID(), name: "Concurrent \($0)", type: "chat") }
        var leases: [HanlinConversationRunLease] = []
        var mounts: [HanlinWorkspaceChatMount] = []
        var streams: [HanlinConversationStreamProjection] = []
        defer {
            for lease in leases { lease.revoke() }
            for record in rows { context.delete(record) }
            try? context.save()
        }
        for record in rows { context.insert(record) }
        try context.save()
        func select(_ record: ChatRecords) throws {
            bridge.expectedActiveSessionID = record.id
            try selection.select(record, modelContext: context, sceneID: scene, bridge: bridge, history: nil)
        }
        for (index, record) in rows.enumerated() {
            try select(record)
            let mount = try #require(selection.current)
            mounts.append(mount)
            let lifetime = try #require(mount.lifetime)
            let state = lifetime.turnState
            try lifetime.bind(owner: state.agentSessionOwner, sourceID: scene, record: record,
                modelContext: context, sceneID: scene, validate: {}, retire: { {} })
            let id = try #require(record.id)
            let lease = try HanlinConversationRunLease.acquire(container: app.modelContainer, conversationID: id)
            leases.append(lease)
            let assistant = ChatMessages(role: "assistant", text: "", record: record)
            context.insert(assistant)
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "fixture")
            let stream = HanlinConversationStreamProjection(record: record, context: context,
                messages: [assistant], assistant: assistant, coordinator: coordinator, lease: lease)
            streams.append(stream)
            state.activeAgentCoordinator = coordinator
            state.activeTurnProjection = stream
            lease.publish(container: app.modelContainer, conversationID: id, runID: coordinator.runID) {
                lifetime.onTurnEnded?()
            }
            stream.consume(StreamData(content: "start-\(index)"))
            selection.leave()
            bridge.expectedActiveSessionID = nil
            #expect(throws: HanlinHostError.staleContext) { try lifetime.validateMountedSource() }
            try lifetime.validateProducer(runID: coordinator.runID)
            #expect(throws: HanlinHostError.staleContext) { try lifetime.validateProducer(runID: UUID()) }
        }
        try select(rows[0])
        #expect(selection.current === mounts[0])
        #expect(selection.current?.lifetime?.turnState.activeTurnProjection === streams[0])
        leases[0].revoke()
        streams[0].consume(StreamData(content: "late"))
        #expect(streams[0].assistantMessage.text == "start-0")
        for i in 1...2 {
            let lifetime = try #require(mounts[i].lifetime)
            try lifetime.validateProducer(runID: streams[i].agentCoordinator.runID)
            streams[i].consume(StreamData(content: "-end"))
            try streams[i].finish()
            #expect(streams[i].assistantMessage.text == "start-\(i)-end")
            #expect(streams[i].assistantMessage.record === rows[i])
        }
        for mount in mounts { try await mount.retire()?.value }
    }

    @Test(.timeLimit(.minutes(1)))
    func registeredChatRetainsOriginalOwnerAndDrainsOnRouteRetirement() async throws {
        let application = try #require(HanlinApplicationContextRegistry.soleContext())
        let context = application.modelContainer.mainContext
        let record = ChatRecords(id: UUID(), name: "Workspace mount", type: "chat")
        let other = ChatRecords(id: UUID(), name: "Independent workspace chat", type: "chat")
        context.insert(record)
        context.insert(other)
        try context.save()
        defer { context.delete(record); context.delete(other); try? context.save() }
        let id = try #require(record.id)
        let otherID = try #require(other.id)
        let layout = HanlinWorkspaceLayoutMount(language: .english)
        layout.bridge.expectedActiveSessionID = id
        let selection = HanlinWorkspaceChatSelection()
        func select(_ row: ChatRecords) throws {
            layout.bridge.expectedActiveSessionID = row.id
            try selection.select(row, modelContext: context, sceneID: layout.sceneID,
                bridge: layout.bridge, history: nil)
        }
        try select(record)
        let mount = try #require(selection.current)
        let lifetime = try #require(mount.lifetime)
        #expect(lifetime.executionSceneID == layout.sceneID)
        #expect(!lifetime.isBound)
        let content = NavigationStack {
            ChatViewWrapper(chatRecord: record, matchedMessageID: nil, lifetime: lifetime)
        }
            .modelContainer(application.modelContainer)
            .environment(\.hanlinAIExecutionSceneID, layout.sceneID)
            .environment(\.hanlinComposerSessionBridge, layout.bridge)
        do {
            try await withHost(content) { host in
                try await eventually { lifetime.isBound && layout.bridge.activeEndpoint?.sessionID == id }
                let endpoint = try #require(layout.bridge.activeEndpoint)
                for width: CGFloat in [560, 800] {
                    host.view.bounds.size.width = width
                    host.view.layoutIfNeeded()
                    await Task.yield()
                    try lifetime.validateMountedSource()
                    #expect(layout.bridge.activeEndpoint?.registrationToken == endpoint.registrationToken)
                    #expect(layout.bridge.activeEndpoint?.chatRecord === record)
                }
                // Retire from a tracked callback. Joining inside it would deadlock or fail.
                let drain = try await HanlinConversationLifetime.withOriginalOperation(lifetime: lifetime) {
                    selection.leave()
                    let task = try #require(mount.retire())
                    #expect(lifetime.isInvalidated)
                    #expect(layout.bridge.activeEndpoint == nil)
                    try select(other)
                    #expect(selection.current?.lifetime?.conversationID == otherID)
                    selection.leave()
                    try select(record)
                    // The original tracked operation is still inside A's drain.
                    #expect(selection.current == nil)
                    #expect(selection.waiting === record)
                    return task
                }
                let ready = await selection.finishWaiting(for: record)
                try #require(ready)
                try await drain.value
                try select(record)
                let reopened = try #require(selection.current?.lifetime)
                #expect(reopened !== lifetime)
                try reopened.validateSource()
                selection.leave()
                try await reopened.invalidateAndDrain()
                #expect(record.messages?.isEmpty ?? true)
            }
        } catch {
            try? await mount.retire()?.value
            throw error
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func embeddedWorkspaceWithoutSceneUsesOriginalChat() async throws {
        let application = try #require(HanlinApplicationContextRegistry.soleContext())
        let context = application.modelContainer.mainContext
        let record = ChatRecords(id: UUID(), name: "Embedded workspace chat", type: "chat")
        context.insert(record)
        try context.save()
        defer { context.delete(record); try? context.save() }
        let id = try #require(record.id)
        let bridge = HanlinActiveComposerSessionBridge()
        let content = ListView(requestedSelection: .constant(.init(conversationID: id)), sessionBridge: bridge)
            .hanlinApplicationContext(application)
            .environment(\.hanlinAIExecutionSceneID, nil)
        try await withHost(content) { _ in
            try await eventually { bridge.activeEndpoint?.chatRecord === record }
            #expect(bridge.expectedActiveSessionID == id)
            #expect(record.messages?.isEmpty ?? true)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments:
        [HanlinWorkspaceLayoutLanguage.english, .hebrew], [Focus.home, .composer])
    func originalChatHomeAndComposerRemainMountedAcrossColumnAndHeightChanges(
        language: HanlinWorkspaceLayoutLanguage, focus: Focus
    ) async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let second = ChatRecords(name: "Layout second conversation", type: "chat", useModel: 1)
        second.selectedModelID = fixture.profile.id
        second.lastEdited = .distantPast
        fixture.container.mainContext.insert(second)
        try fixture.container.mainContext.save()
        let secondID = try #require(second.id)
        let mount = HanlinWorkspaceLayoutMount(language: language)

        try await withHost(HanlinWorkspaceLayoutRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                mount.bridge.activeEndpoint?.sessionID == fixture.conversationID &&
                mount.bridge.activeEndpoint?.readInputCommit?() != nil &&
                homeField(in: host.view)?.text == "Initial scene home"
            }
            let endpoint = try #require(mount.bridge.activeEndpoint)
            let input = try #require(endpoint.readInputCommit?())
            let home = try #require(homeField(in: host.view))
            let composer = try #require(composerField(in: host.view))
            let homeText = "Unsaved Home לפני שינוי רוחב 🙂"
            let draft = String(repeating: "Original draft טיוטה — e\u{301} 🙂\n", count: 16)
            #expect(home.becomeFirstResponder())
            home.selectAll(nil); home.insertText(homeText)
            #expect(composer.becomeFirstResponder())
            composer.selectAll(nil); composer.insertText(draft)
            try await eventually { mount.bridge.activeEndpoint?.currentMessage == draft }
            composer.selectedRange = NSRange(location: 7, length: 18)
            if focus == .home {
                #expect(home.becomeFirstResponder())
                let start = try #require(home.position(from: home.beginningOfDocument, offset: 3))
                let end = try #require(home.position(from: start, offset: 8))
                home.selectedTextRange = home.textRange(from: start, to: end)
            }
            let homeSelection = selectedRange(of: home)
            let composerSelection = composer.selectedRange
            let focused: UIView = focus == .home ? home : composer
            #expect(focus == .home ? home.isFirstResponder : composer.isFirstResponder)
            #expect(try fixture.snapshot(sceneID: mount.sceneID) == nil)

            // Same host and same original state; no .id(size), root replacement,
            // cached draft replay, forced keyboard dismissal or input commit.
            for (size, type) in [
                (CGSize(width: 560, height: 860), DynamicTypeSize.large),
                (CGSize(width: 800, height: 540), DynamicTypeSize.xxxLarge),
                (CGSize(width: 560, height: 720), DynamicTypeSize.xxxLarge),
                (CGSize(width: 800, height: 900), DynamicTypeSize.large)
            ] {
                mount.size = size; mount.dynamicType = type
                let identifier = size.width < 640 ? "hanlin-compact-chat-workspace" : "hanlin-wide-chat-workspace"
                try await eventually {
                    accessibilityElement(identifier, in: host.view) != nil &&
                    home.bounds.width > 0 && composer.bounds.width > 0
                }
                host.view.layoutIfNeeded()
                #expect(homeField(in: host.view) === home)
                #expect(composerField(in: host.view) === composer)
                #expect(home.isDescendant(of: host.view) && composer.isDescendant(of: host.view))
                #expect(focused.window === host.view.window)
                #expect(focus == .home ? home.isFirstResponder : composer.isFirstResponder)
                #expect(home.text == homeText && composer.text == draft)
                #expect(selectedRange(of: home) == homeSelection)
                #expect(composer.selectedRange == composerSelection)
                #expect(mount.bridge.activeEndpoint?.registrationToken == endpoint.registrationToken)
                #expect(mount.bridge.activeEndpoint?.readInputCommit?()?.id == input.id)
                #expect(mount.bridge.activeEndpoint?.chatRecord === fixture.row)
                #expect(mount.bridge.expectedActiveSessionID == fixture.conversationID)
                #expect(mount.bridge.navigationPreparationID == nil && mount.bridge.navigationFailure == nil)
                #expect(!mount.bridge.isTransitioningLayoutMode)
                #expect(try fixture.snapshot(sceneID: mount.sceneID) == nil)
                try fixture.expectNoConversationExecution()
            }

            // An actual explicit wide-sidebar selection still takes the
            // original ACK/save/release route, rather than merely changing pane.
            try await activate("hanlin-chat-row-Layout second conversation", in: host.view)
            try await eventually {
                mount.bridge.activeEndpoint?.sessionID == secondID &&
                mount.bridge.activeEndpoint?.readInputCommit?() != nil &&
                homeField(in: host.view)?.text == "Initial scene home"
            }
            #expect(homeField(in: host.view) !== home)
            #expect(mount.bridge.activeEndpoint?.registrationToken != endpoint.registrationToken)
            #expect(mount.bridge.activeEndpoint?.readInputCommit?()?.id != input.id)
            let saved = try #require(try fixture.snapshot(sceneID: mount.sceneID))
            #expect(saved.values["$draft"] == .string(homeText))
            var obsoleteContinuations = 0
            do {
                _ = try await input.perform({}, { obsoleteContinuations += 1; return true })
                Issue.record("The replaced original Home input admitted a retained continuation")
            } catch let error as HanlinHostError { #expect(error == .staleContext) }
            #expect(obsoleteContinuations == 0)
            #expect(second.messages?.isEmpty ?? true)
            try fixture.expectNoConversationExecution()
            try await leave(mount, sessionID: secondID, in: host.view)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinWorkspaceLayoutLanguage.english, .hebrew])
    func originalNewDraftAndMarkedNativeInputDoNotBecomeAnotherChatOnExpansion(
        language: HanlinWorkspaceLayoutLanguage
    ) async throws {
        let fixture = try HanlinChatExecutionSceneFixture()
        let mount = HanlinWorkspaceLayoutMount(language: language, startsCompact: true)
        try await withHost(HanlinWorkspaceLayoutRoot(fixture: fixture, mount: mount)) { host in
            try await eventually {
                accessibilityElement("hanlin-compact-home-screen", in: host.view) != nil &&
                composerField(in: host.view) != nil
            }
            let editor = try #require(composerField(in: host.view))
            #expect(editor.becomeFirstResponder())
            editor.insertText("A new unsent draft טיוטה 🙂 ")
            editor.setMarkedText("הקלדה", selectedRange: NSRange(location: 2, length: 0))
            try #require(editor.markedTextRange != nil)
            let text = try #require(editor.text)
            let marked = range(editor.markedTextRange, in: editor)
            let selected = editor.selectedRange
            for size in [CGSize(width: 800, height: 900), CGSize(width: 560, height: 700),
                         CGSize(width: 800, height: 540)] {
                mount.size = size
                let identifier = size.width < 640 ? "hanlin-compact-home-screen" : "hanlin-wide-home-screen"
                try await eventually { accessibilityElement(identifier, in: host.view) != nil }
                host.view.layoutIfNeeded()
                #expect(composerField(in: host.view) === editor)
                #expect(editor.isDescendant(of: host.view) && editor.window === host.view.window)
                #expect(editor.isFirstResponder && editor.text == text)
                #expect(range(editor.markedTextRange, in: editor) == marked)
                #expect(editor.selectedRange == selected)
                #expect(mount.bridge.activeEndpoint == nil && mount.bridge.expectedActiveSessionID == nil)
                #expect(mount.bridge.pendingFirstTurn == nil)
                #expect(mount.bridge.navigationPreparationID == nil && mount.bridge.navigationFailure == nil)
                #expect(!mount.bridge.isTransitioningLayoutMode)
                #expect(try fixture.container.mainContext.fetch(FetchDescriptor<ChatRecords>()).count == 1)
                #expect(fixture.row.input == "Original composer draft טיוטה")
                try fixture.expectNoConversationExecution()
            }
            editor.unmarkText()
            try await eventually { mount.bridge.homeMessage == text }
            mount.shown = false
        }
    }

    private func leave(_ mount: HanlinWorkspaceLayoutMount, sessionID: UUID, in view: UIView) async throws {
        var accepted = false
        var failure: (any Error)?
        mount.bridge.requestNavigation(expectedSessionID: sessionID, choice: .discard, validating: {
            guard mount.shown else { throw HanlinHostError.staleContext }
        }, perform: { accepted = true; mount.shown = false }, onFailure: { failure = $0 })
        try await eventually { accepted || failure != nil }
        #expect(failure == nil && accepted)
        try await eventually { mount.bridge.activeEndpoint == nil && homeField(in: view) == nil }
    }

    private func selectedRange(of input: UITextField) -> NSRange? { range(input.selectedTextRange, in: input) }

    private func range(_ range: UITextRange?, in input: any UITextInput) -> NSRange? {
        guard let range else { return nil }
        return NSRange(location: input.offset(from: input.beginningOfDocument, to: range.start),
            length: input.offset(from: range.start, to: range.end))
    }

    private func homeField(in view: UIView) -> UITextField? {
        let fields: [UITextField] = descendants(in: view)
        let originals = fields.filter { !($0 is UISearchTextField) && !$0.isHidden && $0.bounds.height > 0 }
        return originals.count == 1 ? originals.first : nil
    }

    private func composerField(in view: UIView) -> UITextView? {
        let fields: [UITextView] = descendants(in: view)
        let originals = fields.filter { $0.isEditable && !$0.isHidden && $0.bounds.height > 0 }
        return originals.count == 1 ? originals.first : nil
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

    private func eventually(_ predicate: @MainActor () throws -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while try !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(try predicate(), "Original responsive workspace did not reach the required native state")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        try #require(UIDevice.current.userInterfaceIdiom == .pad,
            "This affected original column gate is selected only on the owned iPad simulator")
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
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        try #require(window.bounds.width >= 800 && window.bounds.height >= 900,
            "The real native window must contain both authored host sizes")
        try await operation(host)
    }
}
