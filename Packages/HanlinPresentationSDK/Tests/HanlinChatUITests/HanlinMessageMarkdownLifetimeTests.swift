#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import HanlinChatUI
import SwiftUI
import Testing
import UIKit

/// Exercises the original public consumer and its complete environment-modifier
/// composition. The native child remains retained after its real parent retires.
@Suite("Original message Markdown action lifetime", .serialized)
@MainActor
struct HanlinMessageMarkdownLifetimeTests {
    @Test func originalConsumerRetiresEmbeddedActionsWithSelectionActivity() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive },
            "An actual foreground UIKit test-host scene is required.")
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

        let probe = NativeProbe()
        let actions = ActionLog()
        let selection = SelectionLog()
        // The synchronous installer keeps no owner or original View in this
        // async test frame. Only the real renderer closure owns the action.
        installOriginalConsumer(in: host, probe: probe, actions: actions, selection: selection)
        window.makeKeyAndVisible()
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        repeat {
            window.layoutIfNeeded()
            container.view.layoutIfNeeded()
            host.view.layoutIfNeeded()
            if probe.button?.window === window { break }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline

        let button = try #require(probe.button, "The original embedded renderer must mount its native control.")
        try #require(button.window === window && !window.isHidden)
        try #require(button.bounds.width > 0 && button.bounds.height > 0)
        let paragraph = try #require(textViews(in: host.view).first {
            $0.textStorage.string.contains("Original consumer before")
                && !attachments(in: $0).isEmpty
        }, "The actual Hanlin consumer must create its original native Markdown document.")
        let originalAttachments = attachments(in: paragraph)
        try #require(originalAttachments.count == 1)
        try #require(paragraph.window === window)
        #expect(probe.ownerIsAlive)
        button.sendActions(for: .touchUpInside)
        #expect(actions.calls == 1)

        // Remove the actual public consumer while retaining its real native
        // paragraph, text storage, attachment and UIKit control as witnesses.
        host.rootView = AnyView(EmptyView())
        for _ in 0..<8 {
            container.view.layoutIfNeeded()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(paragraph.window == nil)
        #expect(button.window == nil)
        #expect(!probe.ownerIsAlive,
                "The original consumer's retired renderer must release its action owner.")
        button.sendActions(for: .touchUpInside)
        #expect(actions.calls == 1,
                "A retained native control must not dispatch into the retired renderer.")
        withExtendedLifetime((paragraph, originalAttachments, button)) {}
    }

    private func installOriginalConsumer(
        in host: UIHostingController<AnyView>,
        probe: NativeProbe,
        actions: ActionLog,
        selection: SelectionLog
    ) {
        let owner = ActionOwner(log: actions)
        probe.owner = owner
        host.rootView = AnyView(
            HanlinMessageMarkdownView(
                text: "Original consumer before and after",
                documentParts: [
                    .init(id: "before", sourcePrefix: "before:", markdown: "Original consumer before\n\n"),
                    .init(id: "retained-original-action"),
                    .init(id: "after", sourcePrefix: "after:", markdown: "\n\nOriginal consumer after")
                ],
                embeddedBlockRenderer: { id in
                    guard id == "retained-original-action" else { return nil }
                    return AnyView(NativeActionButton(owner: owner, probe: probe).frame(minHeight: 44))
                },
                // This callback deliberately owns only its independent log.
                // It must not accidentally keep the entire public consumer.
                onSelectionActivity: { id, active in
                    selection.events.append((id, active))
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        )
    }

    private func textViews(in view: UIView) -> [UITextView] {
        (view as? UITextView).map { [$0] } ?? view.subviews.flatMap { textViews(in: $0) }
    }

    private func attachments(in view: UITextView) -> [NSTextAttachment] {
        var result: [NSTextAttachment] = []
        view.textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: view.textStorage.length)) {
            value, _, _ in
            if let attachment = value as? NSTextAttachment { result.append(attachment) }
        }
        return result
    }

    @MainActor
    private final class NativeProbe {
        weak var owner: ActionOwner?
        weak var button: UIButton?
        // Return only a value from this synchronous scope; a test diagnostic
        // must not retain a loaded weak reference in its async frame.
        var ownerIsAlive: Bool { owner != nil }
    }

    @MainActor
    private final class ActionLog {
        var calls = 0
    }

    @MainActor
    private final class SelectionLog {
        var events: [(UUID, Bool)] = []
    }

    @MainActor
    private final class ActionOwner {
        let log: ActionLog
        init(log: ActionLog) { self.log = log }
    }

    private struct NativeActionButton: UIViewRepresentable {
        weak var owner: ActionOwner?
        let probe: NativeProbe

        func makeUIView(context: Context) -> UIButton {
            let button = UIButton(type: .system)
            var configuration = UIButton.Configuration.bordered()
            configuration.title = "Original retained action"
            button.configuration = configuration
            button.accessibilityIdentifier = "hanlin-original-consumer-retained-action"
            button.addAction(UIAction { [weak owner] _ in
                owner?.log.calls += 1
            }, for: .touchUpInside)
            probe.button = button
            return button
        }

        func updateUIView(_ uiView: UIButton, context: Context) {}
    }
}
#endif
