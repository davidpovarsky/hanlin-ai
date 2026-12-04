#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// Actual public activity titles in the existing foreground UIKit test host.
/// Pixels, native marker/editor identity and real OS flags are the oracle.
/// No private SwiftUI descendants or implementation-state flags are inspected.
@MainActor
@Suite(.serialized)
struct HanlinLabelRevealLifecycleTests {
    @Test(arguments: Language.allCases)
    func completionRevealsOnceWithoutTitleOrRemountReplay(_ language: Language) async throws {
        try requireStandardSystem()
        let control = Control(language: language)
        try await withHost(control) { host in
            let initial = try await host.waitForTitle()
            try host.record(initial, name: "initial-\(language.rawValue)")
            let identity = try host.identity()
            try await host.requireStatic(initial, for: .milliseconds(360))

            try await host.beginActualActivity()
            control.active = false
            let transient = try await host.waitForTransient(comparedTo: initial)
            try host.record(transient, name: "completion-transient-\(language.rawValue)")
            let settled = try await host.waitForSettled(comparedTo: initial)
            try host.record(settled, name: "completion-settled-\(language.rawValue)")
            try host.requireIdentity(identity)
            #expect(host.recorder.appearances == 1)

            // Exact native Text receives changed mixed-script bytes. This must
            // update the display without a second text-triggered reveal.
            control.title += "\nNew  שָׁלוֹם"
            let edited = try await host.waitForPixels {
                $0.bluePixels == 0 && $0.difference(from: settled) > 1
            }
            try await host.requireStatic(edited, for: .milliseconds(360))
            try host.requireIdentity(identity)

            // Retire while a second genuine completion is visibly in flight.
            try await host.beginActualActivity()
            control.active = false
            _ = try await host.waitForTransient(comparedTo: edited)
            control.mounted = false
            try await host.waitForRemoval()
            #expect(host.recorder.disappearances == 1)
            control.mounted = true
            let remounted = try await host.waitForTitle()
            #expect(remounted.difference(from: edited) <= 1)
            try await host.requireStatic(edited, for: .milliseconds(360))
            #expect(host.recorder.appearances == 2)
            #expect(try host.identity().marker !== identity.marker)
            try host.requireEditor(identity)
            try host.record(remounted, name: "completed-history-remount-\(language.rawValue)")
        }
    }

