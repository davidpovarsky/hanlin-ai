#if canImport(UIKit)
import SwiftUI
import UIKit
import HanlinPresentationKit

/// Presentation-only measurements. This is deliberately not observable:
/// scrolling historic rows must not invalidate the entire chat.
@MainActor
public final class HanlinSendFrameStore {
    private var frames: [String: CGRect] = [:]
    private weak var editor: UITextView?
    public var scrollSample: ChatAutoFollowPosition?
    public init() {}
    public func record(_ frame: CGRect, for key: String) {
        guard frame.width > 0, frame.height > 0, frame.minX.isFinite, frame.minY.isFinite,
              frame.width.isFinite, frame.height.isFinite else { return }
        frames[key] = frame
    }
    public func frame(_ key: String) -> CGRect? { frames[key] }
    public func removeTargets() { frames = frames.filter { !$0.key.hasPrefix("target:") } }
    public func observeEditor(_ view: UITextView, event: NativeMultilineTextEditor.LifecycleEvent) {
        switch event {
        case .attached, .focusChanged: editor = view
        case .detached: if editor === view { editor = nil }
        }
    }

    /// Snapshot only the visible editor text, never the keyboard or screen.
    /// The editor remains the authoritative owner of its draft and focus.
    public func captureText(_ text: String) -> (frame: CGRect, image: UIImage)? {
        guard !text.isEmpty, let editor, let window = editor.window,
              editor.text.trimmingCharacters(in: .whitespacesAndNewlines) == text,
              let range = editor.textRange(from: editor.beginningOfDocument, to: editor.endOfDocument) else { return nil }
        let visible = editor.bounds
        let measured = editor.selectionRects(for: range).map(\.rect).filter { !$0.isEmpty && !$0.isInfinite }
            .reduce(CGRect.null) { $0.union($1) }
        let crop = measured.insetBy(dx: -3, dy: -3).intersection(visible)
        guard !crop.isNull, crop.width > 0, crop.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = min(2, window.screen.scale)
        let image = UIGraphicsImageRenderer(size: crop.size, format: format).image { context in
            context.cgContext.translateBy(x: visible.minX - crop.minX, y: visible.minY - crop.minY)
            editor.drawHierarchy(in: CGRect(origin: .zero, size: visible.size), afterScreenUpdates: false)
        }
        return (editor.convert(crop, to: window), image)
    }
}

public extension View {
    /// The optional key leaves other SDK consumers and old transcript rows
    /// completely untouched. No overlay, accessibility node or hit region.
    @ViewBuilder
    func hanlinSendFrame(_ key: String?, store: HanlinSendFrameStore?) -> some View {
        if let key, let store {
            self.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                store.record(frame, for: key)
            }
        } else { self }
    }
}

/// Source/destination geometry is immutable for the duration of a flight.
/// All parts use a single normalized progress, including the color morph.
@MainActor
public struct HanlinSendFlightPart: Identifiable {
    public let id: String
    public let source: CGRect
    public let destination: CGRect
    public let visual: Visual
    public enum Visual {
        case text(String, UIImage?, rightToLeft: Bool)
        case photo(UIImage)
        case file(URL, UIImage?)
        case content(AnyView, AnyView)
        case capability(AnyView, AnyView)
    }
    public init(id: String, source: CGRect, destination: CGRect, visual: Visual) {
        self.id = id; self.source = source; self.destination = destination; self.visual = visual
    }
}

