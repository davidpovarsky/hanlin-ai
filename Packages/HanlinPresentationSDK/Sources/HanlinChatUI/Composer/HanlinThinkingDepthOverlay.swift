#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import Observation
import HanlinPresentationKit

#if targetEnvironment(simulator)
@MainActor
func hanlinThinkingTrace(_ entry: String) {
    guard ProcessInfo.processInfo.arguments.contains("-LabModelControlFixture") else { return }
    let url = URL.documentsDirectory.appendingPathComponent("HanlinThinkingTrace.log")
    let text = "\(Date().timeIntervalSince1970) \(entry)\n"
    guard let data = text.data(using: .utf8) else { return }
    if let file = try? FileHandle(forWritingTo: url) {
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: data)
    } else {
        try? data.write(to: url)
    }
}
#endif

@MainActor
protocol HanlinThinkingPresenter: AnyObject {
    func updateThinkingPresentation(_ owner: HanlinThinkingOverlayController)
}

/// Geometry only: the original slider floats above its source control.
/// The host does not create a presentation, card, or second glass track.
public enum HanlinThinkingOverlayGeometry {
    public static let preferredWidth: CGFloat = 320
    public static let contentHeight: CGFloat = 68
    public static let pickerSize = CGSize(width: 320, height: 148)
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
public final class HanlinThinkingOverlayController: HanlinModelPopoverPresentation {
    public var isModelPresented: Bool { isPresented }
    public private(set) var modelPresentationGeneration = 0
    @ObservationIgnored private weak var activeEditor: UITextView?
    @ObservationIgnored weak var sourceItemView: UIView?
    @ObservationIgnored weak var activePresenter: (any HanlinThinkingPresenter)?
    @ObservationIgnored private var nativeRequest = false
    @ObservationIgnored private weak var nativeWindow: UIWindow?
    @ObservationIgnored private var backdropView: UIImageView?

    public func modelDidDismiss(presentationID: Int) {
        #if targetEnvironment(simulator)
        hanlinThinkingTrace("owner dismiss \(presentationID) current \(modelPresentationGeneration)")
        #endif
        guard presentationID == modelPresentationGeneration else { return }
        dismiss()
    }

    fileprivate func prepareSource() {
        guard !isPresented else { return }
        nativeRequest = true
        guard let source = sourceItemView, let window = source.window else {
            nativeWindow = nil
            activeEditor = nil
            capture.probe = nil
            return
        }
        nativeWindow = window
        capture.probe = window
        viewport = window.bounds
        sourceFrame = source.convert(source.bounds, to: window)
        func responder(in view: UIView) -> UITextView? {
            if view.isFirstResponder { return view as? UITextView }
            for child in view.subviews {
                if let editor = responder(in: child) { return editor }
            }
            return nil
        }
        activeEditor = responder(in: window)
    }

