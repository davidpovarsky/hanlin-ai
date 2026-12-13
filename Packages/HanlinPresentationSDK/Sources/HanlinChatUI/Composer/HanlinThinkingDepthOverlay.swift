#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import Observation
import HanlinPresentationKit

/// Geometry only: the original slider floats above its source control.
/// The host does not create a presentation, card, or second glass track.
public enum HanlinThinkingOverlayGeometry {
    public static let preferredWidth: CGFloat = 320
    public static let contentHeight: CGFloat = 68
    public static let clearance: CGFloat = 10

    public static func frame(anchor: CGRect, viewport: CGRect) -> CGRect {
        let margin: CGFloat = 12
        let width = min(preferredWidth,max(1,viewport.width-2*margin))
        let height = min(contentHeight,max(1,viewport.height-2*margin))
        let minX = viewport.minX+margin
        let maxX = max(minX,viewport.maxX-margin-width)
        let x = min(maxX,max(minX,anchor.midX-width/2))
        let above = anchor.minY-clearance-height
        let below = anchor.maxY+clearance
        let proposed = above >= viewport.minY+margin ? above : below
        let minY = viewport.minY+margin
        let maxY = max(minY,viewport.maxY-margin-height)
        return CGRect(x:x,y:min(maxY,max(minY,proposed)),width:width,height:height)
    }
}

/// A presentation owner independent of the action center, attachments,
/// inference engine and provider selection. It owns only the transient
/// overlay geometry and its private, in-memory backdrop.
@MainActor @Observable
public final class HanlinThinkingOverlayController {
    public private(set) var isPresented = false
    public private(set) var sourceFrame: CGRect = .zero
    public private(set) var viewport: CGRect = .zero
    private(set) var backdrop: HanlinThinkingBackdrop?
    @ObservationIgnored let capture = HanlinThinkingBackdropCapture()
    public var hasBackdrop: Bool { backdrop != nil }

    public init() {}

    public func toggle(reduceMotion: Bool = false, reduceTransparency: Bool = false) {
        if isPresented { dismiss(reduceMotion: reduceMotion); return }
        present(reduceMotion: reduceMotion, reduceTransparency: reduceTransparency)
    }

    public func present(reduceMotion: Bool = false, reduceTransparency: Bool = false) {
        guard !isPresented, !sourceFrame.isEmpty, !viewport.isEmpty else { return }
        let control = HanlinThinkingOverlayGeometry.frame(anchor: sourceFrame, viewport: viewport)
        backdrop = reduceTransparency ? nil : capture.capture(control: control, viewport: viewport, anchor: sourceFrame)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) { isPresented = true }
    }

    public func dismiss(reduceMotion: Bool = false) {
        guard isPresented else { discardBackdrop(); return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) { isPresented = false }
        discardBackdrop()
    }

    public func discardBackdrop() { backdrop = nil }

    public func updateSource(_ frame: CGRect, reduceMotion: Bool = false) {
        guard sourceFrame != frame else { return }
        let moved = abs(sourceFrame.midX-frame.midX)>2 || abs(sourceFrame.midY-frame.midY)>2
        sourceFrame = frame
        if moved && isPresented { dismiss(reduceMotion: reduceMotion) }
    }

    public func updateViewport(_ frame: CGRect, reduceMotion: Bool = false) {
        guard viewport != frame else { return }
        viewport = frame
        if isPresented { dismiss(reduceMotion: reduceMotion) }
    }
}

/// The approved ring, accessible hit target and measured source. The
/// caller retains authority over model capabilities and inference state.
public struct HanlinThinkingDepthButton: View {
    let fraction: Double
    let label: String
    let value: String
    let controller: HanlinThinkingOverlayController
    let accent: Color?
    let onTap: () -> Void