/// A pure geometry contract shared by the host's scroll destination and the
/// transition layer. No scroll ownership is introduced into the SDK view.
public enum HanlinSendGeometry {
    /// Hosts can tune the send flight without changing its geometry.
    /// The experimental lab chooses its own default until visual approval.
    public static let duration: Double = 0.40
    public static let durationMillisecondsRange: ClosedRange<Double> = 250...2500
    public static func duration(milliseconds: Double) -> Double {
        guard milliseconds.isFinite else { return duration }
        return min(durationMillisecondsRange.upperBound,
                   max(durationMillisecondsRange.lowerBound, milliseconds)) / 1000
    }
    public static func animation(milliseconds: Double) -> Animation {
        .timingCurve(0.28, 0.12, 0.28, 1, duration: duration(milliseconds: milliseconds))
    }
    public static func anchor(viewport: CGFloat, messageHeight: CGFloat, precedingTail: CGFloat = 56) -> CGFloat {
        guard viewport.isFinite, messageHeight.isFinite, viewport > messageHeight else { return 0 }
        return min(0.18, max(0, precedingTail / max(1, viewport - messageHeight)))
    }
    public static func reserve(viewport: CGFloat, userHeight: CGFloat, replyHeight: CGFloat, composer: CGFloat) -> CGFloat {
        max(composer, viewport - max(0, userHeight) - max(0, replyHeight) - 72)
    }
    /// The measured destination layout is immutable. Scale it uniformly
    /// inside a smaller moving bubble; at arrival scale is exactly one.
    /// Reconcile the predicted scroll endpoint with the actual laid-out
    /// target during the final part of the flight. Retain the immutable
    /// layout dimensions so this cannot re-wrap the text at arrival.
    public static func arrivalFrame(predicted: CGRect, actual: CGRect?, progress: CGFloat) -> CGRect {
        guard let actual, !actual.isNull, !actual.isInfinite,
              actual.width > 0, actual.height > 0 else { return predicted }
        let t = min(1, max(0, (progress-0.72)/0.28))
        let blend = t*t*(3-2*t)
        return predicted.offsetBy(dx: (actual.midX-predicted.midX)*blend,
                                  dy: (actual.midY-predicted.midY)*blend)
    }

    public static func textScale(destination: CGSize, current: CGSize) -> CGFloat {
        guard destination.width > 0, destination.height > 0,
              current.width.isFinite, current.height.isFinite else { return 1 }
        return min(1, max(0.01, min(current.width/destination.width, current.height/destination.height)))
    }

    /// Preserve each chip's actual relation to the moving message, rather
    /// than sending it on an independent straight line. Both endpoint
    /// positions are exact, including mixed-direction messages.
    public static func companionFrame(from source: CGRect, to destination: CGRect,
        primarySource: CGRect, primaryDestination: CGRect, primaryFrame: CGRect,
        progress: CGFloat) -> CGRect {
        let p = min(1, max(0, progress))
        let t = p*p*(3-2*p)
        let dx = (source.midX-primarySource.midX)*(1-t) + (destination.midX-primaryDestination.midX)*t
        let dy = (source.midY-primarySource.midY)*(1-t) + (destination.midY-primaryDestination.midY)*t
        let size = frame(from: source, to: destination, progress: t).size
        return CGRect(x: primaryFrame.midX+dx-size.width/2, y: primaryFrame.midY+dy-size.height/2,
                      width: size.width, height: size.height)
    }

    public static func frame(from a: CGRect, to b: CGRect, progress: CGFloat) -> CGRect {
        let t = min(1, max(0, progress))
        return CGRect(x: a.minX + (b.minX-a.minX)*t, y: a.minY + (b.minY-a.minY)*t,
                      width: a.width + (b.width-a.width)*t, height: a.height + (b.height-a.height)*t)
    }
}

/// The native glass surface is a single continuous outline until its neck
/// separates from the composer. All coordinates are physical screen points,
/// independent of the app's RTL/LTR environment.
public struct HanlinLiquidSendGeometry {
    public static let separation: CGFloat = 0.42
    public let bubble: CGRect
    public let bridge: Path?
    public let fillProgress: CGFloat
    public let contour: HanlinMessageCorners
    public let isConnected: Bool

