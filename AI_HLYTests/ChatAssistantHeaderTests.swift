import Foundation
import HanlinChatUI
import HanlinLocalization
import Observation
import SwiftUI
import Testing
import UIKit
@testable import AI_Hanlin

/// Mounts the original App bubble. These cases do not substitute for the
/// device/preview/VoiceOver acceptance of the full conversation.
@MainActor
@Suite("Original assistant reply header", .serialized)
struct ChatAssistantHeaderTests {
    @Test(arguments: ["en", "he"], [false, true])
    func actualAgentIdentityOwnsTheOnlyHeaderAndOrdinaryRepliesKeepTheirTopEdge(
        language: String, dark: Bool
    ) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive },
            "An actual foreground App test-host scene is required.")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let control = HeaderInputs()
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        defer {
            host.rootView = AnyView(EmptyView())
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        func mount() {
            host.rootView = AnyView(HeaderFixture(control: control, language: language, dark: dark)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        }
        mount()
        try await settle(host: host, window: window) {
            bodyFrame(in: host.view, window: window) != nil
        }
        let ordinaryTop = try #require(bodyFrame(in: host.view, window: window)).minY

        // Compare the real first paragraph with the same row's original
        // no-split rendering. Unknown non-model identities are not agents.
        for identity in ["model", "custom", "", "Agent"] {
            control.identity = identity
            control.splitMarker = true
            try await settle(host: host, window: window) {
                !containsModelName(in: host.view)
                    && agentIcons(in: host.view).isEmpty
                    && bodyFrame(in: host.view, window: window).map {
                        abs($0.minY - ordinaryTop) < 1
                    } == true
            }
            #expect(agentIcons(in: host.view).isEmpty)
            #expect(!containsModelName(in: host.view))
        }

        control.identity = "agent"
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).count == 1
                && bodyFrame(in: host.view, window: window).map {
                    $0.minY > ordinaryTop
                } == true
        }
        let firstIcon = try #require(agentIcons(in: host.view).first)
        #expect(firstIcon.accessibilityTraits.contains(.image))
        #expect(firstIcon.accessibilityCustomActions?.isEmpty == false,
            "The genuine icon must retain the original Message actions accessibility route.")
        #expect(firstIcon.accessibilityFrame.width > 0)
        #expect(firstIcon.accessibilityFrame.height > 0)
        #expect(!containsModelName(in: host.view))
        let agentTop = try #require(bodyFrame(in: host.view, window: window)).minY

        // A real observation update, not an independent replacement header.
        control.isResponding = true
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).count == 1
                && bodyFrame(in: host.view, window: window).map {
                    abs($0.minY - agentTop) < 1
                } == true
        }
        control.isResponding = false
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).count == 1 && !containsModelName(in: host.view)
        }

        // The original split boundary still controls whether the genuine
        // icon is repeated within an assistant group.
        control.splitMarker = false
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).isEmpty
                && bodyFrame(in: host.view, window: window).map {
                    abs($0.minY - ordinaryTop) < 1
                } == true
        }
        control.identity = "model"
        control.splitMarker = true
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).isEmpty && !containsModelName(in: host.view)
                && bodyFrame(in: host.view, window: window).map {
                    abs($0.minY - ordinaryTop) < 1
                } == true
        }

        // Remount the actual saved row with the same immutable message fields.
        host.rootView = AnyView(EmptyView())
        try await settle(host: host, window: window) {
            bodyFrame(in: host.view, window: window) == nil && agentIcons(in: host.view).isEmpty
        }
        control.identity = "agent"
        mount()
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).count == 1 && !containsModelName(in: host.view)
                && bodyFrame(in: host.view, window: window).map {
                    abs($0.minY - agentTop) < 1
                } == true
        }
        control.identity = "model"
        control.imageOnly = true
        mount()
        try await settle(host: host, window: window) {
            agentIcons(in: host.view).isEmpty && !containsModelName(in: host.view)
                && nativeObjects(in: host.view).contains {
                    nativeIdentifier(of: $0) == "hanlin-image-message-actions"
                        && $0.isAccessibilityElement && $0.accessibilityTraits.contains(.button)
                }
        }
    }

    @MainActor @Observable
    private final class HeaderInputs {
        let messageID = UUID()
        var identity = "model"
        var imageOnly = false
        var splitMarker = false
        var isResponding = false
    }

    private struct HeaderFixture: View {
        let control: HeaderInputs
        let language: String
        let dark: Bool

        var body: some View {
            ChatBubbleView(
                temporaryRecord: false, containerWidth: 0, id: control.messageID,
                text: control.imageOnly ? "" : "Original answer body שלום", saveTranlatedText: nil,
                images: control.imageOnly ? [UIImage(systemName: "photo")!] : nil,
                imagesText: nil, reasoning: "", reasoningTime: nil,
                isReasoningExpanded: .constant(false), toolContent: "", toolName: "",
                isToolContentExpanded: .constant(false), uploadDocument: nil,
                documentText: nil, resources: nil, prompts: nil, locations: nil,
                routes: nil, events: nil, htmlContent: nil, healthCards: nil,
                codeBlocks: nil, knowledgeCard: nil, searchEngine: nil,
                audioAssets: nil, isVoiceExpanded: .constant(false), showCanvas: false,
                canvas: nil, role: "assistant", model: "Header model must not be displayed",
                modelCompany: "OPENAI", modelIdentity: control.identity,
                modelIcon: "person.crop.circle.fill", isLastAssistant: true,
                isLastAssistantGroup: false, splitMarker: control.splitMarker,
                isResponding: control.isResponding, operationalState: "",
                operationalDescription: "", onRetry: nil, onDelete: nil
            )
            .environment(\.locale, Locale(identifier: language))
            .environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, dark ? .dark : .light)
            .chatMotionPreferences()
            .environment(\.accessibilityEnabled, true)
            // The original native Markdown harness uses this test-only
            // override; no device-wide motion or accessibility setting changes.
            .environment(\._accessibilityReduceMotion, true)
        }
    }

    private func settle(
        host: UIHostingController<AnyView>, window: UIWindow,
        until predicate: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(4))
        repeat {
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline
        try #require(predicate(), "The actual assistant row did not reach its required header/layout state.")
    }

    private func bodyFrame(in root: UIView, window: UIWindow) -> CGRect? {
        let paragraph = nativeObjects(in: root).compactMap { $0 as? UITextView }.first {
            $0.textStorage.string.contains("Original answer body שלום")
        }
        return paragraph.map { $0.convert($0.bounds, to: window) }
    }

    private func agentIcons(in root: UIView) -> [NSObject] {
        nativeObjects(in: root).filter {
            nativeIdentifier(of: $0) == "hanlin-assistant-agent-icon" && $0.isAccessibilityElement
        }
    }

    private func containsModelName(in root: UIView) -> Bool {
        nativeObjects(in: root).contains {
            ($0.accessibilityLabel ?? "").contains("Header model must not be displayed")
                || ($0 as? UILabel)?.text?.contains("Header model must not be displayed") == true
        }
    }

    /// The existing mounted Markdown harness's public UIKit traversal.
    private func nativeObjects(in root: NSObject) -> [NSObject] {
        var visited: Set<ObjectIdentifier> = []
        var result: [NSObject] = []
        func visit(_ object: NSObject) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            result.append(object)
            if let view = object as? UIView {
                for child in view.subviews { visit(child) }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject { visit(child) }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject {
                        visit(child)
                    }
                }
            }
        }
        visit(root)
        return result
    }

    private func nativeIdentifier(of object: NSObject) -> String? {
        if let identified = object as? any UIAccessibilityIdentification {
            return identified.accessibilityIdentifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        guard object.responds(to: getter) else { return nil }
        return object.perform(getter)?.takeUnretainedValue() as? String
    }
}
