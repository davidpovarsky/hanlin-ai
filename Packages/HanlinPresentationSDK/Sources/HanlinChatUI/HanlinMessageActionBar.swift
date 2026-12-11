#if canImport(UIKit)
import SwiftUI
import UIKit
import HanlinLocalization
import HanlinPresentationKit

/// The original Hanlin action row, extracted without replacing its controls,
/// animations or identifiers. Services, persistence and errors stay with hosts.
public struct HanlinMessageActionBar: View {
    public let actions: HanlinMessageActions
    public let state: HanlinMessageActionState
    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var isPresented = false
    @State private var animationGeneration: UInt = 0
    @ScaledMetric(relativeTo: .body) private var size_12: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var size_14: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var size_15: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var size_16: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var size_20: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var size_24: CGFloat = 24

    public init(actions: HanlinMessageActions, state: HanlinMessageActionState = .init()) {
        self.actions = actions; self.state = state
    }

    private var isCopy: Bool { state.isCopied }
    private var isSuccess: Bool { state.copyFeedback }
    private var isSpeechPreparing: Bool { state.isSpeechPreparing }
    private var isSpeaking: Bool { state.isSpeaking }
    private var isTranslating: Bool { state.isTranslating }
    private var translated: Bool { state.isTranslated }
    private var isPersonallySaved: Bool { state.isPersonallySaved }
    private var isResponding: Bool { state.isResponding }

    private var animationPolicy: MessageActionAnimationPolicy {
        .init(motion: motion, scenePhase: scenePhase, branchIsVisible: branchIsVisible,
            reduceMotion: reduceMotion, reduceTransparency: reduceTransparency, voiceOver: voiceOver)
    }

    private var animationScope: MessageActionAnimationScope {
        .init(policy: animationPolicy, isPresented: isPresented, generation: animationGeneration)
    }

    private func scopedAnimation(_ original: Animation) -> Animation? {
        animationScope.allowsAnimation
            ? Animation(MessageActionAnimation(original: original, scope: animationScope)) : nil
    }

