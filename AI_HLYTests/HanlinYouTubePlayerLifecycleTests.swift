#if canImport(UIKit) && canImport(WebKit)
import Foundation
import HanlinA2UI
import Observation
import SwiftUI
import Testing
import UIKit
import WebKit

@MainActor
@Suite("Original YouTube player lifetime", .serialized, .timeLimit(.minutes(1)))
struct HanlinYouTubePlayerLifecycleTests {
    @Test("Two original players retire independently and require a fresh request after replacement or reappearance")
    func originalPlayersRetireIndependentlyAndRequireFreshRequests() async throws {
        let video = try #require(HanlinYouTubeVideo(id: "M7lc1UVf-VE"))
        let replacement = try #require(HanlinYouTubeVideo(id: "aqz-KE-bpKQ"))
        _ = try #require(HanlinYouTubeDocument.origin(bundleID: Bundle.main.bundleIdentifier),
            "The actual original host must provide the player with an admitted bundle identity")
        let control = YouTubeLifecycleControl(video: video)
        let recorder = YouTubeLifecycleRecorder()

        try await withOriginalYouTubePlayers(control, recorder: recorder) { host in
            try await youTubeLifecycleWait {
                youTubeLoadButtons(in: host.view).count == 2 && recorder.appearances == 1
                    && recorder.editor != nil
            }
            #expect(youTubeWebViews(in: host.view).isEmpty,
                "Mounting the two original players must not create WebKit before an explicit request")
            let originalEditor = try #require(recorder.editor)

            // These activate the shipping controls, never their stored actions or
            // the private coordinator. No external iframe-ready signal is awaited.
            try activateYouTubeLoad(at: 0, expectedCount: 2, in: host.view)
            try await youTubeLifecycleWait { youTubeWebViews(in: host.view).count == 1 }
            let first = try #require(youTubeWebViews(in: host.view).first)
            try #require(first.navigationDelegate != nil)
            try await requireOriginalYouTubeDocument(first)

            try await youTubeLifecycleWait { youTubeLoadButtons(in: host.view).count == 1 }
            try activateYouTubeLoad(at: 0, expectedCount: 1, in: host.view)
            try await youTubeLifecycleWait { youTubeWebViews(in: host.view).count == 2 }
            let secondCandidate = youTubeWebViews(in: host.view).first { $0 !== first }
            let second = try #require(secondCandidate)
            try await requireOriginalYouTubeDocument(second)
            try requireCurrentYouTubePlayers(first, second, in: host.view)
            try #require(first !== second && first.navigationDelegate != nil && second.navigationDelegate != nil)

            control.firstEnabled = false
            try await youTubeLifecycleWait {
                let current = youTubeWebViews(in: host.view)
                return current.count == 1 && current.first === second && first.navigationDelegate == nil
                    && youTubeLoadButtons(in: host.view, enabled: false).count == 1
            }
            #expect(second.navigationDelegate != nil)
            #expect(youTubeLoadButtons(in: host.view).isEmpty,
                "The retired first player must present a disabled request control")
            #expect(recorder.appearances == 1 && recorder.disappearances == 0)

            control.firstEnabled = true
            try await youTubeLifecycleWait {
                youTubeLoadButtons(in: host.view).count == 1
                    && originalEditor.accessibilityValue == youTubeLifecycleIdentity(control)
            }
            #expect(youTubeWebViews(in: host.view).count == 1 && youTubeWebViews(in: host.view).first === second,
                "Enabling the original first view must not reuse its retired request")
            try activateYouTubeLoad(at: 0, expectedCount: 1, in: host.view)
            try await youTubeLifecycleWait { youTubeWebViews(in: host.view).count == 2 }
            let restartedCandidate = youTubeWebViews(in: host.view).first { $0 !== second }
            let restartedFirst = try #require(restartedCandidate)
            try await requireOriginalYouTubeDocument(restartedFirst)
            try requireCurrentYouTubePlayers(restartedFirst, second, in: host.view)
            #expect(restartedFirst !== first && restartedFirst !== second)
            #expect(first.navigationDelegate == nil && second.navigationDelegate != nil)

            // Only the first source changes. Its public .id(video.id) boundary
            // must retire the actual old WebKit instance before another request.
            control.firstVideo = replacement
            try await youTubeLifecycleWait {
                let current = youTubeWebViews(in: host.view)
                return current.count == 1 && current.first === second
                    && restartedFirst.navigationDelegate == nil
                    && youTubeLoadButtons(in: host.view).count == 1
                    && originalEditor.accessibilityValue == youTubeLifecycleIdentity(control)
            }
            #expect(second.navigationDelegate != nil)
            #expect(recorder.appearances == 1 && recorder.disappearances == 0,
                "Changing one source must not replace the two-player parent")
            #expect(recorder.editor === originalEditor && originalEditor.text == "Original retained draft")

            control.visible = false
            try await youTubeLifecycleWait {
                recorder.disappearances == 1 && youTubeWebViews(in: host.view).isEmpty
                    && second.navigationDelegate == nil
            }
            control.visible = true
            try await youTubeLifecycleWait {
                recorder.appearances == 2 && youTubeLoadButtons(in: host.view).count == 2
                    && originalEditor.accessibilityValue == youTubeLifecycleIdentity(control)
            }
            #expect(youTubeWebViews(in: host.view).isEmpty,
                "Reappearing with the same current sources must require two fresh user requests")
            #expect(recorder.editor === originalEditor && originalEditor.text == "Original retained draft")

            control.visible = false
            try await youTubeLifecycleWait {
                recorder.disappearances == 2 && youTubeWebViews(in: host.view).isEmpty
            }
            // Retain the actual three native objects through retirement and
            // inspect only their local documents. This does not assert external
            // YouTube playback, fullscreen, network readiness or OS backgrounding.
            for retired in [first, restartedFirst, second] {
                try await requireRetiredYouTubeDocument(retired)
            }
        }
    }
}

