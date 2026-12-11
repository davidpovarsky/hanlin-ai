import Foundation
import HanlinChatUI
import HanlinLocalization
import Observation
import SwiftUI
import Testing
import UIKit
@testable import AI_Hanlin

/// Exercises the original app-internal control and its actual public UIKit AX actions.
/// Programmatic AX calls do not qualify touch dragging, keyboard hardware or spoken VoiceOver.
@MainActor
@Suite("Original vertical Thinking control", .serialized)
struct HanlinThinkingLevelPickerTests {
    enum Language: String, CaseIterable {
        case english = "en"
        case hebrew = "he"
    }

    @MainActor
    @Observable
    fileprivate final class Control {
        var selection = 1
        var writes: [Int] = []
        var enabled = true
        var mounted = true
        var width: CGFloat = 300
        var largeType = false
        var capability = HanlinComposerActionBridge.capabilitySnapshot(for: AllModels(
            name: "thinking-control-fixture", displayName: "Thinking fixture", position: 0,
            company: "OPENAI", supportsReasoning: true, supportReasoningChange: true))
    }

    @MainActor
    private final class Recorder {
        // Keep the actual native objects alive; an allocator address cannot fake identity.
        var markers: [UIView] = []
        var observedScenePhase: ScenePhase?
    }

    @MainActor
    private struct NativeDiagnostics {
        let view: UIView
        let window: UIWindow
        let recorder: Recorder
        let control: Control
        let language: Language
    }

