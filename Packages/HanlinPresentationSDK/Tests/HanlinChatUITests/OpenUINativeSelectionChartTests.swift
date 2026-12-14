#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Synchronization
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Real public OpenUIBlock/WK tests plus explicitly named pure projections.
/// The React cases observe the original caller echo and same-button action
/// boundary without guessing a universal settled default/clear payload. No substitute renderer, evaluator or form store is used.
/// Apple execution is required; source parsing is not a native test result.
@Suite(.serialized)
@MainActor
struct OpenUINativeSelectionChartTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    private struct SelectionCallerBoundary: Decodable {
        let generation: Int
        let updateSequence: Int
        let choice: PresentationValue
    }

    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
        var preview: [PresentationAction] = []
        var snapshots: [[String: PresentationValue]] = []
    }

    @Test func nativeSelectionProjectionPreservesOriginalScalarArrayAndNullRules() {
        let cases: [(PresentationValue?, PresentationValue?, Bool, [String])] = [
            (.string("a"), .string("b"), false, ["a"]),
            (.array([.string("a"), .string("b")]), nil, false, ["a"]),
            (.string(""), .string("b"), false, []),
            (.null, .array([.string("b"), .string("a")]), false, ["b"]),
            (nil, nil, false, []),
            (.array([.string("a"), .number(3), .string("")]), nil, true, ["a", ""]),
            (.string("a"), nil, true, ["a"]),
            (.array([]), .string("b"), true, []),
            (.null, .string("b"), true, ["b"]),
        ]
        for (current, fallback, multiple, expected) in cases {
            #expect(NativeOpenUINode.selectionValues(current: current, defaultValue: fallback,
                                                    multiple: multiple) == expected)
        }
        #expect(NativeOpenUINode.toggledSelection(["a"], value: "a", multiple: false) == .null)
        #expect(NativeOpenUINode.toggledSelection(["a"], value: "b", multiple: false) == .string("b"))
        #expect(NativeOpenUINode.toggledSelection(["a", "b"], value: "a", multiple: true) == .array([.string("b")]))
        #expect(NativeOpenUINode.toggledSelection(["a"], value: "b", multiple: true) == .array([.string("a"), .string("b")]))
    }

    @Test func nativeSelectionKeepsDistinctJavaScriptStringValues() throws {
        let composed = "\u{00e9}", decomposed = "e\u{0301}"
        let first = NativeOpenUINode.toggledSelection([composed], value: decomposed, multiple: false)
        #expect(try #require(first.string).utf8.elementsEqual(decomposed.utf8))
        #expect(NativeOpenUINode.toggledSelection([decomposed], value: decomposed, multiple: false) == .null)

        let added = try #require(NativeOpenUINode.toggledSelection(
            [composed], value: decomposed, multiple: true).array)
        #expect(added.compactMap(\.string).map { Data($0.utf8) } ==
            [Data(composed.utf8), Data(decomposed.utf8)])
        let remaining = try #require(NativeOpenUINode.toggledSelection(
            [composed, decomposed], value: composed, multiple: true).array)
        #expect(remaining.compactMap(\.string).map { Data($0.utf8) } == [Data(decomposed.utf8)])
        #expect(NativeOpenUINode.toggledSelection(
            [decomposed], value: decomposed, multiple: true) == .array([]))
    }

    @Test func polarProjectionPreservesEverySuppliedValueAndDoesNotInventZeros() {
        let radar = NativeOpenUIPolarChartData(kind: .radar, properties: [
            "labels": .array([.string("צפון"), .string("East"), .string("South")]),
            "series": .array([series("Actual", [.number(10), .number(0), .number(5)])])
        ])
        #expect(radar.canPlot)
        #expect(radar.rows.map(\.label) == ["צפון", "East", "South"])
        #expect(radar.rows[1].values == [.number(0)])
        #expect(radar.radarMaximum(excluding: []) == 10)
        #expect(radar.radarMaximum(excluding: [0]) == 0)

        let partial = NativeOpenUIPolarChartData(kind: .radar, properties: [
            "labels": .array([.string("Only label")]),
            "series": .array([series("Original", [.number(-3), .string("pending"), .number(7)])])
        ])
        #expect(!partial.canPlot)
        #expect(partial.rows.count == 3)
        #expect(partial.rows[0].values == [.number(-3)])
        #expect(partial.rows[1].label.isEmpty)
        #expect(partial.rows[1].values == [.string("pending")])
        #expect(partial.rows[2].values == [.number(7)])
        let missing = NativeOpenUIPolarChartData(kind: .radial, properties: [
            "labels": .array([.string("A"), .string("B")]), "values": .array([.number(4)])])
        #expect(!missing.canPlot)
        #expect(missing.rows[1].values[0] == nil)
        let empty = NativeOpenUIPolarChartData(kind: .radial, properties: ["labels": .array([]), "values": .array([])])
        #expect(empty.isEmpty)
        #expect(!empty.canPlot)
    }

    @Test func polarGeometryUsesActualScaleAndKeepsZeroZero() {
        let radial = NativeOpenUIPolarChartData(kind: .radial, properties: [
            "labels": .array([.string("Quarter"), .string("Half"), .string("Zero")]),
            "values": .array([.number(25), .number(50), .number(0)])])
        #expect(radial.canPlot)
        #expect(radial.radialFractions(excluding: []).map(\.fraction) == [0.5, 1, 0])
        #expect(radial.radialFractions(excluding: [1]).map(\.fraction) == [1, 0])
        #expect(radial.radialFractions(excluding: [0, 1, 2]).isEmpty)
        let points = NativeOpenUIPolarChartData.radarVertices(
            values: [10, 0, 5], maximum: 10, size: .init(width: 200, height: 200))
        #expect(points.count == 3)
        #expect(abs(points[0].x - 100) < 0.0001)
        #expect(abs(points[0].y - 30) < 0.0001)
        #expect(points[1] == CGPoint(x: 100, y: 100))
        #expect(NativeOpenUIPolarChartData.radarVertices(
            values: [.nan], maximum: 10, size: .init(width: 200, height: 200)).isEmpty)
    }

    @Test func polarNumberFormattingKeepsFiniteMagnitudeAndActualLocale() {
        let english = Locale(identifier: "en_US")
        for number in [0.000001, -0.000001, 1e100, -1e100] {
            let value = NativeOpenUIPolarChartData.displayValue(.number(number), locale: english)
            #expect(Double(value) == number)
            #expect(value != "0")
            #expect(value.count < 32)
        }
        #expect(NativeOpenUIPolarChartData.displayValue(.number(0), locale: english) == "0")
        #expect(NativeOpenUIPolarChartData.displayValue(.number(10), locale: english) == "10")
        #expect(NativeOpenUIPolarChartData.displayValue(.number(1234.5), locale: english) == "1,234.5")
        #expect(NativeOpenUIPolarChartData.displayValue(.number(1234.5),
                    locale: Locale(identifier: "de_DE")) == "1.234,5")
        #expect(NativeOpenUIPolarChartData.displayValue(.string("pending"), locale: english) == "pending")
        #expect(NativeOpenUIPolarChartData.displayValue(nil, locale: english) == "—")
    }

    @Test(arguments: ["Chips", "OptionCards"])
    func publicNativeBlockKeepsUntouchedDefaultsLocalUntilExplicitCommit(_ type: String) async throws {
        let fixture = try fixture(selectionProgram(type: type, defaultValue: "\"a\"")),
            recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { host in
            // A real evaluated $ready declaration proves the original interpreter
            // ran. Do not use commit as a readiness probe: commit itself is an
            // explicit persistence boundary and would mask accidental hydration.
            let web = try await evaluatedWebView(in: host.view, state: fixture.state)
            try await Task.sleep(for: .milliseconds(150))
            #expect(fixture.state.values["choice"] == nil,
                    "Original local default hydration must not implicitly publish a field.")
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
            try await commit(in: web)
            let expected: PresentationValue = type == "Chips" ? .array([.string("a")]) : .string("a")
            try await eventually { fixture.state.values["choice"]?.object?["value"] == expected }
            #expect(fixture.state.values["choice"]?.object?["componentType"] == .string(type))
            #expect(recorder.production.isEmpty, "An explicit state commit is not a Host action.")
        }
    }

    @Test func publicNativeStreamingDoesNotHydrateSelectionBeforeCompletion() async throws {
        let source = selectionProgram(type: "OptionCards", defaultValue: "\"a\"")
        let fixture = try fixture(source, complete: false), recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await evaluatedWebView(in: host.view, state: fixture.state)
            try await commit(in: web)
            #expect(fixture.state.values["choice"] == nil)
            let complete = part(source, state: fixture.state, target: .swiftui, complete: true)
            host.rootView = OpenUIBlock(part: complete, state: fixture.state) {
                recorder.production.append($0); return .null
            }
            host.view.layoutIfNeeded()
            // The original identity is retained across streaming completion.
            // Wait for the actual completed source to arrive at the shipping
            // bridge before the explicit final snapshot boundary.
            let generation = try await observeNextUpdate(in: web, state: fixture.state, host: host)
            #expect(generation == 2, "Completing the actual part starts its original new generation.")
            try await commit(in: web, generation: generation)
            try await eventually { fixture.state.values["choice"]?.object?["value"] == .string("a") }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: [true, false])
    func originalMountedReactClearActionMatchesObservedCallerEcho(_ hasDefault: Bool) async throws {
        let fixture = try fixture(selectionProgram(type: "OptionCards", defaultValue: hasDefault ? "\"a\"" : "null",
                                                   includeSubmit: true), target: .react), recorder = Recorder()
        let previousObserver = fixture.state.onChange
        fixture.state.onChange = { snapshot in recorder.snapshots.append(snapshot.values) }
        defer { fixture.state.onChange = previousObserver }
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await eventuallyJavaScript(in: web, """
                const items = document.querySelectorAll('.openui-option-card');
                return items.length === 3 && items[0].getAttribute('aria-checked') === '\(hasDefault ? "true" : "false")'
                  && items[2].disabled === true;
                """)
            #expect(recorder.production.isEmpty)
            if !hasDefault {
                try await clickReactChoice(0, in: web)
                try await eventually { fixture.state.values["choice"]?.object?["value"] == .string("a") }
            }
            _ = try await web.callAsyncJavaScript("""
                const originalUpdate = window.hanlinOpenUI.update;
                window.__hanlinSelectionCallerEchoes = [];
                window.hanlinOpenUI.update = input => {
                  const result = originalUpdate(input);
                  const hasChoice = Object.prototype.hasOwnProperty.call(input.state ?? {}, 'choice');
                  window.__hanlinSelectionCallerEchoes.push({
                    generation: input.generation, updateSequence: input.updateSequence, hasChoice,
                    choice: hasChoice ? JSON.parse(JSON.stringify(input.state.choice)) : null
                  });
                  return result;
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            let observationStart = recorder.snapshots.count
            try await clickReactChoice(0, in: web)
            try await eventually {
                recorder.snapshots.dropFirst(observationStart).contains {
                    $0["choice"]?.object?["value"] == .null
                }
            }
            // Observe the original caller update, not a guessed number of
            // animation frames. Return from update is NOT a universal React
            // effect/commit acknowledgement. A later snapshot can legitimately
            // carry the re-applied default; capture the real action boundary.
            try await eventuallyJavaScript(in: web, """
                const echo = window.__hanlinSelectionCallerEchoes.at(-1);
                const choice = echo?.choice;
                return echo?.generation === 1 && echo.hasChoice &&
                  choice?.componentType === 'OptionCards' &&
                  Object.prototype.hasOwnProperty.call(choice, 'value') &&
                  (choice.value === null || (\(hasDefault ? "true" : "false") && choice.value === 'a')) &&
                  document.querySelector('.openui-option-card').getAttribute('aria-checked') === '\(hasDefault ? "true" : "false")';
                """)
            let boundaryJSON = try await web.callAsyncJavaScript("""
                await window.hanlinOpenUI.commit(1, 0);
                const trace = window.__hanlinSelectionCallerEchoes;
                if (!trace.length || trace.some((entry, index) =>
                    entry.generation !== 1 || !Number.isSafeInteger(entry.updateSequence) ||
                    (index > 0 && entry.updateSequence <= trace[index - 1].updateSequence))) {
                  throw new Error('The original same-generation caller update trace is required');
                }
                const echo = trace.at(-1), choice = echo.choice;
                if (!echo.hasChoice || choice?.componentType !== 'OptionCards' ||
                    !Object.prototype.hasOwnProperty.call(choice, 'value') ||
                    !(choice.value === null || (hasDefault && choice.value === 'a'))) {
                  throw new Error('No qualified original caller choice at the action boundary');
                }
                const checked = document.querySelector('.openui-option-card').getAttribute('aria-checked');
                if (checked !== (hasDefault ? 'true' : 'false')) {
                  throw new Error('The actual original selection display is not ready');
                }
                const button = [...document.querySelectorAll('button')].find(
                  button => button.textContent.trim() === 'Submit exact selection');
                if (!button || button.disabled) throw new Error('The original mounted submit is unavailable');
                // No asynchronous yield between this independent caller
                // snapshot and activation of the same already-mounted button.
                const boundary = { generation: echo.generation, updateSequence: echo.updateSequence,
                                   choice, trace };
                button.click();
                return JSON.stringify(boundary);
                """, arguments: ["hasDefault": hasDefault], in: nil, contentWorld: .page)
            let raw = try #require(boundaryJSON as? String)
            let boundary = try JSONDecoder().decode(SelectionCallerBoundary.self, from: Data(raw.utf8))
            #expect(boundary.generation == 1)
            #expect(boundary.updateSequence > 0)
            let expectedChoice = try #require(boundary.choice.object)
            let expectedValue = try #require(expectedChoice["value"])
            if hasDefault { #expect(expectedValue == .null || expectedValue == .string("a")) }
            else { #expect(expectedValue == .null) }
            try await eventually { recorder.production.count == 1 }
            let action = try #require(recorder.production.first)
            let event = try #require(action.parameters["event"]?.object)
            let snapshot = try #require(event["formState"]?.object)
            #expect(snapshot["choice"] == boundary.choice,
                    "A mismatch with the observed caller boundary is a failure, not permission to widen accepted values.")
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["humanFriendlyMessage"] == .string("Selection submitted"))
            #expect(recorder.preview.isEmpty)
            let observed = try JSONEncoder().encode(PresentationValue.array(recorder.snapshots.map(PresentationValue.object)))
            print("ORIGINAL_REACT_CALLER_BOUNDARY hasDefault=\(hasDefault) \(raw)")
            print("ORIGINAL_SWIFT_SELECTION_SNAPSHOTS " + String(decoding: observed, as: UTF8.self))
        }
    }

    @Test func originalMountedReactMultipleAndDisabledItemsKeepActualFormValues() async throws {
        let fixture = try fixture(selectionProgram(type: "Chips", defaultValue: "\"a\""), target: .react),
            recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await eventuallyJavaScript(in: web, """
                const items = document.querySelectorAll('.openui-chip-item');
                return items.length === 3 && items[0].getAttribute('aria-selected') === 'true' && items[2].disabled;
                """)
            let beforeDisabled = try await web.callAsyncJavaScript("""
                return JSON.stringify([...document.querySelectorAll('.openui-chip-item')].map(item =>
                  ({ selected: item.getAttribute('aria-selected'), disabled: item.disabled })));
                """, arguments: [:], in: nil, contentWorld: .page)
            _ = try await web.callAsyncJavaScript("""
                document.querySelectorAll('.openui-chip-item')[2].click();
                """, arguments: [:], in: nil, contentWorld: .page)
            try await commit(in: web)
            let afterDisabled = try await web.callAsyncJavaScript("""
                return JSON.stringify([...document.querySelectorAll('.openui-chip-item')].map(item =>
                  ({ selected: item.getAttribute('aria-selected'), disabled: item.disabled })));
                """, arguments: [:], in: nil, contentWorld: .page)
            let originalSelection = try #require(beforeDisabled as? String)
            let currentSelection = try #require(afterDisabled as? String)
            #expect(originalSelection == currentSelection,
                    "Disabled-item activation cannot change the actual original selection.")
            _ = try await web.callAsyncJavaScript("""
                document.querySelectorAll('.openui-chip-item')[1].click();
                """, arguments: [:], in: nil, contentWorld: .page)
            try await eventually { fixture.state.values["choice"]?.object?["value"] == .array([.string("a"), .string("b")]) }
            _ = try await web.callAsyncJavaScript("""
                document.querySelectorAll('.openui-chip-item')[0].click();
                """, arguments: [:], in: nil, contentWorld: .page)
            try await eventually { fixture.state.values["choice"]?.object?["value"] == .array([.string("b")]) }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func publicNativeOptionCardImageUsesOriginalLiveLoaderAndNoPreviewLoader() async throws {
        try #require(URLProtocol.registerClass(OpenUISelectionImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUISelectionImageProtocol.self) }
        let token = UUID().uuidString.lowercased()
        let liveURL = try #require(URL(string: "https://hanlin-selection-" + token + ".invalid/live.png"))
        let previewURL = try #require(URL(string: "https://hanlin-selection-" + token + ".invalid/preview.png"))
        for url in [liveURL, previewURL] { OpenUISelectionImageProtocol.observe(url) }
        defer { for url in [liveURL, previewURL] { OpenUISelectionImageProtocol.remove(url) } }
        let recorder = Recorder()
        let live = try fixture(imageProgram(liveURL))
        try await withHost(block(live, recorder: recorder)) { host in
            _ = try await evaluatedWebView(in: host.view, state: live.state)
            try await eventually { OpenUISelectionImageProtocol.count(liveURL) > 0 }
        }
        let preview = try fixture(imageProgram(previewURL))
        try await withHost(block(preview,
            configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
            recorder: recorder)) { host in
            _ = try await evaluatedWebView(in: host.view, state: preview.state)
            try await Task.sleep(for: .milliseconds(300))
            #expect(OpenUISelectionImageProtocol.count(previewURL) == 0)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
        // The live request must be observed or this test fails. Lack of
        // URLProtocol observability can never count as a no-network pass.
    }

    private let nativeFormProgram = """
    $ready = true
    red = ChipItem("red", "Red")
    blue = ChipItem("blue", "Blue")
    choices = Chips("choices", "multiple", [red, blue], {required: true}, "red")
    first = OptionCard("a", "First")
    second = OptionCard("b", "Second")
    cards = OptionCards("cards", "single", [first, second], {required: true}, "b")
    save = Button("Submit original defaults", @ToAssistant("Native local default payload", {source: "native-parity"}))
    root = Form("selection", Buttons([save]), [FormControl("Choices", choices), FormControl("Cards", cards)])
    """
    private let nativeFormActionID = "root/root/buttons/buttons/0/save"

    @Test func publicNativeFormSubmitsActualDefaultsOnlyToPreviewCallback() async throws {
        let fixture = try fixture(nativeFormProgram), recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(policy: .localPreview,
                                                        onPreviewAction: { recorder.preview.append($0) })
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            let web = try await evaluatedWebView(in: host.view, state: fixture.state)
            try await Task.sleep(for: .milliseconds(150))
            #expect(fixture.state.values["selection"] == nil)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
            // Invoke the shipping native action entry point using the ID
            // independently qualified against the actual original evaluator.
            // Actual button taps are exercised by the original-app UI suite.
            _ = try await web.callAsyncJavaScript("window.hanlinOpenUI.action(id, 1)",
                arguments: ["id": nativeFormActionID], in: nil, contentWorld: .page)
            try await eventually { recorder.preview.count == 1 }
            #expect(recorder.production.isEmpty)
            let action = try #require(recorder.preview.first)
            #expect(action.identity == fixture.state.identity)
            #expect(action.partID == fixture.part.id)
            let event = try #require(action.parameters["event"]?.object)
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["humanFriendlyMessage"] == .string("Native local default payload"))
            #expect(event["params"]?.object?["context"]?.object?["source"] == .string("native-parity"))
            let form = try #require(event["formState"]?.object?["selection"]?.object)
            #expect(form["choices"]?.object?["value"] == .array([.string("red")]))
            #expect(form["cards"]?.object?["value"] == .string("b"))
            #expect(form["choices"]?.object?["componentType"] == .string("Chips"))
            #expect(form["cards"]?.object?["componentType"] == .string("OptionCards"))
            #expect(fixture.state.values["selection"] == .object(form))
        }
    }

    private func series(_ name: String, _ values: [PresentationValue]) -> PresentationValue {
        .object(["typeName": .string("Series"), "props": .object([
            "category": .string(name), "values": .array(values)])])
    }

    private func selectionProgram(type: String, defaultValue: String, includeSubmit: Bool = false) -> String {
        let item = type == "Chips" ? "ChipItem" : "OptionCard"
        let first = type == "Chips" ? #"ChipItem("a", "First")"# : #"OptionCard("a", "**First**", "Original subtitle")"#
        let second = "\(item)(\"b\", \"Second\")"
        let locked = type == "Chips"
            ? #"ChipItem("locked", "Locked", null, true)"#
            : #"OptionCard("locked", "Locked", null, null, true)"#
        let field = "\(type)(\"choice\", \"\(type == "Chips" ? "multiple" : "single")\", [first, second, locked], null, \(defaultValue))"
        return """
        $ready = true
        first = \(first)
        second = \(second)
        locked = \(locked)
        \(includeSubmit ? "field = " + field : "")
        \(includeSubmit ? #"submit = Button("Submit exact selection", @ToAssistant("Selection submitted"))"# : "")
        root = \(includeSubmit ? "Stack([field, Buttons([submit])])" : field)
        """
    }

    private func imageProgram(_ url: URL) -> String {
        """
        $ready = true
        picture = Image("Supplied card image", "\(url.absoluteString)")
        choice = OptionCard("a", "[Original title](https://example.invalid)", "Original subtitle", picture)
        root = OptionCards("choice", "single", [choice])
        """
    }

    private func fixture(_ source: String, target: OpenUIRenderTarget = .swiftui, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-native-selection-chart-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        return .init(part: part(source, state: state, target: target, complete: complete), state: state)
    }

    private func part(_ source: String, state: MessageOpenUIStateStore,
                      target: OpenUIRenderTarget, complete: Bool = true) -> MessageRichPart {
        .init(id: "native-parity-part", identity: state.identity, streamOrder: 0,
              catalogVersions: state.profile.catalogs.map(\.reference),
              payload: .openUI(program: source, target: target), isComplete: complete)
    }

    private func block(_ fixture: Fixture, configuration: OpenUIRendererConfiguration = .bundled,
                       recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0); return .null
        }
    }

    private func clickReactChoice(_ index: Int, in web: WKWebView) async throws {
        _ = try await web.callAsyncJavaScript("""
            const item = document.querySelectorAll('.openui-option-card')[index];
            if (!item || item.disabled) throw new Error('Original enabled React option is required');
            item.click();
            """, arguments: ["index": index], in: nil, contentWorld: .page)
    }

    private func observeNextUpdate(in web: WKWebView, state: MessageOpenUIStateStore,
                                   host: UIHostingController<OpenUIBlock>) async throws -> Int {
        _ = try await web.callAsyncJavaScript("""
            const original = window.hanlinOpenUI.update;
            window.hanlinOpenUI.update = input => {
              if (input.complete && input.state?.['$barrier'] === 'completed') {
                window.__parityCompleteGeneration = input.generation;
              }
              return original(input);
            };
            """, arguments: [:], in: nil, contentWorld: .page)
        state.set(.string("completed"), for: "$barrier")
        host.view.layoutIfNeeded()
        try await eventuallyJavaScript(in: web, "return window.__parityCompleteGeneration === 2")
        let generation = try await web.callAsyncJavaScript("return window.__parityCompleteGeneration",
            arguments: [:], in: nil, contentWorld: .page)
        return try #require(generation as? Int)
    }

    private func evaluatedWebView(in view: UIView, state: MessageOpenUIStateStore) async throws -> WKWebView {
        try await eventually { state.values["$ready"] == .bool(true) && findWebView(in: view) != nil }
        return try #require(findWebView(in: view))
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript(in: web, "return typeof window.hanlinOpenUI?.update === 'function'")
        return web
    }

    private func commit(in web: WKWebView, generation: Int = 1) async throws {
        _ = try await web.callAsyncJavaScript("return await window.hanlinOpenUI.commit(generation, 0)",
            arguments: ["generation": generation], in: nil, contentWorld: .page)
    }

    private func eventuallyJavaScript(in web: WKWebView, _ source: String) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var result = false
        while !result, clock.now < deadline {
            result = try await web.callAsyncJavaScript(source, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !result { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(result, "The actual bundled renderer did not reach its expected settled state")
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original mounted SDK path did not reach its expected state")
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first,
            "The original test host must provide its actual scene")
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

/// This original Foundation URLProtocol seam has no mutable instance state.
/// Counts are synchronized; an observed live image request is a mandatory control.
private final class OpenUISelectionImageProtocol: URLProtocol, @unchecked Sendable {
    private static let requests = Mutex<[String: Int]>([:])
    static func observe(_ url: URL) { requests.withLock { $0[url.absoluteString] = 0 } }
    static func count(_ url: URL) -> Int { requests.withLock { $0[url.absoluteString] ?? 0 } }
    static func remove(_ url: URL) { _ = requests.withLock { $0.removeValue(forKey: url.absoluteString) } }
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return requests.withLock { $0[url.absoluteString] != nil }
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                            headerFields: ["Content-Type": "image/png"]),
              let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jQmcAAAAASUVORK5CYII=") else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        Self.requests.withLock { $0[url.absoluteString, default: 0] += 1 }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: pixel)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
#endif