    private static func clamp(_ p: CGFloat) -> CGFloat { min(1, max(0, p)) }
    private static func smooth(_ p: CGFloat) -> CGFloat {
        let t = clamp(p); return t * t * (3 - 2 * t)
    }
    private static func mix(_ a: CGFloat, _ b: CGFloat, _ p: CGFloat) -> CGFloat { a + (b-a)*p }
    private static func hermite(_ a: CGFloat, _ b: CGFloat, _ m0: CGFloat, _ m1: CGFloat, _ t: CGFloat) -> CGFloat {
        let t2 = t*t, t3 = t2*t
        return (2*t3-3*t2+1)*a + (t3-2*t2+t)*m0 + (-2*t3+3*t2)*b + (t3-t2)*m1
    }

    public static func rebaseSource(_ source: CGRect, from original: CGRect?, to current: CGRect?) -> CGRect {
        guard let original, let current, current.width > 0, current.height > 0 else { return source }
        return source.offsetBy(dx: current.midX-original.midX, dy: current.maxY-original.maxY)
    }

    public init(source: CGRect, destination: CGRect, composer: CGRect?, rightToLeft: Bool, progress: CGFloat) {
        let p = Self.clamp(progress)
        let split = Self.separation
        fillProgress = Self.smooth((p - split) / (0.94-split))
        let settledShape = Self.smooth((p-0.30)/0.70)
        contour = .userMessage(rightToLeft: rightToLeft, progress: settledShape)
        let ordinary = HanlinSendGeometry.frame(from: source, to: destination, progress: p)
        // For a first message with a tiny scroll distance, or a missing
        // source frame, retain the ordinary flight instead of inventing a neck.
        guard let composer, composer.width > 35, composer.height > 15,
              composer.insetBy(dx: -5, dy: -8).intersects(source),
              destination.maxY < composer.minY - 48 else {
            bubble = ordinary; bridge = nil; isConnected = false; return
        }
        let releaseHeight = Self.mix(source.height, destination.height, split)
        let releaseY = max(destination.midY, composer.minY - 37 - releaseHeight/2)
        guard source.midY > releaseY, releaseY > destination.midY else {
            bubble = ordinary; bridge = nil; isConnected = false; return
        }
        // Monotone cubic motion with a common velocity at the join: the
        // bud rises slowly near the glass, then travels freely, without a
        // second acceleration jump when the neck pinches off.
        let d1 = (source.midY-releaseY)/split
        let d2 = (releaseY-destination.midY)/(1-split)
        let speed = 2*d1*d2/max(0.001,d1+d2)
        let y: CGFloat
        if p <= split {
            y = Self.hermite(source.midY, releaseY, -0.35*d1*split, -speed*split, p/split)
        } else {
            y = Self.hermite(releaseY, destination.midY, -speed*(1-split), 0, (p-split)/(1-split))
        }
        let swell = sin(.pi * Self.clamp(p/split))
        let width = max(1, ordinary.width + min(8, ordinary.width*0.08)*swell)
        let height = max(1, ordinary.height + min(8, ordinary.height*0.22)*swell)
        let dx = destination.midX-source.midX
        let releaseX = source.midX + min(16, max(-16, dx*0.08))
        let centerX = p <= split
            ? Self.mix(source.midX, releaseX, Self.smooth(p/split))
            : Self.mix(releaseX, destination.midX, Self.smooth((p-split)/(1-split)))
        let frame = CGRect(x: centerX-width/2, y: y-height/2, width: width, height: height)
        bubble = frame
        isConnected = p < split
        // The bridge overlaps both actual surfaces. Its central waist
        // vanishes smoothly, not through a crossfade of two glass shapes.
        let upper = frame.maxY - min(8, height*0.23)
        let lower = composer.minY + min(10, composer.height*0.20)
        guard p < split, upper < lower else { bridge = nil; return }
        let strength = 1-Self.smooth((p-0.12)/(split-0.12))
        let halfUpper = min(30, width*0.32) * strength
        let halfLower = min(36, width*0.38) * strength
        let waist = min(halfUpper, halfLower)*0.30
        guard halfUpper > 0.000001, waist > 0.000001 else { bridge = nil; return }
        let edgeInset = min(composer.width/2, 28+halfLower)
        let baseX = min(composer.maxX-edgeInset, max(composer.minX+edgeInset, source.midX))
        let cx = frame.midX, mid = (upper+lower)/2
        let mx = (cx+baseX)/2
        var path = Path()
        path.move(to: CGPoint(x: cx-halfUpper, y: upper))
        path.addCurve(to: CGPoint(x: mx-waist, y: mid),
                      control1: CGPoint(x: cx-halfUpper, y: upper+(mid-upper)*0.58),
                      control2: CGPoint(x: mx-waist, y: mid-(mid-upper)*0.52))
        path.addCurve(to: CGPoint(x: baseX-halfLower, y: lower),
                      control1: CGPoint(x: mx-waist, y: mid+(lower-mid)*0.52),
                      control2: CGPoint(x: baseX-halfLower, y: lower-(lower-mid)*0.50))
        path.addLine(to: CGPoint(x: baseX+halfLower, y: lower))
        path.addCurve(to: CGPoint(x: mx+waist, y: mid),
                      control1: CGPoint(x: baseX+halfLower, y: lower-(lower-mid)*0.50),
                      control2: CGPoint(x: mx+waist, y: mid+(lower-mid)*0.52))
        path.addCurve(to: CGPoint(x: cx+halfUpper, y: upper),
                      control1: CGPoint(x: mx+waist, y: mid-(mid-upper)*0.52),
                      control2: CGPoint(x: cx+halfUpper, y: upper+(mid-upper)*0.58))
        path.closeSubpath()
        bridge = path
    }

