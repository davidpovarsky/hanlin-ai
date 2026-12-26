import Foundation
import Testing
import HanlinPresentationKit
@testable import HanlinChatUI

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import Observation

@MainActor
@Suite(.serialized)
struct HanlinHostSurfaceStyleTests {
    private let red = HostSurfaceColor(red: 190, green: 20, blue: 30)
    private let blue = HostSurfaceColor(red: 20, green: 30, blue: 190)

    /// At the lowest window height a quotation and the composer need more room than there is.
    @Test func aComposerTallerThanTheWindowKeepsItsLowerEdge() {
        var frame = CGRect.zero
        let view = HanlinChatView(shell: .init(id: "test", title: "Test")) { Color.clear } composer: {
            Color.red.frame(height: 300).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        }.ignoresSafeArea()
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 320, height: 180))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: .now + 0.2)
        #expect(frame.height == 300)
        #expect(abs(frame.maxY - 180) < 1)
    }

    @Test func originalStyleLeavesEveryNewOverrideAbsent() {
        let original = HanlinHostSurface.original
        #expect(original.title == nil && original.background == nil && original.accent == nil)
        #expect(original.contentInsets == nil && original.material == nil)
        #expect(HostTypographyRole.allCases.allSatisfy { original.font(for: $0) == nil })
        #expect(original.chatAppearance.conversationBackground == nil)
        #expect(original.chatAppearance.bodyFont == nil && original.chatAppearance.composerFont == nil)
    }

    @Test func originalAppearanceInitializerReferencesKeepExactSourceSignature() {
        typealias OriginalInitializer = (Color?, Color?, Color?, Color?, Color?, Color?,
            Color?, [Color]?, Color?, Color?, Color?, Color?) -> HanlinChatAppearance
        let named: OriginalInitializer = HanlinChatAppearance.init(composerAccent:composerHighlight:
            capabilityAccent:toolAccent:toolInk:toolSurface:activeTitle:shimmerColors:
            userMessageBackground:userMessageForeground:temporaryMessageBackground:temporaryMessageForeground:)
        let inferred: OriginalInitializer = HanlinChatAppearance.init
        for make in [named, inferred] {
            let value = make(.red, .orange, .yellow, .green, .blue, .indigo,
                .purple, [.red, .blue], .black, .white, .gray, .mint)
            #expect(value.composerAccent == .red && value.composerHighlight == .orange)
            #expect(value.capabilityAccent == .yellow && value.toolAccent == .green)
            #expect(value.toolInk == .blue && value.toolSurface == .indigo)
            #expect(value.activeTitle == .purple && value.shimmerColors == [.red, .blue])
            #expect(value.userMessageBackground == .black && value.userMessageForeground == .white)
            #expect(value.temporaryMessageBackground == .gray && value.temporaryMessageForeground == .mint)
            #expect(value.conversationBackground == nil && value.bodyFont == nil && value.headlineFont == nil)
            #expect(value.sourceFont == nil && value.codeFont == nil && value.metadataFont == nil && value.composerFont == nil)
        }
        #expect(HanlinChatAppearance().conversationBackground == nil)
    }

    @Test func missingLocalFontAndIconUseNativeFallbackWithoutLoadingResources() {
        let descriptor = HostSurfaceDescriptor(title: "Host", systemImageName: "hanlin.nonexistent.symbol.987654321",
            typography: .init(body: .init(.body, design: .serif,
                installedFont: .init(postScriptName: "HanlinMissingFont987654321", basePointSize: 17))))
        let surface = HanlinHostSurface(descriptor)
        #expect(!surface.usesInstalledFont(for: .body))
        #expect(surface.font(for: .body) == Font.system(.body, design: .serif, weight: .regular))
        #expect(surface.systemImageName == "app")
    }

    @Test func explicitAppearanceFieldsWinAndUnspecifiedFieldsInheritHost() {
        let surface = HanlinHostSurface(descriptor("Host", accent: red))
        let appearance = HanlinChatAppearance(composerAccent: .green, conversationBackground: nil, bodyFont: .headline)
            .fillingMissing(with: surface.chatAppearance)
        #expect(appearance.composerAccent == .green)
        #expect(appearance.bodyFont == .headline)
        #expect(appearance.toolAccent == surface.accent)
        #expect(appearance.conversationBackground == surface.background)
        #expect(appearance.temporaryMessageBackground == nil)
    }

    @Test func reducedTransparencySuppressesMaterialAndRetainsOpaqueHostTokens() {
        let host = HostSurfaceDescriptor(title: "Host", palettes: .init(light: .init(background: red)),
            typography: .init(body: .init(.body)), material: .regular)
        let standard = HanlinHostSurface(host)
        let reduced = HanlinHostSurface(host, reducesTransparency: true)
        #expect(standard.material != nil && reduced.material == nil)
        #expect(reduced.background == standard.background)
        #expect(reduced.font(for: .body) == standard.font(for: .body))
    }

    @Test func siblingEmbedsUseSeparateHostEnvironments() async throws {
        let first = Recorder(), second = Recorder()
        let one = descriptor("Notebook", accent: red)
        let two = descriptor("Otzaria", accent: blue)
        try await withHosted(HStack {
            Probe(recorder: first).hanlinHostSurfaceStyle(one)
            Probe(recorder: second).hanlinHostSurfaceStyle(two)
        }) { _ in
            try await eventually { first.last?.title == "Notebook" && second.last?.title == "Otzaria" }
            #expect(first.last?.accent == HanlinHostSurface(one).accent)
            #expect(second.last?.accent == HanlinHostSurface(two).accent)
            #expect(first.last?.accent != second.last?.accent)
            #expect(first.last?.identity != second.last?.identity)
            #expect(first.last?.composerAccent == first.last?.accent)
            #expect(second.last?.composerAccent == second.last?.accent)
        }
    }

    @Test func replacingAndRemovingHostPreserveMountedDraftAndOriginalOverrides() async throws {
        let control = Control(surface: descriptor("First", accent: red))
        let recorder = Recorder()
        try await withHosted(ControlledProbe(control: control, recorder: recorder)
            .hanlinChatAppearance(.init(composerAccent: .green))) { _ in
            try await eventually { recorder.last?.title == "First" }
            let identity = try #require(recorder.last?.identity)
            let draft = try #require(recorder.draft)
            draft.wrappedValue = "שלום retained draft"
            try await eventually { recorder.last?.draft == "שלום retained draft" }
            control.surface = descriptor("Second", accent: blue)
            try await eventually { recorder.last?.title == "Second" }
            #expect(recorder.last?.identity == identity && recorder.last?.draft == "שלום retained draft")
            #expect(recorder.last?.composerAccent == .green)
            control.surface = nil
            try await eventually { recorder.last?.title == nil && recorder.last?.accent == nil }
            #expect(recorder.last?.identity == identity && recorder.last?.draft == "שלום retained draft")
            #expect(recorder.last?.composerAccent == .green)
            #expect(recorder.last?.background == nil)
        }
    }

    @Test func darkContrastAndAccessibilityChangesReachActualMountedSurface() async throws {
        let highContrast = HostSurfaceColor(red: 255, green: 255, blue: 255)
        let host = HostSurfaceDescriptor(title: "Host", palettes: .init(
            light: .init(background: red), dark: .init(background: blue),
            increasedContrastDark: .init(background: highContrast)),
            typography: .init(body: .init(.body, design: .serif)),
            contentInsets: .init(top: 4, leading: 20, bottom: 8, trailing: 12), material: .regular)
        let control = Control(surface: host)
        let recorder = Recorder()
        try await withHosted(ControlledProbe(control: control, recorder: recorder)) { hostingController in
            try await eventually { recorder.last?.background == HanlinHostSurface(host).background }
            let identity = try #require(recorder.last?.identity)
            control.colorScheme = .dark
            hostingController.traitOverrides.accessibilityContrast = .high
            control.dynamicType = .accessibility5
            control.direction = .rightToLeft
            try await eventually {
                recorder.last?.background == HanlinHostSurface(host, colorScheme: .dark, contrast: .increased).background
                    && recorder.last?.contrast == .increased && recorder.last?.dynamicType == .accessibility5
                    && recorder.last?.direction == .rightToLeft
                    && recorder.last?.hasMaterial == !UIAccessibility.isReduceTransparencyEnabled
            }
            #expect(recorder.last?.identity == identity)
            #expect(recorder.last?.leading == 20 && recorder.last?.trailing == 12)
            #expect(recorder.last?.bodyFont == HanlinHostSurface(host).font(for: .body))
            control.direction = .leftToRight
            control.dynamicType = .medium
            try await eventually { recorder.last?.direction == .leftToRight && recorder.last?.dynamicType == .medium }
            #expect(recorder.last?.identity == identity)
        }
    }

    @Test func unsupportedDescriptorDoesNotDisplaceExistingAppearance() async throws {
        let recorder = Recorder()
        let invalid = HostSurfaceDescriptor(schemaVersion: 999, title: "Unavailable",
                                             palettes: .init(light: .init(accent: red)))
        try await withHosted(Probe(recorder: recorder)
            .hanlinHostSurfaceStyle(invalid)
            .hanlinChatAppearance(.init(composerAccent: .green, conversationBackground: .orange))) { _ in
            try await eventually { recorder.last != nil }
            #expect(recorder.last?.title == nil && recorder.last?.accent == nil)
            #expect(recorder.last?.composerAccent == .green)
            #expect(recorder.last?.appearanceBackground == .orange)
        }
    }

    private func descriptor(_ title: String, accent: HostSurfaceColor) -> HostSurfaceDescriptor {
        .init(title: title, systemImageName: "book", palettes: .init(light: .init(background: accent, accent: accent)),
              typography: .init(body: .init(.body, design: .serif)))
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The real mounted host surface did not reach the expected state")
    }

    private func withHosted<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
                                 "An actual native host scene is required")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try await operation(host)
    }

    @Observable fileprivate final class Control {
        var surface: HostSurfaceDescriptor?
        var colorScheme = ColorScheme.light
        var direction = LayoutDirection.leftToRight
        var dynamicType = DynamicTypeSize.large
        init(surface: HostSurfaceDescriptor?) { self.surface = surface }
    }

    private struct ControlledProbe: View {
        let control: Control
        let recorder: Recorder
        var body: some View {
            Probe(recorder: recorder)
                .hanlinHostSurfaceStyle(control.surface)
                .environment(\.colorScheme, control.colorScheme)
                .environment(\.layoutDirection, control.direction)
                .environment(\.dynamicTypeSize, control.dynamicType)
        }
    }

    private final class Recorder {
        struct Sample {
            let title: String?
            let accent: Color?
            let background: Color?
            let appearanceBackground: Color?
            let composerAccent: Color?
            let bodyFont: Font?
            let hasMaterial: Bool
            let contrast: ColorSchemeContrast
            let direction: LayoutDirection
            let dynamicType: DynamicTypeSize
            let leading: CGFloat?
            let trailing: CGFloat?
            let identity: UUID
            let draft: String
        }
        var last: Sample?
        var draft: Binding<String>?
    }

    private struct Probe: View {
        let recorder: Recorder
        @Environment(\.hanlinHostSurface) private var surface
        @Environment(\.hanlinChatAppearance) private var appearance
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.layoutDirection) private var direction
        @Environment(\.dynamicTypeSize) private var dynamicType
        @State private var identity = UUID()
        @State private var draft = "Original draft"

        var body: some View {
            let _ = record()
            HanlinChatView(shell: .init(id: "hanlin.standard", title: "Hanlin")) {
                Text("A real original chat surface")
            } composer: {
                TextField("Draft", text: $draft)
            }
        }

        private func record() {
            recorder.last = .init(title: surface.title, accent: surface.accent, background: surface.background,
                appearanceBackground: appearance.conversationBackground, composerAccent: appearance.composerAccent,
                bodyFont: appearance.bodyFont, hasMaterial: surface.material != nil,
                contrast: contrast, direction: direction, dynamicType: dynamicType,
                leading: surface.contentInsets?.leading, trailing: surface.contentInsets?.trailing,
                identity: identity, draft: draft)
            recorder.draft = $draft
        }
    }
}
#endif
