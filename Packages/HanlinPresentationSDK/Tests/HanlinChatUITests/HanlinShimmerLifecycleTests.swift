#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// Requires an actual foreground native test-host scene. These tests render the
/// original public components; the small UIKit views are content/measurement
/// fixtures, not replacements for Hanlin's shimmer or its clock.
///
/// The runner must select and actually configure one supported OS accessibility
/// scenario. Public UIAccessibility flags must match it exactly; no accessibility
/// environment is overwritten. This suite does not toggle OS Settings or prove a
/// same-host settings notification, viewport suspension, or energy improvement.
/// Native-control actions below are programmatic.
@MainActor
@Suite(.serialized)
struct HanlinShimmerLifecycleTests {
    @Test(arguments: Language.allCases)
    func systemConfigurationPreservesOriginalRendering(_ language: Language) async throws {
        let scenario = try requiredScenario()
        let control = Control(language: language, scenario: scenario)
        let expected: RenderExpectation = scenario == .standard ? .visible : .suppressed

        try await withHosted(control) { host in
            let first = try await host.render(expected,
                named: "\(scenario.rawValue)-initial-\(language.rawValue)")
            let identity = try host.contentIdentity()
            let sibling = try host.prepareNativeSiblings()
            try host.checkNativeSiblings(sibling, activate: true)

            // Keep the real system configuration and original caller timestamps
            // unchanged. This is not a synthetic live settings transition.
            try await Task.sleep(for: .milliseconds(180))
            let settled = try await host.render(expected,
                named: "\(scenario.rawValue)-settled-\(language.rawValue)")
            try first.requireSameRaster(as: settled, region: .sample)
            if scenario != .standard {
                try first.requireSameRaster(as: settled, region: .title)
            }
            #expect(try host.contentIdentity() == identity)
            #expect(host.recorder.appearances == 1)
            #expect(host.recorder.disappearances == 0)
            try host.checkNativeSiblings(sibling, activate: true)
            try scenario.requireActualFlags()
        }
    }

    @Test(arguments: [false, true])
    func firstMountAndRemountKeepOriginalPhaseAndNativeSiblings(_ scrollHost: Bool) async throws {
        let scenario = try requiredScenario(standardOnly: true)
        let control = Control(language: scrollHost ? .hebrew : .english, scenario: scenario)
        try await withHosted(control, scrollHost: scrollHost) { host in
            let first = try await host.render(.visible, named: "first-mount-scroll-\(scrollHost)")
            let sibling = try host.prepareNativeSiblings()
            let originalStart = control.startedAt
            let originalStop = control.stoppedAt
            let originalLiveStart = control.liveStartedAt
            try host.checkNativeSiblings(sibling, activate: true)

            control.isMounted = false
            _ = try await host.render(.removed, named: "removed-scroll-\(scrollHost)")
            #expect(host.recorder.appearances == 1)
            #expect(host.recorder.disappearances == 1)
            try host.checkNativeSiblings(sibling, activate: false)

            control.isMounted = true
            let remounted = try await host.render(.visible, named: "remounted-scroll-\(scrollHost)")
            #expect(host.recorder.appearances == 2)
            #expect(host.recorder.disappearances == 1)
            #expect(control.startedAt == originalStart)
            #expect(control.stoppedAt == originalStop)
            #expect(control.liveStartedAt == originalLiveStart)
            try first.requireSameRaster(as: remounted, region: .sample)
            try host.checkNativeSiblings(sibling, activate: true)

            // Exercise the existing caller-supplied stoppedAt, not a replacement
            // clock: zero elapsed time puts the full-width beam before the text.
            control.stoppedAt = control.startedAt
            _ = try await host.render(.phaseBeforeText, named: "caller-phase-zero-scroll-\(scrollHost)")
            control.stoppedAt = originalStop
            let phaseRestored = try await host.render(.visible, named: "caller-phase-restored-scroll-\(scrollHost)")
            try first.requireSameRaster(as: phaseRestored, region: .sample)

            // A paused caller phase stays visually frozen across real elapsed
            // time, while the separate original activity title remains live.
            try await Task.sleep(for: .milliseconds(180))
            let frozen = try await host.render(.visible, named: "caller-phase-frozen-scroll-\(scrollHost)")
            try first.requireSameRaster(as: frozen, region: .sample)
            try host.checkNativeSiblings(sibling, activate: true)
        }
    }

