#if canImport(UIKit) && canImport(SwiftUI)
import Observation
import SwiftUI
import Testing
import UIKit
@testable import HanlinChatUI

@Suite(.serialized)
@MainActor
struct HanlinScrollMotionVisibilityTests {
    @Test func retainedRowSuspendsAndResumesFromActualViewport() async throws {
        let host = try Host(rowHeight: 80)
        var diagnosticStage = "initial-visible"
        defer {
            print("HANLIN_VIEWPORT_DIAGNOSTIC stage=\(diagnosticStage) visible=\(String(describing: host.recorder.visible)) intersects=\(host.sampleIntersectsViewport) frame=\(String(describing: host.recorder.frame)) window=\(host.window.bounds) appearances=\(host.recorder.appearances) target=\(host.control.target)")
            host.close()
        }
        try await waitUntil { host.recorder.visible == true && host.sampleIntersectsViewport }
        let appearances = host.recorder.appearances
        diagnosticStage = "offscreen-after-scroll"
        host.control.target = "end"
        try await waitUntil { host.recorder.visible == false && !host.sampleIntersectsViewport }
        #expect(host.recorder.appearances == appearances)
        diagnosticStage = "visible-after-return"
        host.control.target = "sample"
        try await waitUntil { host.recorder.visible == true && host.sampleIntersectsViewport }
        #expect(host.recorder.appearances == appearances)
    }

    @Test func rowTallerThanViewportStillAnimatesVisiblePortion() async throws {
        let host = try Host(rowHeight: 48_000)
        defer { host.close() }
        try await waitUntil { host.recorder.visible == true && host.sampleIntersectsViewport }
        let frame = try #require(host.recorder.frame)
        #expect(frame.height > host.window.bounds.height * 20)
        // A 50% threshold can never be satisfied by this retained long answer.
        #expect(frame.intersection(host.window.bounds).height / frame.height < 0.05)
    }

    @Test func scrollVisibilityCannotOverrideCollapsedParent() async throws {
        let host = try Host(rowHeight: 80, branchVisible: false)
        defer { host.close() }
        try await waitUntil { host.recorder.visible == false && host.sampleIntersectsViewport }
        host.control.branchVisible = true
        try await waitUntil { host.recorder.visible == true }
        host.control.branchVisible = false
        try await waitUntil { host.recorder.visible == false }
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !predicate() && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(40))
        }
        try #require(predicate(), "The original SwiftUI scroll viewport did not reach the required state")
    }

    @Observable
    fileprivate final class Control {
        let rowHeight: CGFloat
        var branchVisible: Bool
        var target = "sample"
        init(rowHeight: CGFloat, branchVisible: Bool) {
            self.rowHeight = rowHeight
            self.branchVisible = branchVisible
        }
    }

    private final class Recorder {
        var visible: Bool?
        var appearances = 0
        var frame: CGRect?
    }

    private struct Probe: View {
        let recorder: Recorder
        @Environment(\.hanlinActivityBranchVisible) private var visible
        var body: some View {
            Text("Activity · פעילות")
                .onAppear {
                    recorder.appearances += 1
                    recorder.visible = visible
                }
                .onChange(of: visible) { _, value in recorder.visible = value }
        }
    }

    private struct Fixture: View {
        let control: Control
        let recorder: Recorder
        var body: some View {
            ScrollViewReader { proxy in
                ScrollView {
                    // Eager content intentionally remains mounted outside the
                    // viewport, proving appearance alone is not the authority.
                    VStack(spacing: 0) {
                        Probe(recorder: recorder)
                            .frame(maxWidth: .infinity)
                            .frame(height: control.rowHeight)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                recorder.frame = $0
                            }
                            .hanlinMotionInScrollViewport()
                            .id("sample")
                        Color.clear.frame(height: 2_000)
                        Color.clear.frame(height: 2).id("end")
                    }
                }
                .environment(\.hanlinActivityBranchVisible, control.branchVisible)
                .onChange(of: control.target) { _, target in
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
    }

    @MainActor
    private final class Host {
        let window: UIWindow
        let control: Control
        let recorder = Recorder()
        private let previousKeyWindow: UIWindow?

        init(rowHeight: CGFloat, branchVisible: Bool = true) throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive })
            previousKeyWindow = scene.windows.first(where: { $0.isKeyWindow })
            control = Control(rowHeight: rowHeight, branchVisible: branchVisible)
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
            let controller = UIHostingController(rootView: Fixture(control: control, recorder: recorder))
            controller.safeAreaRegions = []
            window.rootViewController = controller
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            controller.view.layoutIfNeeded()
        }

        var sampleIntersectsViewport: Bool {
            guard let frame = recorder.frame else { return false }
            return !frame.intersection(window.bounds).isEmpty
        }

        func close() {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
    }
}
#endif