    @MainActor
    private struct Marker: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            recorder.markers.append(view)
            recorder.observedScenePhase = context.environment.scenePhase
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {
            recorder.observedScenePhase = context.environment.scenePhase
        }
    }

    /// A UIKit-hosted fixture takes its phase from the same real scene as its window.
    /// Scene-scoped notifications keep the bridge current; no app-wide active override is used.
    @MainActor
    private struct SceneBoundRoot<Content: View>: View {
        let content: Content
        let scene: UIWindowScene
        @State private var phase: ScenePhase

        init(content: Content, scene: UIWindowScene) {
            self.content = content
            self.scene = scene
            _phase = State(initialValue: Self.phase(for: scene.activationState))
        }

        var body: some View {
            content
                .environment(\.scenePhase, phase)
                .onAppear { phase = Self.phase(for: scene.activationState) }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification, object: scene)) { _ in
                    phase = Self.phase(for: scene.activationState)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification, object: scene)) { _ in
                    // The real scene is about to stop accepting input.
                    phase = .inactive
                }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification, object: scene)) { _ in
                    // Entering the foreground is not yet activation.
                    phase = .inactive
                }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didEnterBackgroundNotification, object: scene)) { _ in
                    phase = .background
                }
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification, object: scene)) { _ in
                    phase = .background
                }
        }

        private static func phase(for state: UIScene.ActivationState) -> ScenePhase {
            switch state {
            case .foregroundActive: return .active
            case .foregroundInactive: return .inactive
            case .background, .unattached: return .background
            @unknown default: return .inactive
            }
        }
    }

    @MainActor
    private struct MountedControl: View {
        let control: Control
        let recorder: Recorder
        let language: Language

        var body: some View {
            VStack {
                if control.mounted {
                    HanlinThinkingLevelPicker(selection: Binding(
                        get: { control.selection },
                        set: { control.selection = $0; control.writes.append($0) }),
                        capability: control.capability)
                        .background(Marker(recorder: recorder))
                }
            }
            .frame(width: control.width)
            .disabled(!control.enabled)
            .environment(\.locale, Locale(identifier: language.rawValue))
            .environment(\.layoutDirection, language == .hebrew ? .rightToLeft : .leftToRight)
            .dynamicTypeSize(control.largeType ? .accessibility3 : .large)
            .chatMotionPreferences()
            .environment(\.accessibilityEnabled, true)
        }
    }

    @Test(arguments: Language.allCases)
    func nativeAdjustmentsKeepOriginalBindingAndRetireUnavailableActions(_ language: Language) async throws {
        let control = Control(), recorder = Recorder()
        try await withHost(MountedControl(control: control, recorder: recorder, language: language)) { host, window in
            let diagnostics = NativeDiagnostics(view: host.view, window: window,
                recorder: recorder, control: control, language: language)
            try await eventually("initial-control-exposure", diagnostics: diagnostics) {
                guard let element = element(in: host.view) else { return false }
                return element.accessibilityTraits.contains(.adjustable)
                    && element.accessibilityValue == label("Brief", language: language)
                    && recorder.markers.first?.window === window
            }
            let marker = try #require(recorder.markers.first)
            try #require(recorder.markers.count == 1)
            let native = try #require(element(in: host.view))
            #expect(native.accessibilityLabel == label("Thinking Depth", language: language))
            #expect(control.selection == 1 && control.writes.isEmpty)

            native.accessibilityIncrement()
            try await eventually("increment-to-medium", diagnostics: diagnostics) { control.selection == 2 && element(in: host.view)?.accessibilityValue == label("Medium", language: language) }
            let second = try #require(element(in: host.view))
            second.accessibilityIncrement()
            try await eventually("increment-to-deep", diagnostics: diagnostics) { control.selection == 3 && element(in: host.view)?.accessibilityValue == label("Deep", language: language) }
            let upper = try #require(element(in: host.view))
            upper.accessibilityIncrement()
            #expect(control.selection == 3 && control.writes == [2, 3])
            upper.accessibilityDecrement()
            try await eventually("decrement-from-upper-stop", diagnostics: diagnostics) { control.selection == 2 }
            #expect(control.writes == [2, 3, 2])

            // An external/restored value is not silently coerced on rendering.
            control.selection = 97
            try await eventually("external-value-preserved", diagnostics: diagnostics) { element(in: host.view)?.accessibilityValue == "97" }
            #expect(control.writes == [2, 3, 2])
            let unknown = try #require(element(in: host.view))
            unknown.accessibilityDecrement()
            try await eventually("unknown-value-deliberate-reset", diagnostics: diagnostics) { control.selection == 0 && element(in: host.view)?.accessibilityValue == label("Default", language: language) }
            let lower = try #require(element(in: host.view))
            lower.accessibilityDecrement()
            #expect(control.selection == 0 && control.writes == [2, 3, 2, 0])

            control.width = 220
            control.largeType = true
            try await eventually("large-type-narrow-layout", diagnostics: diagnostics) {
                guard let element = element(in: host.view) else { return false }
                return element.accessibilityFrame.width > 0 && element.accessibilityFrame.width <= 221
                    && element.accessibilityValue == label("Default", language: language)
            }
            #expect(recorder.markers.count == 1 && recorder.markers.first === marker)
            #expect(marker.window === window && host.view.window === window)

            control.enabled = false
            try await eventually("disabled-trait", diagnostics: diagnostics) { element(in: host.view)?.accessibilityTraits.contains(.notEnabled) == true }
            let disabled = try #require(element(in: host.view))
            let beforeDisabled = control.writes
            disabled.accessibilityIncrement()
            #expect(control.selection == 0 && control.writes == beforeDisabled)
            control.enabled = true
            try await eventually("reenabled-trait", diagnostics: diagnostics) { element(in: host.view)?.accessibilityTraits.contains(.notEnabled) == false }
            let enabled = try #require(element(in: host.view))
            enabled.accessibilityIncrement()
            try await eventually("reenabled-action", diagnostics: diagnostics) { control.selection == 1 }

            let retained = try #require(element(in: host.view))
            control.mounted = false
            try await eventually("retired-control-detached", diagnostics: diagnostics) { element(in: host.view) == nil && marker.window == nil }
            let beforeRetired = control.writes
            retained.accessibilityIncrement()
            #expect(control.selection == 1 && control.writes == beforeRetired)
            control.mounted = true
            try await eventually("replacement-control-mounted", diagnostics: diagnostics) { element(in: host.view) != nil && recorder.markers.count == 2 }
            let replacementMarker = try #require(recorder.markers.last)
            #expect(replacementMarker !== marker && replacementMarker.window === window)
            let replacement = try #require(element(in: host.view))
            replacement.accessibilityIncrement()
            try await eventually("replacement-action", diagnostics: diagnostics) { control.selection == 2 }

            // Consume the original snapshot's capability, not a fixture-only availability table.
            let unavailable = HanlinComposerActionBridge.capabilitySnapshot(for: AllModels(
                name: "thinking-control-unavailable", displayName: "Unavailable effort fixture", position: 0,
                company: "ANTHROPIC", supportsReasoning: true, supportReasoningChange: true))
            try #require(!unavailable.supportsThinkingLengthMenu)
            let previouslyAvailable = try #require(element(in: host.view))
            control.capability = unavailable
            try await eventually("unavailable-control-retired", diagnostics: diagnostics) { element(in: host.view) == nil }
            let beforeUnavailable = control.writes
            previouslyAvailable.accessibilityDecrement()
            #expect(control.selection == 2 && control.writes == beforeUnavailable)
            #expect(window.isKeyWindow && !window.isHidden && host.view.window === window)
        }
    }

    @Test
    func measuredStopsHandleUnequalRowHeightsAndFiniteProjection() {
        let stops = [HanlinThinkingStop(value: 0, center: 22), .init(value: 1, center: 91),
                     .init(value: 2, center: 217), .init(value: 3, center: 391)]
        #expect(HanlinThinkingStop.nearest(to: 101, in: stops) == 1)
        #expect(HanlinThinkingStop.nearest(to: 250, in: stops) == 2)
        #expect(HanlinThinkingStop.nearest(to: -500, in: stops) == 0)
        #expect(HanlinThinkingStop.nearest(to: 900, in: stops) == 3)
        #expect(HanlinThinkingStop.nearest(to: -.greatestFiniteMagnitude, in: stops) == 0)
        #expect(HanlinThinkingStop.nearest(to: .greatestFiniteMagnitude, in: stops) == 3)
        #expect(HanlinThinkingStop.nearest(to: .nan, in: stops) == nil)
        #expect(HanlinThinkingStop.nearest(to: .infinity, in: stops) == nil)
        #expect(HanlinThinkingStop.nearest(to: 20, in: []) == nil)
        #expect(HanlinThinkingStop.nearest(to: 20, in: [.init(value: 0, center: .nan)]) == nil)
    }

    @Test
    func thinkingChipOmitsAnUnavailableEffortWithoutDisablingReasoning() throws {
        func snapshot(_ company: String) -> HanlinComposerActionBridge.ModelCapabilitySnapshot {
            HanlinComposerActionBridge.capabilitySnapshot(for: AllModels(name: "fixture",
                displayName: "Fixture", position: 0, company: company,
                supportsReasoning: true, supportReasoningChange: true))
        }
        func chips(_ capability: HanlinComposerActionBridge.ModelCapabilitySnapshot) -> [HanlinComposerActiveChip] {
            HanlinComposerActionBridge.activeModeChips(capability: capability,
                ifSearch: false, ifKnowledge: false, ifThink: true, thinkingLength: 3,
                ifPlanning: false, ifAudio: false, ifToolUse: false,
                activeMCPServerCount: 0, selectedImageSize: "")
        }
        let offered = snapshot("OPENAI"), unavailable = snapshot("ANTHROPIC")
        try #require(offered.supportsThinkingLengthMenu && !unavailable.supportsThinkingLengthMenu)
        let offeredChip = chips(offered).first { $0.kind == .thinking }
        let unavailableChip = chips(unavailable).first { $0.kind == .thinking }
        let actualOffered = try #require(offeredChip), actualUnavailable = try #require(unavailableChip)
        #expect(actualOffered.title.contains(HanlinComposerActionBridge.thinkingLengthShortLabel(3)))
        #expect(actualUnavailable.title == String(localized: "Deep Thinking", bundle: HanlinLocalization.bundle))
        #expect(actualUnavailable.isRemovable && actualUnavailable.kind == .thinking)
    }

    private func label(_ key: String, language: Language) -> String {
        // Fixed expectations do not repeat the production localization lookup.
        switch (key, language) {
        case ("Thinking Depth", .english): return "Thinking Depth"
        case ("Thinking Depth", .hebrew): return "עומק חשיבה"
        case ("Default", .english): return "Default"
        case ("Default", .hebrew): return "ברירת מחדל"
        case ("Brief", .english): return "Brief"
        case ("Brief", .hebrew): return "קצר"
        case ("Medium", .english): return "Medium"
        case ("Medium", .hebrew): return "בינוני"
        case ("Deep", .english): return "Deep"
        case ("Deep", .hebrew): return "עמוק"
        default: preconditionFailure("Unexpected Thinking label fixture: \(key)")
        }
    }

    private func nativeAccessibilityIdentifier(_ object: NSObject) -> String? {
        if let identified = object as? any UIAccessibilityIdentification {
            return identified.accessibilityIdentifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        guard object.responds(to: getter) else { return nil }
        return object.perform(getter)?.takeUnretainedValue() as? String
    }

    private func element(in view: UIView) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if nativeAccessibilityIdentifier(object)
                == "hanlin-general-thinking-length-picker" { return object }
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

    private func eventually(_ stage: String, diagnostics: NativeDiagnostics,
        fileID: StaticString = #fileID, line: UInt = #line,
        _ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        do {
            try #require(predicate(), "Original Thinking control did not expose the required native state. Stage: \(stage); caller: \(fileID):\(line).")
        } catch {
            print(nativeFailureReport(stage: stage, fileID: fileID, line: line, diagnostics: diagnostics))
            throw error
        }
    }

    private func nativeFailureReport(stage: String, fileID: StaticString, line: UInt,
        diagnostics: NativeDiagnostics) -> String {
        let selected = element(in: diagnostics.view)
        var visited: Set<ObjectIdentifier> = []
        var nodes: [(object: NSObject, path: String)] = []
        func visit(_ object: NSObject, path: String) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            nodes.append((object, path))
            if let view = object as? UIView {
                for (index, child) in view.subviews.enumerated() {
                    visit(child, path: "\(path).subviews[\(index)]")
                }
            }
            for (kind, children) in [("accessibilityElements", object.accessibilityElements ?? []),
                                     ("automationElements", object.automationElements ?? [])] {
                for (index, child) in children.enumerated() {
                    if let child = child as? NSObject { visit(child, path: "\(path).\(kind)[\(index)]") }
                }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject {
                        visit(child, path: "\(path).accessibilityElement[\(index)]")
                    }
                }
            }
        }
        visit(diagnostics.view, path: "host.view")
        let candidateIndexes = nodes.indices.filter {
            nativeAccessibilityIdentifier(nodes[$0].object)
                == "hanlin-general-thinking-length-picker"
        }
        var report = [
            "[ThinkingNativePredicateTimeout] stage=\(stage) caller=\(fileID):\(line)",
            "language=\(diagnostics.language.rawValue) selection=\(diagnostics.control.selection) writes=\(diagnostics.control.writes) enabled=\(diagnostics.control.enabled) mounted=\(diagnostics.control.mounted)",
            "hostWindowMatches=\(diagnostics.view.window === diagnostics.window) hostHidden=\(diagnostics.view.isHidden) hostFrame=\(diagnostics.view.frame) windowKey=\(diagnostics.window.isKeyWindow) windowHidden=\(diagnostics.window.isHidden) sceneActivation=\(String(describing: diagnostics.window.windowScene?.activationState.rawValue))",
            "markers=\(diagnostics.recorder.markers.count) firstMarkerWindowMatches=\(diagnostics.recorder.markers.first?.window === diagnostics.window) exactIDCandidateIndexes=\(candidateIndexes) subtreeNodes=\(nodes.count)",
            "observedSwiftUIScenePhase=\(String(reflecting: diagnostics.recorder.observedScenePhase)) incrementBlockPresent=\(selected?.accessibilityIncrementBlock != nil) decrementBlockPresent=\(selected?.accessibilityDecrementBlock != nil)",
            "firstResolverType=\(String(reflecting: selected.map { type(of: $0) })) isAccessibilityElement=\(String(describing: selected?.isAccessibilityElement)) traits=\(String(describing: selected?.accessibilityTraits.rawValue)) value=\(String(reflecting: selected?.accessibilityValue)) expectedInitialBrief=\(String(reflecting: label("Brief", language: diagnostics.language)))"
        ]
        for (index, marker) in diagnostics.recorder.markers.enumerated() {
            report.append("marker[\(index)] type=\(String(reflecting: type(of: marker))) windowMatches=\(marker.window === diagnostics.window) hasWindow=\(marker.window != nil) hidden=\(marker.isHidden) frame=\(marker.frame)")
        }
        for (index, node) in nodes.enumerated() {
            let object = node.object
            let identifier = nativeAccessibilityIdentifier(object)
            let attached = (object as? UIView).map { "windowMatches=\($0.window === diagnostics.window) hasWindow=\($0.window != nil)" } ?? "notUIView"
            report.append("subtree[\(index)] path=\(node.path) type=\(String(reflecting: type(of: object))) isAccessibilityElement=\(object.isAccessibilityElement) id=\(String(reflecting: identifier)) identificationConformance=\(object is any UIAccessibilityIdentification) respondsToIdentifier=\(object.responds(to: #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier))) traits=\(object.accessibilityTraits.rawValue) label=\(String(reflecting: object.accessibilityLabel)) value=\(String(reflecting: object.accessibilityValue)) frame=\(object.accessibilityFrame) \(attached)")
        }
        return report.joined(separator: "\n")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<SceneBoundRoot<Content>>, UIWindow) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: SceneBoundRoot(content: content, scene: scene))
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            window.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        try await operation(host, window)
    }
}