    @Test(arguments: Gate.allCases)
    func existingSingleGatesSuppressAndRestoreOriginalOverlay(_ gate: Gate) async throws {
        let scenario = try requiredScenario(standardOnly: true)
        let control = Control(language: .english, scenario: scenario)
        try await withHosted(control) { host in
            let visible = try await host.render(.visible, named: "\(gate.rawValue)-before")
            let identity = try host.contentIdentity()
            let sibling = try host.prepareNativeSiblings()
            gate.setSuppressed(true, on: control)
            _ = try await host.render(.suppressed, named: "\(gate.rawValue)-suppressed")
            #expect(try host.contentIdentity() == identity)
            try host.checkNativeSiblings(sibling, activate: true)

            gate.setSuppressed(false, on: control)
            let restored = try await host.render(.visible, named: "\(gate.rawValue)-restored")
            try visible.requireSameRaster(as: restored, region: .sample)
            #expect(try host.contentIdentity() == identity)
            #expect(host.recorder.appearances == 1)
            #expect(host.recorder.disappearances == 0)
            try host.checkNativeSiblings(sibling, activate: true)
        }
    }

    enum Language: String, CaseIterable, Sendable {
        case english, hebrew
        var title: String { self == .hebrew ? "עובד כעת" : "Working now" }
        var action: String { self == .hebrew ? "פעולה" : "Action" }
        var direction: LayoutDirection { self == .hebrew ? .rightToLeft : .leftToRight }
        var locale: Locale { Locale(identifier: self == .hebrew ? "he" : "en") }
    }

    enum Gate: String, CaseIterable, Sendable {
        case inactive, hiddenBranch, inactiveScene, noAnimations

        @MainActor
        fileprivate func setSuppressed(_ suppressed: Bool, on control: Control) {
            switch self {
            case .inactive: control.isActive = !suppressed
            case .hiddenBranch: control.branchVisible = !suppressed
            case .inactiveScene: control.scenePhase = suppressed ? .inactive : .active
            case .noAnimations: control.preset = suppressed ? .none : .relaxed
            }
        }
    }

    fileprivate struct AccessibilityFlags: Equatable {
        let reduceTransparency: Bool
        let reduceMotion: Bool
        let voiceOver: Bool

        @MainActor static var current: Self {
            Self(reduceTransparency: UIAccessibility.isReduceTransparencyEnabled,
                reduceMotion: UIAccessibility.isReduceMotionEnabled,
                voiceOver: UIAccessibility.isVoiceOverRunning)
        }

        var description: String {
            "reduceTransparency=\(reduceTransparency), reduceMotion=\(reduceMotion), voiceOver=\(voiceOver)"
        }
    }