    public var silhouette: Path {
        let shape = contour.path(in: bubble)
        if let bridge { return shape.union(bridge) }
        return shape
    }

    /// One boolean-unioned outline for the entire composer/bud system.
    /// Never stroke the composer and bud independently while connected.
    public func materialOutline(composer: CGRect) -> Path {
        let base = RoundedRectangle(cornerRadius: HanlinMorphStyle.inputCornerRadius,
                                    style: .continuous).path(in: composer)
        return fillProgress >= 1 ? base : base.union(silhouette)
    }

}

private struct HanlinLiquidContour: Shape {
    let outline: Path
    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path { outline }
}

/// Replaces, rather than overlays, the original input glass during a
/// text flight. The composer and its emerging bud share one glass effect
/// and one outer stroke. Controls are drawn above this material.
public struct HanlinLiquidSendMaterial: View, Animatable {
    public nonisolated var progress: CGFloat
    private let part: HanlinSendFlightPart
    private let composer: CGRect
    private let liveTargets: HanlinSendFrameStore?
    @Namespace private var materialNamespace
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(part: HanlinSendFlightPart, composer: CGRect, progress: CGFloat,
                liveTargets: HanlinSendFrameStore? = nil) {
        self.part = part; self.composer = composer; self.progress = progress
        self.liveTargets = liveTargets
    }