@MainActor @Observable
private final class YouTubeLifecycleControl {
    var firstVideo: HanlinYouTubeVideo
    let secondVideo: HanlinYouTubeVideo
    var firstEnabled = true
    var visible = true
    init(video: HanlinYouTubeVideo) { firstVideo = video; secondVideo = video }
}

@MainActor
private final class YouTubeLifecycleRecorder {
    weak var editor: UITextView?
    var appearances = 0
    var disappearances = 0
}

@MainActor
private struct YouTubeLifecycleParent: View {
    let control: YouTubeLifecycleControl
    let recorder: YouTubeLifecycleRecorder

    var body: some View {
        VStack(spacing: 12) {
            if control.visible {
                VStack(spacing: 12) {
                    HanlinYouTubePlayerView(video: control.firstVideo)
                        .disabled(!control.firstEnabled)
                    HanlinYouTubePlayerView(video: control.secondVideo)
                }
                .frame(width: 380)
                // The host below first requires a real foreground scene. This
                // is component environment delivery, not an OS lifecycle probe.
                .environment(\.scenePhase, .active)
                .onAppear { recorder.appearances += 1 }
                .onDisappear { recorder.disappearances += 1 }
            }
            YouTubeLifecycleEditor(recorder: recorder, identity: youTubeLifecycleIdentity(control))
                .frame(width: 300, height: 60)
        }
    }
}

@MainActor
private struct YouTubeLifecycleEditor: UIViewRepresentable {
    let recorder: YouTubeLifecycleRecorder
    let identity: String
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.text = "Original retained draft"
        view.accessibilityValue = identity
        recorder.editor = view
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        view.accessibilityValue = identity
        recorder.editor = view
    }
}

@MainActor
private func youTubeLifecycleIdentity(_ control: YouTubeLifecycleControl) -> String {
    "\(control.firstVideo.id)|\(control.secondVideo.id)|\(control.firstEnabled)|\(control.visible)"
}

@MainActor
private func withOriginalYouTubePlayers(_ control: YouTubeLifecycleControl,
    recorder: YouTubeLifecycleRecorder,
    operation: @MainActor (UIHostingController<YouTubeLifecycleParent>) async throws -> Void) async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive },
        "The original native test host must supply a foreground scene")
    let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
    let window = UIWindow(windowScene: scene)
    let host = UIHostingController(rootView: YouTubeLifecycleParent(control: control, recorder: recorder))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.loadViewIfNeeded()
    host.view.layoutIfNeeded()
    defer {
        control.visible = false
        host.view.endEditing(true)
        window.isHidden = true
        window.rootViewController = nil
        previousKeyWindow?.makeKey()
    }
    try #require(window.isKeyWindow && !window.isHidden && window.bounds.width >= 380
        && host.view.window === window)
    try await operation(host)
}

@MainActor
private func youTubeLifecycleWait(_ condition: @MainActor () -> Bool) async throws {
    let clock = ContinuousClock(), deadline = clock.now.advanced(by: .seconds(3))
    while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(condition(), "The original player did not reach the required local native lifecycle state")
}

@MainActor
private func youTubeWebViews(in root: UIView) -> [WKWebView] {
    var result: [WKWebView] = []
    func visit(_ view: UIView) {
        if let webView = view as? WKWebView { result.append(webView) }
        for child in view.subviews { visit(child) }
    }
    visit(root)
    return result
}

