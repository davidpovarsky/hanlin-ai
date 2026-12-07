#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinPresentationKit

/// Provider-independent inference-depth indicator. The host supplies the
/// normalized selected level (not runtime progress). No continuous animation.
public struct HanlinThinkingDepthGlyph: View {
    public let fraction: Double
    public let accent: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(fraction: Double, accent: Color = HanlinMorphStyle.azure) {
        self.fraction = fraction.isFinite ? min(1,max(0,fraction)) : 0
        self.accent = accent
    }

    private struct Pulse {
        var opacity: Double = 0
        var scale: CGFloat = 1
    }

    public var body: some View {
        ZStack {
            Circle().stroke(accent,lineWidth:2.2)
                .blur(radius:3.5)
                .keyframeAnimator(initialValue: Pulse(), trigger: fraction) { content, phase in
                    content
                        .scaleEffect(reduceMotion ? 1 : phase.scale)
                        .opacity(reduceMotion ? 0 : phase.opacity)
                } keyframes: { _ in
                    KeyframeTrack(\.opacity) {
                        LinearKeyframe(0.68,duration:0.10)
                        LinearKeyframe(0,duration:0.44)
                    }
                    KeyframeTrack(\.scale) {
                        LinearKeyframe(1.10,duration:0.10)
                        CubicKeyframe(1.45,duration:0.44)
                    }
                }
            Circle().stroke(Color.secondary.opacity(0.34),lineWidth:1.8)
            Circle()
                .trim(from:0,to:fraction)
                .stroke(accent,style:StrokeStyle(lineWidth:2,lineCap:.round))
                .rotationEffect(.degrees(-90))
                .opacity(fraction > 0 ? 1 : 0)
            HanlinThinkingSparkle()
                .fill(fraction > 0 ? accent : Color.secondary)
                .frame(width:10.5,height:10.5)
                .scaleEffect(0.88 + 0.12*CGFloat(fraction))
        }
        .frame(width:22,height:22)
        .animation(reduceMotion ? nil : .spring(response:0.32,dampingFraction:0.82),value:fraction)
        .accessibilityHidden(true)
    }
}

private struct HanlinThinkingSparkle: Shape {
    func path(in r: CGRect) -> Path {
        let x = r.midX, y = r.midY, dx = r.width/2, dy = r.height/2
        var p = Path()
        p.move(to:CGPoint(x:x,y:y-dy))
        p.addQuadCurve(to:CGPoint(x:x+dx,y:y),control:CGPoint(x:x+dx*0.10,y:y-dy*0.10))
        p.addQuadCurve(to:CGPoint(x:x,y:y+dy),control:CGPoint(x:x+dx*0.10,y:y+dy*0.10))
        p.addQuadCurve(to:CGPoint(x:x-dx,y:y),control:CGPoint(x:x-dx*0.10,y:y+dy*0.10))
        p.addQuadCurve(to:CGPoint(x:x,y:y-dy),control:CGPoint(x:x-dx*0.10,y:y-dy*0.10))
        p.closeSubpath()
        return p
    }
}
#endif
