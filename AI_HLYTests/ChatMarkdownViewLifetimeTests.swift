import Foundation
import HanlinChatUI
import Observation
import HanlinLocalization
import SwiftStreamingMarkdown
import SwiftUI
import Testing
import UIKit
@testable import AI_Hanlin

/// Covers the App's original wrapper, including its source-scoped callbacks.
/// The SDK consumer has its own gate; this does not replace or rerun that gate.
@MainActor
@Suite("Original App Markdown callback lifetime", .serialized)
struct ChatMarkdownViewLifetimeTests {
    @Test(arguments: [false, true])
    func originalWrapperReleasesEmbeddedOwnerAndPreservesCallbacks(documentSelection: Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive },
            "An actual foreground App test-host scene is required.")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let container = UIViewController()
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        window.rootViewController = container
        container.loadViewIfNeeded()
        container.addChild(host)
        host.loadViewIfNeeded()
        host.view.translatesAutoresizingMaskIntoConstraints = false
        container.view.addSubview(host.view)
        host.didMove(toParent: container)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: container.view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            host.view.trailingAnchor.constraint(equalTo: container.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            host.view.topAnchor.constraint(equalTo: container.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            host.view.bottomAnchor.constraint(equalTo: container.view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
        defer {
            host.rootView = AnyView(EmptyView())
            host.view.endEditing(true)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: UUID(),
                                       runID: UUID(), title: "Original App source")
        let probe = NativeProbe()
        let actions = ActionLog()
        let callbacks = CallbackLog()
        // The synchronous installer retains no View/owner in this async frame.
        installOriginalWrapper(in: host, source: source, documentSelection: documentSelection,
                               probe: probe, actions: actions, callbacks: callbacks)
        window.makeKeyAndVisible()
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        repeat {
            window.layoutIfNeeded()
            container.view.layoutIfNeeded()
            host.view.layoutIfNeeded()
            if callbacks.rendered > 0 && (documentSelection || probe.button?.window === window) { break }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline

        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        let paragraph = try #require(textViews(in: host.view).first {
            $0.textStorage.string.contains("Original App before")
                && (documentSelection || !attachments(in: $0).isEmpty)
        }, "The actual App wrapper must create its original native Markdown paragraph.")
        let originalAttachments = attachments(in: paragraph)
        try #require(paragraph.window === window)
        let button: UIButton?
        if documentSelection {
            // The original selection projection expands rich slots into their
            // copy text; it intentionally does not mount the embedded control.
            try #require(originalAttachments.isEmpty && probe.button == nil)
            #expect(paragraph.isScrollEnabled)
            #expect(paragraph.textStorage.string.contains("Original embedded copy"))
            button = nil
        } else {
            let nativeButton = try #require(probe.button, "The normal App document must mount its native rich child.")
            try #require(nativeButton.window === window && nativeButton.bounds.width > 0 && nativeButton.bounds.height > 0)
            try #require(originalAttachments.count == 1)
            button = nativeButton
        }
        try #require(callbacks.rendered > 0 && !callbacks.renderedMessageIDs.isEmpty)
        #expect(callbacks.renderedMessageIDs.allSatisfy { $0 == source.messageID })
        #expect(probe.ownerIsAlive)
        button?.sendActions(for: .touchUpInside)
        let expectedActionCount = documentSelection ? 0 : 1
        #expect(actions.calls == expectedActionCount)

        // Exercise the real native delegate/menu callbacks. This is not a claim
        // about the visual edit menu, touch gestures or spoken accessibility.
        try exerciseOriginalSelection(in: paragraph, documentSelection: documentSelection, callbacks: callbacks)

        // Retain the native document/attachment/control after the real App View
        // retires. An unrelated callback must not retain its embedded renderer.
        host.rootView = AnyView(EmptyView())
        for _ in 0..<8 {
            container.view.layoutIfNeeded()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(paragraph.window == nil && button?.window == nil)
        #expect(!probe.ownerIsAlive, "Retired App callback wrappers must release the embedded action owner.")
        button?.sendActions(for: .touchUpInside)
        #expect(actions.calls == expectedActionCount, "The retained original control must not reach a retired renderer.")
        withExtendedLifetime((paragraph, originalAttachments, button)) {}
    }


    @Test(arguments: ["en", "he"])
    func originalAppLiveStreamingMountsApprovedRendererAndRetiresForHistory(_ language: String) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "The actual foreground App test-host scene is required.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let prefix = language == "he" ? "שלום עולם" : "Hello world"
        let suffix = language == "he" ? " זו תשובה חיה" : " this is a live answer"
        let control = LiveAnswerControl(text: prefix)
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: UUID(),
                                       runID: UUID(), title: "Original App streaming source")
        let host = UIHostingController(rootView: LiveAnswerHost(control: control, source: source, language: language))
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        defer {
            window.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && host.view.window === window)

        // A loaded history document must remain the original selectable text,
        // even when the independently chosen animation is word reveal.
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view) == nil
                && self.textViews(in: host.view).contains { $0.textStorage.string.contains(prefix) }
        }

        // Exercise the actual App inline-document -> App Markdown adapter ->
        // public SDK chain, not a replacement renderer or a source assertion.
        control.isStreaming = true
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view)?.accessibilityLabel?.contains(prefix) == true
        }
        control.text += suffix
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view)?.accessibilityLabel?.contains(control.text) == true
        }

        control.reduceMotion = true
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view) == nil
                && self.textViews(in: host.view).contains { $0.textStorage.string.contains(control.text) }
        }
        control.reduceMotion = false
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view) != nil
        }

        // Completion and cancellation use the same original response flag.
        // Both retire the live renderer and leave native selectable Markdown.
        control.isStreaming = false
        try await awaitNativeDocument(in: host, window: window) {
            self.liveAnswerElement(in: host.view) == nil
                && self.textViews(in: host.view).contains { $0.textStorage.string.contains(control.text) }
        }
        #expect(window.isKeyWindow && host.view.window === window)
    }

    @MainActor @Observable
    fileprivate final class LiveAnswerControl {
        var text: String
        var isStreaming = false
        var reduceMotion = false
        init(text: String) { self.text = text }
    }

    @MainActor
    private struct LiveAnswerHost: View {
        let control: LiveAnswerControl
        let source: ChatExcerptSource
        let language: String

        var body: some View {
            HanlinInlineMessageDocument(
                parts: [.init(id: "answer", content: .markdown(text: control.text, sourcePrefix: ""))],
                messageText: control.text, isStreaming: control.isStreaming
            )
            .environment(\.chatExcerptSource, source)
            .environment(\.locale, Locale(identifier: language))
            .environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)
            .hanlinResponseMotion(.init(streaming: .wordReveal))
            .chatMotionPreferences()
            .environment(\.accessibilityEnabled, true)
            // Test only: override the effective SwiftUI accessibility value.
            // The original preference mapping and renderer read this same value;
            // this does not change the device-wide UIAccessibility setting.
            .environment(\._accessibilityReduceMotion, control.reduceMotion)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func awaitNativeDocument<Content: View>(in host: UIHostingController<Content>, window: UIWindow,
        callerLine: Int = #line, until predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(4))
        repeat {
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline
        do {
            try #require(predicate(), "The actual App Markdown consumer did not reach the required native state.")
        } catch {
            print("HANLIN_NATIVE_MARKDOWN_TIMEOUT caller=\(callerLine) keyWindow=\(window.isKeyWindow) attached=\(host.view.window === window) reduceMotion=\(UIAccessibility.isReduceMotionEnabled) voiceOver=\(UIAccessibility.isVoiceOverRunning)")
            print(nativeDocumentDiagnostics(in: host.view))
            throw error
        }
    }

    /// Failure evidence only: keep the original resolver and every predicate.
    private func nativeDocumentDiagnostics(in root: NSObject) -> String {
        var visited: Set<ObjectIdentifier> = []
        var rows: [String] = []
        func visit(_ object: NSObject, depth: Int) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            let identifier = nativeAccessibilityIdentifier(of: object)
            let view = object as? UIView
            rows.append("depth=\(depth) type=\(String(reflecting: type(of: object))) id=\(String(reflecting: identifier)) conformsIdentification=\(object is any UIAccessibilityIdentification) respondsIdentifier=\(object.responds(to: #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier))) element=\(object.isAccessibilityElement) traits=\(object.accessibilityTraits.rawValue) label=\(String(reflecting: object.accessibilityLabel)) value=\(String(reflecting: object.accessibilityValue)) attached=\(view?.window != nil) frame=\(String(describing: view?.frame))")
            if let text = object as? UITextView {
                rows.append("nativeText=\(String(reflecting: text.textStorage.string))")
            }
            if let view {
                for child in view.subviews { visit(child, depth: depth + 1) }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject { visit(child, depth: depth + 1) }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject {
                        visit(child, depth: depth + 1)
                    }
                }
            }
        }
        visit(root, depth: 0)
        return rows.joined(separator: "\n")
    }

    /// Read the same public UIKit identifier from each actual semantic object.
    private func nativeAccessibilityIdentifier(of object: NSObject) -> String? {
        if let identified = object as? any UIAccessibilityIdentification {
            return identified.accessibilityIdentifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        guard object.responds(to: getter) else { return nil }
        return object.perform(getter)?.takeUnretainedValue() as? String
    }

    private func liveAnswerElement(in root: NSObject) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if nativeAccessibilityIdentifier(of: object)
                == "hanlin-ml231-original-answer" { return object }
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
        return find(root)
    }

    private func installOriginalWrapper(
        in host: UIHostingController<AnyView>, source: ChatExcerptSource, documentSelection: Bool,
        probe: NativeProbe, actions: ActionLog, callbacks: CallbackLog
    ) {
        let owner = ActionOwner(log: actions)
        probe.owner = owner
        host.rootView = AnyView(
            ChatMarkdownView(
                text: "Original App before and after שלום 👋🏽",
                documentParts: [
                    .init(id: "before", sourcePrefix: "before:", markdown: "Original App before\n\n"),
                    .init(id: "original-app-action", selectionText: "Original embedded copy"),
                    .init(id: "after", sourcePrefix: "after:", markdown: "\n\nOriginal App after שלום 👋🏽")
                ],
                embeddedBlockRenderer: { id in
                    guard id == "original-app-action" else { return nil }
                    return AnyView(NativeActionButton(owner: owner, probe: probe).frame(minHeight: 44))
                },
                savePersonal: { callbacks.personal.append($0) },
                saveKnowledge: { callbacks.knowledge.append($0) },
                onRendered: { callbacks.rendered += 1 },
                documentSelectionMode: documentSelection,
                onSelectionChanged: { callbacks.changed.append($0) },
                allowsRemoteImages: false
            )
            .environment(\.chatExcerptSource, source)
            .environment(\.chatMarkdownDidRender, { callbacks.renderedMessageIDs.append($0) })
            .environment(\.chatMarkdownSelectionActivity, { id, active in callbacks.activity.append((id, active)) })
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        )
    }

    private func exerciseOriginalSelection(
        in paragraph: UITextView, documentSelection: Bool, callbacks: CallbackLog
    ) throws {
        let quote = "שלום 👋🏽"
        let renderedBlock = "Original App after שלום 👋🏽"
        let expectedRange = (renderedBlock as NSString).range(of: quote, options: .literal)
        let range = (paragraph.textStorage.string as NSString).range(of: quote, options: .literal)
        try #require(range.location != NSNotFound && range.length == quote.utf16.count)
        try #require(range.location > expectedRange.location,
                     "The actual native document selection must follow another source block.")
        try #require(paragraph.becomeFirstResponder() && paragraph.isFirstResponder)
        paragraph.selectedRange = range
        let delegate = try #require(paragraph.delegate)
        delegate.textViewDidChangeSelection?(paragraph)
        let changed = try #require(callbacks.changed.last)
        #expect(changed.text.utf16.elementsEqual(quote.utf16))
        // The original selection model supplies this block's local coordinate
        // space, not the native document's global offset across prior content.
        #expect(changed.renderedText.utf16.elementsEqual(renderedBlock.utf16))
        #expect(changed.range == expectedRange && changed.isExactRenderedRange)
        let sourceBlockID = try #require(changed.sourceBlockID)
        #expect(sourceBlockID.hasPrefix("after:"))
        #expect(callbacks.activity.last?.1 == true)

        let menu = try #require(delegate.textView?(paragraph, editMenuForTextIn: range, suggestedActions: []))
        let menuActions = actions(in: menu)
        let personal = try #require(menuActions.first {
            $0.title == String(localized: "Save for myself", bundle: HanlinLocalization.bundle)
        })
        let knowledge = try #require(menuActions.first {
            $0.title == String(localized: "Save to knowledge", bundle: HanlinLocalization.bundle)
        })
        // Dispatch the actual menu UIActions through UIKit; no private action
        // handler or substitute selection callback is injected into the View.
        let personalControl = UIButton(type: .system)
        personalControl.addAction(personal, for: .touchUpInside)
        personalControl.sendActions(for: .touchUpInside)
        let knowledgeControl = UIButton(type: .system)
        knowledgeControl.addAction(knowledge, for: .touchUpInside)
        knowledgeControl.sendActions(for: .touchUpInside)
        try #require(callbacks.personal.count == 1 && callbacks.knowledge.count == 1)
        let saved = try #require(callbacks.personal.first)
        #expect(saved.text.utf16.elementsEqual(quote.utf16))
        #expect(saved.renderedText.utf16.elementsEqual(changed.renderedText.utf16))
        #expect(saved.range == expectedRange && saved.isExactRenderedRange)
        #expect(saved.sourceBlockID == (documentSelection ? "hanlin-message:" + sourceBlockID : sourceBlockID))
        #expect(callbacks.knowledge[0].utf16.elementsEqual(quote.utf16))
        // This synchronous scope releases the menu, actions and temporary
        // dispatch controls before the native lifetime assertions run.
    }

    private func actions(in menu: UIMenu) -> [UIAction] {
        menu.children.flatMap { element in
            if let action = element as? UIAction { return [action] }
            if let submenu = element as? UIMenu { return actions(in: submenu) }
            return []
        }
    }

    private func textViews(in view: UIView) -> [UITextView] {
        (view as? UITextView).map { [$0] } ?? view.subviews.flatMap { textViews(in: $0) }
    }

    private func attachments(in view: UITextView) -> [NSTextAttachment] {
        var result: [NSTextAttachment] = []
        view.textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: view.textStorage.length)) {
            value, _, _ in if let attachment = value as? NSTextAttachment { result.append(attachment) }
        }
        return result
    }

    @MainActor private final class NativeProbe {
        weak var owner: ActionOwner?
        weak var button: UIButton?
        var ownerIsAlive: Bool { owner != nil }
    }

    @MainActor private final class ActionLog {
        var calls = 0
    }

    @MainActor private final class CallbackLog {
        var rendered = 0
        var renderedMessageIDs: [UUID] = []
        var personal: [ChatTextQuote] = []
        var knowledge: [String] = []
        var changed: [ChatTextQuote] = []
        var activity: [(UUID, Bool)] = []
    }

    @MainActor private final class ActionOwner {
        let log: ActionLog
        init(log: ActionLog) { self.log = log }
    }

    private struct NativeActionButton: UIViewRepresentable {
        weak var owner: ActionOwner?
        let probe: NativeProbe

        func makeUIView(context: Context) -> UIButton {
            let button = UIButton(type: .system)
            var configuration = UIButton.Configuration.bordered()
            configuration.title = "Original App retained action"
            button.configuration = configuration
            button.accessibilityIdentifier = "hanlin-app-markdown-retained-action"
            button.addAction(UIAction { [weak owner] _ in owner?.log.calls += 1 }, for: .touchUpInside)
            probe.button = button
            return button
        }

        func updateUIView(_ uiView: UIButton, context: Context) {}
    }
}
