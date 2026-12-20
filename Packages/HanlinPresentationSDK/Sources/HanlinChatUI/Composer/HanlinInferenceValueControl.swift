#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinPresentationKit

/// Host supplies capabilities and the actual parameter contract. Presentation
/// never guesses provider support, creates a request, or owns the selection.
public struct HanlinInferenceParameterSpec: Equatable, Sendable {
    public let minimum: Double
    public let maximum: Double
    public let step: Double
    public let defaultValue: Double

    public init(minimum: Double, maximum: Double, step: Double, defaultValue: Double) {
        precondition(minimum.isFinite && maximum.isFinite && maximum > minimum)
        precondition(step.isFinite && step > 0)
        self.minimum = minimum; self.maximum = maximum
        self.step = step; self.defaultValue = defaultValue
    }

    public func normalized(_ value: Double) -> Double {
        let raw = value.isFinite ? value : (defaultValue.isFinite ? defaultValue : minimum)
        let clamped = min(maximum, max(minimum, raw))
        if clamped == maximum { return maximum }
        let snapped = minimum + ((clamped-minimum)/step).rounded()*step
        // Stable decimal values, including token steps and small fractional values.
        return min(maximum, max(minimum, (snapped*1_000_000).rounded()/1_000_000))
    }

    public func fraction(_ value: Double) -> Double {
        (normalized(value)-minimum)/(maximum-minimum)
    }

    public func value(at fraction: Double) -> Double {
        normalized(minimum + min(1,max(0,fraction))*(maximum-minimum))
    }
}

/// Hanlin's independent single-value inference control. Uses native glass,
/// not redistributed SwiftPieces component code. A second thumb would imply
/// a range which temperature/top_p/max_tokens do not have.
public struct HanlinInferenceValueControl: View {
    @Binding private var value: Double
    private let spec: HanlinInferenceParameterSpec
    private let title: String
    private let format: (Double) -> String
    private let explicitAccent: Color?
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var surface
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var enabled
    @GestureState private var touching = false
    @State private var tick = 0

    public init(_ title: String, value: Binding<Double>, spec: HanlinInferenceParameterSpec,
                format: @escaping (Double) -> String) {
        self.init(title, value: value, spec: spec, accent: nil, format: format)
    }

    /// The host retains its existing parameter binding and optional accent.
    /// Requiring the new argument preserves references to the original initializer.
    public init(_ title: String, value: Binding<Double>, spec: HanlinInferenceParameterSpec,
                accent: Color?, format: @escaping (Double) -> String) {
        self.title = title; _value = value; self.spec = spec; self.format = format
        self.explicitAccent = accent
    }

    private var accent: Color {
        appearance.resolvedComposerControlAccent(explicit: explicitAccent,
            hostAccent: surface.accent, fallback: HanlinMorphStyle.azure)
    }

    private func commit(_ candidate: Double) {
        let next = spec.normalized(candidate)
        guard enabled, next != value else { return }
        value = next; tick &+= 1
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                Text(format(spec.normalized(value))).font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            GeometryReader { geo in
                let inset: CGFloat = 18
                let width = max(1, geo.size.width-inset*2)
                let rtl = direction == .rightToLeft
                let fraction = CGFloat(spec.fraction(value))
                let start = rtl ? inset+width : inset
                let x = inset + width * (rtl ? 1-fraction : fraction)
                let fill = abs(x-start)
                ZStack {
                    Capsule().fill(Color.secondary.opacity(0.13))
                        .frame(width: width,height: 6).position(x: inset+width/2,y: 26)
                    ZStack {
                        if fill > 0.5 {
                            Capsule().fill(accent.opacity(0.58))
                                .frame(width: fill,height: 7).position(x: (x+start)/2,y: 26)
                        }
                        Circle().fill(reduceTransparency ? Color(uiColor: .secondarySystemBackground) : Color(uiColor: .systemBackground).opacity(0.65))
                            .frame(width: touching ? 34 : 28,height: touching ? 34 : 28)
                            .glassEffect(reduceTransparency ? .identity : .regular, in: Circle())
                            .overlay { Circle().strokeBorder(accent.opacity(0.24),lineWidth: 0.7) }
                            .position(x: x,y: 26)
                    }
                    .frame(width: geo.size.width,height: geo.size.height)
                }
                .frame(maxWidth: .infinity,maxHeight: .infinity)
                .contentShape(Rectangle())
                .environment(\.layoutDirection,.leftToRight)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _,state,_ in state = enabled }
                    .onChanged { drag in
                        let f = Double((drag.location.x-inset)/width)
                        commit(spec.value(at: rtl ? 1-f : f))
                    }, including: enabled ? .all : .none)
                .animation(reduceMotion ? nil : .snappy(duration: 0.16),value: touching)
            }
            .frame(height: 52)
            .hanlinPanelDragControl()
            HStack {
                Text(format(spec.minimum))
                Spacer()
                Text(format(spec.maximum))
            }.font(.caption2).foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(spec.normalized(value)))
        .accessibilityAdjustableAction { action in
            switch action {
            case .increment: commit(value+spec.step)
            case .decrement: commit(value-spec.step)
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection,trigger: tick)
    }
}
#endif