    public nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    public var body: some View {
        GeometryReader { geo in
            if case let .text(_, _, rtl) = part.visual {
                let actual = geo.frame(in: .global)
                let source = HanlinLiquidSendGeometry.rebaseSource(part.source, from: composer, to: actual)
                let destination = HanlinSendGeometry.arrivalFrame(predicted: part.destination,
                    actual: liveTargets?.frame("target:" + part.id), progress: progress)
                let liquid = HanlinLiquidSendGeometry(source: source, destination: destination,
                    composer: actual, rightToLeft: rtl, progress: progress)
                let outline = liquid.materialOutline(composer: actual)
                let bounds = outline.boundingRect
                let origin = actual.origin
                let shape = HanlinLiquidContour(outline: outline.offsetBy(dx: -bounds.minX, dy: -bounds.minY))
                Color.clear
                    .frame(width: bounds.width, height: bounds.height)
                    .glassEffect(.regular, in: shape)
                    .glassEffectID("composer-liquid-send", in: materialNamespace)
                    .glassEffectTransition(.identity)
                    .overlay {
                        shape.stroke((appearance.composerAccent ?? HanlinMorphStyle.blue).opacity(0.30), lineWidth: 0.8)
                    }
                    .position(x: bounds.midX-origin.x, y: bounds.midY-origin.y)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Independent implementation of a content handoff, using only Hanlin and
/// public SwiftUI/UIKit APIs. The real destination is laid out underneath
/// with its existing identity; this temporary overlay never receives touches.
public struct HanlinMessageSendTransition: View, Animatable {
    public nonisolated var progress: CGFloat
    private let parts: [HanlinSendFlightPart]
    private let composerFrame: CGRect?
    private let sharedMaterial: Bool
    private let initialComposerFrame: CGRect?
    private let liveTargets: HanlinSendFrameStore?
    @Namespace private var sendGlassNamespace
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(parts: [HanlinSendFlightPart], progress: CGFloat, composerFrame: CGRect? = nil,
                sharedMaterial: Bool = false, initialComposerFrame: CGRect? = nil,
                liveTargets: HanlinSendFrameStore? = nil) {
        self.parts = parts; self.progress = progress; self.composerFrame = composerFrame
        self.sharedMaterial = sharedMaterial
        self.initialComposerFrame = initialComposerFrame
        self.liveTargets = liveTargets
    }
    public nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func mix(_ a: CGFloat, _ b: CGFloat, _ p: CGFloat) -> CGFloat { a + (b-a)*p }
    private func ramp(_ value: CGFloat) -> CGFloat {
        let x = min(1, max(0, value))
        return x*x*(3-2*x)
    }

    public var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let p = min(1, max(0, progress))
            let resolvedParts = parts.map { part in
                HanlinSendFlightPart(id: part.id, source: part.source,
                    destination: HanlinSendGeometry.arrivalFrame(predicted: part.destination,
                        actual: liveTargets?.frame("target:" + part.id), progress: p), visual: part.visual)
            }
            let primary = resolvedParts.first { if case .text = $0.visual { return true }; return false }
            let primaryLiquid = primary.flatMap { part -> HanlinLiquidSendGeometry? in
                guard case let .text(_, _, rtl) = part.visual else { return nil }
                return HanlinLiquidSendGeometry(
                    source: HanlinLiquidSendGeometry.rebaseSource(part.source, from: initialComposerFrame, to: composerFrame),
                    destination: part.destination, composer: composerFrame, rightToLeft: rtl, progress: p)
            }
            ForEach(resolvedParts) { part in
                if case let .text(text, snapshot, rtl) = part.visual {
                    let source = HanlinLiquidSendGeometry.rebaseSource(part.source, from: initialComposerFrame, to: composerFrame)
                    let liquid = HanlinLiquidSendGeometry(source: source, destination: part.destination,
                        composer: composerFrame, rightToLeft: rtl, progress: p)
                    liquidSurface(part, text: text, snapshot: snapshot, rtl: rtl, liquid: liquid, origin: origin, p: p)
                } else if case .capability = part.visual, let primary, let liquid = primaryLiquid {
                    let frame = HanlinSendGeometry.companionFrame(from: part.source, to: part.destination,
                        primarySource: primary.source, primaryDestination: primary.destination,
                        primaryFrame: liquid.bubble, progress: p)
                    surface(part, frame: frame, p: p)
                        .position(x: frame.midX-origin.x, y: frame.midY-origin.y)
                } else {
                    let frame = HanlinSendGeometry.frame(from: part.source, to: part.destination, progress: p)
                    surface(part, frame: frame, p: p)
                        .position(x: frame.midX-origin.x, y: frame.midY-origin.y)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func liquidSurface(_ part: HanlinSendFlightPart, text: String, snapshot: UIImage?, rtl: Bool,
                               liquid: HanlinLiquidSendGeometry, origin: CGPoint, p: CGFloat) -> some View {
        let bounds = liquid.silhouette.boundingRect
        let local = liquid.silhouette.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        let shape = HanlinLiquidContour(outline: local)
        let reveal = liquid.fillProgress
        let frame = liquid.bubble
        return ZStack {
            if sharedMaterial {
                liquid.contour
                    .fill((appearance.userMessageBackground ?? Color.hanlinHLBlue).opacity(Double(reveal)))
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX-origin.x, y: frame.midY-origin.y)
            } else {
                Color.clear
                    .frame(width: bounds.width, height: bounds.height)
                    .glassEffect(reveal >= 1 ? .identity : .regular, in: shape)
                    .glassEffectID("hanlin-send-bud", in: sendGlassNamespace)
                    .glassEffectTransition(.identity)
                    .overlay {
                        shape.fill((appearance.userMessageBackground ?? Color.hanlinHLBlue).opacity(Double(reveal)))
                    }
                    .position(x: bounds.midX-origin.x, y: bounds.midY-origin.y)
            }
            // Both foreground colors share the exact final line breaks,
            // font, padding and baseline. Never ask Text to re-wrap inside
            // the interpolated rectangle; it would truncate or jump.
            let finalSize = part.destination.size
            let scale = HanlinSendGeometry.textScale(destination: finalSize, current: frame.size)
            ZStack {
                HanlinUserMessageText(text: text, rightToLeft: rtl)
                    .foregroundStyle(.primary)
                    .opacity(Double(1-reveal))
                HanlinUserMessageText(text: text, rightToLeft: rtl)
                    .foregroundStyle(appearance.userMessageForeground ?? .white)
                    .opacity(Double(reveal))
            }
            .padding(10)
            .frame(width: finalSize.width, height: finalSize.height)
            .scaleEffect(scale)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX-origin.x, y: frame.midY-origin.y)
        }
    }

    @ViewBuilder private func surface(_ part: HanlinSendFlightPart, frame: CGRect, p: CGFloat) -> some View {
        let reveal = ramp((p-0.12)/0.76)
        switch part.visual {
        case .text: EmptyView() // Handled by the single liquid surface above.
        case let .photo(image):
            Color.clear.frame(width: frame.width, height: frame.height)
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: mix(15,16,p), style: .continuous))
        case let .file(url, image):
            ZStack {
                Group {
                    if let image { Image(uiImage: image).resizable().scaledToFit() }
                    else { Image(systemName: "doc").font(.system(size: 36)).foregroundStyle(.secondary) }
                }
                .frame(width: part.source.width, height: part.source.height)
                .opacity(Double(1-reveal))
                HanlinMessageDocumentAttachments(documents: [url], inlineMaxWidth: part.destination.width, thumbnail: image)
                    .frame(width: part.destination.width, height: part.destination.height)
                    .opacity(Double(reveal))
            }
            .frame(width: frame.width, height: frame.height)
            .clipped()
        case let .capability(_, destination):
            // The removal control belongs to the draft only. From the
            // instant of sending show one read-only chip, not two labels
            // crossfading at different sizes. Its measured center follows
            // the primary message and the final chip has exact scale one.
            let fit = min(frame.width / max(1, part.destination.width),
                          frame.height / max(1, part.destination.height))
            destination
                .frame(width: part.destination.width, height: part.destination.height)
                .scaleEffect(min(1.15, max(0.01, fit)))
                .frame(width: frame.width, height: frame.height)
        case let .content(source, destination):
            ZStack {
                source.frame(width: part.source.width, height: part.source.height).opacity(Double(1-reveal))
                destination.frame(width: part.destination.width, height: part.destination.height).opacity(Double(reveal))
            }
            .frame(width: frame.width, height: frame.height)
            .clipped()
        }
    }
}
#endif