    fileprivate func presentationChanged(_ visible: Bool) {
        guard !visible, !isPresented else { return }
        defer { activeEditor = nil }
        guard let editor = activeEditor, let window = nativeWindow, window.isKeyWindow,
              editor.window === window, !editor.isFirstResponder,
              editor.isEditable, editor.isUserInteractionEnabled else { return }
        editor.becomeFirstResponder()
    }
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
        // Only the legacy floating overlay requires SwiftUI coordinate data.
        // UIKit has its UIBarButtonItem even before backdrop layout is available.
        guard !isPresented, nativeRequest || (!sourceFrame.isEmpty && !viewport.isEmpty) else { return }
        modelPresentationGeneration &+= 1
        #if targetEnvironment(simulator)
        NSLog("HanlinPopover thinking request generation=%d attached=%d", modelPresentationGeneration, nativeWindow != nil ? 1 : 0)
        #endif
        var control = HanlinThinkingOverlayGeometry.frame(anchor: sourceFrame, viewport: viewport)
        if nativeRequest {
            let bottom = control.maxY
            control.size.height = HanlinThinkingOverlayGeometry.pickerSize.height
            control.origin.y = max(viewport.minY, bottom - control.height)
        }
        backdrop = reduceTransparency ? nil : capture.capture(control: control, viewport: viewport, anchor: sourceFrame)
        if let backdrop, let window = nativeWindow, let host = window.rootViewController?.view {
            // Blur the live editor's window, even when the editor is in the modal.
            let image = UIImageView(image: backdrop.image)
            image.frame = host.convert(backdrop.frame, from: window)
            image.isUserInteractionEnabled = false
            image.isAccessibilityElement = false
            host.addSubview(image)
            backdropView = image
        }
        if nativeRequest {
            isPresented = true
            #if targetEnvironment(simulator)
            hanlinThinkingTrace("request \(modelPresentationGeneration) anchor \(sourceFrame) viewport \(viewport) presenter \(activePresenter != nil)")
            #endif
            activePresenter?.updateThinkingPresentation(self)
        } else {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) { isPresented = true }
        }
    }

    public func dismiss(reduceMotion: Bool = false) {
        guard isPresented else { discardBackdrop(); return }
        modelPresentationGeneration &+= 1
        if nativeRequest {
            isPresented = false
            #if targetEnvironment(simulator)
            hanlinThinkingTrace("owner close \(modelPresentationGeneration)")
            #endif
        } else {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) { isPresented = false }
        }
        nativeRequest = false
        discardBackdrop()
    }

    public func discardBackdrop() {
        backdropView?.removeFromSuperview()
        backdropView = nil
        backdrop = nil
    }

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
    private var picker: AnyView?
    private var sourceID = "hanlin-composer-thinking-shortcut"
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(fraction: Double, label: String, value: String,
                controller: HanlinThinkingOverlayController, accent: Color? = nil, onTap: @escaping () -> Void) {
        self.fraction = fraction; self.label = label; self.value = value
        self.controller = controller; self.accent = accent; self.onTap = onTap
    }

    public func levelPicker<Picker: View>(sourceID: String,
        @ViewBuilder content: () -> Picker) -> Self {
        var result = self
        result.sourceID = sourceID
        result.picker = AnyView(content())
        return result
    }

    private var glyph: some View {
        HanlinThinkingDepthGlyph(fraction: fraction, accent: accent)
    }

    private func source<Label: View>(_ content: Label) -> some View {
        Button {
            #if targetEnvironment(simulator)
            hanlinThinkingTrace("tap \(ObjectIdentifier(controller)) open \(controller.isPresented)")
            #endif
            if picker != nil { controller.prepareSource() }
            onTap()
        } label: {
            content
                .frame(width: HanlinMorphStyle.inputControlHitSize, height: HanlinMorphStyle.inputControlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    public var body: some View {
        if let picker {
            // The same UIBarButtonItem stays alive for both UIKit morph directions.
            HanlinNativeModelPopover(presentation: controller,
                presentationID: controller.modelPresentationGeneration,
                contentSize: HanlinThinkingOverlayGeometry.pickerSize, onResizeCompleted: { _, _ in },
                onPresentationChange: { _, visible in controller.presentationChanged(visible) }) {
                glyph
            } content: { picker }
            .frame(width: HanlinMorphStyle.inputControlHitSize, height: HanlinMorphStyle.inputControlHitSize)
            // The bar item consumes 8pt at each side of a 44pt toolbar.
            // Keep its animated glyph as the morph source and give the entire
            // outer square to exactly one accessible button, including edges.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay { source(Color.clear).accessibilityIdentifier(sourceID) }
            .onChange(of: reduceTransparency) { _, value in if value { controller.discardBackdrop() } }
            .onDisappear {
                #if targetEnvironment(simulator)
                hanlinThinkingTrace("source disappeared \(ObjectIdentifier(controller))")
                #endif
                if controller.sourceItemView?.window == nil { controller.dismiss(reduceMotion: true) }
            }
        } else {
            source(glyph).hanlinThinkingOverlaySource(controller)
        }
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
    private var modelControl: AnyView?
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

    public func model<Model: View>(@ViewBuilder content: () -> Model) -> Self {
        var result = self
        result.modelControl = AnyView(content())
        return result
    }

    public var body: some View {
        VStack(spacing: modelControl == nil ? 8 : 0) {
            Text(title)
                .font(appearance.headlineFont ?? (modelControl == nil ? .subheadline.weight(.semibold) : .title3.weight(.bold)))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier(titleID)
            if let modelControl {
                modelControl.frame(height: HanlinMorphStyle.inputControlHitSize)
            }
            slider(appearance.resolvedComposerControlAccent(explicit:explicitAccent,
                hostAccent:surface.accent,fallback:HanlinMorphStyle.azure))
        }
        .padding(.horizontal, modelControl == nil ? 8 : 16)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .accessibilityElement(children:.contain)
        .accessibilityIdentifier(accessibilityID)
        .accessibilityAction(.escape) { controller.dismiss(reduceMotion:reduceMotion) }
        .accessibilityAction(named:closeLabel) { controller.dismiss(reduceMotion:reduceMotion) }
    }
}

public struct HanlinThinkingModelLabel: View {
    private let title: String
    public init(_ title: String) { self.title = title }
    public var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: title).lineLimit(1).minimumScaleFactor(0.8)
            Image(systemName: "chevron.forward").font(.caption.weight(.medium)).accessibilityHidden(true)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(height: HanlinMorphStyle.inputControlHitSize)
        .contentShape(Rectangle())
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
