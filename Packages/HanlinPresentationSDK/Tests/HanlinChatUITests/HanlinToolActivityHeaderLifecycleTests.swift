#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// Real public live/compact Header surfaces in the original foreground host.
/// The public toolSurface override supplies a measurable background; the Header
/// still owns its layout, crossfade and original TimelineView clock. No private
/// SwiftUI state, replacement animation, synthetic OS flag or timer is used.
/// These five standard invocations require actual accessibility flags OFF.
/// Actual OS-ON, physical input, spoken accessibility and energy remain separate.
@MainActor
@Suite(.serialized)
struct HanlinToolActivityHeaderLifecycleTests {
    @Test(arguments: Interruption.allCases)
    func policyInterruptionSettlesBothHeaderEndpointsWithoutReplay(_ interruption: Interruption) async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let references = try await host.establishOriginalEndpoints()
            let original = try host.original()

            // Both directions must be visibly in flight before policy changes.
            // A normal completed fade cannot satisfy the early-frame oracle.
            for targetIsLive in [true, false] {
                let clock = ContinuousClock()
                let began = clock.now
                control.active = targetIsLive
                let transient = try await host.waitForIntermediate(references, began: began)
                interruption.apply(to: control)
                let settled = try host.capture()
                try #require(began.duration(to: clock.now) < .seconds(Self.fadeDuration * 2 / 3),
                    "The interruption frame arrived after the finite-fade observation bound")
                #expect(references.matches(settled, isLive: targetIsLive),
                    "The next committed native frame must already show the current endpoint")
                try host.requireOriginal(original, attached: true)
                try await host.requireEndpoint(references, isLive: targetIsLive,
                    for: .seconds(Self.fadeDuration * 2), frozenRaster: settled)

                interruption.restore(control)
                // The live TimelineView may resume its original clock. Only the
                // calibrated surface/geometry is static after policy re-entry.
                try await host.requireEndpoint(references, isLive: targetIsLive,
                    for: .seconds(Self.fadeDuration * 2))
                if targetIsLive { try await host.requireLiveClockMovement(references) }
                try host.requireOriginal(original, attached: true)
                #expect(host.recorder.appearances == 1)
                #expect(host.recorder.disappearances == 0)
                try host.record(transient, name: "\(interruption.rawValue)-\(targetIsLive)-transient")
                try host.record(settled, name: "\(interruption.rawValue)-\(targetIsLive)-settled")
            }
        }
    }

    @Test
    func rapidActiveReversalCannotApplyARetiredCompactCompletion() async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let references = try await host.establishOriginalEndpoints()
            let original = try host.original()
            control.active = true
            _ = try await host.waitForEndpoint(references, isLive: true)

            let began = ContinuousClock().now
            control.active = false
            let transient = try await host.waitForIntermediate(references, began: began)
            control.active = true
            let live = try await host.waitForEndpoint(references, isLive: true,
                refusingCompactDuringWait: true)
            // This extends beyond both the retired compact completion and the
            // new finite live transition, without changing the original clock.
            try await host.requireEndpoint(references, isLive: true,
                for: .seconds(Self.fadeDuration * 2))
            try await host.requireLiveClockMovement(references)
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.appearances == 1)
            #expect(host.recorder.disappearances == 0)
            try host.record(transient, name: "rapid-reversal-before")
            try host.record(live, name: "rapid-reversal-live")
        }
    }

    @Test
    func retainedParentReturnSettlesTheCurrentHeaderWithoutReplaying() async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let references = try await host.establishOriginalEndpoints()
            let original = try host.original()
            control.active = true
            _ = try await host.waitForEndpoint(references, isLive: true)
            let began = ContinuousClock().now
            control.active = false
            _ = try await host.waitForIntermediate(references, began: began)

            // Retain the genuine UIHostingController and its native editor;
            // a freshly allocated Header would not test a retired task.
            host.detach()
            try await host.waitUntil { host.recorder.disappearances == 1 }
            try host.requireOriginal(original, attached: false)
            control.active = true
            try await Task.sleep(for: .seconds(Self.fadeDuration * 2))

            let clock = ContinuousClock()
            let returning = clock.now
            host.attach()
            try await host.waitUntil { host.recorder.appearances == 2 }
            let returned = try host.capture()
            try #require(returning.duration(to: clock.now) < .seconds(Self.fadeDuration / 2),
                "The returned Header must be sampled before a new fade could finish")
            #expect(references.matches(returned, isLive: true),
                "Reattaching the same parent must show its current live endpoint immediately")
            try host.requireOriginal(original, attached: true)
            try await host.requireEndpoint(references, isLive: true,
                for: .seconds(Self.fadeDuration * 2))
            try await host.requireLiveClockMovement(references)
            #expect(host.recorder.appearances == 2)
            #expect(host.recorder.disappearances == 1)
            try host.record(returned, name: "retained-parent-current-live")
        }
    }

    private static var fadeDuration: Double {
        ChatMotionConfiguration.forPreset(.gentleSqueeze).resultDuration
    }

    private func requireStandardSystem() throws {
        try #require(!UIAccessibility.isReduceMotionEnabled
            && !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isVoiceOverRunning,
            "This native transition gate requires the actual standard OS configuration")
    }

    enum Interruption: String, CaseIterable {
        case branch, scene, preset

        @MainActor fileprivate func apply(to control: Control) {
            switch self {
            case .branch: control.branchVisible = false
            case .scene: control.phase = .inactive
            case .preset: control.preset = .none
            }
        }

        @MainActor fileprivate func restore(_ control: Control) {
            switch self {
            case .branch: control.branchVisible = true
            case .scene: control.phase = .active
            case .preset: control.preset = .gentleSqueeze
            }
        }
    }

    @MainActor @Observable
    fileprivate final class Control {
        let startedAt = Date()
        var active = true
        var branchVisible = true
        var phase = ScenePhase.active
        var preset = ChatMotionPreset.gentleSqueeze
    }

    @MainActor
    private final class Recorder {
        weak var header: UIView?
        weak var raster: UIView?
        weak var editor: UITextView?
        var deliveredActive: Bool?
        var appearances = 0
        var disappearances = 0
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder

        var body: some View {
            VStack(alignment: .leading, spacing: 16) {
                HanlinToolActivityHeader(title: "Original פעולה", status: "Done", symbol: "terminal",
                    family: .command, isActive: control.active, showsShimmer: false,
                    startedAt: control.startedAt)
                    .frame(width: 320)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Marker(region: .header, active: control.active, recorder: recorder))
                    .frame(height: 72, alignment: .topLeading)
                    .background(Marker(region: .raster, active: control.active, recorder: recorder))
                    .onAppear { recorder.appearances += 1 }
                    .onDisappear { recorder.disappearances += 1 }
                NativeEditor(recorder: recorder).frame(width: 320, height: 72)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .hanlinChatAppearance(.init(toolSurface: Color(red: 1, green: 0, blue: 0)))
            .hanlinChatMotion(control.preset)
            .environment(\.hanlinActivityBranchVisible, control.branchVisible)
            .environment(\.scenePhase, control.phase)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.dynamicTypeSize, .large)
            .preferredColorScheme(.light)
        }
    }

    private enum Region { case header, raster }

    private struct Marker: UIViewRepresentable {
        let region: Region
        let active: Bool
        let recorder: Recorder
        func makeCoordinator() -> Recorder { recorder }
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            register(view)
            return view
        }
        func updateUIView(_ view: UIView, context: Context) { register(view) }
        private func register(_ view: UIView) {
            switch region {
            case .header:
                recorder.header = view
                recorder.deliveredActive = active
            case .raster: recorder.raster = view
            }
        }
    }

    private struct NativeEditor: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
            view.font = .systemFont(ofSize: 18)
            view.text = "Original draft שָׁלוֹם"
            view.selectedRange = NSRange(location: 2, length: 4)
            view.backgroundColor = .white
            recorder.editor = view
            return view
        }
        func updateUIView(_ view: UITextView, context: Context) { recorder.editor = view }
    }

    private struct Original {
        let header: UIView
        let raster: UIView
        let editor: UITextView
        let draftUTF8: [UInt8]
        let selection: NSRange
        let startedAt: Date
    }

    private struct Sample {
        let image: UIImage
        let rect: CGRect
        let headerRect: CGRect
        let surfaceRect: CGRect
        let surfaceSignal: Double
        let rgba: [UInt8]
        let captureStarted: TimeInterval
        let captureCompleted: TimeInterval
        let requestedActive: Bool
        let deliveredActive: Bool?

        var inkPixels: Int {
            stride(from: 0, to: rgba.count, by: 4).reduce(0) {
                $0 + (min(rgba[$1], min(rgba[$1 + 1], rgba[$1 + 2])) < 230 ? 1 : 0)
            }
        }

        func rasterDifference(from other: Self) -> Double {
            guard rect == other.rect, rgba.count == other.rgba.count, !rgba.isEmpty else { return .infinity }
            return zip(rgba, other.rgba).reduce(0.0) {
                $0 + abs(Double($1.0) - Double($1.1))
            } / Double(rgba.count)
        }
    }

    /// Calibrated from actual continuing live frames after the public surface
    /// has settled. Only these demonstrated moving pixels qualify clock freeze;
    /// the large static background cannot dilute the motion measurement.
    private struct ClockProbe {
        let offsets: [Int]
        let demonstratedMovement: Double

        var liveThreshold: Double { max(4, demonstratedMovement / 4) }
        var freezeTolerance: Double { min(1, liveThreshold / 4) }

        func difference(_ first: Sample, _ second: Sample) -> Double {
            guard first.rect == second.rect, first.rgba.count == second.rgba.count,
                  !offsets.isEmpty else { return .infinity }
            let sum = offsets.reduce(0.0) { total, index in
                total + (0..<3).reduce(0.0) {
                    $0 + abs(Double(first.rgba[index + $1]) - Double(second.rgba[index + $1]))
                }
            }
            return sum / Double(offsets.count * 3)
        }

        static func calibrated(_ first: Sample, _ second: Sample) -> Self? {
            guard first.rect == second.rect, first.rgba.count == second.rgba.count else { return nil }
            let offsets = stride(from: 0, to: first.rgba.count, by: 4).filter { index in
                (0..<3).contains {
                    abs(Int(first.rgba[index + $0]) - Int(second.rgba[index + $0])) > 16
                }
            }
            guard offsets.count >= 8 else { return nil }
            let probe = Self(offsets: offsets, demonstratedMovement: 0)
            let movement = probe.difference(first, second)
            guard movement.isFinite && movement >= 8 else { return nil }
            return Self(offsets: offsets, demonstratedMovement: movement)
        }
    }

    private struct Endpoints {
        let compact: Sample
        let live: Sample
        let clockProbe: ClockProbe

        func fraction(_ sample: Sample) -> Double {
            (sample.surfaceSignal - compact.surfaceSignal) / (live.surfaceSignal - compact.surfaceSignal)
        }

        func matches(_ sample: Sample, isLive: Bool) -> Bool {
            let reference = isLive ? live : compact
            return sample.rect == reference.rect && sample.inkPixels > 20
                && abs(sample.headerRect.height - reference.headerRect.height) <= 1
                && abs(sample.surfaceSignal - reference.surfaceSignal) <= 2
        }
    }

    private func withHost(_ control: Control,
        operation: @MainActor (Host) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "An actual foreground native test-host scene is required")
        let host = Host(control: control, scene: scene)
        defer {
            // Encode evidence after the timed operation, including on failure.
            host.recordCaptureTrace()
            host.close()
        }
        try await operation(host)
    }

    @MainActor
    private final class Host {
        let control: Control
        let recorder = Recorder()
        let window: UIWindow
        let container = UIViewController()
        let controller: UIHostingController<Fixture>
        let previousKeyWindow: UIWindow?
        private var captureTrace: [[String: Any]] = []
        private var omittedTraceSamples = 0

        init(control: Control, scene: UIWindowScene) {
            self.control = control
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

        func original() throws -> Original {
            let header = try #require(recorder.header)
            let raster = try #require(recorder.raster)
            let editor = try #require(recorder.editor)
            try #require(header.window === window && raster.window === window && editor.window === window)
            return Original(header: header, raster: raster, editor: editor,
                draftUTF8: Array(editor.text.utf8), selection: editor.selectedRange, startedAt: control.startedAt)
        }

        func requireOriginal(_ original: Original, attached: Bool) throws {
            #expect(recorder.header === original.header && recorder.raster === original.raster)
            #expect(recorder.editor === original.editor)
            #expect(Array(original.editor.text.utf8) == original.draftUTF8)
            #expect(original.editor.selectedRange == original.selection)
            #expect(control.startedAt == original.startedAt)
            if attached {
                #expect(controller.parent === container && controller.view.window === window)
                #expect(original.header.window === window && original.raster.window === window
                    && original.editor.window === window)
            } else {
                #expect(controller.parent == nil && controller.view.window == nil)
                #expect(original.header.window == nil && original.raster.window == nil && original.editor.window == nil)
            }
        }

        func establishOriginalEndpoints() async throws -> Endpoints {
            let live = try await waitForSample { $0.surfaceSignal > 240 && $0.inkPixels > 20 }
            let clockProbe = try await calibrateLiveClock(from: live)
            control.active = false
            let compact = try await waitForSample {
                $0.surfaceSignal <= 2 && $0.inkPixels > 20 && $0.headerRect.height < live.headerRect.height - 1
            }
            try #require(live.surfaceSignal - compact.surfaceSignal > 200,
                "The actual public Header background must provide a strong native calibration")
            let references = Endpoints(compact: compact, live: live, clockProbe: clockProbe)
            try await requireEndpoint(references, isLive: false, for: .milliseconds(80))
            try record(live, name: "original-live-reference")
            try record(compact, name: "original-compact-reference")
            return references
        }

        private func calibrateLiveClock(from live: Sample) async throws -> ClockProbe {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            var previous = live
            repeat {
                try await Task.sleep(for: .milliseconds(80))
                let current = try capture()
                try #require(abs(current.surfaceSignal - live.surfaceSignal) <= 2
                    && current.headerRect == live.headerRect,
                    "Clock calibration requires the actual settled live Header")
                if let probe = ClockProbe.calibrated(previous, current) {
                    // A second positive movement on the same pixels rejects a
                    // one-time first-frame layout/appearance change as a clock.
                    try await Task.sleep(for: .milliseconds(80))
                    let confirmation = try capture()
                    try #require(abs(confirmation.surfaceSignal - live.surfaceSignal) <= 2
                        && confirmation.headerRect == live.headerRect)
                    let movement = probe.difference(current, confirmation)
                    if movement.isFinite && movement >= probe.liveThreshold {
                        try recordClock(probe, observedMovement: movement, name: "enabled-clock-calibration")
                        return probe
                    }
                    previous = confirmation
                } else { previous = current }
            } while clock.now < deadline
            try record(previous, name: "enabled-clock-did-not-move")
            throw ClockObservationFailure.noContinuingMovement
        }

        func requireLiveClockMovement(_ references: Endpoints) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            var previous = try capture()
            try #require(references.matches(previous, isLive: true))
            var movement = 0.0
            repeat {
                try await Task.sleep(for: .milliseconds(80))
                let current = try capture()
                try #require(references.matches(current, isLive: true),
                    "Clock re-entry must not replay the settled Header transition")
                movement = references.clockProbe.difference(previous, current)
                if movement.isFinite && movement >= references.clockProbe.liveThreshold {
                    try recordClock(references.clockProbe, observedMovement: movement, name: "enabled-clock-resumed")
                    return
                }
                previous = current
            } while clock.now < deadline
            try record(previous, name: "enabled-clock-did-not-resume")
            try #require(movement.isFinite && movement >= references.clockProbe.liveThreshold,
                "The same demonstrated native clock pixels must move again after live re-entry")
        }

        private enum ClockObservationFailure: Error { case noContinuingMovement }

        private func recordClock(_ probe: ClockProbe, observedMovement: Double, name: String) throws {
            let report: [String: Any] = [
                "name": name, "selectedByteOffsets": probe.offsets,
                "movingPixelCount": probe.offsets.count,
                "calibrationMovement": probe.demonstratedMovement,
                "observedMovement": observedMovement,
                "requiredLiveMovement": probe.liveThreshold,
                "maximumFrozenMovement": probe.freezeTolerance,
                "source": "Actual original Header live frames; no replacement clock or animation"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "tool-header-\(name).json")
        }

        func waitForIntermediate(_ references: Endpoints, began: ContinuousClock.Instant) async throws -> Sample {
            let deadline = began.advanced(by: .seconds(HanlinToolActivityHeaderLifecycleTests.fadeDuration / 3))
            let sample = try await waitForSample(before: deadline) {
                let fraction = references.fraction($0)
                return fraction > 0.05 && fraction < 0.95
            }
            try #require(ContinuousClock().now < deadline,
                "A real intermediate Header frame is required before one third of the original fade duration")
            return sample
        }

        func waitForEndpoint(_ references: Endpoints, isLive: Bool,
            refusingCompactDuringWait: Bool = false) async throws -> Sample {
            try await waitForSample { sample in
                if refusingCompactDuringWait {
                    try #require(references.fraction(sample) > 0.01,
                        "A retired compact completion must not remove the reactivated live Header")
                }
                return references.matches(sample, isLive: isLive)
            }
        }

        func waitUntil(_ predicate: () -> Bool) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            while !predicate() && clock.now < deadline { try await Task.sleep(for: .milliseconds(12)) }
            try #require(predicate(), "The original native containment/lifecycle condition did not occur")
        }

        func waitForSample(before deadline: ContinuousClock.Instant? = nil,
            _ predicate: (Sample) throws -> Bool) async throws -> Sample {
            let clock = ContinuousClock()
            let bound = deadline ?? clock.now.advanced(by: .seconds(3))
            var last: Sample?
            repeat {
                if recorder.header?.window === window && recorder.raster?.window === window {
                    let sample = try capture()
                    last = sample
                    if try predicate(sample) { return sample }
                }
                // Timed reversal observes a 100 ms slice of the actual fade.
                // Yield promptly between captures so polling does not skip its
                // earliest intermediate frame; the original bound is unchanged.
                try await Task.sleep(for: .milliseconds(deadline == nil ? 12 : 1))
            } while clock.now < bound
            if let last { try record(last, name: "required-native-state-failed") }
            let sample = try #require(last, "The actual Header did not mount in its native window")
            try #require(try predicate(sample), "The actual Header did not reach the required visual state")
            return sample
        }

        func requireEndpoint(_ references: Endpoints, isLive: Bool, for duration: Duration,
            frozenRaster: Sample? = nil) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: duration)
            repeat {
                let sample = try capture()
                let endpointMatches = references.matches(sample, isLive: isLive)
                let frozenMatches = frozenRaster.map { sample.rasterDifference(from: $0) <= 1 } ?? true
                let clockFrozenMatches = !isLive || (frozenRaster.map {
                    references.clockProbe.difference($0, sample) <= references.clockProbe.freezeTolerance
                } ?? true)
                if !endpointMatches || !frozenMatches || !clockFrozenMatches {
                    try record(sample, name: "unexpected-header-replay")
                }
                try #require(endpointMatches, "The current Header endpoint must remain settled across the retired deadline")
                try #require(frozenMatches, "The actual policy-suppressed Header clock/raster must remain frozen")
                try #require(clockFrozenMatches,
                    "The demonstrated moving native clock pixels must freeze under the actual policy gate")
                try await Task.sleep(for: .milliseconds(12))
            } while clock.now < deadline
        }

        func capture() throws -> Sample {
            let captureStarted = ProcessInfo.processInfo.systemUptime
            try #require(!UIAccessibility.isReduceMotionEnabled
                && !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isVoiceOverRunning)
            try #require(!window.isHidden && window.isKeyWindow && controller.view.window === window)
            try #require(window.windowScene?.activationState == .foregroundActive)
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let header = try #require(recorder.header)
            let raster = try #require(recorder.raster)
            try #require(header.window === window && raster.window === window)
            let rect = raster.convert(raster.bounds, to: window).integral
            let headerRect = header.convert(header.bounds, to: window).integral
            try #require(rect.width > 0 && rect.height > 0 && headerRect.width > 0 && headerRect.height > 0)
            try #require(window.bounds.contains(rect) && rect.contains(headerRect))
            // Measured central top background band, away from title/pulse ink.
            // Both endpoints are independently calibrated in the actual Header.
            let surfaceRect = CGRect(x: headerRect.minX + headerRect.width * 0.35,
                y: headerRect.minY + headerRect.height * 0.06,
                width: headerRect.width * 0.30, height: headerRect.height * 0.04).integral
            try #require(surfaceRect.width > 0 && surfaceRect.height > 0 && headerRect.contains(surfaceRect))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            var complete = false
            // Draw the same actual native window at the same scale, clipped to
            // the measured 320x72 raster. The original early-frame budget stays
            // 100ms; unrelated iPad pixels need not be allocated for its oracle.
            let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
                context.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
                complete = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(complete)
            let cgImage = try #require(image.cgImage)
            let localRect = CGRect(origin: .zero, size: rect.size)
            let localSurfaceRect = surfaceRect.offsetBy(dx: -rect.minX, dy: -rect.minY)
            try #require(cgImage.width == Int(rect.width) && cgImage.height == Int(rect.height))
            try #require(localRect.contains(localSurfaceRect))
            let rgba = try pixels(cgImage, in: localRect)
            let band = try pixels(cgImage, in: localSurfaceRect)
            let signal = stride(from: 0, to: band.count, by: 4).reduce(0.0) {
                $0 + Double(max(0, Int(band[$1]) - max(Int(band[$1 + 1]), Int(band[$1 + 2]))))
            } / Double(band.count / 4)
            let sample = Sample(image: image, rect: rect, headerRect: headerRect,
                surfaceRect: surfaceRect, surfaceSignal: signal, rgba: rgba,
                captureStarted: captureStarted, captureCompleted: ProcessInfo.processInfo.systemUptime,
                requestedActive: control.active, deliveredActive: recorder.deliveredActive)
            if captureTrace.count < 512 {
                captureTrace.append([
                    "captureStartedUptime": sample.captureStarted,
                    "captureCompletedUptime": sample.captureCompleted,
                    "captureDurationSeconds": sample.captureCompleted - sample.captureStarted,
                    "requestedActive": sample.requestedActive,
                    "deliveredActive": sample.deliveredActive as Any? ?? NSNull(),
                    "headerRect": NSCoder.string(for: sample.headerRect),
                    "surfaceSignal": sample.surfaceSignal
                ])
            } else { omittedTraceSamples += 1 }
            return sample
        }

        func recordCaptureTrace() {
            let report: [String: Any] = [
                "source": "Same actual window hierarchy clipped to original Header raster; caller input observed by original native marker update, not animation state",
                "samples": captureTrace, "omittedSamples": omittedTraceSamples,
                "originalFadeDurationSeconds": HanlinToolActivityHeaderLifecycleTests.fadeDuration,
                "originalIntermediateBoundSeconds": HanlinToolActivityHeaderLifecycleTests.fadeDuration / 3
            ]
            do {
                Attachment.record(try JSONSerialization.data(withJSONObject: report,
                    options: [.prettyPrinted, .sortedKeys]), named: "tool-header-native-capture-trace.json")
            } catch {
                Issue.record("Could not encode actual Header capture evidence: \(error)")
            }
        }

        private func pixels(_ image: CGImage, in rect: CGRect) throws -> [UInt8] {
            let crop = try #require(image.cropping(to: rect))
            var bytes = [UInt8](repeating: 0, count: crop.width * crop.height * 4)
            try bytes.withUnsafeMutableBytes { storage in
                let context = try #require(CGContext(data: storage.baseAddress,
                    width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(crop, in: CGRect(x: 0, y: 0,
                    width: CGFloat(crop.width), height: CGFloat(crop.height)))
            }
            return bytes
        }

        func record(_ sample: Sample, name: String) throws {
            Attachment.record(try #require(sample.image.pngData()), named: "tool-header-\(name).png")
            let report: [String: Any] = [
                "name": name, "rect": NSCoder.string(for: sample.rect),
                "headerRect": NSCoder.string(for: sample.headerRect),
                "surfaceRect": NSCoder.string(for: sample.surfaceRect),
                "surfaceSignal": sample.surfaceSignal, "inkPixels": sample.inkPixels,
                "imageRegionInWindow": NSCoder.string(for: sample.rect),
                "captureStartedUptime": sample.captureStarted,
                "captureCompletedUptime": sample.captureCompleted,
                "captureDurationSeconds": sample.captureCompleted - sample.captureStarted,
                "requestedActiveAtCapture": sample.requestedActive,
                "deliveredActiveAtCapture": sample.deliveredActive as Any? ?? NSNull(),
                "active": control.active, "branchVisible": control.branchVisible,
                "scenePhaseInput": String(describing: control.phase), "preset": control.preset.rawValue,
                "originalCallerStartedAt": control.startedAt.timeIntervalSinceReferenceDate,
                "appearances": recorder.appearances, "disappearances": recorder.disappearances,
                "actualForegroundScene": window.windowScene?.activationState == .foregroundActive,
                "actualOSReduceMotion": UIAccessibility.isReduceMotionEnabled,
                "actualOSReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                "actualOSVoiceOver": UIAccessibility.isVoiceOverRunning,
                "scope": "Public Header/native pixels/adjacent editor; no physical touch, spoken AX, live OS toggle or energy claim"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "tool-header-\(name).json")
        }
    }
}
#endif
