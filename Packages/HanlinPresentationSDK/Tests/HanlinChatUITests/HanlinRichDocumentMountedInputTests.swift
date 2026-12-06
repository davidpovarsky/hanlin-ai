#if canImport(UIKit) && canImport(SwiftUI) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinChatUI
import HanlinPresentationKit
import HanlinRichUI

/// Actual original document/editor surfaces and native UIKit responders. These
/// tests do not replace the interpreter, ACK barrier, engine or persistence.
@MainActor
@Suite(.serialized)
struct HanlinRichDocumentMountedInputTests {
    @Test func originalDocumentCommitEndsMarkedNativeInputBeforeItsSnapshot() async throws {
        let document = try makeDocument(source: """
        ```openui-lang renderTarget=swiftui
        $draft = "Initial draft"
        root = Input("extensionDraft", "Share input", "text", null, $draft)
        ```
        """)
        let controller = HanlinRichDocumentController(), output = Output(document)
        try await withHost(originalView(document, controller: controller, output: output)) { host in
            try await eventually { findTextField(in: host.content.view) != nil }
            let field = try #require(findTextField(in: host.content.view))
            try #require(field.becomeFirstResponder())
            field.selectAll(nil)
            let text = "Latest original draft שלום"
            field.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            try #require(field.isFirstResponder && field.markedTextRange != nil)
            try #require(field.text == text)
            try await controller.commitPendingChanges()
            #expect(!field.isFirstResponder && field.markedTextRange == nil)
            #expect(output.document.snapshot.values["$draft"] == .string(text))
            #expect(output.changes > 0 && output.actions == 0)
            #expect(!controller.isCommitting && !controller.hasPendingChanges)
        }
    }

    @Test func originalEmptyEditorRegistersItsOwnNativeHost() async throws {
        let document = try makeDocument(source: "")
        let controller = HanlinRichDocumentController(), output = Output(document)
        let editor = HanlinRichDocumentEditor(
            document: Binding(get: { output.document }, set: { output.document = $0 }),
            controller: controller
        ) { _ in
            output.actions += 1
            Issue.record("Committing native input must not perform a Host action")
            return .null
        }
        try await withHost(editor) { host in
            let field = host.addNativeEditor()
            try #require(field.becomeFirstResponder())
            let text = "Original empty-editor input"
            field.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            try #require(field.isFirstResponder && field.markedTextRange != nil)
            try await controller.commitPendingChanges()
            #expect(!field.isFirstResponder && field.markedTextRange == nil)
            #expect(field.text == text && output.actions == 0)
            #expect(output.document.source.isEmpty)
        }
    }

