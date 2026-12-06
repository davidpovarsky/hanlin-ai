#if canImport(UIKit)
import SwiftUI
import UIKit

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
    public static let durationMillisecondsRange: ClosedRange<Double> = 250...2000
    public static func duration(milliseconds: Double) -> Double {
        guard milliseconds.isFinite else { return duration }
        return min(durationMillisecondsRange.upperBound,
                   max(durationMillisecondsRange.lowerBound, milliseconds)) / 1000
    }
    public static func animation(milliseconds: Double) -> Animation {
        .timingCurve(0.22, 0.60, 0.32, 1, duration: duration(milliseconds: milliseconds))
    }
    public static func anchor(viewport: CGFloat, messageHeight: CGFloat, precedingTail: CGFloat = 56) -> CGFloat {
        guard viewport.isFinite, messageHeight.isFinite, viewport > messageHeight else { return 0 }
        return min(0.18, max(0, precedingTail / max(1, viewport - messageHeight)))
    }
    public static func reserve(viewport: CGFloat, userHeight: CGFloat, replyHeight: CGFloat, composer: CGFloat) -> CGFloat {
        max(composer, viewport - max(0, userHeight) - max(0, replyHeight) - 72)
    }
    public static func frame(from a: CGRect, to b: CGRect, progress: CGFloat) -> CGRect {
        let t = min(1, max(0, progress))
        return CGRect(x: a.minX + (b.minX-a.minX)*t, y: a.minY + (b.minY-a.minY)*t,
                      width: a.width + (b.width-a.width)*t, height: a.height + (b.height-a.height)*t)
    }
}

/// Independent implementation of a content handoff, using only Hanlin and
/// public SwiftUI/UIKit APIs. The real destination is laid out underneath
/// with its existing identity; this temporary overlay never receives touches.
public struct HanlinMessageSendTransition: View, Animatable {
    public nonisolated var progress: CGFloat
    private let parts: [HanlinSendFlightPart]
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(parts: [HanlinSendFlightPart], progress: CGFloat) {
        self.parts = parts; self.progress = progress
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
            ForEach(parts) { part in
                let frame = HanlinSendGeometry.frame(from: part.source, to: part.destination, progress: p)
                surface(part, frame: frame, p: p)
                    .position(x: frame.midX-origin.x, y: frame.midY-origin.y)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func surface(_ part: HanlinSendFlightPart, frame: CGRect, p: CGFloat) -> some View {
        let reveal = ramp((p-0.12)/0.76)
        switch part.visual {
        case let .text(text, snapshot, rtl):
            let shape = HanlinMessageCorners.userMessage(rightToLeft: rtl, progress: p)
            ZStack {
                shape.fill((appearance.userMessageBackground ?? Color.hanlinHLBlue).opacity(Double(reveal)))
                if let snapshot {
                    Image(uiImage: snapshot).resizable().scaledToFit()
                        .frame(width: part.source.width, height: part.source.height)
                        .opacity(Double(1-reveal))
                } else {
                    Text(text).foregroundStyle(.primary)
                        .frame(width: part.source.width, height: part.source.height)
                        .opacity(Double(1-reveal))
                }
                Text(text)
                    .foregroundStyle(appearance.userMessageForeground ?? .white)
                    .padding(10)
                    .frame(width: part.destination.width, height: part.destination.height, alignment: .center)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .opacity(Double(reveal))
            }
            .frame(width: frame.width, height: frame.height)
            .clipShape(shape)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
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
