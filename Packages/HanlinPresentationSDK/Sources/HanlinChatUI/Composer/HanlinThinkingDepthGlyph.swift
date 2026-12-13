#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinPresentationKit

/// Deterministic, bounded animation of the selected depth, not runtime progress.
/// Rising to the maximum is deliberately exclusive of the moving tip glow.
public struct HanlinThinkingDepthTransition: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case none, increase, decrease, deep }

    public struct Sample: Equatable, Sendable {
        public let fraction: Double
        public let edgeStart: Double
        public let edgeOpacity: Double
        public let fullOpacity: Double
        public let rotation: Double

        fileprivate static func idle(_ fraction: Double) -> Self {
            .init(fraction: fraction, edgeStart: fraction, edgeOpacity: 0,
                  fullOpacity: 0, rotation: 0)
        }
    }

    public let from: Double
    public let to: Double
    public let mode: Mode

    public init(from: Double, to: Double, previousSelection: Double) {
        self.from = Self.normalized(from)
        self.to = Self.normalized(to)
        let previous = Self.normalized(previousSelection)
        if self.to < previous {
            mode = .decrease
        } else if self.to > previous && self.to > self.from {
            mode = self.to == 1 ? .deep : .increase
        } else {
            mode = .none
        }
    }

    public static func normalized(_ fraction: Double) -> Double {
        fraction.isFinite ? min(1, max(0, fraction)) : 0
    }

    public var duration: Double {
        switch mode {
        case .none: 0
        case .increase: 1.05
        case .decrease: 0.48
        case .deep: 1.70
        }
    }

    private static func smooth(_ value: Double) -> Double {
        let t = normalized(value)
        return t * t * (3 - 2 * t)
    }

    public func sample(elapsed: Double) -> Sample {
        guard mode != .none, elapsed.isFinite, elapsed < duration else { return .idle(to) }
        let t = max(0, elapsed)
        let fillDuration = mode == .decrease ? 0.48 : 0.55
        let fill = Self.normalized(from + (to - from) * Self.smooth(t / fillDuration))
        var edge = 0.0
        var full = 0.0
        if mode == .increase && fill > from {
            edge = Self.smooth(t / 0.10) * (1 - Self.smooth((t - 0.48) / 0.57))
        } else if mode == .deep && t >= fillDuration {
            // Fill first, then the full circumference receives its one glow.
            full = Self.smooth((t - 0.55) / 0.22) * (1 - Self.smooth((t - 1.20) / 0.50))
        }
        return .init(fraction: fill,
                     edgeStart: edge > 0 ? max(from, fill - 0.16) : fill,
                     edgeOpacity: edge, fullOpacity: full,
                     rotation: full > 0 ? (t - 0.55) * 340 : 0)
    }
}

