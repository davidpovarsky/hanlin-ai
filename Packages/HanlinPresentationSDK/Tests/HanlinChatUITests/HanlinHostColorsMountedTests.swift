#if canImport(UIKit)
import HanlinPlatformContracts
import SwiftUI
import Testing
import UIKit
@testable import HanlinChatUI

/// The host sets its colours once, at the root. A pushed screen and a sheet
/// must receive them without being handed anything.
@MainActor @Suite(.serialized)
struct HanlinHostColorsMountedTests {
    @Test func colorsReachAPushedScreenAndASheet() async throws {
        let colors = HanlinHostColors(background: .brown, surface: .orange, secondaryForeground: .gray, accent: .purple)
        let pushed = Recorder(), sheet = Recorder()
        try await withHosted(Presenter(pushed: pushed, sheet: sheet).hanlinHostColors(colors)) {
            try await eventually { pushed.colors != nil && sheet.colors != nil }
            #expect(pushed.colors == colors)
            #expect(sheet.colors == colors)
            #expect(sheet.appearance?.composerAccent == .purple)
        }
    }

    @Test func withoutHostColorsNestedScreensKeepTheOriginals() async throws {
        let pushed = Recorder(), sheet = Recorder()
        try await withHosted(Presenter(pushed: pushed, sheet: sheet)) {
            try await eventually { pushed.colors != nil && sheet.colors != nil }
            #expect(pushed.colors == .original && sheet.colors == .original)
            #expect(sheet.appearance?.composerAccent == nil && sheet.appearance?.userMessageBackground == nil)
            #expect(sheet.appearance?.conversationBackground == nil && sheet.appearance?.shimmerColors == nil)
        }
    }

    @Test func explicitChatValuesWinOverHostColors() {
        var environment = EnvironmentValues()
        environment.hanlinHostColors = .init(background: .brown, accent: .purple, accentForeground: .black)
        environment.hanlinChatAppearance = .init(composerAccent: .green, userMessageBackground: .yellow)
        let appearance = environment.hanlinChatAppearance
        #expect(appearance.composerAccent == .green)
        #expect(appearance.toolAccent == .purple)
        #expect(appearance.conversationBackground == .brown)
        // Black was chosen for the purple accent, not for the caller's yellow bubble.
        #expect(appearance.userMessageForeground == nil)
        #expect(environment.hanlinExplicitChatAppearance.toolAccent == nil)
    }

    private struct Presenter: View {
        let pushed: Recorder
        let sheet: Recorder
        @State private var showsPushed = true
        @State private var showsSheet = false
        var body: some View {
            NavigationStack {
                Color.clear.navigationDestination(isPresented: $showsPushed) { Probe(recorder: pushed) }
            }
            .sheet(isPresented: $showsSheet) { Probe(recorder: sheet) }
            .onAppear { showsSheet = true }
        }
    }

    private struct Probe: View {
        let recorder: Recorder
        @Environment(\.hanlinHostColors) private var colors
        @Environment(\.hanlinChatAppearance) private var appearance
        var body: some View {
            HanlinHostList { Text(verbatim: "Row") }
                .onAppear { recorder.colors = colors; recorder.appearance = appearance }
        }
    }

    private final class Recorder {
        var colors: HanlinHostColors?
        var appearance: HanlinChatAppearance?
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The nested screens were not presented")
    }

    private func withHosted<Content: View>(_ content: Content, operation: @MainActor () async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
                                 "An actual native host scene is required")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: content)
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try await operation()
    }
}
#endif