    fileprivate enum SystemScenario: String {
        case standard
        case reduceTransparency = "reduce-transparency"
        case reduceMotion = "reduce-motion"
        case voiceOver = "voice-over"

        var expectedFlags: AccessibilityFlags {
            AccessibilityFlags(reduceTransparency: self == .reduceTransparency,
                reduceMotion: self == .reduceMotion, voiceOver: self == .voiceOver)
        }

        @MainActor func requireActualFlags() throws {
            let actual = AccessibilityFlags.current
            try #require(actual == expectedFlags,
                "Runner scenario \(rawValue) requires \(expectedFlags.description); actual OS flags: \(actual.description)")
        }
    }

    private func requiredScenario(standardOnly: Bool = false) throws -> SystemScenario {
        let name = try #require(ProcessInfo.processInfo.environment["HANLIN_SHIMMER_SYSTEM_SCENARIO"],
            "The native runner must explicitly select and configure the actual OS accessibility scenario")
        let scenario = try #require(SystemScenario(rawValue: name),
            "Supported scenarios: standard, reduce-transparency, reduce-motion, voice-over")
        if standardOnly {
            try #require(scenario == .standard,
                "Mount/phase/writable-gate tests are selected only in the standard all-off lane")
        }
        try scenario.requireActualFlags()
        return scenario
    }

    @MainActor @Observable
    fileprivate final class Control {
        let language: Language
        let scenario: SystemScenario
        let startedAt = Date(timeIntervalSinceReferenceDate: 0)
        let liveStartedAt = Date()
        var stoppedAt = Date(timeIntervalSinceReferenceDate: 1)
        var isMounted = true
        var isActive = true
        var branchVisible = true
        var scenePhase = ScenePhase.active
        var preset = ChatMotionPreset.relaxed

        init(language: Language, scenario: SystemScenario) {
            self.language = language
            self.scenario = scenario
        }
    }

    private enum Region: String, CaseIterable, Hashable {
        case sample, title, action, calibration, plain
    }

    @MainActor
    private final class Recorder {
        private final class WeakView {
            weak var view: UIView?
            init(_ view: UIView) { self.view = view }
        }
        private var regions: [Region: WeakView] = [:]
        var ambiguousRegions: Set<Region> = []
        var appearances = 0
        var disappearances = 0
        var actionCount = 0
        weak var editor: UITextView?

        func register(_ view: UIView, as region: Region) {
            if let old = regions[region]?.view, old !== view, old.window != nil {
                ambiguousRegions.insert(region)
            }
            regions[region] = WeakView(view)
        }

        func remove(_ view: UIView, from region: Region) {
            if regions[region]?.view === view { regions[region] = nil }
        }

        func view(for region: Region) -> UIView? { regions[region]?.view }
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder

        var body: some View {
            VStack(spacing: 12) {
                if control.isMounted {
                    VStack(spacing: 10) {
                        label
                            .chatShimmer(isActive: control.isActive, colors: [.red, .red],
                                startedAt: control.startedAt, stoppedAt: control.stoppedAt)
                            .background(RegionMarker(region: .sample, recorder: recorder))

                        HanlinActivityTitle(control.language.title,
                            font: .system(size: 28, weight: .semibold), baseColor: .gray,
                            isActive: control.isActive, startedAt: control.liveStartedAt)
                            .frame(width: 260, height: 44, alignment: .leading)
                            .background(RegionMarker(region: .title, recorder: recorder))

                        NativeAction(title: control.language.action, recorder: recorder)
                            .frame(width: 260, height: 44)
                            .chatShimmer(isActive: control.isActive, colors: [.red, .red],
                                startedAt: control.startedAt, stoppedAt: control.stoppedAt)
                            .background(RegionMarker(region: .action, recorder: recorder))
                    }
                    .hanlinChatMotion(control.preset)
                    .environment(\.scenePhase, control.scenePhase)
                    .environment(\.hanlinActivityBranchVisible, control.branchVisible)
                    .onAppear { recorder.appearances += 1 }
                    .onDisappear { recorder.disappearances += 1 }
                } else {
                    Color.clear.frame(width: 260, height: 152)
                }

                // Plain red raster calibration only. It is deliberately not a
                // shimmer positive: real OS accessibility settings also govern
                // the original effect. The standard lane must prove that effect
                // separately in both the red subject and original live title.
                Text(control.language.title)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 260, height: 44, alignment: .leading)
                    .background(RegionMarker(region: .calibration, recorder: recorder))

                label.background(RegionMarker(region: .plain, recorder: recorder))
                NativeDraft(recorder: recorder).frame(width: 260, height: 72)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.layoutDirection, control.language.direction)
            .environment(\.locale, control.language.locale)
            .preferredColorScheme(.light)
        }

        private var label: some View {
            Text(control.language.title)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.gray)
                .frame(width: 260, height: 44, alignment: .leading)
        }
    }

    /// Owned clear UIView markers locate real rendered regions. They do not
    /// inspect SwiftUI implementation classes or provide the expected pixels.
    private struct RegionMarker: UIViewRepresentable {
        let region: Region
        let recorder: Recorder

        func makeCoordinator() -> Coordinator { Coordinator(region: region, recorder: recorder) }
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            recorder.register(view, as: region)
            return view
        }
        func updateUIView(_ view: UIView, context: Context) { recorder.register(view, as: region) }
        static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
            coordinator.recorder.remove(view, from: coordinator.region)
        }
        @MainActor final class Coordinator {
            let region: Region
            let recorder: Recorder
            init(region: Region, recorder: Recorder) {
                self.region = region
                self.recorder = recorder
            }
        }
    }

    private final class ActionButton: UIButton {}

    private struct NativeAction: UIViewRepresentable {
        let title: String
        let recorder: Recorder

        func makeUIView(context: Context) -> ActionButton {
            let button = ActionButton(frame: .zero)
            button.setTitleColor(.black, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 22, weight: .semibold)
            button.addAction(UIAction { [weak recorder] _ in recorder?.actionCount += 1 }, for: .touchUpInside)
            return button
        }
        func updateUIView(_ button: ActionButton, context: Context) { button.setTitle(title, for: .normal) }
    }

    private struct NativeDraft: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
            view.font = .systemFont(ofSize: 18)
            view.textColor = .black
            view.backgroundColor = .white
            view.text = "original draft"
            recorder.editor = view
            return view
        }
        func updateUIView(_ view: UITextView, context: Context) { recorder.editor = view }
    }

    private enum RenderExpectation: Equatable {
        case visible, suppressed, removed, phaseBeforeText
    }

    private struct Raster {
        let width: Int
        let height: Int
        let rgba: [UInt8]

        var counts: (red: Int, blue: Int, ink: Int) {
            var red = 0, blue = 0, ink = 0
            for index in stride(from: 0, to: rgba.count, by: 4) {
                let r = Int(rgba[index]), g = Int(rgba[index + 1]), b = Int(rgba[index + 2])
                if r > 150 && r > g + 50 && r > b + 50 { red += 1 }
                if b > 100 && b > r + 20 && b > g + 5 { blue += 1 }
                if min(r, min(g, b)) < 220 { ink += 1 }
            }
            return (red, blue, ink)
        }
    }

    private struct Snapshot {
        let image: UIImage
        let regions: [Region: Raster]
        let rects: [Region: CGRect]

        func matches(_ expected: RenderExpectation) -> Bool {
            guard let calibration = regions[.calibration]?.counts,
                  let plain = regions[.plain]?.counts,
                  calibration.red > 60, plain.ink > 60, plain.red == 0, plain.blue == 0 else { return false }
            if expected == .removed {
                return regions[.sample] == nil && regions[.title] == nil && regions[.action] == nil
            }
            guard let sample = regions[.sample]?.counts, let title = regions[.title]?.counts,
                  regions[.action] != nil, sample.ink > 60, title.ink > 60 else { return false }
            switch expected {
            case .visible: return sample.red > 60 && title.blue > 20
            case .suppressed: return sample.red == 0 && title.blue == 0
            case .phaseBeforeText: return sample.red == 0 && title.blue > 20
            case .removed: return false
            }
        }

        func requireSameRaster(as other: Snapshot, region: Region) throws {
            let first = try #require(regions[region])
            let second = try #require(other.regions[region])
            try #require(first.width == second.width && first.height == second.height)
            try #require(first.rgba.count == second.rgba.count && !first.rgba.isEmpty)
            let difference = zip(first.rgba, second.rgba).reduce(0.0) {
                $0 + abs(Double($1.0) - Double($1.1))
            } / Double(first.rgba.count)
            #expect(difference <= 1.0, "Frozen original content changed beyond one mean RGBA level: \(difference)")
            #expect(rects[region] == other.rects[region], "Original rendered bounds changed")
        }
    }

    private struct NativeSiblings {
        let editor: UITextView
        let hostID: ObjectIdentifier
        let rootID: ObjectIdentifier
        let windowID: ObjectIdentifier
        let draft: String
        let selection: NSRange
        let scrollOffset: CGPoint?
    }

    private func withHosted(_ control: Control, scrollHost: Bool = false,
        operation: @MainActor (MountedHost) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "An actual foreground native test-host scene is required")
        let host = MountedHost(control: control, scene: scene, scrollHost: scrollHost)
        defer { host.close() }
        try await operation(host)
    }

    @MainActor
    private final class MountedHost {
        let control: Control
        let recorder: Recorder
        let window: UIWindow
        let controller: UIHostingController<Fixture>
        let root: UIViewController
        let scrollView: UIScrollView?
        let previousKeyWindow: UIWindow?

        init(control: Control, scene: UIWindowScene, scrollHost: Bool) {
            let recorder = Recorder()
            let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
            let window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
            let controller = UIHostingController(rootView: Fixture(control: control, recorder: recorder))
            let root: UIViewController
            let scrollView: UIScrollView?
            if scrollHost {
                let container = UIViewController()
                let scroll = UIScrollView()
                root = container
                scrollView = scroll
                container.loadViewIfNeeded()
                scroll.contentInsetAdjustmentBehavior = .never
                scroll.frame = window.bounds
                scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                container.view.addSubview(scroll)
                container.addChild(controller)
                controller.loadViewIfNeeded()
                controller.view.frame = CGRect(x: 0, y: 0, width: window.bounds.width,
                    height: window.bounds.height + 240)
                scroll.addSubview(controller.view)
                controller.didMove(toParent: container)
                scroll.contentSize = controller.view.bounds.size
                scroll.setContentOffset(CGPoint(x: 0, y: 12), animated: false)
            } else {
                root = controller
                scrollView = nil
            }
            self.control = control
            self.recorder = recorder
            self.previousKeyWindow = previousKeyWindow
            self.window = window
            self.controller = controller
            self.root = root
            self.scrollView = scrollView
            root.view.backgroundColor = .white
            controller.view.backgroundColor = .white
            window.rootViewController = root
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
        }

        func close() {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        func contentIdentity() throws -> [ObjectIdentifier] {
            let regions: [Region] = [.sample, .title, .action]
            return try regions.map { region in
                let view = try #require(recorder.view(for: region))
                try #require(view.window === window)
                return ObjectIdentifier(view)
            }
        }

        func prepareNativeSiblings() throws -> NativeSiblings {
            let editor = try #require(recorder.editor)
            try #require(editor.window === window)
            editor.text = "שלום draft $5"
            let selection = NSRange(location: 1, length: 3)
            editor.selectedRange = selection
            return NativeSiblings(editor: editor, hostID: ObjectIdentifier(controller),
                rootID: ObjectIdentifier(root), windowID: ObjectIdentifier(window),
                draft: editor.text, selection: selection, scrollOffset: scrollView?.contentOffset)
        }

        func checkNativeSiblings(_ original: NativeSiblings, activate: Bool) throws {
            #expect(ObjectIdentifier(controller) == original.hostID)
            #expect(ObjectIdentifier(root) == original.rootID)
            #expect(ObjectIdentifier(window) == original.windowID)
            #expect(recorder.editor === original.editor)
            #expect(original.editor.window === window)
            #expect(original.editor.text == original.draft)
            #expect(original.editor.selectedRange == original.selection)
            #expect(scrollView?.contentOffset == original.scrollOffset)
            guard activate else { return }
            let marker = try #require(recorder.view(for: .action))
            try #require(marker.window === window)
            let rect = marker.convert(marker.bounds, to: window)
            var hit = window.hitTest(CGPoint(x: rect.midX, y: rect.midY), with: nil)
            // Only the fixture's own UIButton type is identified. No SwiftUI
            // class name, private descendant or fabricated action is used.
            while let view = hit, !(view is ActionButton) { hit = view.superview }
            let button = try #require(hit as? ActionButton,
                "The original shimmer overlay must leave its native content hittable")
            #expect(button.currentTitle == control.language.action)
            let before = recorder.actionCount
            button.sendActions(for: .touchUpInside)
            #expect(recorder.actionCount == before + 1)
        }

        func render(_ expected: RenderExpectation, named name: String) async throws -> Snapshot {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(4))
            var last: Snapshot?
            repeat {
                try control.scenario.requireActualFlags()
                try #require(!window.isHidden && window.isKeyWindow && controller.view.window === window)
                try #require(window.windowScene?.activationState == .foregroundActive)
                try #require(recorder.ambiguousRegions.isEmpty, "Ambiguous owned region markers")
                let snapshot = try capture()
                last = snapshot
                if snapshot.matches(expected) {
                    try record(snapshot, name: name)
                    return snapshot
                }
                try await Task.sleep(for: .milliseconds(80))
            } while clock.now < deadline
            let snapshot = try #require(last)
            try record(snapshot, name: name + "-failed")
            try #require(snapshot.matches(expected),
                "The original native effect did not reach the required rendered state; inspect PNG and counts")
            return snapshot
        }

        private func capture() throws -> Snapshot {
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            var complete = false
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                complete = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(complete, "The native window snapshot must contain complete image data")
            let cgImage = try #require(image.cgImage)
            var regions: [Region: Raster] = [:]
            var rects: [Region: CGRect] = [:]
            for region in Region.allCases {
                guard let marker = recorder.view(for: region), marker.window === window else { continue }
                let rect = marker.convert(marker.bounds, to: window).integral
                guard rect.width > 0, rect.height > 0 else { continue }
                try #require(window.bounds.contains(rect), "A required rendered region is outside the native window")
                let crop = try #require(cgImage.cropping(to: rect))
                let width = crop.width, height = crop.height
                var bytes = [UInt8](repeating: 0, count: width * height * 4)
                try bytes.withUnsafeMutableBytes { storage in
                    let context = try #require(CGContext(data: storage.baseAddress,
                        width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(crop, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
                }
                regions[region] = Raster(width: width, height: height, rgba: bytes)
                rects[region] = rect
            }
            return Snapshot(image: image, regions: regions, rects: rects)
        }

        private func record(_ snapshot: Snapshot, name: String) throws {
            Attachment.record(try #require(snapshot.image.pngData()), named: "shimmer-\(name).png")
            let rows = snapshot.regions.map { region, raster -> [String: Any] in
                let counts = raster.counts
                return ["region": region.rawValue, "width": raster.width, "height": raster.height,
                    "red": counts.red, "blue": counts.blue, "ink": counts.ink,
                    "rect": snapshot.rects[region].map { NSCoder.string(for: $0) } ?? "missing"]
            }.sorted { ($0["region"] as? String ?? "") < ($1["region"] as? String ?? "") }
            let report: [String: Any] = [
                "name": name, "language": control.language.rawValue, "regions": rows,
                "appearances": recorder.appearances, "disappearances": recorder.disappearances,
                "nativeActionCount": recorder.actionCount,
                "startedAt": control.startedAt.timeIntervalSinceReferenceDate,
                "stoppedAt": control.stoppedAt.timeIntervalSinceReferenceDate,
                "liveStartedAt": control.liveStartedAt.timeIntervalSinceReferenceDate,
                "runnerSelectedScenario": control.scenario.rawValue,
                "runnerExpectedFlags": control.scenario.expectedFlags.description,
                "scenePhaseInput": String(describing: control.scenePhase),
                "branchVisible": control.branchVisible,
                "isActive": control.isActive,
                "preset": control.preset.rawValue,
                "calibrationRole": "Plain red text; not an original-shimmer positive",
                "systemReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                "systemReduceMotion": UIAccessibility.isReduceMotionEnabled,
                "systemVoiceOver": UIAccessibility.isVoiceOverRunning,
                "actualSceneForegroundActive": window.windowScene?.activationState == .foregroundActive,
                "scope": "Actual renderer under verified OS accessibility configuration; no live-settings-toggle, physical-tap, viewport or energy claim"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "shimmer-\(name).json")
        }
    }
}
#endif
