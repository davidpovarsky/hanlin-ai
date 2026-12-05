#if canImport(UIKit) && canImport(SwiftUI)
import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import HanlinChatUI

/// The public original action row in one foreground UIKit host. Endpoint pixels
/// come from this same mounted row; no replacement layout or animation is used.
/// Standard-system cases do not claim real OS toggles, touch or spoken AX output.
@MainActor
@Suite(.serialized)
struct HanlinMessageActionBarMotionTests {
    @Test(arguments: Interruption.allCases)
    func policyInterruptionSettlesCopyLayoutAndPixels(_ interruption: Interruption) async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let endpoints = try await host.establishEndpoints(for: .copy)
            let original = try host.original()
            for target in [true, false] {
                let began = ContinuousClock().now
                control.state.isCopied = target
                let transient = try await host.waitForTransient(endpoints, began: began)
                interruption.apply(to: control)
                let settled = try await host.captureAfterNativeCommit()
                try #require(began.duration(to: ContinuousClock().now) < .milliseconds(360),
                    "The interrupted frame must precede the original 0.8-second row spring")
                try #require(endpoints.matches(settled, active: target),
                    "The next committed frame must settle the actual icon, feedback text and row layout")
                try await host.requireEndpoint(endpoints, active: target, for: .milliseconds(1600))
                try host.requireOriginal(original, attached: true)

                interruption.restore(control)
                try await host.requireEndpoint(endpoints, active: target, for: .milliseconds(1600))
                try host.requireOriginal(original, attached: true)
                #expect(host.recorder.appearances == 1 && host.recorder.disappearances == 0)
                #expect(control.actions.isEmpty, "Changing presentation policy must not invoke a host action")
                try host.record(transient, name: "\(interruption.rawValue)-copy-\(target)-transient")
                try host.record(settled, name: "\(interruption.rawValue)-copy-\(target)-settled")
            }
        }
    }

    @Test
    func speechFeedbackSettlesAndFutureStateChangesStillAnimate() async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let endpoints = try await host.establishEndpoints(for: .speech)
            let original = try host.original()
            let began = ContinuousClock().now
            control.state.isSpeaking = true
            let transient = try await host.waitForTransient(endpoints, began: began, bound: .milliseconds(120))
            control.preset = .none
            let settled = try await host.captureAfterNativeCommit()
            try #require(began.duration(to: ContinuousClock().now) < .milliseconds(200),
                "The speech scale must be interrupted before its original 0.3-second spring settles")
            try #require(endpoints.matches(settled, active: true))
            try await host.requireEndpoint(endpoints, active: true, for: .milliseconds(700))

            // A fresh state change while disabled is immediately current. Policy
            // re-entry alone must not animate it, but the next actual state edit must.
            control.state.isSpeaking = false
            let disabled = try await host.captureAfterNativeCommit()
            try #require(endpoints.matches(disabled, active: false))
            control.preset = .relaxed
            try await host.requireEndpoint(endpoints, active: false, for: .milliseconds(700))
            let restarted = ContinuousClock().now
            control.state.isSpeaking = true
            let freshTransient = try await host.waitForTransient(endpoints,
                began: restarted, bound: .milliseconds(120))
            _ = try await host.waitForEndpoint(endpoints, active: true)
            try host.requireOriginal(original, attached: true)
            #expect(control.actions.isEmpty)
            try host.record(transient, name: "speech-interrupted")
            try host.record(settled, name: "speech-settled")
            try host.record(freshTransient, name: "speech-fresh-state-still-animates")
        }
    }

    @Test
    func rapidFeedbackReversalPreservesOriginalRowAndEditor() async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let endpoints = try await host.establishEndpoints(for: .copy)
            let original = try host.original()
            control.state.isCopied = true
            _ = try await host.waitForEndpoint(endpoints, active: true)
            let began = ContinuousClock().now
            control.state.isCopied = false
            let removing = try await host.waitForTransient(endpoints, began: began)
            control.state.isCopied = true
            _ = try await host.waitForEndpoint(endpoints, active: true)
            try await host.requireEndpoint(endpoints, active: true, for: .milliseconds(1800))
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.appearances == 1 && host.recorder.disappearances == 0)
            #expect(control.actions.isEmpty)
            try host.record(removing, name: "copy-removal-before-rapid-reversal")
        }
    }

    @Test
    func retainedParentReturnUsesCurrentEndpointWithoutReplay() async throws {
        try requireStandardSystem()
        let control = Control()
        try await withHost(control) { host in
            let endpoints = try await host.establishEndpoints(for: .copy)
            let original = try host.original()
            let began = ContinuousClock().now
            control.state.isCopied = true
            _ = try await host.waitForTransient(endpoints, began: began)
            host.detach()
            try await host.waitUntil { host.recorder.disappearances == 1 }
            try host.requireOriginal(original, attached: false)
            control.state.isCopied = false
            try await Task.sleep(for: .milliseconds(1700))

            let returnedAt = ContinuousClock().now
            host.attach()
            try await host.waitUntil { host.recorder.appearances == 2 }
            let returned = try host.capture()
            try #require(returnedAt.duration(to: ContinuousClock().now) < .milliseconds(200))
            try #require(endpoints.matches(returned, active: false),
                "The same retained parent must immediately render current state without replay")
            try await host.requireEndpoint(endpoints, active: false, for: .milliseconds(1800))
            try host.requireOriginal(original, attached: true)
            #expect(host.recorder.appearances == 2 && host.recorder.disappearances == 1)
            #expect(control.actions.isEmpty)
            try host.record(returned, name: "retained-parent-current-endpoint")
        }
    }

    private func requireStandardSystem() throws {
        try #require(!UIAccessibility.isReduceMotionEnabled
            && !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isVoiceOverRunning,
            "These seven standard invocations require actual accessibility suppression flags OFF")
    }

    enum Interruption: String, CaseIterable {
        case branch, scene, disabledPreset, differentAnimatedPreset

        @MainActor fileprivate func apply(to control: Control) {
            switch self {
            case .branch: control.branchVisible = false
            case .scene: control.phase = .inactive
            case .disabledPreset: control.preset = .none
            case .differentAnimatedPreset: control.preset = .quietFade
            }
        }

        @MainActor fileprivate func restore(_ control: Control) {
            switch self {
            case .branch: control.branchVisible = true
            case .scene: control.phase = .active
            case .disabledPreset, .differentAnimatedPreset: control.preset = .relaxed
            }
        }
    }

    private enum Feedback: Equatable {
        case copy, speech

        @MainActor func set(_ active: Bool, on control: Control) {
            switch self {
            case .copy: control.state.isCopied = active
            case .speech: control.state.isSpeaking = active
            }
        }
    }

    @MainActor @Observable
    fileprivate final class Control {
        var state = HanlinMessageActionState(canSavePersonal: false, isResponding: true) {
            didSet { recordInputChange("state") }
        }
        var branchVisible = true { didSet { recordInputChange("branch") } }
        var phase = ScenePhase.active { didSet { recordInputChange("scene") } }
        var preset = ChatMotionPreset.relaxed { didSet { recordInputChange("preset") } }
        var actions: [String] = []
        @ObservationIgnored var inputChanges: [[String: Any]] = []

        private func recordInputChange(_ field: String) {
            let changedAt = ProcessInfo.processInfo.systemUptime
            guard inputChanges.count < 128 else { return }
            inputChanges.append(["field": field, "changedUptime": changedAt,
                "input": Input(self).report])
        }
    }

    /// An immutable value read by this original fixture body and delivered to
    /// its native marker. Delivery is an input witness, not GPU-frame completion.
    private struct Input {
        let state: HanlinMessageActionState
        let branchVisible: Bool
        let phase: ScenePhase
        let preset: ChatMotionPreset

        @MainActor init(_ control: Control) {
            state = control.state
            branchVisible = control.branchVisible
            phase = control.phase
            preset = control.preset
        }

        // This code is also drawn by SwiftUI in the same fixture body as the
        // original row. A UIKit marker update alone does not witness that frame.
        var renderCode: UInt32 {
            let value = "\(state.isCopied)|\(state.isSpeaking)|\(branchVisible)|\(phase)|\(preset.rawValue)"
            return value.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        }

        var report: [String: Any] {
            ["renderCode": renderCode, "copied": state.isCopied, "copyFeedback": state.copyFeedback,
             "speechPreparing": state.isSpeechPreparing, "speaking": state.isSpeaking,
             "translating": state.isTranslating, "translated": state.isTranslated,
             "personallySaved": state.isPersonallySaved, "canSavePersonal": state.canSavePersonal,
             "responding": state.isResponding, "branchVisible": branchVisible,
             "sceneInput": String(describing: phase), "preset": preset.rawValue]
        }
    }

    private struct DeliveredInput {
        let input: Input
        let sequence: Int
        let uptime: TimeInterval

        var report: [String: Any] {
            ["input": input.report, "sequence": sequence, "deliveredUptime": uptime]
        }
    }

    @MainActor
    private final class Recorder {
        weak var row: UIView?
        weak var raster: UIView?
        weak var witness: UIView?
        weak var editor: UITextView?
        var deliveredInput: DeliveredInput?
        var deliveryCount = 0
        var appearances = 0
        var disappearances = 0
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder

        var body: some View {
            VStack(alignment: .leading, spacing: 16) {
                HanlinMessageActionBar(actions: .init(
                    copy: { control.actions.append("copy") },
                    select: { control.actions.append("select") },
                    speech: { control.actions.append("speech") },
                    savePersonal: { control.actions.append("save-personal") },
                    retry: { control.actions.append("retry") }), state: control.state)
                    .fixedSize()
                    .background(Marker(region: .row, input: Input(control), recorder: recorder))
                    .padding(.top, 8)
                    .frame(width: 320, height: 72, alignment: .topLeading)
                    .background(Marker(region: .raster, input: Input(control), recorder: recorder))
                    .overlay {
                        RenderedInputWitness(code: Input(control).renderCode)
                            .frame(width: 136, height: 4)
                            .background(Marker(region: .witness, input: Input(control), recorder: recorder))
                            // The existing row raster ends at y=72 and the
                            // editor begins at y=88. Use only their spacing;
                            // keep every original raster pixel unchanged.
                            .position(x: 68, y: 80)
                    }
                    .onAppear { recorder.appearances += 1 }
                    .onDisappear { recorder.disappearances += 1 }
                NativeEditor(recorder: recorder).frame(width: 320, height: 72)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .hanlinChatMotion(control.preset)
            .environment(\.hanlinActivityBranchVisible, control.branchVisible)
            .environment(\.scenePhase, control.phase)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.dynamicTypeSize, .large)
            .preferredColorScheme(.light)
        }
    }

    /// A native SwiftUI raster witness outside the original measured action row.
    /// It identifies the first captured frame containing the requested input;
    /// observation never waits for the row pixels to match their endpoint.
    private struct RenderedInputWitness: View {
        let code: UInt32
        var body: some View {
            HStack(spacing: 0) {
                Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(width: 4)
                ForEach(0..<32, id: \.self) { bit in
                    (code & (UInt32(1) << bit) == 0 ? Color.black : Color.white)
                        .frame(width: 4)
                }
                Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 4)
            }
            .environment(\.layoutDirection, .leftToRight)
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private enum Region { case row, raster, witness }

    private struct Marker: UIViewRepresentable {
        let region: Region
        let input: Input
        let recorder: Recorder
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
            case .row:
                recorder.row = view
                recorder.deliveryCount += 1
                recorder.deliveredInput = DeliveredInput(input: input,
                    sequence: recorder.deliveryCount, uptime: ProcessInfo.processInfo.systemUptime)
            case .raster: recorder.raster = view
            case .witness: recorder.witness = view
            }
        }
    }

    private struct NativeEditor: UIViewRepresentable {
        let recorder: Recorder
        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
            view.text = "טיוטה מקורית — original e\u{301}"
            view.font = .systemFont(ofSize: 17)
            view.selectedRange = NSRange(location: 2, length: 4)
            view.isScrollEnabled = false
            recorder.editor = view
            return view
        }
        func updateUIView(_ view: UITextView, context: Context) { recorder.editor = view }
    }

    private struct Original {
        let row: UIView
        let raster: UIView
        let editor: UITextView
        let draftUTF8: [UInt8]
        let selection: NSRange
    }

    private struct CaptureObservation {
        let started: TimeInterval
        let completed: TimeInterval
        let requested: Input
        let deliveredBeforeDraw: DeliveredInput?
        let deliveredAfterDraw: DeliveredInput?
        let rowRectBeforeDraw: CGRect
        let rowRectAfterDraw: CGRect
        let renderedInputCode: UInt32?
        let witnessRect: CGRect
        let nativeCommitUptime: TimeInterval?

        var report: [String: Any] {
            ["captureStartedUptime": started, "captureCompletedUptime": completed,
             "captureDurationSeconds": completed - started, "requestedInputAtStart": requested.report,
             "nativeMarkerBeforeDraw": deliveredBeforeDraw?.report as Any? ?? NSNull(),
             "nativeMarkerAfterDraw": deliveredAfterDraw?.report as Any? ?? NSNull(),
             "rowRectBeforeDraw": NSCoder.string(for: rowRectBeforeDraw),
             "rowRectAfterDraw": NSCoder.string(for: rowRectAfterDraw),
             "renderedInputCode": renderedInputCode as Any? ?? NSNull(),
             "witnessRect": NSCoder.string(for: witnessRect),
             "nativeCommitUptime": nativeCommitUptime as Any? ?? NSNull()]
        }
    }

    private struct Sample {
        let image: UIImage
        let rect: CGRect
        let rowRect: CGRect
        let rgba: [UInt8]
        let observation: CaptureObservation

        static func renderedInputCode(from rgba: [UInt8], width: Int, height: Int) -> UInt32? {
            guard width >= 136, height >= 4 else { return nil }
            // CGImage/context row origins may differ. The two color anchors
            // identify the witness, without assuming a bitmap vertical origin.
            for y in [2, height - 3] {
              for originX in [0, width - 136] {
                func pixel(_ x: Int) -> (UInt8, UInt8, UInt8) {
                    let offset = (y * width + originX + x) * 4
                    return (rgba[offset], rgba[offset + 1], rgba[offset + 2])
                }
                let start = pixel(2), end = pixel(134)
                guard start.2 > 220 && start.0 < 40 && end.0 > 220 && end.2 < 40 else { continue }
                var code: UInt32 = 0
                var complete = true
                for bit in 0..<32 {
                    let p = pixel(6 + 4 * bit)
                    if min(p.0, min(p.1, p.2)) > 240 { code |= UInt32(1) << bit }
                    else if max(p.0, max(p.1, p.2)) >= 15 { complete = false; break }
                }
                if complete { return code }
              }
            }
            return nil
        }

        var inkPixels: Int {
            stride(from: 0, to: rgba.count, by: 4).reduce(0) {
                $0 + (min(rgba[$1], min(rgba[$1 + 1], rgba[$1 + 2])) < 225 ? 1 : 0)
            }
        }

        func difference(from other: Self, offsets: [Int]? = nil) -> Double {
            guard rect == other.rect, rgba.count == other.rgba.count, !rgba.isEmpty else { return .infinity }
            let selected = offsets ?? Array(stride(from: 0, to: rgba.count, by: 4))
            guard !selected.isEmpty else { return .infinity }
            let total = selected.reduce(0.0) { sum, index in
                sum + (0..<3).reduce(0.0) {
                    $0 + abs(Double(rgba[index + $1]) - Double(other.rgba[index + $1]))
                }
            }
            return total / Double(selected.count * 3)
        }
    }

    /// Use only pixels whose change is demonstrated by the two real endpoints;
    /// a large static background cannot dilute the interpolation/settle oracle.
    private struct Endpoints {
        let inactive: Sample
        let active: Sample
        let offsets: [Int]
        let signal: Double

        var tolerance: Double { min(1, signal / 30) }

        func distance(_ sample: Sample, active target: Bool) -> Double {
            sample.difference(from: target ? active : inactive, offsets: offsets)
        }

        func matches(_ sample: Sample, active target: Bool) -> Bool {
            let reference = target ? active : inactive
            let distance = distance(sample, active: target)
            return distance.isFinite && distance <= tolerance
                && abs(sample.rowRect.width - reference.rowRect.width) <= 0.75
                && abs(sample.rowRect.height - reference.rowRect.height) <= 0.75
                && sample.inkPixels > 20
        }
    }

    private func withHost(_ control: Control,
        operation: @MainActor (Host) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "The existing native test host must have an actual foreground scene")
        let host = Host(control: control, scene: scene)
        defer {
            // Serialize evidence only after the original timed operation ends.
            host.recordCaptureTrace()
            host.close()
        }
        do { try await operation(host) }
        catch {
            host.recordLastCaptureAfterFailure()
            throw error
        }
    }

    @MainActor
    private final class Host {
        let control: Control
        let recorder = Recorder()
        let window: UIWindow
        let container = UIViewController()
        let controller: UIHostingController<Fixture>
        let previousKeyWindow: UIWindow?
        private var captureTrace: [CaptureObservation] = []
        private var omittedTraceSamples = 0
        private var lastCapture: Sample?
        private var lastNativeCommitUptime: TimeInterval?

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
            let row = try #require(recorder.row)
            let raster = try #require(recorder.raster)
            let editor = try #require(recorder.editor)
            try #require(row.window === window && raster.window === window && editor.window === window)
            return Original(row: row, raster: raster, editor: editor,
                draftUTF8: Array(editor.text.utf8), selection: editor.selectedRange)
        }

        func requireOriginal(_ original: Original, attached: Bool) throws {
            #expect(recorder.row === original.row && recorder.raster === original.raster)
            #expect(recorder.editor === original.editor)
            #expect(Array(original.editor.text.utf8) == original.draftUTF8)
            #expect(original.editor.selectedRange == original.selection)
            #expect(!control.state.canSavePersonal && control.state.isResponding)
            if attached {
                #expect(controller.parent === container && controller.view.window === window)
                #expect(original.row.window === window && original.raster.window === window
                    && original.editor.window === window)
            } else {
                #expect(controller.parent == nil && controller.view.window == nil)
                #expect(original.row.window == nil && original.raster.window == nil && original.editor.window == nil)
            }
        }

        func establishEndpoints(for feedback: Feedback) async throws -> Endpoints {
            try await waitUntil { recorder.appearances == 1 && recorder.row?.window === window
                && recorder.raster?.window === window && recorder.editor?.window === window }
            control.preset = .none
            feedback.set(false, on: control)
            let inactive = try await waitForStableSample()
            feedback.set(true, on: control)
            let active = try await waitForStableSample()
            try #require(inactive.rect == active.rect && inactive.rgba.count == active.rgba.count)
            for sample in [inactive, active] {
                try #require(sample.observation.renderedInputCode == sample.observation.requested.renderCode,
                    "Endpoint references must contain the requested SwiftUI-rendered input")
            }
            // The witness is captured outside this original raster. Preserve
            // the original all-pixel endpoint mask without excluding any rows.
            let offsets = stride(from: 0, to: inactive.rgba.count, by: 4).filter { index in
                (0..<3).contains { abs(Int(inactive.rgba[index + $0]) - Int(active.rgba[index + $0])) > 12 }
            }
            try #require(offsets.count >= 20, "The actual two endpoints must provide a visible pixel signal")
            let signal = active.difference(from: inactive, offsets: offsets)
            try #require(signal.isFinite && signal > 12)
            if feedback == .copy {
                try #require(active.rowRect.width > inactive.rowRect.width + 12,
                    "The original copied label must actually expand the native action row")
            }
            let endpoints = Endpoints(inactive: inactive, active: active, offsets: offsets, signal: signal)
            feedback.set(false, on: control)
            _ = try await waitForEndpoint(endpoints, active: false)
            control.preset = .relaxed
            try await requireEndpoint(endpoints, active: false, for: .milliseconds(100))
            try record(inactive, name: "\(feedback)-inactive-reference")
            try record(active, name: "\(feedback)-active-reference")
            return endpoints
        }

        func waitForStableSample() async throws -> Sample {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(3))
            var previous = try capture()
            var stable = 0
            repeat {
                try await Task.sleep(for: .milliseconds(30))
                let current = try capture()
                let difference = current.difference(from: previous)
                if difference.isFinite && difference <= 0.05
                    && current.rowRect == previous.rowRect && current.inkPixels > 20 {
                    stable += 1
                    if stable == 4 { return current }
                } else { stable = 0 }
                previous = current
            } while clock.now < deadline
            try record(previous, name: "native-endpoint-did-not-stabilize")
            throw ObservationFailure.noStableEndpoint
        }

        func waitForTransient(_ endpoints: Endpoints, began: ContinuousClock.Instant,
            bound: Duration = .milliseconds(220)) async throws -> Sample {
            let deadline = began.advanced(by: bound)
            let sample = try await waitForSample(before: deadline) { sample in
                let first = endpoints.distance(sample, active: false)
                let second = endpoints.distance(sample, active: true)
                return first.isFinite && second.isFinite
                    && first > endpoints.tolerance * 3 && second > endpoints.tolerance * 3
            }
            try #require(ContinuousClock().now < deadline,
                "A genuine intermediate rendered frame is required before the original spring can finish")
            return sample
        }

        func waitForEndpoint(_ endpoints: Endpoints, active: Bool) async throws -> Sample {
            try await waitForSample { endpoints.matches($0, active: active) }
        }

        func requireEndpoint(_ endpoints: Endpoints, active: Bool, for duration: Duration) async throws {
            let deadline = ContinuousClock().now.advanced(by: duration)
            repeat {
                let sample = try capture()
                if !endpoints.matches(sample, active: active) {
                    try record(sample, name: "unexpected-feedback-replay")
                }
                try #require(endpoints.matches(sample, active: active),
                    "The current endpoint must remain settled across the old animation's deadline")
                try await Task.sleep(for: .milliseconds(12))
            } while ContinuousClock().now < deadline
        }

        func waitUntil(_ predicate: () -> Bool) async throws {
            let deadline = ContinuousClock().now.advanced(by: .seconds(3))
            while !predicate() && ContinuousClock().now < deadline { try await Task.sleep(for: .milliseconds(12)) }
            try #require(predicate(), "The actual native containment/lifecycle condition did not occur")
        }

        func waitForSample(before deadline: ContinuousClock.Instant? = nil,
            _ predicate: (Sample) throws -> Bool) async throws -> Sample {
            let bound = deadline ?? ContinuousClock().now.advanced(by: .seconds(3))
            var last: Sample?
            repeat {
                let sample = try capture()
                last = sample
                if try predicate(sample) { return sample }
                try await Task.sleep(for: .milliseconds(12))
            } while ContinuousClock().now < bound
            if let last { try record(last, name: "required-native-state-failed") }
            throw ObservationFailure.requiredStateMissing
        }

        private enum ObservationFailure: Error { case noStableEndpoint, requiredStateMissing }

        func captureAfterNativeCommit() async throws -> Sample {
            let expected = Input(control).renderCode
            let deadline = ContinuousClock().now.advanced(by: .milliseconds(200))
            repeat {
                // Acquire the first native commit containing the new input.
                // Never wait for the action row to match its expected endpoint.
                // The caller still measures its original input-event deadline.
                try await waitForNativeCommit(before: deadline)
                let sample = try capture()
                if sample.observation.renderedInputCode == expected { return sample }
            } while ContinuousClock().now < deadline
            throw ObservationFailure.requiredStateMissing
        }

        private func waitForNativeCommit(before deadline: ContinuousClock.Instant) async throws {
            let remaining = ContinuousClock().now.duration(to: deadline)
            guard remaining > .zero else { throw ObservationFailure.requiredStateMissing }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let link = UIUpdateLink(view: controller.view)
                var completed = false
                let timeout = Task { @MainActor in
                    try await Task.sleep(for: remaining)
                    guard !completed else { return }
                    completed = true
                    link.isEnabled = false
                    continuation.resume(throwing: ObservationFailure.requiredStateMissing)
                }
                link.addAction(to: .afterCATransactionCommit) { link, _ in
                    guard !completed else { return }
                    completed = true
                    self.lastNativeCommitUptime = ProcessInfo.processInfo.systemUptime
                    link.isEnabled = false
                    timeout.cancel()
                    continuation.resume()
                }
                link.requiresContinuousUpdates = true
                link.isEnabled = true
            }
        }

        func capture() throws -> Sample {
            let started = ProcessInfo.processInfo.systemUptime
            let requested = Input(control)
            try #require(!UIAccessibility.isReduceMotionEnabled
                && !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isVoiceOverRunning)
            try #require(!window.isHidden && window.isKeyWindow && controller.view.window === window)
            try #require(window.windowScene?.activationState == .foregroundActive)
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let row = try #require(recorder.row)
            let raster = try #require(recorder.raster)
            let witness = try #require(recorder.witness)
            try #require(row.window === window && raster.window === window)
            try #require(witness.window === window)
            let windowBounds = window.bounds
            let rasterBounds = raster.convert(raster.bounds, to: window)
            let rowBounds = row.convert(row.bounds, to: window)
            let witnessBounds = witness.convert(witness.bounds, to: window)
            for bounds in [windowBounds, rasterBounds, rowBounds, witnessBounds] {
                try #require([bounds.minX, bounds.minY, bounds.width, bounds.height].allSatisfy { $0.isFinite }
                    && bounds.width > 0 && bounds.height > 0,
                    "Native pixel observation requires finite positive geometry")
            }
            let rect = rasterBounds.integral
            let rowRect = rowBounds.integral
            let witnessRect = witnessBounds.integral
            try #require(rect.width > 0 && rect.height > 0 && rowRect.width > 0 && rowRect.height > 0)
            try #require(windowBounds.contains(rect) && rect.contains(rowRect))
            try #require(windowBounds.contains(witnessRect) && !rect.intersects(witnessRect),
                "The input witness must never overwrite an original observation pixel")
            let captureRect = rect.union(witnessRect).integral
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            var complete = false
            let deliveredBeforeDraw = recorder.deliveredInput
            // Draw once, then keep the full original raster and the separate
            // input witness as independent crops of that same native image.
            let rendered = UIGraphicsImageRenderer(size: captureRect.size, format: format).image { context in
                context.cgContext.translateBy(x: -captureRect.minX, y: -captureRect.minY)
                complete = window.drawHierarchy(in: windowBounds, afterScreenUpdates: true)
            }
            let deliveredAfterDraw = recorder.deliveredInput
            let rowRectAfterDraw = row.convert(row.bounds, to: window).integral
            try #require(rendered.scale == 1)
            let cgImage = try #require(rendered.cgImage)
            let pixelRect = rect.offsetBy(dx: -captureRect.minX, dy: -captureRect.minY).integral
            let pixelBounds = CGRect(x: 0, y: 0, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height))
            try #require([pixelRect.minX, pixelRect.minY, pixelRect.width, pixelRect.height].allSatisfy { $0.isFinite }
                && pixelRect.width > 0 && pixelRect.height > 0 && pixelBounds.contains(pixelRect),
                "The complete native observation region must lie inside the actual image pixel bounds")
            let crop = try #require(cgImage.cropping(to: pixelRect))
            try #require(crop.width == Int(pixelRect.width) && crop.height == Int(pixelRect.height),
                "CGImage must not silently clip the requested native observation region")
            let image = UIImage(cgImage: crop, scale: 1, orientation: .up)
            try #require(complete && image.scale == 1)
            let rgba = try pixelBytes(crop)
            let witnessPixels = witnessRect.offsetBy(dx: -captureRect.minX, dy: -captureRect.minY).integral
            try #require(pixelBounds.contains(witnessPixels))
            let witnessCrop = try #require(cgImage.cropping(to: witnessPixels))
            try #require(witnessCrop.width == Int(witnessPixels.width)
                && witnessCrop.height == Int(witnessPixels.height))
            let witnessRGBA = try pixelBytes(witnessCrop)
            let observation = CaptureObservation(started: started,
                completed: ProcessInfo.processInfo.systemUptime, requested: requested,
                deliveredBeforeDraw: deliveredBeforeDraw, deliveredAfterDraw: deliveredAfterDraw,
                rowRectBeforeDraw: rowRect, rowRectAfterDraw: rowRectAfterDraw,
                renderedInputCode: Sample.renderedInputCode(from: witnessRGBA,
                    width: witnessCrop.width, height: witnessCrop.height),
                witnessRect: witnessRect, nativeCommitUptime: lastNativeCommitUptime)
            let sample = Sample(image: image, rect: rect, rowRect: rowRect, rgba: rgba,
                observation: observation)
            if captureTrace.count < 512 { captureTrace.append(observation) }
            else { omittedTraceSamples += 1 }
            lastCapture = sample
            return sample
        }

        private func pixelBytes(_ image: CGImage) throws -> [UInt8] {
            var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
            try rgba.withUnsafeMutableBytes { storage in
                let context = try #require(CGContext(data: storage.baseAddress,
                    width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0,
                    width: CGFloat(image.width), height: CGFloat(image.height)))
            }
            return rgba
        }

        func recordCaptureTrace() {
            let report: [String: Any] = [
                "scope": "Input delivery, native capture timing and SwiftUI-rendered input witness; endpoint pixels remain the independent oracle",
                "sampleLimit": 512, "samples": captureTrace.map { $0.report },
                "inputChangeLimit": 128, "inputChanges": control.inputChanges,
                "omittedSamples": omittedTraceSamples,
                "capture": "One actual-window image; complete original action-row raster and disjoint input-witness crop"
            ]
            do {
                Attachment.record(try JSONSerialization.data(withJSONObject: report,
                    options: [.prettyPrinted, .sortedKeys]), named: "message-actions-capture-trace.json")
            } catch { Issue.record("Could not encode ActionBar capture diagnostics: \(error)") }
        }

        func recordLastCaptureAfterFailure() {
            // Retain the actual sample used by an immediate failing assertion.
            // If capture itself failed, this is explicitly only the last prior
            // successful sample; do not take a replacement frame during cleanup.
            guard let lastCapture else { return }
            do { try record(lastCapture, name: "last-successful-capture-before-test-failure") }
            catch { Issue.record("Could not preserve ActionBar failure capture: \(error)") }
        }

        func record(_ sample: Sample, name: String) throws {
            Attachment.record(try #require(sample.image.pngData()), named: "message-actions-\(name).png")
            let report: [String: Any] = [
                "name": name, "rect": NSCoder.string(for: sample.rect),
                "rowRect": NSCoder.string(for: sample.rowRect), "inkPixels": sample.inkPixels,
                "imageRegionInWindow": NSCoder.string(for: sample.rect),
                "captureObservation": sample.observation.report,
                "legacyControlFieldsDescribeRecordTime": true,
                "copied": control.state.isCopied, "speaking": control.state.isSpeaking,
                "branchVisible": control.branchVisible, "sceneInput": String(describing: control.phase),
                "preset": control.preset.rawValue, "appearances": recorder.appearances,
                "disappearances": recorder.disappearances, "hostActions": control.actions,
                "actualForegroundScene": window.windowScene?.activationState == .foregroundActive,
                "actualOSReduceMotion": UIAccessibility.isReduceMotionEnabled,
                "actualOSReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                "actualOSVoiceOver": UIAccessibility.isVoiceOverRunning,
                "scope": "Original native row pixels/bounds/adjacent editor; no physical input, spoken AX or OS-toggle claim"
            ]
            Attachment.record(try JSONSerialization.data(withJSONObject: report,
                options: [.prettyPrinted, .sortedKeys]), named: "message-actions-\(name).json")
        }
    }
}
#endif