/// Covers the exact selection policy used by both the product ring and the
/// injected original horizontal picker. These do not qualify physical gestures.
@MainActor
@Suite("Product quick thinking selection")
struct HanlinQuickThinkingSelectionTests {
    @Test func allFiveOptionalStopsAndMandatoryEfforts() {
        typealias Policy = HanlinQuickThinkingSelection
        #expect(Policy.options(canDisable: true) == [-1, 0, 1, 2, 3])
        #expect(Policy.options(canDisable: false) == [0, 1, 2, 3])
        for enabled in [true, false] {
            for restored in -2...5 {
                let original = Policy.Value(enabled: enabled, length: restored)
                let normalized = (0...3).contains(restored) ? restored : 0
                #expect(Policy.display(original, canDisable: true) == (enabled ? normalized : -1))
                #expect(Policy.display(original, canDisable: false) == normalized)
                #expect(Policy.fraction(original, canDisable: false) == Double(normalized + 1) / 4)
                for selected in -2...4 {
                    for canDisable in [true, false] {
                        #expect(Policy.selecting(selected, current: original,
                            canDisable: canDisable, permitsInput: false) == nil)
                        let value = Policy.selecting(selected, current: original,
                            canDisable: canDisable, permitsInput: true)
                        if !Policy.options(canDisable: canDisable).contains(selected) {
                            #expect(value == nil)
                        } else if selected == -1 {
                            #expect(value == Policy.Value(enabled: false, length: restored))
                        } else {
                            #expect(value == Policy.Value(enabled: canDisable ? true : enabled, length: selected))
                        }
                    }
                }
            }
        }
    }
}
