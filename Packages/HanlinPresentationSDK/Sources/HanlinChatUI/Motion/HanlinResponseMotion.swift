#if canImport(SwiftUI)
import SwiftUI

/// Independent choices. The original behavior remains the default for every host.
public enum HanlinThinkingAnimation: String, CaseIterable, Codable, Sendable {
    case original, dotOrb
}

public enum HanlinStreamingAnimation: String, CaseIterable, Codable, Sendable {
    case original, wordReveal
}

public struct HanlinResponseMotion: Equatable, Codable, Sendable {
    public var thinking: HanlinThinkingAnimation
    public var streaming: HanlinStreamingAnimation
    public init(thinking: HanlinThinkingAnimation = .original, streaming: HanlinStreamingAnimation = .original) {
        self.thinking = thinking
        self.streaming = streaming
    }
    public static let original = Self()
}

private struct HanlinResponseMotionKey: EnvironmentKey {
    static let defaultValue = HanlinResponseMotion.original
}

public extension EnvironmentValues {
    var hanlinResponseMotion: HanlinResponseMotion {
        get { self[HanlinResponseMotionKey.self] }
        set { self[HanlinResponseMotionKey.self] = newValue }
    }
}

public extension View {
    /// A scoped host choice; never writes another conversation's preferences.
    func hanlinResponseMotion(_ motion: HanlinResponseMotion) -> some View {
        environment(\.hanlinResponseMotion, motion)
    }
}

/// Scoped visual tuning. Ordinary consumers need no override: the activity
/// header obtains its phase and time from the actual run. An offline preview
/// may freeze its own clock without altering the canonical receipts.
public struct HanlinOrbDisplayConfiguration: Equatable, Sendable {
    public var size: CGFloat
    public var particles: Int
    public var displayStartedAt: Date?
    public var stoppedAt: Date?

    public init(size: CGFloat = 72, particles: Int = 170,
                displayStartedAt: Date? = nil, stoppedAt: Date? = nil) {
        self.size = size; self.particles = particles
        self.displayStartedAt = displayStartedAt; self.stoppedAt = stoppedAt
    }
}

private struct HanlinOrbDisplayConfigurationKey: EnvironmentKey {
    static let defaultValue = HanlinOrbDisplayConfiguration()
}

public extension EnvironmentValues {
    var hanlinOrbDisplayConfiguration: HanlinOrbDisplayConfiguration {
        get { self[HanlinOrbDisplayConfigurationKey.self] }
        set { self[HanlinOrbDisplayConfigurationKey.self] = newValue }
    }
}

public extension View {
    func hanlinOrbDisplayConfiguration(_ configuration: HanlinOrbDisplayConfiguration) -> some View {
        environment(\.hanlinOrbDisplayConfiguration, configuration)
    }
}

/// Host-supplied semantic activity, not a fabricated sequence of verbs.
public enum HanlinOrbPhase: Int, CaseIterable, Codable, Sendable {
    case scanning, braiding, drafting, breathing, shaping, gathering, listening, linking, solving
}

/// The original ML-231 Canvas engine. A host can select a semantic phase, and
/// the view morphs from its actual preceding phase. No replay or provider task.
public struct HanlinThinkingOrb: View {
    public let phase: HanlinOrbPhase
    public let isActive: Bool
    public let size: CGFloat
    public let particles: Int
    public let ink: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @Environment(\.hanlinActivityBranchVisible) private var visible
    @Environment(\.chatMotion) private var motion
    @State private var previous: HanlinOrbPhase
    @State private var current: HanlinOrbPhase
    @State private var changedAt = Date()
    @State private var mountedAt = Date()

    public init(phase: HanlinOrbPhase = .scanning, isActive: Bool = true,
                size: CGFloat = 72, particles: Int = 170, ink: Color = .primary) {
        self.phase = phase; self.isActive = isActive
        self.size = size; self.particles = particles; self.ink = ink
        _previous = State(initialValue: phase); _current = State(initialValue: phase)
    }

    private var animates: Bool {
        isActive && visible && scene == .active && motion.isAnimated && !reduceMotion && !voiceOver
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animates)) { context in
            let now = context.date
            let mix = animates ? ml231Smooth(max(0, now.timeIntervalSince(changedAt)) / 0.45) : 1
            ML231DotOrb(a: previous.rawValue, b: current.rawValue, m: mix,
                        ph: animates ? max(0, now.timeIntervalSince(mountedAt)) / 3 : 0,
                        n: min(max(particles, 100), 320), ink: ink)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .onChange(of: phase) { _, value in
            previous = current; current = value; changedAt = .now
        }
        .onChange(of: animates) { _, value in
            if value { previous = current; mountedAt = .now; changedAt = .now }
        }
    }
}

