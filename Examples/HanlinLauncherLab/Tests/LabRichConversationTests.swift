import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI
@testable import HanlinLauncherLab

@MainActor @Suite("Rich OpenUI conversation fixtures", .serialized)
struct LabRichConversationTests {
    private func parts(_ fixture: ResponseFixture) throws -> (MessageOpenUIStateStore, [MessageRichPart]) {
        let host = try OpenUICatalogs.host(appID: "hanlin.launcher.lab")
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID)
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        return (state, OpenUIInlineParts.split(fixture.text, identity: identity,
            catalogs: profile.catalogs.map(\.reference), isStreaming: false))
    }

    @Test func editorialRetentionIsExactAndInertOnly() throws {
        let host = try OpenUICatalogs.host(appID: "hanlin.launcher.lab")
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID)
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let config = OpenUIRendererConfiguration(policy: .localPreview, editorialStyle: true)
        let parts = OpenUIInlineParts.split(ResponseFixture.editorialSolar.text, identity: identity,
            catalogs: profile.catalogs.map(\.reference), isStreaming: false)
        let part = try #require(parts.first { if case .openUI = $0.payload { return true }; return false })
        let key = try #require(HanlinEditorialProjectionKey.admit(part: part, state: state,
            configuration: config, locale: "he", isRTL: true))
        let tree: PresentationValue = .object(["typeName": .string("Stack"), "props": .object([
            "children": .array([.object(["typeName": .string("TextContent"),
                "props": .object(["text": .string("Read only")])])])])])
        #expect(HanlinEditorialProjectionCache.isInert(tree))
        HanlinEditorialProjectionCache.store(.init(key: key, tree: tree))
        #expect(HanlinEditorialProjectionCache.value(for: key) == tree)
        let changedLocale = try #require(HanlinEditorialProjectionKey.admit(part: part, state: state,
            configuration: config, locale: "en", isRTL: false))
        #expect(HanlinEditorialProjectionCache.value(for: changedLocale) == nil)
        let interactive: PresentationValue = .object(["typeName": .string("Stack"),"props": .object([
            "children": .array([.object(["typeName": .string("Button"),"props": .object(["hasAction": .bool(true)])])])])])
        #expect(!HanlinEditorialProjectionCache.isInert(interactive))
        let incomplete = MessageRichPart(id: part.id, identity: identity, streamOrder: part.streamOrder,
            catalogVersions: part.catalogVersions, payload: part.payload, isComplete: false)
        #expect(HanlinEditorialProjectionKey.admit(part: incomplete,state: state,configuration: config,locale: "he",isRTL: true) == nil)
        state.set(.number(1), for: "$changed")
        #expect(HanlinEditorialProjectionKey.admit(part: part,state: state,configuration: config,locale: "he",isRTL: true) == nil)
    }

    @Test func sixConversationsContainThirteenNativeBlocks() throws {
        var count = 0
        for fixture in ResponseFixture.richOpenUICases {
            let (_, parts) = try parts(fixture)
            #expect(fixture.userPrompt != fixture.title)
            #expect(Set(parts.map(\.id)).count == parts.count)
            #expect(parts.contains { if case .markdown = $0.payload { return true }; return false })
            let rich = parts.filter { if case .openUI = $0.payload { return true }; return false }
            #expect(rich.count >= 2)
            for part in rich {
                if case .openUI(let program, let target) = part.payload {
                    #expect(part.isComplete && target == .swiftui)
                    #expect(program.contains("root = "))
                    #expect(!program.contains("Query(") && !program.contains("Mutation(") && !program.contains("@OpenUrl"))
                }
            }
            count += rich.count
        }
        #expect(count == 13)
    }

    @Test func originalRendererProjectsEveryRichBlock() async throws {
        let cases: [(ResponseFixture, [String])] = [
            (.openUIBusiness, ["סקירת חצי שנה", "ניתוח והמלצות"]),
            (.openUITravel, ["תוכנית הטיול", "בחר את החופשה שלך"]),
            (.openUIComparison, ["Compare configurations", "Tailor the recommendation"]),
            (.openUIBudget, ["הגדרות האירוע", "תרחישי תקציב"]),
            (.openUIProject, ["סיכום משימות", "שלבי מסירה", "הגדרת המשך עבודה"]),
            (.openUIStudy, ["מושגי יסוד", "שאלת תרגול"])
        ]
        for (fixture, labels) in cases {
            let (state, all) = try parts(fixture)
            let blocks = all.filter { if case .openUI = $0.payload { return true }; return false }
            try #require(blocks.count == labels.count)
            for (part, label) in zip(blocks, labels) {
                try await withBlock(part, state: state) { host in
                    try await eventually("Native projection: " + fixture.rawValue + " / " + label) {
                        host.view.layoutIfNeeded()
                        return findAccessibleText(label, in: host.view)
                    }
                    #expect(findWebView(in: host.view) != nil)
                }
            }
        }
    }

    @Test func liveBudgetReevaluatesTheOriginalNativeTree() async throws {
        let (state, all) = try parts(.openUIBudget)
        let first = try #require(all.first { if case .openUI = $0.payload { return true }; return false })
        try await withBlock(first, state: state) { host in
            try await eventually("Initial total 6900") {
                host.view.layoutIfNeeded()
                return findAccessibleText("₪ 6900", in: host.view)
            }
            state.set(.array([.number(100)]), for: "$guests")
            try await eventually("Recomputed total 8200") {
                host.view.layoutIfNeeded()
                return findAccessibleText("₪ 8200", in: host.view)
            }
        }
    }

    @Test func canonicalLocalActionPreservesDraftAndRejectsStaleOrigins() throws {
        let session = LabSession()
        var message = LabMessage(isUser: false, text: ResponseFixture.openUIBudget.text)
        let host = try OpenUICatalogs.host(appID: "hanlin.launcher.lab")
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: session.conversationID, messageID: message.id)
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID)
        message.activityState = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        session.messages.append(message)
        let part = try #require(OpenUIInlineParts.split(message.text, identity: identity,
            catalogs: profile.catalogs.map(\.reference), isStreaming: false).first {
                if case .openUI = $0.payload { return true }; return false
            })
        session.draft.text = "Existing draft"
        let event: PresentationValue = .object(["type":.string("continue_conversation"),
            "humanFriendlyMessage":.string("Local next turn"), "formState":.object(["guests":.number(100)])])
        let action = PresentationAction(identity: identity, partID: part.id, name: "action", parameters: ["event":event])
        try session.receiveLocalOpenUIAction(action)
        #expect(session.draft.text.hasPrefix("Existing draft"))
        #expect(session.draft.text.contains("Local next turn"))
        #expect(session.draft.text.contains("100"))
        #expect(!session.isResponseActive)
        #expect(session.messages.last?.responseNotice?.contains("Local follow-up draft ready") == true)
        #expect(throws: LabRichFixtureError.self) {
            try session.receiveLocalOpenUIAction(.init(identity: identity, partID: "stale", name: "action", parameters: ["event":event]))
        }
        session.deleteMessage(message.id)
        #expect(throws: LabRichFixtureError.self) { try session.receiveLocalOpenUIAction(action) }
    }

    private func withBlock(_ part: MessageRichPart, state: MessageOpenUIStateStore,
                           operation: @MainActor (UIHostingController<OpenUIBlock>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let old = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let block = OpenUIBlock(part: part, state: state, configuration: .init(policy: .localPreview,
            onPreviewAction: { _ in })) { _ in throw LabRichFixtureError.externalActionDisabled }
        let host = UIHostingController(rootView: block)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil; old?.makeKey() }
        try await operation(host)
    }

    private func eventually(_ label: String, condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(12))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(40)) }
        try #require(condition(), Comment(rawValue: label))
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func findAccessibleText(_ text: String, in view: UIView) -> Bool {
        var visited: Set<ObjectIdentifier> = []
        func contains(_ object: NSObject) -> Bool {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return false }
            if object.accessibilityLabel == text { return true }
            if let view = object as? UIView, view.subviews.contains(where: { contains($0) }) { return true }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject, contains(child) { return true }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject, contains(child) { return true }
                }
            }
            return false
        }
        return contains(view)
    }
}