@MainActor
private func requireCurrentYouTubePlayers(_ first: WKWebView, _ second: WKWebView, in root: UIView) throws {
    let current = youTubeWebViews(in: root)
    let containsFirst = current.contains { $0 === first }
    let containsSecond = current.contains { $0 === second }
    try #require(current.count == 2 && containsFirst && containsSecond
        && first.navigationDelegate != nil && second.navigationDelegate != nil,
        "Both actual players must still be current before attributing retirement to the next local action")
}

@MainActor
private func activateYouTubeLoad(at index: Int, expectedCount: Int, in view: UIView) throws {
    let buttons = youTubeLoadButtons(in: view)
    try #require(buttons.count == expectedCount && buttons.indices.contains(index))
    let frames = buttons.map(\.accessibilityFrame)
    try #require(frames.allSatisfy {
        $0.minX.isFinite && $0.minY.isFinite && $0.width.isFinite && $0.height.isFinite
            && $0.width > 0 && $0.height > 0
    })
    if expectedCount == 2 { try #require(frames[0].minY < frames[1].minY) }
    try #require(buttons[index].accessibilityActivate(),
        "The actual shipping YouTube request control must accept native activation")
    // This synchronous helper releases the control objects before any retirement.
}

/// The same public AX traversal used by the original mounted media fixtures.
@MainActor
private func youTubeLoadButtons(in root: UIView, enabled: Bool = true) -> [NSObject] {
    var visited: Set<ObjectIdentifier> = [], result: [NSObject] = []
    func visit(_ object: NSObject) {
        guard visited.insert(ObjectIdentifier(object)).inserted else { return }
        if (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier == "hanlin-youtube-load",
           object.accessibilityTraits.contains(.button),
           object.accessibilityTraits.contains(.notEnabled) != enabled {
            result.append(object)
        }
        if let view = object as? UIView { for child in view.subviews { visit(child) } }
        for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
            if let child = child as? NSObject { visit(child) }
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let child = object.accessibilityElement(at: index) as? NSObject { visit(child) }
            }
        }
    }
    visit(root)
    return result.sorted { $0.accessibilityFrame.minY < $1.accessibilityFrame.minY }
}

@MainActor
private final class YouTubeDocumentProbe {
    var completed = false
    var matches = false
    var failure: String?
}

@MainActor
private func requireOriginalYouTubeDocument(_ webView: WKWebView) async throws {
    let clock = ContinuousClock(), deadline = clock.now.advanced(by: .seconds(3))
    var last = YouTubeDocumentProbe()
    repeat {
        try #require(webView.navigationDelegate != nil)
        let probe = YouTubeDocumentProbe()
        // The original inline document installs these before the external API
        // becomes ready. This is a positive local-document witness, not playback.
        webView.evaluateJavaScript("""
            Boolean(document.getElementById('player') &&
              typeof window.hanlinStopYouTube === 'function' &&
              window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hanlinYouTube)
            """) { value, error in
                probe.matches = (value as? Bool) == true
                probe.failure = error.map { String(describing: $0) }
                probe.completed = true
            }
        while !probe.completed, clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(probe.completed, "The original local document probe must complete within its deadline")
        last = probe
        if probe.failure == nil && probe.matches {
            try #require(webView.navigationDelegate != nil)
            return
        }
        if clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    } while clock.now < deadline
    try #require(last.failure == nil && last.matches,
        "The actual original document, stop function and message handler must be installed before retirement")
}

@MainActor
private func requireRetiredYouTubeDocument(_ webView: WKWebView) async throws {
    try await youTubeLifecycleWait { webView.navigationDelegate == nil && !webView.isLoading }
    let probe = YouTubeDocumentProbe()
    // Read-only inspection of the actual retained, dismantled WKWebView; no
    // injected player, callback, navigation or document mutation is involved.
    webView.evaluateJavaScript("""
        Boolean(document.body && document.body.childElementCount === 0 &&
          document.body.textContent.trim() === '' && document.scripts.length === 0 &&
          !document.getElementById('player') && typeof window.hanlinStopYouTube === 'undefined' &&
          !(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hanlinYouTube))
        """) { value, error in
            probe.matches = (value as? Bool) == true
            probe.failure = error.map { String(describing: $0) }
            probe.completed = true
        }
    try await youTubeLifecycleWait { probe.completed }
    try #require(probe.failure == nil, "The retired native document must remain inspectable")
    #expect(probe.matches, "The original teardown must remove its document, scripts and message handler")
    #expect(webView.navigationDelegate == nil && !webView.isLoading)
}
#endif