/// Exact ML-231 narrow moving gradient, retaining the real localized Text.
public struct HanlinOrbThinkingTitle: View {
    let title: String
    let startedAt: Date
    let isActive: Bool
    let font: Font
    @State private var currentTitle: String
    @State private var previousTitle: String
    @State private var titleChangedAt = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @Environment(\.hanlinActivityBranchVisible) private var visible
    @Environment(\.chatMotion) private var motion

    public init(_ title: String, startedAt: Date, isActive: Bool = true, font: Font = .body.weight(.semibold)) {
        self.title = title; self.startedAt = startedAt; self.isActive = isActive; self.font = font
        _currentTitle = State(initialValue: title)
        _previousTitle = State(initialValue: title)
    }

    private var animates: Bool {
        isActive && visible && scene == .active && motion.showsShimmer &&
            !reduceMotion && !reduceTransparency && !voiceOver
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animates)) { context in
            let progress = animates && previousTitle != currentTitle
                ? ml231Smooth(max(0, context.date.timeIntervalSince(titleChangedAt)) / 0.4) : 1
            let swap = swappedText(progress)
            swap.foregroundStyle(.secondary)
                .overlay {
                    if animates {
                        GeometryReader { geometry in
                            let seconds = max(0, context.date.timeIntervalSince(startedAt))
                            let sweep = (seconds * 0.9).truncatingRemainder(dividingBy: 1)
                            LinearGradient(colors: [.clear, .primary, .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 70)
                                .offset(x: -70 + sweep * (geometry.size.width + 140))
                                .frame(width: geometry.size.width, alignment: .leading)
                        }.mask(swap).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .onChange(of: title) { _, next in
            previousTitle = currentTitle; currentTitle = next; titleChangedAt = .now
        }
    }

    private func swappedText(_ p: Double) -> some View {
        ZStack(alignment: .leading) {
            if p < 1 {
                Text(previousTitle).opacity(1 - p).blur(radius: p * 6).offset(y: -p * 8)
            }
            Text(currentTitle).opacity(p).blur(radius: (1 - p) * 6).offset(y: (1 - p) * 8)
        }.font(font)
    }

}

/// Native thinking surface with independently selectable original spinner or
/// ML-231 orb. The host supplies actual dates, label, phase and active state.
public struct HanlinThinkingIndicator: View {
    public let title: String
    public let startedAt: Date
    public let phase: HanlinOrbPhase
    public let isThinking: Bool
    public let isResponding: Bool
    public let stoppedAt: Date?
    public let orbSize: CGFloat
    public let particles: Int
    @Environment(\.hanlinResponseMotion) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scene
    @Environment(\.hanlinActivityBranchVisible) private var visible

    public init(title: String, startedAt: Date, phase: HanlinOrbPhase = .scanning,
                isThinking: Bool, isResponding: Bool, stoppedAt: Date? = nil,
                orbSize: CGFloat = 72, particles: Int = 170) {
        self.title = title; self.startedAt = startedAt; self.phase = phase
        self.isThinking = isThinking; self.isResponding = isResponding; self.stoppedAt = stoppedAt
        self.orbSize = orbSize; self.particles = particles
    }

    public var body: some View {
        Group {
            if style.thinking == .original {
                if isThinking { ProgressView().controlSize(.small).accessibilityLabel(title) }
            } else {
                HStack(spacing: 12) {
                    HanlinThinkingOrb(phase: isThinking ? phase : .scanning,
                                      isActive: isResponding, size: isThinking ? orbSize : 36, particles: particles)
                    if isThinking {
                        VStack(alignment: .leading, spacing: 3) {
                            HanlinOrbThinkingTitle(title, startedAt: startedAt, isActive: isThinking && isResponding)
                            TimelineView(.animation(minimumInterval: 1, paused: !isResponding || scene != .active || !visible)) { context in
                                Text(Duration.seconds(max(0, Int((stoppedAt ?? context.date).timeIntervalSince(startedAt)))),
                                     format: .time(pattern: .minuteSecond))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    .contentTransition(.numericText())
                            }
                        }.transition(.opacity)
                    }
                }
                .animation(!reduceMotion && motion.isAnimated ? .spring(response: 0.55, dampingFraction: 0.72) : nil,
                           value: isThinking)
                .accessibilityElement(children: .contain)
            }
        }
    }
}
#endif