    @Test func mountedControllerCannotDismissASeparateMountedWindowEditor() async throws {
        let firstDocument = try makeDocument(source: "First original document")
        let secondDocument = try makeDocument(source: "Second original document")
        let first = HanlinRichDocumentController(), second = HanlinRichDocumentController()
        let firstOutput = Output(firstDocument), secondOutput = Output(secondDocument)
        try await withHost(originalView(firstDocument, controller: first, output: firstOutput)) { firstHost in
            let firstField = firstHost.addNativeEditor()
            try #require(firstField.becomeFirstResponder())
            firstField.insertText("The first mounted window")
            try await first.commitPendingChanges()
            try #require(!firstField.isFirstResponder)
            try await withHost(originalView(secondDocument, controller: second, output: secondOutput)) { secondHost in
                try #require(firstHost.window !== secondHost.window)
                try #require(firstHost.content.view.window === firstHost.window && !firstHost.window.isHidden)
                try #require(secondHost.content.view.window === secondHost.window && secondHost.window.isKeyWindow)
                let secondField = secondHost.addNativeEditor()
                try #require(secondField.becomeFirstResponder())
                secondField.insertText("Only the second controller owns this focused window")
                try #require(secondField.isFirstResponder)
                try await first.commitPendingChanges()
                #expect(secondField.isFirstResponder,
                    "A real mount in the first window gives no responder authority over the second window")
                #expect(secondField.text == "Only the second controller owns this focused window")
                try await second.commitPendingChanges()
                #expect(!secondField.isFirstResponder)
                #expect(firstField.text == "The first mounted window")
                #expect(firstOutput.actions == 0 && secondOutput.actions == 0)
            }
        }
    }

    @Test func unmountedControllerCannotDismissAnotherOriginalHostEditor() async throws {
        let document = try makeDocument(source: "Original document")
        let active = HanlinRichDocumentController(), unmounted = HanlinRichDocumentController()
        let output = Output(document)
        try await withHost(originalView(document, controller: active, output: output)) { host in
            let field = host.addNativeEditor()
            try #require(field.becomeFirstResponder())
            field.insertText("This editor belongs to the mounted controller")
            try #require(field.isFirstResponder)
            try await unmounted.commitPendingChanges()
            #expect(field.isFirstResponder, "An unmounted controller has no native window authority")
            #expect(field.text == "This editor belongs to the mounted controller")
            try await active.commitPendingChanges()
            #expect(!field.isFirstResponder, "The actual mounted controller still completes native input")
            #expect(output.actions == 0)
        }
    }

    @Test func detachedDocumentCannotDismissAnEditorInItsFormerWindow() async throws {
        let document = try makeDocument(source: "Original document")
        let controller = HanlinRichDocumentController(), output = Output(document)
        try await withHost(originalView(document, controller: controller, output: output)) { host in
            let field = host.addNativeEditor()
            try #require(field.becomeFirstResponder())
            field.insertText("New native owner in the existing window")
            try await controller.commitPendingChanges()
            try #require(!field.isFirstResponder)
            // Retain the original hosted View itself, but remove its actual
            // native mount. A cached or global window would still find field.
            host.detachOriginalContent()
            try #require(host.content.view.window == nil && field.window === host.window)
            try #require(field.becomeFirstResponder())
            try await controller.commitPendingChanges()
            #expect(field.isFirstResponder, "A detached original mount cannot control its former window")
            #expect(field.text == "New native owner in the existing window")
            #expect(output.actions == 0)
        }
    }

    @MainActor
    private final class Output {
        var document: HanlinRichDocument
        var changes = 0
        var actions = 0
        init(_ document: HanlinRichDocument) { self.document = document }
    }

    private func makeDocument(source: String) throws -> HanlinRichDocument {
        try OpenUICatalogs.richDocument(appID: "original-share-native-input",
            containerID: UUID(), documentID: UUID(), source: source, plainText: "Original content")
    }

    private func originalView(_ document: HanlinRichDocument,
        controller: HanlinRichDocumentController, output: Output) -> HanlinRichDocumentView {
        HanlinRichDocumentView(document: document, controller: controller, onChange: {
            output.document = $0
            output.changes += 1
        }, perform: { _ in
            output.actions += 1
            Issue.record("Committing input must not invoke a Host action")
            return .null
        })
    }

    @MainActor
    private final class Host {
        let window: UIWindow
        let container: UIViewController
        let content: UIHostingController<AnyView>
        init(window: UIWindow, container: UIViewController, content: UIHostingController<AnyView>) {
            self.window = window; self.container = container; self.content = content
        }
        func addNativeEditor() -> UITextView {
            let field = UITextView(frame: CGRect(x: 16, y: 100, width: 280, height: 96))
            field.backgroundColor = .secondarySystemBackground
            container.view.addSubview(field)
            return field
        }
        func detachOriginalContent() {
            guard content.parent != nil else { return }
            content.willMove(toParent: nil)
            content.view.removeFromSuperview()
            content.removeFromParent()
        }
    }

    private func withHost<Content: View>(_ view: Content,
        operation: @MainActor (Host) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive })
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), container = UIViewController()
        let content = UIHostingController(rootView: AnyView(view))
        window.rootViewController = container
        container.loadViewIfNeeded()
        container.addChild(content)
        content.view.frame = container.view.bounds
        content.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.view.addSubview(content.view)
        content.didMove(toParent: container)
        window.makeKeyAndVisible()
        container.view.layoutIfNeeded()
        content.view.layoutIfNeeded()
        let host = Host(window: window, container: container, content: content)
        defer {
            container.view.endEditing(true)
            host.detachOriginalContent()
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await eventually { content.view.window === window && !content.view.bounds.isEmpty }
        await Task.yield()
        try await operation(host)
    }

    private func findTextField(in view: UIView) -> UITextField? {
        if let field = view as? UITextField { return field }
        for child in view.subviews {
            if let field = findTextField(in: child) { return field }
        }
        return nil
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(predicate(), "The original native document host did not reach its required state")
    }
}
#endif