    public init(fraction: Double, label: String, value: String,
                controller: HanlinThinkingOverlayController, accent: Color? = nil, onTap: @escaping () -> Void) {
        self.fraction = fraction; self.label = label; self.value = value
        self.controller = controller; self.accent = accent; self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            HanlinThinkingDepthGlyph(fraction: fraction, accent:accent)
                .frame(width:44,height:44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .hanlinThinkingOverlaySource(controller)
    }
}

/// Bare slider content, not a material card. The original app-licensed
/// LevelPicker or any other host control is supplied by the caller. The
/// builder receives the same resolved accent as the animated ring.
public struct HanlinThinkingDepthContent<Slider: View>: View {
    let title: String
    let closeLabel: String
    let controller: HanlinThinkingOverlayController
    let explicitAccent: Color?
    let accessibilityID: String
    let titleID: String
    let slider: (Color) -> Slider
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(title: String, closeLabel: String, controller: HanlinThinkingOverlayController,
                accent: Color? = nil, accessibilityID: String = "hanlin-thinking-overlay",
                titleID: String = "hanlin-thinking-level-title", @ViewBuilder slider: @escaping (Color) -> Slider) {
        self.title = title; self.closeLabel = closeLabel; self.controller = controller
        self.explicitAccent = accent; self.slider = slider
        self.accessibilityID = accessibilityID; self.titleID = titleID
    }

    public var body: some View {
        VStack(spacing:8) {
            Text(title)
                .font(appearance.headlineFont ?? .subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier(titleID)
            slider(appearance.resolvedComposerControlAccent(explicit:explicitAccent,
                hostAccent:surface.accent,fallback:HanlinMorphStyle.azure))
        }
        .padding(.horizontal,8)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .accessibilityElement(children:.contain)
        .accessibilityIdentifier(accessibilityID)
        .accessibilityAction(.escape) { controller.dismiss(reduceMotion:reduceMotion) }
        .accessibilityAction(named:closeLabel) { controller.dismiss(reduceMotion:reduceMotion) }
    }
}

private struct HanlinThinkingOverlaySourceModifier: ViewModifier {
    let controller: HanlinThinkingOverlayController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame in
            controller.updateSource(frame,reduceMotion:reduceMotion)
        }
    }
}

private struct HanlinThinkingOverlayModifier<SliderContent: View>: ViewModifier {
    let controller: HanlinThinkingOverlayController
    let enabled: Bool
    let slider: () -> SliderContent
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background { HanlinThinkingBackdropProbe(capture:controller.capture) }
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame in
                controller.updateViewport(frame,reduceMotion:reduceMotion)
            }
            .overlay {
                if controller.isPresented && enabled {
                    GeometryReader { overlay in
                        let viewport = overlay.frame(in:.global)
                        let frame = HanlinThinkingOverlayGeometry.frame(anchor:controller.sourceFrame,viewport:viewport)
                        ZStack(alignment:.topLeading) {
                            Color.clear.contentShape(Rectangle())
                                .onTapGesture { controller.dismiss(reduceMotion:reduceMotion) }
                                .accessibilityHidden(true)
                            if let backdrop = controller.backdrop, !reduceTransparency {
                                Image(uiImage:backdrop.image)
                                    .resizable()
                                    .frame(width:backdrop.frame.width,height:backdrop.frame.height)
                                    .position(x:backdrop.frame.midX-viewport.minX,y:backdrop.frame.midY-viewport.minY)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                            slider()
                                .environment(\.layoutDirection,direction)
                                .frame(width:frame.width,height:frame.height)
                                .position(x:frame.midX-viewport.minX,y:frame.midY-viewport.minY)
                        }
                        .environment(\.layoutDirection,.leftToRight)
                    }
                    .transition(.opacity.combined(with:.scale(scale:0.97,anchor:.bottom)))
                }
            }
            .onChange(of: enabled) { _, value in
                if !value { controller.dismiss(reduceMotion:reduceMotion) }
            }
            .onChange(of: reduceTransparency) { _, reduced in
                if reduced { controller.discardBackdrop() }
            }
            .onDisappear { controller.dismiss(reduceMotion:true) }
    }
}

public extension View {
    /// For a custom source instead of HanlinThinkingDepthButton.
    func hanlinThinkingOverlaySource(_ controller: HanlinThinkingOverlayController) -> some View {
        modifier(HanlinThinkingOverlaySourceModifier(controller:controller))
    }

    /// Mount on the host's chat viewport; the original editor and tools
    /// remain in their existing hierarchy and retain all selections.
    func hanlinThinkingOverlay<SliderContent: View>(_ controller: HanlinThinkingOverlayController,
        enabled: Bool = true, @ViewBuilder content: @escaping () -> SliderContent) -> some View {
        modifier(HanlinThinkingOverlayModifier(controller:controller,enabled:enabled,slider:content))
    }
}
#endif