/// Provider-independent inference-depth indicator. A paused timeline is
/// resumed only during an actual selection change. Interruption starts from
/// the visible fill and discards the old glow, including during a downgrade.
public struct HanlinThinkingDepthGlyph: View {
    public let fraction: Double
    private let explicitAccent: Color?
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    public var accent: Color {
        appearance.resolvedComposerControlAccent(explicit: explicitAccent,
            hostAccent: hostSurface.accent, fallback: HanlinMorphStyle.azure)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled: Double
    @State private var flight: Flight?

    private struct Flight: Equatable {
        let id = UUID()
        let motion: HanlinThinkingDepthTransition
        let started: Date
        func sample(at date: Date) -> HanlinThinkingDepthTransition.Sample {
            motion.sample(elapsed: date.timeIntervalSince(started))
        }
    }

    public init(fraction: Double, accent: Color? = nil) {
        let value = HanlinThinkingDepthTransition.normalized(fraction)
        self.fraction = value
        self.explicitAccent = accent
        _settled = State(initialValue: value)
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: flight == nil || reduceMotion)) { context in
            let sample = reduceMotion ? .idle(fraction) : (flight?.sample(at: context.date) ?? .idle(settled))
            glyph(sample)
                .transaction { $0.animation = nil }
        }
        .frame(width: 22, height: 22)
        .onChange(of: fraction) { old, next in
            let now = Date()
            let visible = flight?.sample(at: now).fraction ?? settled
            let motion = HanlinThinkingDepthTransition(from: visible, to: next, previousSelection: old)
            if reduceMotion || motion.mode == .none {
                flight = nil
                settled = next
            } else {
                flight = Flight(motion: motion, started: now)
            }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { settle() }
        }
        .task(id: flight?.id) {
            guard let active = flight else { return }
            do {
                try await Task.sleep(for: .seconds(active.motion.duration))
                guard !Task.isCancelled, flight?.id == active.id else { return }
                settle()
            } catch { /* New selection or disappearance cancelled this flight. */ }
        }
        .onDisappear { settle() }
        .accessibilityHidden(true)
    }

    private func settle() {
        settled = fraction
        flight = nil
    }

    private func point(at fraction: Double) -> UnitPoint {
        let angle = fraction * 2 * Double.pi - Double.pi / 2
        return .init(x: 0.5 + 0.5 * cos(angle), y: 0.5 + 0.5 * sin(angle))
    }

    private func tipGradient(_ sample: HanlinThinkingDepthTransition.Sample) -> LinearGradient {
        LinearGradient(stops: [
            .init(color: accent.opacity(0), location: 0),
            .init(color: accent.mix(with: .white, by: 0.32), location: 0.55),
            .init(color: accent.mix(with: .white, by: 0.92), location: 1)
        ], startPoint: point(at: sample.edgeStart), endPoint: point(at: sample.fraction))
    }

    private func fullGradient(_ rotation: Double) -> AngularGradient {
        AngularGradient(colors: [accent, accent.mix(with: .white, by: 0.32),
            accent.mix(with: .white, by: 0.72), .white,
            accent.mix(with: .white, by: 0.48), accent],
            center: .center, angle: .degrees(rotation - 90))
    }

    private func glyph(_ sample: HanlinThinkingDepthTransition.Sample) -> some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.34), lineWidth: 1.8)
            if sample.fraction > 0 {
                Circle().trim(from: 0, to: CGFloat(sample.fraction))
                    .stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if sample.edgeOpacity > 0 && sample.fraction > sample.edgeStart {
                // The gradient is evaluated in ring coordinates; the mask
                // follows exactly the new portion at the moving fill tip.
                tipGradient(sample)
                    .mask {
                        Circle().trim(from: CGFloat(sample.edgeStart), to: CGFloat(sample.fraction))
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .blur(radius: 2.6)
                    .opacity(sample.edgeOpacity * 0.72)
                tipGradient(sample)
                    .mask {
                        Circle().trim(from: CGFloat(sample.edgeStart), to: CGFloat(sample.fraction))
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .opacity(sample.edgeOpacity)
            }
            if sample.fullOpacity > 0 {
                Circle().stroke(fullGradient(sample.rotation), lineWidth: 3.8)
                    .blur(radius: 2.8)
                    .opacity(sample.fullOpacity * 0.75)
                Circle().stroke(fullGradient(sample.rotation), lineWidth: 2.2)
                    .opacity(sample.fullOpacity)
            }
            HanlinThinkingSparkle()
                .fill(sample.fraction > 0 ? accent : Color.secondary)
                .frame(width: 10.5, height: 10.5)
        }
    }
}

private struct HanlinThinkingSparkle: Shape {
    func path(in r: CGRect) -> Path {
        let x = r.midX, y = r.midY, dx = r.width / 2, dy = r.height / 2
        var p = Path()
        p.move(to: CGPoint(x: x, y: y-dy))
        p.addQuadCurve(to: CGPoint(x: x+dx, y: y), control: CGPoint(x: x+dx*0.10, y: y-dy*0.10))
        p.addQuadCurve(to: CGPoint(x: x, y: y+dy), control: CGPoint(x: x+dx*0.10, y: y+dy*0.10))
        p.addQuadCurve(to: CGPoint(x: x-dx, y: y), control: CGPoint(x: x-dx*0.10, y: y+dy*0.10))
        p.addQuadCurve(to: CGPoint(x: x, y: y-dy), control: CGPoint(x: x-dx*0.10, y: y-dy*0.10))
        p.closeSubpath()
        return p
    }
}
#endif