    public var body: some View {
        HStack(spacing: 8) {
            // 复制按钮
            if let copy = actions.copy {
            Button(action: copy) {
                HanlinCopyFeedbackGlyph(isCopied: isCopy, allowsAnimation: animationScope.allowsAnimation)
                    .font(HanlinTypography.fixed(size: size_15, weight: .medium))
                    .frame(width: size_24, height: size_24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HanlinQuoteCopyStrings.copy)
            .accessibilityValue(isCopy ? HanlinQuoteCopyStrings.copied : "")
            .accessibilityIdentifier("hanlin-action-copy")
            .modifier(HanlinFeedbackModifier(.success, trigger: isSuccess))
            }

            if let quote = actions.quote {
                Button(action: quote) {
                    Image(systemName: "quote.bubble")
                        .font(HanlinTypography.fixed(size: size_15, weight: .medium))
                        .frame(width: size_24, height: size_24)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HanlinQuoteCopyStrings.quote)
                .accessibilityIdentifier("hanlin-action-quote")
            }

            // 选择文本
            if let select = actions.select {
            Button(action: select) {
                Image(systemName: "text.redaction")
                    .font(HanlinTypography.fixed(size: size_15, weight: .medium))
                    .frame(width: size_24, height: size_24)
                    .foregroundColor(.secondary)
                    .clipShape(Circle())
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(String(localized: "选择文本", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-action-select")

            }

            // 语音朗读
            if let speech = actions.speech {
            Button(action: speech) {
                if isSpeechPreparing {
                    ProgressView()
                        .scaledToFit()
                        .padding(2)
                        .frame(width: size_24, height: size_24)
                        .foregroundColor(.secondary)
                        .clipShape(Circle())
                        .tint(.hanlinHLBluefont)
                } else {
                    Image(systemName: isSpeaking ? "pause.circle" : "waveform")
                        .font(HanlinTypography.fixed(size: size_16, weight: .medium))
                        .frame(width: size_24, height: size_24)
                        .foregroundColor(isSpeaking ? Color(.systemRed) : .secondary)
                        .clipShape(Circle())
                        .modifier(MessageActionScale(scale: isSpeaking ? 1.2 : 1.0,
                            allowsAnimation: animationScope.allowsAnimation, targetScale: isSpeaking ? 1.2 : 1.0))
                        .animation(scopedAnimation(.spring(response: 0.3, dampingFraction: 0.7)), value: isSpeaking)
                }
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityIdentifier("hanlin-action-tts")

            if isSpeechPreparing {
                Text("正在请求", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.fixed(size: size_12, weight: .medium))
                    .foregroundColor(.hanlinHLBluefont)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }

            }

            // 翻译按钮
            if let translate = actions.translate {
            Button(action: translate) {
                if isTranslating {
                    ProgressView()
                        .scaledToFit()
                        .padding(2)
                        .frame(width: size_24, height: size_24)
                        .foregroundColor(.secondary)
                        .clipShape(Circle())
                        .tint(.hanlinHLBluefont)
                } else if translated {
                    ZStack(alignment: .center) {
                        Image(hanlinAsset: "translate")
                            .resizable()
                            .renderingMode(.template)
                            .scaledToFit()
                            .padding(2)
                            .frame(width: size_20, height: size_20)
                            .foregroundColor(.secondary)
                            .clipShape(Circle())

                        Image(systemName: "line.diagonal")
                            .font(HanlinTypography.fixed(size: size_20))
                            .frame(width: size_24, height: size_24)
                            .foregroundColor(.hanlinHLRed)
                            .rotationEffect(.degrees(90))
                            .background(
                                Circle()
                                    .fill(Color(.systemBackground).opacity(0.5))
                                    .frame(width: size_24, height: size_24)
                            )
                    }
                } else {
                    Image(hanlinAsset: "translate")
                        .resizable()
                        .renderingMode(.template)
                        .scaledToFit()
                        .padding(2)
                        .frame(width: size_24, height: size_24)
                        .foregroundColor(.secondary)
                        .clipShape(Circle())
                }
            }
            .disabled(isTranslating)
            .buttonStyle(PlainButtonStyle())
            .accessibilityIdentifier("hanlin-action-translate")

            if isTranslating {
                Text("正在翻译", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.fixed(size: size_12, weight: .medium))
                    .foregroundColor(.hanlinHLBluefont)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }

            }

            if let savePersonal = actions.savePersonal {
            Button(action: savePersonal) {
                Image(systemName: isPersonallySaved ? "bookmark.fill" : "bookmark")
                    .font(HanlinTypography.fixed(size: size_16, weight: .medium))
                    .frame(width: size_24, height: size_24)
                    .foregroundStyle(isPersonallySaved ? Color.hanlinHLBluefont : .secondary)
            }
            .disabled(!state.canSavePersonal)
            .accessibilityLabel(String(localized: "Save for myself", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-action-save-personal")

            }

            // 背包按钮
            if let saveKnowledge = actions.saveKnowledge {
            Button(action: saveKnowledge) {
                Image(systemName: "backpack")
                    .font(HanlinTypography.fixed(size: size_14, weight: .medium))
                    .frame(width: size_24, height: size_24)
                    .foregroundColor(.secondary)
                    .clipShape(Circle())
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(String(localized: "存为知识", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-action-knowledge")

            }

            if let onContinue = actions.continueResponse {
                Button(String(localized: "Continue", bundle: HanlinLocalization.bundle), systemImage: "arrow.right") { onContinue() }
                    .font(HanlinTypography.caption)
                    .disabled(isResponding)
                    .accessibilityIdentifier("hanlin-action-continue")
            }

            // 重新请求
            if let retryAction = actions.retry {
                Button(action: retryAction) {
                    Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                        .font(HanlinTypography.fixed(size: size_15, weight: .medium))
                        .frame(width: size_24, height: size_24)
                        .foregroundColor(.secondary)
                        .clipShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityIdentifier("hanlin-action-retry")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-action-buttons-row")
        .padding(.leading, 5)
        .animation(
            scopedAnimation(.spring(response: 0.8, dampingFraction: 0.9, blendDuration: 0.5)),
            value: [isPersonallySaved, isTranslating, isSpeechPreparing]
        )
        .transaction { transaction in
            if !animationScope.allowsAnimation {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        // The environment belongs to this same original row and reaches the
        // native spring while it is running, including its layout/transitions.
        .environment(\.hanlinMessageActionAnimationScope, animationScope)
        .onAppear { setPresented(true) }
        .onDisappear { setPresented(false) }
        .onChange(of: animationPolicy) { _, _ in retireAnimations() }
    }

    private func setPresented(_ presented: Bool) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            animationGeneration &+= 1
            isPresented = presented
        }
    }

    private func retireAnimations() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { animationGeneration &+= 1 }
    }
}

/// Keep the existing icon and its spring identity. A nonanimatable policy gate
/// projects the current endpoint immediately, including while SwiftUI retires
/// an in-flight spring whose target value itself has not changed.
private nonisolated struct MessageActionScale: ViewModifier, Animatable {
    var scale: CGFloat
    let allowsAnimation: Bool
    let targetScale: CGFloat

    var animatableData: CGFloat {
        get { scale }
        set { scale = newValue }
    }

    func body(content: Content) -> some View {
        content.scaleEffect(allowsAnimation ? scale : targetScale)
    }
}

private nonisolated struct MessageActionAnimationPolicy: Equatable, Sendable {
    let motion: ChatMotionConfiguration
    let scenePhase: ScenePhase
    let branchIsVisible: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let voiceOver: Bool

    var allowsAnimation: Bool {
        motion.isAnimated && scenePhase == .active && branchIsVisible
            && !reduceMotion && !reduceTransparency && !voiceOver
    }
}

private nonisolated struct MessageActionAnimationScope: Equatable, Sendable {
    let policy: MessageActionAnimationPolicy
    let isPresented: Bool
    let generation: UInt

    var allowsAnimation: Bool { isPresented && policy.allowsAnimation }
}

private struct MessageActionAnimationScopeKey: EnvironmentKey {
    nonisolated static let defaultValue: MessageActionAnimationScope? = nil
}

private extension EnvironmentValues {
    nonisolated var hanlinMessageActionAnimationScope: MessageActionAnimationScope? {
        get { self[MessageActionAnimationScopeKey.self] }
        set { self[MessageActionAnimationScopeKey.self] = newValue }
    }
}

/// SwiftUI remains the only animation owner. This adapter delegates the exact
/// original spring's values, velocity and merge behavior; it adds only a live
/// policy/lifetime check. Returning nil retires even an already-target layout or
/// removal transition, rather than merely disabling the next transaction.
private nonisolated struct MessageActionAnimation: CustomAnimation {
    let original: Animation
    let scope: MessageActionAnimationScope

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.original == rhs.original && lhs.scope == rhs.scope
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(original)
        hasher.combine(scope.generation)
    }

    private func isCurrent(_ environment: EnvironmentValues) -> Bool {
        scope.allowsAnimation && environment.hanlinMessageActionAnimationScope == scope
    }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval,
        context: inout AnimationContext<V>) -> V? {
        guard isCurrent(context.environment) else { return nil }
        return original.animate(value: value, time: time, context: &context)
    }

    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval,
        context: AnimationContext<V>) -> V? {
        guard isCurrent(context.environment) else { return nil }
        return original.velocity(value: value, time: time, context: context)
    }

    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V,
        time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        guard isCurrent(context.environment),
              let previous = previous.base as? MessageActionAnimation,
              previous.scope == scope else { return false }
        return original.shouldMerge(previous: previous.original,
            value: value, time: time, context: &context)
    }
}
#endif
