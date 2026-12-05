#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// Public disclosure in an actual foreground UIKit host. The oracle is its
/// rendered footer position and the original native editor, not private state.
@MainActor
@Suite(.serialized)
struct HanlinDisclosureLifecycleTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_DISCLOSURE_SYSTEM_SCENARIO"] != "reduce-motion"),
        arguments: Interruption.allCases)
    func interruptionSettlesBothEndpointsAndPreservesEditing(_ interruption: Interruption) async throws {
        try requireAnimatedSystem()
        let control = Control()
        try await withHost(control) { host in
            let open = try await host.waitForOpen()
            let original = try host.editOriginal()
            control.expanded = false
            _ = try await host.waitForSample { $0.footerY < open.footerY - 120 }
            try await host.waitForDetachedEditor(original)
            let closed = try host.capture()

            let clock = ContinuousClock()
            let openingStart = clock.now
            control.expanded = true
            let opening = try await host.waitForSample {
                $0.footerY > closed.footerY + 3 && $0.footerY < open.footerY - 3
            }
            defer { try? host.record(opening, name: "\(interruption.rawValue)-opening") }
            let openingDuration = ChatMotionConfiguration.forPreset(.gentleSqueeze).openingDuration
            try #require(openingStart.duration(to: clock.now) < .seconds(openingDuration / 2),
                "The native fixture must observe the transition before its ordinary endpoint")
            interruption.apply(to: control)
            let interruptedOpen = try host.capture()
            try #require(openingStart.duration(to: clock.now) < .seconds(openingDuration * 0.8))
            #expect(abs(interruptedOpen.footerY - open.footerY) <= 1,
                "The next committed native frame must use the expanded endpoint")
            try host.requireOriginal(original, attached: true)
            try await host.requireStable(open.footerY, for: .milliseconds(380))
            interruption.restore(control)
            try await host.requireStable(open.footerY, for: .milliseconds(380))
            try host.requireOriginal(original, attached: true)

            let closingStart = clock.now
            control.expanded = false
            let closing = try await host.waitForSample {
                $0.footerY > closed.footerY + 3 && $0.footerY < open.footerY - 3
            }
            defer { try? host.record(closing, name: "\(interruption.rawValue)-closing") }
            let closingDuration = ChatMotionConfiguration.forPreset(.gentleSqueeze).closingDuration
            try #require(closingStart.duration(to: clock.now) < .seconds(closingDuration / 2))
            interruption.apply(to: control)
            let interruptedClosed = try host.capture()
            try #require(closingStart.duration(to: clock.now) < .seconds(closingDuration * 0.8))
            #expect(abs(interruptedClosed.footerY - closed.footerY) <= 1,
                "The next committed native frame must use the collapsed endpoint")
            try host.requireOriginal(original, attached: false)
            try await host.requireStable(closed.footerY, for: .milliseconds(380))
            interruption.restore(control)
            try await host.requireStable(closed.footerY, for: .milliseconds(380))
            control.expanded = true
            _ = try await host.waitForSample { abs($0.footerY - open.footerY) <= 1 }
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.creations == 1,
                "A policy interruption must not replace the original editor or its selection")
            try host.record(interruptedClosed, name: "\(interruption.rawValue)-settled")
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_DISCLOSURE_SYSTEM_SCENARIO"] != "reduce-motion"))
    func reversalCannotApplyARetiredCollapseCompletion() async throws {
        try requireAnimatedSystem()
        let control = Control()
        try await withHost(control) { host in
            let open = try await host.waitForOpen()
            let original = try host.editOriginal()
            control.expanded = false
            _ = try await host.waitForSample {
                $0.footerY > open.footerY - 120 && $0.footerY < open.footerY - 3
            }
            control.expanded = true
            _ = try await host.waitForSample { abs($0.footerY - open.footerY) <= 1 }
            // Outlive both original durations. An old collapse completion must
            // never detach the re-opened native subtree after this point.
            try await host.requireStable(open.footerY, for: .milliseconds(800))
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.creations == 1)
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_DISCLOSURE_SYSTEM_SCENARIO"] != "reduce-motion"))
    func retainedHostDisappearanceSettlesWithoutReplayingOnReturn() async throws {
        try requireAnimatedSystem()
        let control = Control()
        try await withHost(control) { host in
            let open = try await host.waitForOpen()
            let original = try host.editOriginal()
            control.expanded = false
            _ = try await host.waitForSample {
                $0.footerY > open.footerY - 120 && $0.footerY < open.footerY - 3
            }
            host.detach()
            try await host.waitUntil { host.recorder.disappearances == 1 }
            #expect(host.controller.view.window == nil)
            control.expanded = true
            try await Task.sleep(for: .milliseconds(500))

            let clock = ContinuousClock()
            let returning = clock.now
            host.attach()
            try await host.waitUntil { host.recorder.appearances == 2 }
            let returned = try host.capture()
            try #require(returning.duration(to: clock.now)
                < .seconds(ChatMotionConfiguration.forPreset(.gentleSqueeze).openingDuration / 2))
            #expect(abs(returned.footerY - open.footerY) <= 1,
                "Returning the same native parent must not replay an offscreen state update")
            try host.requireOriginal(original, attached: true)
            try await host.requireStable(open.footerY, for: .milliseconds(600))
            #expect(host.recorder.creations == 1)
            try host.record(returned, name: "retained-parent-return")
        }
    }

    /// Opt in with HANLIN_DISCLOSURE_SYSTEM_SCENARIO=reduce-motion only after
    /// a real OS setup. Default discovery excludes this gate; exclusion is not
    /// accessibility acceptance. Once enabled, the actual OS assertion must pass.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_DISCLOSURE_SYSTEM_SCENARIO"] == "reduce-motion"))
    func actualSystemReduceMotionKeepsTheSameEditorAtBothEndpoints() async throws {
        try #require(UIAccessibility.isReduceMotionEnabled,
            "This case requires actual system Reduce Motion, not a synthetic environment flag")
        let control = Control()
        try await withHost(control) { host in
            let open = try await host.waitForOpen()
            let original = try host.editOriginal()
            control.expanded = false
            let closed = try host.capture()
            #expect(closed.footerY < open.footerY - 120)
            try host.requireOriginal(original, attached: false)
            try await host.requireStable(closed.footerY, for: .milliseconds(380))
            control.expanded = true
            let reopened = try host.capture()
            #expect(abs(reopened.footerY - open.footerY) <= 1)
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.creations == 1)
        }
    }

    private func requireAnimatedSystem() throws {
        let scenario = ProcessInfo.processInfo.environment["HANLIN_DISCLOSURE_SYSTEM_SCENARIO"] ?? "standard"
        try #require(scenario == "standard",
            "Supported disclosure scenarios are standard and reduce-motion; selection does not configure OS flags")
        try #require(!UIAccessibility.isReduceMotionEnabled,
            "The transient-frame cases require actual system Reduce Motion to be off")
    }

    enum Interruption: String, CaseIterable {
        case branch, scene, staticPreset, animatedPreset

        @MainActor fileprivate func apply(to control: Control) {
            switch self {
            case .branch: control.branchVisible = false
            case .scene: control.phase = .inactive
            case .staticPreset: control.preset = .none
            case .animatedPreset: control.preset = .heightReveal
            }
        }

        @MainActor fileprivate func restore(_ control: Control) {
            switch self {
            case .branch: control.branchVisible = true
            case .scene: control.phase = .active
            case .staticPreset, .animatedPreset: control.preset = .gentleSqueeze
            }
        }
    }

    @MainActor @Observable
    fileprivate final class Control {
        var expanded = true
        var branchVisible = true
        var phase: ScenePhase = .active
        var preset: ChatMotionPreset = .gentleSqueeze
    }

    @MainActor
    fileprivate final class Recorder {
        weak var boundsView: UIView?
        weak var editor: UITextView?
        var creations = 0
        var appearances = 0
        var disappearances = 0
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(height: 4)
                HanlinAnimatedDisclosure(isExpanded: control.expanded, spacing: 6) {
                    Editor(recorder: recorder).frame(height: 160)
                }
                .onAppear { recorder.appearances += 1 }
                .onDisappear { recorder.disappearances += 1 }
                Marker(recorder: recorder, footer: true).frame(height: 6)
                Spacer(minLength: 0)
            }
            .frame(width: 320, height: 280, alignment: .topLeading)
            .background(Marker(recorder: recorder, footer: false))
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .hanlinChatMotion(control.preset)
            .environment(\.scenePhase, control.phase)
            .environment(\.hanlinActivityBranchVisible, control.branchVisible)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he"))
            .preferredColorScheme(.light)
        }
    }

    private struct Marker: UIViewRepresentable {
        let recorder: Recorder
        let footer: Bool

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = footer ? UIColor(red: 0, green: 1, blue: 0, alpha: 1) : .clear
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            if !footer { recorder.boundsView = view }
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            if !footer { recorder.boundsView = view }
        }
    }

    private struct Editor: UIViewRepresentable {
        let recorder: Recorder

        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
            view.font = .systemFont(ofSize: 18)
            view.text = "שָׁלוֹם — original selected text"
            view.backgroundColor = .white
            recorder.editor = view
            recorder.creations += 1
            return view
        }

        func updateUIView(_ view: UITextView, context: Context) { recorder.editor = view }
    }

    private struct Original {
        let editor: UITextView
        let text: String
        let selection: NSRange
    }

    private struct Sample {
        let image: UIImage
        let footerY: Double
        let capturedAt: ContinuousClock.Instant
        let nativeCaptureSeconds: Double
        let pixelAnalysisSeconds: Double
    }

    private func withHost(_ control: Control,
        operation: @MainActor (Host) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "An actual foreground test-host scene is required")
        let host = Host(control: control, scene: scene)
        defer { host.close() }
        try await operation(host)
    }

    @MainActor
    private final class Host {
        let recorder = Recorder()
        let window: UIWindow
        let container = UIViewController()
        let controller: UIHostingController<Fixture>
        let previousKeyWindow: UIWindow?

        init(control: Control, scene: UIWindowScene) {
            previousKeyWindow = scene.windows.first { $0.isKeyWindow }
            window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
            controller = UIHostingController(rootView: Fixture(control: control, recorder: recorder))
            container.view.backgroundColor = .white
            controller.view.backgroundColor = .white
            window.backgroundColor = .white
            window.rootViewController = container
            window.makeKeyAndVisible()
            attach()
        }

        func attach() {
            guard controller.parent == nil else { return }
            container.addChild(controller)
            controller.beginAppearanceTransition(true, animated: false)
            controller.view.frame = container.view.bounds
            controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.view.addSubview(controller.view)
            controller.didMove(toParent: container)
            controller.endAppearanceTransition()
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
        }

        func detach() {
            guard controller.parent === container else { return }
            controller.willMove(toParent: nil)
            controller.beginAppearanceTransition(false, animated: false)
            controller.view.removeFromSuperview()
            controller.removeFromParent()
            controller.endAppearanceTransition()
        }

        func close() {
            controller.view.endEditing(true)
            detach()
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        func editOriginal() throws -> Original {
            let editor = try #require(recorder.editor)
            try #require(editor.window === window)
            editor.text += "\nעריכה שנשמרת"
            editor.selectedRange = NSRange(location: 2, length: 5)
            return Original(editor: editor, text: editor.text, selection: editor.selectedRange)
        }

        func requireOriginal(_ original: Original, attached: Bool) throws {
            #expect(recorder.editor === original.editor)
            #expect(original.editor.text == original.text)
            #expect(original.editor.selectedRange == original.selection)
            #expect((original.editor.window === window) == attached)
        }

        func waitForDetachedEditor(_ original: Original) async throws {
            try await waitUntil { original.editor.window == nil }
            try requireOriginal(original, attached: false)
        }

        func waitForOpen() async throws -> Sample {
            try await waitUntil { recorder.editor?.window === window && recorder.boundsView?.window === window }
            return try await waitForSample { $0.footerY > 150 }
        }

        func waitUntil(_ predicate: () -> Bool) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            while !predicate() && clock.now < deadline {
                try await Task.sleep(for: .milliseconds(12))
            }
            try #require(predicate(), "The required original native lifetime state was not observed")
        }

        func waitForSample(_ predicate: (Sample) -> Bool) async throws -> Sample {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            var latest: Sample?
            repeat {
                let sample = try await captureAfterNativeCommit()
                latest = sample
                if predicate(sample) { return sample }
            } while clock.now < deadline
            let last = try #require(latest)
            try record(last, name: "missing-native-geometry")
            try #require(predicate(last), "The required rendered disclosure geometry was not observed")
            return last
        }

        func requireStable(_ y: Double, for duration: Duration) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: duration)
            repeat {
                let sample = try capture()
                if abs(sample.footerY - y) > 1 { try record(sample, name: "unexpected-disclosure-replay") }
                try #require(abs(sample.footerY - y) <= 1,
                    "A settled disclosure must not replay a retired transition")
                try await Task.sleep(for: .milliseconds(12))
            } while clock.now < deadline
        }

        func captureAfterNativeCommit() async throws -> Sample {
            // Wait for the next native UI transaction instead of repeatedly
            // rasterizing an unchanged frame while starving the update loop.
            // The original opening/closing observation bounds remain unchanged.
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let link = UIUpdateLink(view: controller.view)
                var completed = false
                let timeout = Task { @MainActor in
                    try await Task.sleep(for: .seconds(1))
                    guard !completed else { return }
                    completed = true
                    link.isEnabled = false
                    continuation.resume(throwing: NativeCommitFailure.unavailable)
                }
                link.addAction(to: .afterCATransactionCommit) { link, _ in
                    guard !completed else { return }
                    completed = true
                    link.isEnabled = false
                    timeout.cancel()
                    continuation.resume()
                }
                link.requiresContinuousUpdates = true
                link.isEnabled = true
            }
            return try capture()
        }

        private enum NativeCommitFailure: Error { case unavailable }

        func capture() throws -> Sample {
            let captureStarted = ProcessInfo.processInfo.systemUptime
            try #require(window.isKeyWindow && !window.isHidden && controller.view.window === window)
            try #require(window.windowScene?.activationState == .foregroundActive)
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let boundsView = try #require(recorder.boundsView)
            try #require(boundsView.window === window)
            let rect = boundsView.convert(boundsView.bounds, to: window).integral
            try #require(rect.width > 0 && rect.height > 0 && window.bounds.contains(rect))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            var complete = false
            // Preserve the same native window/marker oracle while allocating
            // only its measured region, rather than every unrelated iPad pixel.
            let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
                context.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
                complete = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(complete)
            // Capture and analysis diagnostics do not replace the original
            // elapsed-time assertions, which still include all fixture work.
            let capturedAt = ContinuousClock().now
            let capturedUptime = ProcessInfo.processInfo.systemUptime
            let crop = try #require(image.cgImage)
            try #require(crop.width == Int(rect.width) && crop.height == Int(rect.height))
            let width = crop.width, height = crop.height
            var rgba = [UInt8](repeating: 0, count: width * height * 4)
            try rgba.withUnsafeMutableBytes { bytes in
                let context = try #require(CGContext(data: bytes.baseAddress, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(crop, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            }
            // Inspect every original pixel with the same two marker thresholds.
            // One bounded pass avoids closure/allocation overhead in the timed
            // native observation without sampling fewer pixels or easing its bound.
            var rows: [Int] = []
            var anchorRows: [Int] = []
            rgba.withUnsafeBufferPointer { pixels in
                for y in 0..<height {
                    var green = 0, red = 0
                    for x in 0..<width {
                        let i = (y * width + x) * 4
                        let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
                        if r < 40 && g > 220 && b < 40 { green += 1 }
                        if r > 220 && g < 40 && b < 40 { red += 1 }
                    }
                    if green > width * 3 / 4 { rows.append(y) }
                    if red > width * 3 / 4 { anchorRows.append(y) }
                }
            }
            try #require(rows.count >= 3 && rows.count <= 8,
                "The actual native footer must be visible as one bounded green strip")
            if anchorRows.count < 2 || anchorRows.count > 6 {
                if let png = UIImage(cgImage: crop).pngData() {
                    Attachment.record(png, named: "disclosure-missing-native-anchor.png")
                }
                let report: [String: Any] = [
                    "anchorRows": anchorRows, "footerRows": rows,
                    "width": width, "height": height,
                    "actualForegroundScene": window.windowScene?.activationState == .foregroundActive
                ]
                Attachment.record(try JSONSerialization.data(withJSONObject: report,
                    options: [.prettyPrinted, .sortedKeys]), named: "disclosure-missing-native-anchor.json")
            }
            try #require(anchorRows.count >= 2 && anchorRows.count <= 6,
                "The actual native root must expose its independent fixed anchor")
            // Distance between two real strips is independent of bitmap row
            // origin; no assumed Core Graphics vertical orientation is needed.
            let footerY = abs(Double(rows.reduce(0, +)) / Double(rows.count)
                - Double(anchorRows.reduce(0, +)) / Double(anchorRows.count))
            return Sample(image: UIImage(cgImage: crop), footerY: footerY,
                capturedAt: capturedAt, nativeCaptureSeconds: capturedUptime - captureStarted,
                pixelAnalysisSeconds: ProcessInfo.processInfo.systemUptime - capturedUptime)
        }

        func record(_ sample: Sample, name: String) throws {
            let png = try #require(sample.image.pngData())
            Attachment.record(png, named: "disclosure-\(name).png")
            let report: [String: Any] = [
                "name": name, "renderedMarkerDistance": sample.footerY,
                "nativeCaptureSeconds": sample.nativeCaptureSeconds,
                "pixelAnalysisSeconds": sample.pixelAnalysisSeconds,
                "nativeEditorCreations": recorder.creations,
                "appearances": recorder.appearances, "disappearances": recorder.disappearances,
                "actualForegroundScene": window.windowScene?.activationState == .foregroundActive,
                "actualOSReduceMotion": UIAccessibility.isReduceMotionEnabled,
                "actualOSReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                "actualOSVoiceOver": UIAccessibility.isVoiceOverRunning,
                "scope": "Native component geometry/lifetime; no physical, App, spoken AX or energy claim"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "disclosure-\(name).json")
        }
    }
}
#endif
