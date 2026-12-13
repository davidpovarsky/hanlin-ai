#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
import HanlinRichUI
@testable import AI_Hanlin

/// Uses the shipping app factory and bundled interpreter. Input is entered in
/// actual native editors; submit uses the original public action callback.
/// This does not qualify touch gestures, spoken accessibility or visual style.
@MainActor
@Suite("Original ComponentKit consumer", .serialized)
struct HanlinComponentKitConsumerTests {
    private enum FixtureFailure: Error { case retiredHost }

    private struct Entry {
        let element: OpenUINativeElement
        let actions: OpenUINativeActions
    }

    @MainActor
    private final class Recorder {
        var entries: [String: Entry] = [:]
        var actions: [PresentationAction] = []
        var generation: PresentationRendererGeneration?
        weak var callerLabel: UILabel?

        func lifecycle(_ event: PresentationRendererLifecycleEvent) {
            switch event {
            case .mounted(let generation): self.generation = generation
            case .invalidated(let generation):
                if self.generation == generation { self.generation = nil }
            }
        }
    }

    @Test
    func originalFactoryRoutesThreeLeavesWithoutReplacingRuntimeOrCaller() async throws {
        let host = try OpenUICatalogs.host(appID: "componentkit-consumer",
                                          capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(
            appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let part = MessageRichPart(id: "original-kit-form", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .swiftui), isComplete: true)
        let recorder = Recorder(), scope = OpenUICommitScope()
        defer { recorder.entries.removeAll() }

        let base = OpenUIRendererConfiguration(nativeComponent: { element, actions in
            recorder.entries[element.id] = Entry(element: element, actions: actions)
            if element.typeName == "Input",
               element.properties["name"] == .string("callerOwned") {
                return AnyView(CallerMarker(recorder: recorder))
            }
            return nil
        })
        let configuration = HanlinAppRichPresentation.rendererConfiguration(
            messageText: "Original message שלום", base: base)
        #expect(configuration.resourceDirectory == base.resourceDirectory)
        #expect(configuration.policy == .live)

        let previewBase = OpenUIRendererConfiguration(
            resourceDirectory: base.resourceDirectory, policy: .localPreview)
        let preview = HanlinAppRichPresentation.rendererConfiguration(
            messageText: "Original preview", base: previewBase)
        #expect(preview.policy == previewBase.policy)
        #expect(preview.resourceDirectory == previewBase.resourceDirectory)
        #expect(preview.nativeComponent == nil, "Local preview must not acquire the live Kit override")

        let block = OpenUIBlock(part: part, state: state, configuration: configuration,
            commitScope: scope, onRendererLifecycle: recorder.lifecycle, validateState: { snapshot in
                guard snapshot.identity == identity, snapshot.profile == profile else {
                    throw FixtureFailure.retiredHost
                }
            }) { action in
            recorder.actions.append(action)
            return .null
        }
        try await withHost(block) { controller in
            try await eventually {
                recorder.generation != nil
                    && entry(type: "Input", name: "profileName", in: recorder) != nil
                    && entry(type: "TextArea", name: "profileNotes", in: recorder) != nil
                    && entry(type: "Button", label: "Submit actual Kit", in: recorder) != nil
                    && entry(type: "Select", name: "fallbackChoice", in: recorder) != nil
                    && recorder.callerLabel?.window === controller.view.window
            }
            #expect(!descendants(WKWebView.self, in: controller.view).isEmpty,
                    "The original local interpreter must be mounted")
            let name = try #require(entry(type: "Input", name: "profileName", in: recorder))
            let notes = try #require(entry(type: "TextArea", name: "profileNotes", in: recorder))
            let submit = try #require(entry(type: "Button", label: "Submit actual Kit", in: recorder))
            let select = try #require(entry(type: "Select", name: "fallbackChoice", in: recorder))

            // These are the actual original runtime elements/actions. Before
            // the hookup the app factory returns nil for all three Kit leaves.
            for original in [name, notes, submit] {
                #expect(original.element.isEnabled)
                #expect(configuration.nativeComponent?(original.element, original.actions) != nil)
            }
            #expect(configuration.nativeComponent?(select.element, select.actions) == nil,
                    "An unsupported Kit leaf must retain the original Select")
            #expect(recorder.callerLabel?.text == "Caller-owned view",
                    "The existing caller override must win over the Kit Input")
            #expect(recorder.actions.isEmpty, "Constructing mappings must not dispatch")

