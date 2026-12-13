#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// The original React DOM is the interaction oracle. Native consumer cases use
/// the public nativeComponent observation/actions seam and return nil, retaining
/// the bundled SwiftUI view and the real input sequence owner. Actual Toggle
/// gestures are covered by HanlinOpenUINativeBooleanGroupUITests.
/// Apple execution is required; portable projection checks are reported separately.
@Suite(.serialized)
@MainActor
struct OpenUINativeBooleanGroupTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    private struct NativeEntry {
        let element: OpenUINativeElement
        let actions: OpenUINativeActions
    }

    @MainActor private final class Recorder {
        var native: [String: NativeEntry] = [:]
        var production: [PresentationAction] = []
        var snapshots: [[String: PresentationValue]] = []
    }

    @Test func aggregateIncludesEveryDeclaredDefaultAndPreservesFalse() {
        let items = [item("first", .bool(true)), item("second", .bool(true)),
                     item("zero", .bool(false)), item("unset")]
        #expect(NativeOpenUINode.booleanGroupValues(items: items, current: nil) ==
                ["first": .bool(true), "second": .bool(true), "zero": .bool(false), "unset": .bool(false)])
        #expect(NativeOpenUINode.booleanGroupValues(items: items, current: .object(["first": .bool(false)])) ==
                ["first": .bool(false), "second": .bool(true), "zero": .bool(false), "unset": .bool(false)])
    }

    @Test func aggregateTreatsNullAsMissingAndRetainsAnEmptyName() {
        let items = [item("first", .bool(true)), item("nullDefault", .null), item("", .bool(true))]
        #expect(NativeOpenUINode.booleanGroupValues(items: items, current: .null) ==
                ["first": .bool(true), "nullDefault": .bool(false), "": .bool(true)])
        #expect(NativeOpenUINode.booleanGroupValues(items: items,
                current: .object(["first": .null, "": .bool(false)])) ==
                ["first": .bool(true), "nullDefault": .bool(false), "": .bool(false)])
    }

    @Test func duplicateNamesShareTheLastDeclaredDefault() {
        let items = [item("duplicate", .bool(true)), item("duplicate", .bool(false)),
                     item("", .bool(false)), item("", .bool(true))]
        #expect(NativeOpenUINode.booleanGroupValues(items: items, current: nil) ==
                ["duplicate": .bool(false), "": .bool(true)])
        #expect(NativeOpenUINode.booleanGroupValues(items: items,
                current: .object(["duplicate": .null, "": .null])) ==
                ["duplicate": .bool(false), "": .bool(true)])
        #expect(NativeOpenUINode.booleanGroupValues(items: items,
                current: .object(["duplicate": .bool(true), "": .bool(false)])) ==
                ["duplicate": .bool(true), "": .bool(false)])
    }

    @Test func aggregateExcludesUndeclaredKeysAndSupportsEmptyGroups() {
        let items = [item("first", .bool(true)), item("second", .bool(true))]
        #expect(NativeOpenUINode.booleanGroupValues(items: items,
                current: .object(["first": .bool(false), "removed": .bool(true)])) ==
                ["first": .bool(false), "second": .bool(true)])
        #expect(NativeOpenUINode.booleanGroupValues(items: [],
                current: .object(["removed": .bool(true)])) == [:])
    }

    @Test func originalPendingOwnerPreservesTwoCompleteAggregatesBeforeAcknowledgement() {
        let items = [item("first", .bool(true)), item("second", .bool(true))]
        let field = "original/group"
        var input = OpenUINativeInputState()
        input.beginGeneration()
        var first = NativeOpenUINode.booleanGroupValues(items: items,
            current: input.value(for: field, fallback: .object(["removed": .bool(true)])))
        first["first"] = .bool(false)
        let firstSequence = input.write(.object(first), for: field)
        var second = NativeOpenUINode.booleanGroupValues(items: items,
            current: input.value(for: field, fallback: nil))
        second["second"] = .bool(false)
        let secondSequence = input.write(.object(second), for: field)
        #expect(firstSequence == 1 && secondSequence == 2)
        #expect(input.value(for: field, fallback: nil) ==
                .object(["first": .bool(false), "second": .bool(false)]))
        let acceptedStaleTree = input.acceptTree(generation: 1, editSequence: 1, eventSequence: 1)
        #expect(!acceptedStaleTree)
        let acceptedDifferentGenerationTree = input.acceptTree(generation: 2, editSequence: 2, eventSequence: 2)
        #expect(!acceptedDifferentGenerationTree)
        #expect(input.value(for: field, fallback: nil) == .object(second))
        let acceptedCurrentState = input.acceptState(generation: 1, editSequence: 2, eventSequence: 2)
        #expect(acceptedCurrentState)
        let acceptedCurrentTree = input.acceptTree(generation: 1, editSequence: 2, eventSequence: 3)
        #expect(acceptedCurrentTree)
        #expect(input.value(for: field, fallback: nil) == nil)
        let acceptedStaleState = input.acceptState(generation: 1, editSequence: 1, eventSequence: 4)
        #expect(!acceptedStaleState)
    }

    @Test(arguments: ["CheckBoxGroup", "SwitchGroup"])
    func originalMountedReactEditsAndSubmitsTheCompleteDeclaredAggregate(_ type: String) async throws {
        let initial = seededForm(type: type)
        let fixture = try fixture(program(type), target: .react, initial: initial)
        let recorder = Recorder()
        fixture.state.onChange = { recorder.snapshots.append($0.values) }
        defer { fixture.state.onChange = nil }
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await webView(in: host.view)
            let selector = type == "CheckBoxGroup" ? ".openui-checkbox-item-root" : ".openui-switch-item-root"
            try await eventuallyJavaScript(in: web, """
                const controls = [...document.querySelectorAll(selector)];
                const expected = ['true','true','false','false','false','true'];
                return controls.length === expected.length &&
                  controls.every((control, index) => !control.disabled &&
                    control.getAttribute('aria-checked') === expected[index]);
                """, arguments: ["selector": selector])
            #expect(fixture.state.values["booleans"] == initial["booleans"])
            #expect(recorder.production.isEmpty)
            _ = try await web.callAsyncJavaScript("""
                const first = document.querySelector(selector);
                if (!first || first.disabled) throw new Error('Original enabled Boolean control is required');
                first.click();
                """, arguments: ["selector": selector], in: nil, contentWorld: .page)
            try await eventually { groupValue(fixture.state) == .object(editedValues) }
            #expect(fixture.state.values["booleans"]?.object?["preferences"] ==
                    .object(["componentType": .null, "value": .object(editedValues)]))
            try await eventuallyJavaScript(in: web, """
                const controls = [...document.querySelectorAll(selector)];
                return controls.length === 6 && controls[0].getAttribute('aria-checked') === 'false' &&
                  controls[1].getAttribute('aria-checked') === 'true' &&
                  controls[3].getAttribute('aria-checked') === 'false' &&
                  controls[4].getAttribute('aria-checked') === 'false' &&
                  document.body.textContent.includes('Second untouched default');
                """, arguments: ["selector": selector])
            _ = try await web.callAsyncJavaScript("""
                const submit = [...document.querySelectorAll('button')].find(
                    button => button.textContent.trim() === 'Submit boolean group');
                if (!submit || submit.disabled) throw new Error('Original submit button is required');
                submit.click();
                """, arguments: [:], in: nil, contentWorld: .page)
            try await eventually { recorder.production.count == 1 }
            try assertAction(recorder, fixture: fixture, type: type, expected: editedValues)
            print("ORIGINAL_REACT_BOOLEAN_GROUP \(type) " +
                  String(decoding: try JSONEncoder().encode(recorder.snapshots), as: UTF8.self))
        }
    }

    @Test(arguments: ["CheckBoxGroup", "SwitchGroup"])
    func publicNativeConsumerUsesRealInputAcknowledgementsAndCanonicalAction(_ type: String) async throws {
        let initial = seededForm(type: type)
        let fixture = try fixture(program(type), initial: initial), recorder = Recorder()
        fixture.state.onChange = { recorder.snapshots.append($0.values) }
        defer { fixture.state.onChange = nil }
        try await withHost(block(fixture, configuration: observing(recorder), recorder: recorder)) { _ in
            try await eventually { nativeGroup(type, recorder: recorder)?.element.isEnabled == true }
            let group = try #require(nativeGroup(type, recorder: recorder))
            let items = try #require(group.element.properties["items"]?.array)
            #expect(fixture.state.values["booleans"] == initial["booleans"])
            #expect(recorder.production.isEmpty)
            var aggregate = NativeOpenUINode.booleanGroupValues(
                items: items, current: group.element.properties["currentValue"])
            #expect(aggregate == ["first": .bool(true), "second": .bool(true),
                                  "zero": .bool(false), "duplicate": .bool(false), "": .bool(true)])
            aggregate["first"] = .bool(false)
            // The existing public native consumer API issues the real sequence.
            // No JavaScript field call, fabricated acknowledgement or private model is used.
            group.actions.setValue(.object(aggregate))
            try await eventually { groupValue(fixture.state) == .object(editedValues) }
            let submit = try #require(nativeButton("Submit boolean group", recorder: recorder))
            #expect(submit.element.isEnabled)
            submit.actions.performAction()
            try await eventually { recorder.production.count == 1 }
            try assertAction(recorder, fixture: fixture, type: type, expected: editedValues)
            print("PUBLIC_NATIVE_BOOLEAN_GROUP \(type) " +
                  String(decoding: try JSONEncoder().encode(recorder.snapshots), as: UTF8.self))
        }
    }

    @Test(arguments: ["CheckBoxGroup", "SwitchGroup"])
    func publicNativeStreamingAndDefaultDisplayDoNotPublishAnUntouchedGroup(_ type: String) async throws {
        let source = program(type), recorder = Recorder()
        let fixture = try fixture(source, complete: false)
        let configuration = observing(recorder)
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            try await eventually { nativeGroup(type, recorder: recorder) != nil }
            #expect(nativeGroup(type, recorder: recorder)?.element.isEnabled == false)
            #expect(fixture.state.values["booleans"] == nil)
            #expect(recorder.production.isEmpty)
            let web = try await webView(in: host.view)
            _ = try await web.callAsyncJavaScript("""
                const original = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  const result = original(input);
                  if (input.complete) window.__booleanCompletedGeneration = input.generation;
                  return result;
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            let completed = Fixture(part: part(source, state: fixture.state, target: .swiftui, complete: true),
                                    state: fixture.state)
            host.rootView = block(completed, configuration: configuration, recorder: recorder)
            host.view.layoutIfNeeded()
            try await eventually { nativeGroup(type, recorder: recorder)?.element.isEnabled == true }
            try await eventuallyJavaScript(in: web,
                "return Number.isInteger(window.__booleanCompletedGeneration);")
            let rawGeneration = try await web.callAsyncJavaScript(
                "return window.__booleanCompletedGeneration;", arguments: [:], in: nil, contentWorld: .page)
            let actualGeneration = try #require(rawGeneration as? Int)
            _ = try await web.callAsyncJavaScript(
                "return await window.hanlinOpenUI.commit(generation, 0);",
                arguments: ["generation": actualGeneration], in: nil, contentWorld: .page)
            #expect(fixture.state.values["booleans"] == nil,
                    "Original Boolean defaults remain display-only until an edit.")
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func publicNativeSameFieldNamesRetainSeparateOriginalFormNamespaces() async throws {
        let initial: [String: PresentationValue] = [
            "firstForm": .object(["preferences": wrapped("CheckBoxGroup",
                ["first": .bool(true), "removed": .bool(true)])]),
            "secondForm": .object(["preferences": wrapped("SwitchGroup",
                ["first": .bool(false), "second": .bool(false)])])
        ]
        let fixture = try fixture(twoFormsProgram, initial: initial), recorder = Recorder()
        try await withHost(block(fixture, configuration: observing(recorder), recorder: recorder)) { _ in
            try await eventually {
                nativeGroup("CheckBoxGroup", recorder: recorder)?.element.isEnabled == true &&
                nativeGroup("SwitchGroup", recorder: recorder)?.element.isEnabled == true
            }
            let first = try #require(nativeGroup("CheckBoxGroup", recorder: recorder))
            let second = try #require(nativeGroup("SwitchGroup", recorder: recorder))
            #expect(first.element.id != second.element.id)
            var aggregate = NativeOpenUINode.booleanGroupValues(
                items: try #require(first.element.properties["items"]?.array),
                current: first.element.properties["currentValue"])
            aggregate["first"] = .bool(false)
            first.actions.setValue(.object(aggregate))
            let expected = wrapped("CheckBoxGroup", ["first": .bool(false), "second": .bool(true)])
            try await eventually { fixture.state.values["firstForm"]?.object?["preferences"] == expected }
            #expect(fixture.state.values["secondForm"] == initial["secondForm"])
            #expect(recorder.production.isEmpty)
        }
    }

    private let checkBoxProgram = """
    $ready = true
    first = CheckBoxItem("First", "First help", "first", true)
    second = CheckBoxItem("Second", "Second untouched default", "second", true)
    zero = CheckBoxItem("Zero", "Stored false wins", "zero", true)
    duplicateFirst = CheckBoxItem("Duplicate first", "First duplicate help", "duplicate", true)
    duplicateLast = CheckBoxItem("Duplicate last", "Last duplicate help", "duplicate", false)
    empty = CheckBoxItem("Empty name", "Allowed empty name", "", true)
    group = CheckBoxGroup("preferences", [first, second, zero, duplicateFirst, duplicateLast, empty], null)
    submit = Button("Submit boolean group", @ToAssistant("Boolean groups submitted", {source: "boolean-groups"}))
    root = Form("booleans", Buttons([submit]), [FormControl("Boolean preferences", group)])
    """

    private let switchProgram = """
    $ready = true
    first = SwitchItem("First", "First help", "first", true)
    second = SwitchItem("Second", "Second untouched default", "second", true)
    zero = SwitchItem("Zero", "Stored false wins", "zero", true)
    duplicateFirst = SwitchItem("Duplicate first", "First duplicate help", "duplicate", true)
    duplicateLast = SwitchItem("Duplicate last", "Last duplicate help", "duplicate", false)
    empty = SwitchItem("Empty name", "Allowed empty name", "", true)
    group = SwitchGroup("preferences", [first, second, zero, duplicateFirst, duplicateLast, empty], "clear")
    submit = Button("Submit boolean group", @ToAssistant("Boolean groups submitted", {source: "boolean-groups"}))
    root = Form("booleans", Buttons([submit]), [FormControl("Boolean preferences", group)])
    """

    private let twoFormsProgram = """
    $ready = true
    checkFirst = CheckBoxItem("Check first", "First help", "first", true)
    checkSecond = CheckBoxItem("Check second", "Second untouched default", "second", true)
    switchFirst = SwitchItem("Switch first", "First help", "first", true)
    switchSecond = SwitchItem("Switch second", "Second help", "second", true)
    checks = CheckBoxGroup("preferences", [checkFirst, checkSecond], null)
    switches = SwitchGroup("preferences", [switchFirst, switchSecond], "clear")
    firstForm = Form("firstForm", Buttons([Button("Submit first")]), [FormControl("First", checks)])
    secondForm = Form("secondForm", Buttons([Button("Submit second")]), [FormControl("Second", switches)])
    root = Stack([firstForm, secondForm])
    """

    private var editedValues: [String: PresentationValue] {
        ["first": .bool(false), "second": .bool(true), "zero": .bool(false),
         "duplicate": .bool(false), "": .bool(true)]
    }

    private func item(_ name: String, _ defaultChecked: PresentationValue? = nil) -> PresentationValue {
        var properties: [String: PresentationValue] = ["name": .string(name)]
        properties["defaultChecked"] = defaultChecked
        return .object(["typeName": .string("CheckBoxItem"), "props": .object(properties)])
    }

    private func program(_ type: String) -> String {
        type == "CheckBoxGroup" ? checkBoxProgram : switchProgram
    }

    private func seededForm(type: String) -> [String: PresentationValue] {
        ["booleans": .object(["preferences": .object([
            "componentType": .string(type),
            "value": .object(["first": .null, "zero": .bool(false), "removed": .bool(true)])
        ])])]
    }

    private func wrapped(_ type: String, _ values: [String: PresentationValue]) -> PresentationValue {
        .object(["componentType": .string(type), "value": .object(values)])
    }

    private func groupValue(_ state: MessageOpenUIStateStore) -> PresentationValue? {
        state.values["booleans"]?.object?["preferences"]?.object?["value"]
    }

    private func nativeGroup(_ type: String, recorder: Recorder) -> NativeEntry? {
        recorder.native.values.first {
            $0.element.typeName == type && $0.element.properties["name"] == .string("preferences")
        }
    }

    private func nativeButton(_ label: String, recorder: Recorder) -> NativeEntry? {
        recorder.native.values.first {
            $0.element.typeName == "Button" && $0.element.properties["label"] == .string(label)
        }
    }

    private func observing(_ recorder: Recorder) -> OpenUIRendererConfiguration {
        .init(nativeComponent: { element, actions in
            recorder.native[element.id] = NativeEntry(element: element, actions: actions)
            return nil // Preserve the original bundled native view.
        })
    }

    private func assertAction(_ recorder: Recorder, fixture: Fixture, type: String,
                              expected: [String: PresentationValue]) throws {
        let action = try #require(recorder.production.first)
        #expect(recorder.production.count == 1)
        #expect(action.identity == fixture.state.identity)
        #expect(action.partID == fixture.part.id)
        let event = try #require(action.parameters["event"]?.object)
        #expect(event["type"] == .string("continue_conversation"))
        #expect(event["humanFriendlyMessage"] == .string("Boolean groups submitted"))
        #expect(event["params"]?.object?["context"]?.object?["source"] == .string("boolean-groups"))
        if case .openUI(_, .react) = fixture.part.payload {
            #expect(event["formState"]?.object?["booleans"]?.object?["preferences"] ==
                    .object(["value": .object(expected)]))
        } else {
            #expect(event["formState"]?.object?["booleans"]?.object?["preferences"] == wrapped(type, expected))
        }
        #expect(groupValue(fixture.state) == .object(expected))
    }

    private func fixture(_ source: String, target: OpenUIRenderTarget = .swiftui,
                         complete: Bool = true, initial: [String: PresentationValue] = [:]) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-native-boolean-group-tests",
                                          capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        return Fixture(part: part(source, state: state, target: target, complete: complete), state: state)
    }

    private func part(_ source: String, state: MessageOpenUIStateStore,
                      target: OpenUIRenderTarget, complete: Bool) -> MessageRichPart {
        .init(id: "boolean-group-part", identity: state.identity, streamOrder: 0,
              catalogVersions: state.profile.catalogs.map(\.reference),
              payload: .openUI(program: source, target: target), isComplete: complete)
    }

    private func block(_ fixture: Fixture, configuration: OpenUIRendererConfiguration = .bundled,
                       recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0)
            return .null
        }
    }

    private func webView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript(in: web, "return typeof window.hanlinOpenUI?.update === 'function';")
        return web
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews {
            if let web = findWebView(in: child) { return web }
        }
        return nil
    }

    private func eventuallyJavaScript(in web: WKWebView, _ source: String,
                                     arguments: [String: Any] = [:]) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, clock.now < deadline {
            ready = try await web.callAsyncJavaScript(source, arguments: arguments,
                in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original mounted renderer did not reach the required observable state.")
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original public SDK path did not reach the expected state.")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first, "The original test host must provide its actual scene.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }
}
#endif