    @Test(arguments: Suppression.allCases)
    func interruptionSettlesTheMountedTitleWithoutReplaying(_ suppression: Suppression) async throws {
        try requireStandardSystem()
        let control = Control(language: .hebrew)
        try await withHost(control) { host in
            let clear = try await host.waitForTitle()
            let identity = try host.identity()
            try await host.beginActualActivity()
            let clock = ContinuousClock()
            let completionStart = clock.now
            control.active = false
            let transient = try await host.waitForTransient(comparedTo: clear)
            try host.record(transient, name: "\(suppression.rawValue)-before-interruption")

            // The probe must observe the transition early enough that simply
            // waiting for its normal end cannot satisfy the interruption check.
            let firstThird = ChatMotionConfiguration.forPreset(.gentleSqueeze).resultDuration / 3
            try #require(completionStart.duration(to: clock.now) < .seconds(firstThird),
                "The native probe did not sample the live reveal early enough")
            suppression.apply(to: control)
            let interrupted = try host.capture()
            try #require(completionStart.duration(to: clock.now) < .seconds(firstThird * 2),
                "The native interruption snapshot arrived after the observation bound")
            #expect(interrupted.bluePixels == 0)
            #expect(interrupted.difference(from: clear) <= 1,
                "The next committed native frame must already be settled")
            try host.requireIdentity(identity)
            try await host.requireStatic(clear, for: .milliseconds(360))

            suppression.restore(control)
            try await host.requireStatic(clear, for: .milliseconds(360))
            #expect(host.recorder.appearances == 1)
            #expect(host.recorder.disappearances == 0)
            try host.requireIdentity(identity)
            try host.record(interrupted, name: "\(suppression.rawValue)-settled")
        }
    }

    /// Select separately under an actually configured accessibility OS scenario.
    /// Standard OS execution is a failure, never a skip or borrowed setting PASS.
    @Test
    func actualSystemAccessibilitySuppressionKeepsCompletionStatic() async throws {
        try #require(UIAccessibility.isReduceMotionEnabled
            || UIAccessibility.isReduceTransparencyEnabled || UIAccessibility.isVoiceOverRunning,
            "An actual Reduce Motion, Reduce Transparency or VoiceOver OS scenario is required")
        let control = Control(language: .hebrew)
        try await withHost(control) { host in
            let clear = try await host.waitForTitle()
            let identity = try host.identity()
            control.active = true
            try await Task.sleep(for: .milliseconds(80))
            control.active = false
            try await host.requireStatic(clear, for: .milliseconds(400))
            control.title += "  café"
            let edited = try await host.waitForPixels {
                $0.bluePixels == 0 && $0.difference(from: clear) > 1
            }
            try await host.requireStatic(edited, for: .milliseconds(360))
            try host.requireIdentity(identity)
            try host.record(edited, name: "actual-system-suppression")
        }
    }

    private func requireStandardSystem() throws {
        try #require(!UIAccessibility.isReduceMotionEnabled
            && !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isVoiceOverRunning,
            "This native transition case requires the actual standard OS configuration")
    }

    fileprivate enum Language: String, CaseIterable {
        case english, hebrew
        var title: String {
            self == .english ? "Cafe\u{301}  finished\nExact source" : "שָׁלוֹם  הושלם\nExact source"
        }
        var direction: LayoutDirection { self == .hebrew ? .rightToLeft : .leftToRight }
        var locale: Locale { Locale(identifier: self == .hebrew ? "he" : "en") }
    }

    fileprivate enum Suppression: String, CaseIterable {
        case branch, scene, preset

        @MainActor func apply(to control: Control) {
            switch self {
            case .branch: control.branchVisible = false
            case .scene: control.phase = .inactive
            case .preset: control.preset = .none
            }
        }

        @MainActor func restore(_ control: Control) {
            switch self {
            case .branch: control.branchVisible = true
            case .scene: control.phase = .active
            case .preset: control.preset = .gentleSqueeze
            }
        }
    }

    @MainActor @Observable
    fileprivate final class Control {
        let language: Language
        var title: String
        var active = false
        var mounted = true
        var branchVisible = true
        var phase: ScenePhase = .active
        var preset: ChatMotionPreset = .gentleSqueeze
        var startedAt = Date()

        init(language: Language) {
            self.language = language
            self.title = language.title
        }
    }

    @MainActor
    private final class Recorder {
        weak var marker: UIView?
        weak var editor: UITextView?
        var appearances = 0
        var disappearances = 0
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder

        var body: some View {
            VStack(alignment: .leading, spacing: 16) {
                if control.mounted {
                    HanlinActivityTitle(control.title, font: .system(size: 28, weight: .semibold),
                        baseColor: .gray, isActive: control.active, startedAt: control.startedAt)
                        .frame(width: 320, height: 116, alignment: .leading)
                        .background(Marker(recorder: recorder))
                        .onAppear { recorder.appearances += 1 }
                        .onDisappear { recorder.disappearances += 1 }
                } else {
                    Color.clear.frame(width: 320, height: 116)
                }
                NativeEditor(recorder: recorder).frame(width: 320, height: 72)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .hanlinChatMotion(control.preset)
            .environment(\.scenePhase, control.phase)
            .environment(\.hanlinActivityBranchVisible, control.branchVisible)
            .environment(\.layoutDirection, control.language.direction)
            .environment(\.locale, control.language.locale)
            .preferredColorScheme(.light)
        }
    }

    private struct Marker: UIViewRepresentable {
        let recorder: Recorder
        func makeCoordinator() -> Recorder { recorder }
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            recorder.marker = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) { recorder.marker = view }
        static func dismantleUIView(_ view: UIView, coordinator: Recorder) {
            if coordinator.marker === view { coordinator.marker = nil }
        }
    }

    private struct NativeEditor: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
            view.font = .systemFont(ofSize: 18)
            view.text = "Original draft שלום"
            view.selectedRange = NSRange(location: 2, length: 4)
            view.backgroundColor = .white
            recorder.editor = view
            return view
        }
        func updateUIView(_ view: UITextView, context: Context) { recorder.editor = view }
    }

    private struct Identity {
        let marker: UIView
        let editor: UITextView
        let draft: String
        let selection: NSRange
    }

    private struct Capture {
        let image: UIImage
        let rect: CGRect
        let rgba: [UInt8]
        var bluePixels: Int {
            stride(from: 0, to: rgba.count, by: 4).reduce(0) { count, i in
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                return count + (b > 100 && b > r + 20 && b > g + 5 ? 1 : 0)
            }
        }
        var inkPixels: Int {
            stride(from: 0, to: rgba.count, by: 4).reduce(0) {
                $0 + (min(rgba[$1], min(rgba[$1 + 1], rgba[$1 + 2])) < 230 ? 1 : 0)
            }
        }
        func difference(from other: Self) -> Double {
            guard rect.size == other.rect.size, rgba.count == other.rgba.count,
                  !rgba.isEmpty else { return .infinity }
            return zip(rgba, other.rgba).reduce(0.0) {
                $0 + abs(Double($1.0) - Double($1.1))
            } / Double(rgba.count)
        }
    }

    private func withHost(_ control: Control,
        operation: @MainActor (Host) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "An actual foreground native test-host scene is required")
        let host = Host(control: control, scene: scene)
        defer { host.close() }
        try await operation(host)
    }

    @MainActor
    private final class Host {
        let control: Control
        let recorder = Recorder()
        let window: UIWindow
        let controller: UIHostingController<Fixture>
        let previousKeyWindow: UIWindow?

        init(control: Control, scene: UIWindowScene) {
            self.control = control
            previousKeyWindow = scene.windows.first { $0.isKeyWindow }
            window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
            controller = UIHostingController(rootView: Fixture(control: control, recorder: recorder))
            controller.view.backgroundColor = .white
            window.backgroundColor = .white
            window.rootViewController = controller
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

        func identity() throws -> Identity {
            let marker = try #require(recorder.marker)
            let editor = try #require(recorder.editor)
            try #require(marker.window === window && editor.window === window)
            return Identity(marker: marker, editor: editor,
                            draft: editor.text, selection: editor.selectedRange)
        }

        func requireEditor(_ original: Identity) throws {
            #expect(recorder.editor === original.editor)
            #expect(original.editor.window === window)
            #expect(original.editor.text == original.draft)
            #expect(original.editor.selectedRange == original.selection)
        }

        func requireIdentity(_ original: Identity) throws {
            #expect(try identity().marker === original.marker)
            try requireEditor(original)
        }

        func beginActualActivity() async throws {
            let duration = ChatMotionConfiguration.forPreset(control.preset).shimmerDuration
            control.startedAt = Date().addingTimeInterval(-duration / 2)
            control.active = true
            _ = try await waitForPixels { $0.bluePixels > 20 }
        }

        func waitForTitle() async throws -> Capture {
            try await waitForPixels { $0.inkPixels > 60 && $0.bluePixels == 0 }
        }

        func waitForTransient(comparedTo clear: Capture) async throws -> Capture {
            try await waitForPixels {
                $0.inkPixels > 40 && $0.bluePixels == 0 && $0.difference(from: clear) > 1
            }
        }

        func waitForSettled(comparedTo clear: Capture) async throws -> Capture {
            try await waitForPixels { $0.bluePixels == 0 && $0.difference(from: clear) <= 1 }
        }

        func waitForPixels(_ matches: (Capture) -> Bool) async throws -> Capture {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            var last: Capture?
            repeat {
                if recorder.marker?.window === window {
                    let snapshot = try capture()
                    last = snapshot
                    if matches(snapshot) { return snapshot }
                }
                try await Task.sleep(for: .milliseconds(12))
            } while clock.now < deadline
            if let last { try record(last, name: "required-pixel-state-failed") }
            let result = try #require(last, "The original title was not mounted in the native host")
            try #require(matches(result), "The original title did not reach the required native pixel state")
            return result
        }

        func waitForRemoval() async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            while recorder.marker?.window === window && clock.now < deadline {
                try await Task.sleep(for: .milliseconds(12))
            }
            try #require(recorder.marker?.window !== window, "The original title must actually leave its native window")
        }

        func requireStatic(_ reference: Capture, for duration: Duration) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: duration)
            repeat {
                let snapshot = try capture()
                let difference = snapshot.difference(from: reference)
                if difference > 1 || snapshot.bluePixels != 0 {
                    try record(snapshot, name: "unexpected-replay")
                }
                try #require(snapshot.rect == reference.rect)
                try #require(snapshot.bluePixels == 0 && difference <= 1,
                    "A suppressed, edited or restored title must not replay: mean RGBA delta \(difference)")
                try await Task.sleep(for: .milliseconds(12))
            } while clock.now < deadline
        }

        func capture() throws -> Capture {
            try #require(!window.isHidden && window.isKeyWindow && controller.view.window === window)
            try #require(window.windowScene?.activationState == .foregroundActive)
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let marker = try #require(recorder.marker)
            try #require(marker.window === window)
            let rect = marker.convert(marker.bounds, to: window).integral
            try #require(rect.width > 0 && rect.height > 0 && window.bounds.contains(rect))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            var complete = false
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                complete = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(complete)
            let cgImage = try #require(image.cgImage)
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
            return Capture(image: image, rect: rect, rgba: bytes)
        }

        func record(_ capture: Capture, name: String) throws {
            Attachment.record(try #require(capture.image.pngData()), named: "label-reveal-\(name).png")
            let report: [String: Any] = [
                "name": name, "language": control.language.rawValue,
                "rect": NSCoder.string(for: capture.rect),
                "inkPixels": capture.inkPixels, "bluePixels": capture.bluePixels,
                "titleUTF8Bytes": control.title.utf8.count,
                "appearances": recorder.appearances, "disappearances": recorder.disappearances,
                "active": control.active, "mounted": control.mounted,
                "branchVisible": control.branchVisible,
                "scenePhaseInput": String(describing: control.phase),
                "preset": control.preset.rawValue,
                "actualForegroundScene": window.windowScene?.activationState == .foregroundActive,
                "actualOSReduceMotion": UIAccessibility.isReduceMotionEnabled,
                "actualOSReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                "actualOSVoiceOver": UIAccessibility.isVoiceOverRunning,
                "scope": "Native pixel/lifetime component case; no physical, App, live OS-toggle or energy claim"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "label-reveal-\(name).json")
        }
    }
}
#endif