            try await eventually {
                editor(displaying: "Initial name", in: controller.view) != nil
                    && editor(displaying: "Initial notes", in: controller.view) != nil
            }
            let nativeName = try #require(editor(displaying: "Initial name", in: controller.view))
            let nativeNotes = try #require(editor(displaying: "Initial notes", in: controller.view))
            let expectedGeneration = try #require(recorder.generation)
            let expectedWindow = try #require(controller.view.window)
            let nameValue = "שלום e\u{301} 👩🏽‍💻"
            let notesValue = "שורה ראשונה\nSecond line"
            try nativeName.replace(with: nameValue)
            try nativeNotes.replace(with: notesValue)
            controller.view.endEditing(true)
            try await scope.commitPendingChanges(for: [part]) {
                guard recorder.generation == expectedGeneration,
                      controller.view.window === expectedWindow,
                      expectedWindow.rootViewController === controller,
                      expectedWindow.isKeyWindow, !expectedWindow.isHidden,
                      expectedWindow.windowScene?.activationState == .foregroundActive,
                      state.identity == identity, state.profile == profile else {
                    throw FixtureFailure.retiredHost
                }
            }
            #expect(state.values["$draft"] == .string(nameValue))
            #expect(state.values["$notes"] == .string(notesValue))
            #expect(!scope.hasPendingChanges)
            #expect(recorder.actions.isEmpty)

            // Invoke the real callback exposed by the native component seam,
            // preserving the original runtime/Host action owner and scope.
            let currentSubmit = try #require(entry(type: "Button", label: "Submit actual Kit", in: recorder))
            #expect(currentSubmit.element.isEnabled)
            currentSubmit.actions.performAction()
            try await eventually { recorder.actions.count == 1 }
            let action = try #require(recorder.actions.first)
            #expect(action.identity == identity)
            #expect(action.partID == part.id)
            let event = try #require(action.parameters["event"]?.object)
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["humanFriendlyMessage"] == .string("Kit submitted"))
            #expect(event["params"]?.object?["context"]?.object?["source"] == .string("kit-consumer"))
            #expect(state.values["$draft"] == .string(nameValue))
            #expect(state.values["$notes"] == .string(notesValue))
        }
    }

    private func entry(type: String, name: String? = nil, label: String? = nil,
                       in recorder: Recorder) -> Entry? {
        recorder.entries.values.first { candidate in
            guard candidate.element.typeName == type else { return false }
            if let name, candidate.element.properties["name"] != .string(name) { return false }
            if let label, candidate.element.properties["label"] != .string(label) { return false }
            return true
        }
    }

    @MainActor
    private struct CallerMarker: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UILabel {
            let label = UILabel()
            label.text = "Caller-owned view"
            recorder.callerLabel = label
            return label
        }
        func updateUIView(_ uiView: UILabel, context: Context) {}
    }

    @MainActor
    private enum NativeEditor {
        case field(UITextField)
        case textView(UITextView)

        func replace(with value: String) throws {
            switch self {
            case .field(let field):
                try #require(field.becomeFirstResponder())
                field.selectAll(nil)
                field.insertText(value)
                #expect(field.text == value)
            case .textView(let textView):
                try #require(textView.becomeFirstResponder())
                textView.selectAll(nil)
                textView.insertText(value)
                #expect(textView.text == value)
            }
        }
    }

    private func editor(displaying value: String, in view: UIView) -> NativeEditor? {
        if let field = descendants(UITextField.self, in: view).first(where: { $0.text == value }) {
            return .field(field)
        }
        if let textView = descendants(UITextView.self, in: view).first(where: { $0.text == value }) {
            return .textView(textView)
        }
        return nil
    }

    private func descendants<T: UIView>(_ type: T.Type, in view: UIView) -> [T] {
        ((view as? T).map { [$0] } ?? [])
            + view.subviews.flatMap { descendants(type, in: $0) }
    }

    private func withHost<Content: View>(
        _ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void
    ) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first(where: { $0.isKeyWindow })
        let window = UIWindow(windowScene: scene)
        let controller = UIHostingController(rootView: content)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 760)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        controller.view.layoutIfNeeded()
        defer {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden)
        try #require(controller.view.window === window)
        try await operation(controller)
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(predicate(), "The original ComponentKit consumer did not reach the required state")
    }

    private var program: String {
        """
        root = Stack([caption, form])
        $draft = "Initial name"
        $notes = "Initial notes"
        $choice = "one"
        caption = TextContent("**Original Markdown**")
        name = Input("profileName", "Name", "text", null, $draft)
        notes = TextArea("profileNotes", "Notes", null, null, $notes)
        choice = Select("fallbackChoice", [SelectItem("one", "One"), SelectItem("two", "Two")], null, null, $choice)
        caller = Input("callerOwned", "Caller", "text", null)
        submit = Button("Submit actual Kit", @ToAssistant("Kit submitted", {source: "kit-consumer"}))
        form = Form("componentKit", Buttons([submit]), [FormControl("Name", name), FormControl("Notes", notes), FormControl("Choice", choice), FormControl("Caller", caller)])
        """
    }
}
#endif
