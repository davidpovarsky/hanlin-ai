// App-only vertical adaptation of SwiftPieces LevelPicker1.0.0.
// Original source: Saivion/SwiftPieces@6bc1c77b3a1f1b2bc23258160c7e544264bd0446.
// The complete original license notice is retained below. See
// docs/ui/thinking-level-picker-provenance.md for the exact source boundary.
//
// Copyright (c) 2026 Saivion Hayes
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, and distribute the Software as part of
// an application, website, or product, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// Commons Clause Restriction
//
// You may use this Software, including for any commercial purpose, so long as
// you do not sell, sublicense, or redistribute the components themselves, whether
// alone, in a bundle, or as a ported version.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import SwiftUI

// Both app hosts compile this same app-internal source. The offline lab
// cannot import the production persistence/provider bridge.
#if HANLIN_UI_LAB
struct HanlinThinkingPickerCapability: Equatable, Sendable {
    let supportsReasoning: Bool
    let supportsThinkingLengthMenu: Bool
}
#else
typealias HanlinThinkingPickerCapability = HanlinComposerActionBridge.ModelCapabilitySnapshot
#endif

/// The original Composer's four existing effort values, presented vertically.
/// The supplied binding is the only selected-value owner. This app-internal
/// control does not add a model capability, provider conversion, or SDK export.
@MainActor
struct HanlinThinkingLevelPicker: View {
    @Binding var selection: Int
    let capability: HanlinThinkingPickerCapability
    var tint: Color = .hanlinHLPurple

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.chatMotion) private var motion
    @Namespace private var coordinateSpace
    @State private var mountedGeneration: UUID?
    @State private var feedbackTick = 0
    @GestureState private var isDragging = false

    private let levels = Array(0...3)
    private let railWidth: CGFloat = 44

    private struct InteractionContext: Equatable {
        let capability: HanlinThinkingPickerCapability
        let enabled: Bool
        let active: Bool

        var permitsInput: Bool {
            enabled && active && capability.supportsReasoning
                && capability.supportsThinkingLengthMenu
        }
    }

    private var context: InteractionContext {
        InteractionContext(capability: capability, enabled: isEnabled, active: scenePhase == .active)
    }

    private var available: Bool {
        capability.supportsReasoning && capability.supportsThinkingLengthMenu
    }

    private var allowsMotion: Bool {
        mountedGeneration != nil && scenePhase == .active
            && isEnabled && !reduceMotion && !voiceOver && motion.isAnimated
    }

    var body: some View {
        let generation = mountedGeneration
        Group {
            if available {
                VStack(alignment: .leading, spacing: 6) {
                    Text(thinkingDepthTitle)
                        .font(HanlinTypography.footnote.weight(.semibold))
                        .accessibilityHidden(true)

                    VStack(spacing: 4) {
                        ForEach(levels, id: \.self) { level in
                            Button {
                                commit(level, generation: generation)
                            } label: {
                                HStack(spacing: 8) {
                                    Color.clear.frame(width: railWidth, height: 1)
                                    Text(label(level))
                                        .font(HanlinTypography.subheadline)
                                        .fontWeight(selection == level ? .semibold : .regular)
                                        .foregroundStyle(selection == level ? Color.primary : Color.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.trailing, 8)
                                .padding(.vertical, 6)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .anchorPreference(key: HanlinThinkingStopFrames.self, value: .bounds) {
                                [level: $0]
                            }
                        }
                    }
                    .coordinateSpace(name: coordinateSpace)
                    .overlayPreferenceValue(HanlinThinkingStopFrames.self) { anchors in
                        GeometryReader { proxy in
                            let stops = levels.compactMap { level -> HanlinThinkingStop? in
                                guard let anchor = anchors[level] else { return nil }
                                let bounds = proxy[anchor]
                                guard bounds.width > 0, bounds.height > 0 else { return nil }
                                return HanlinThinkingStop(value: level, center: bounds.midY)
                            }
                            if stops.count == levels.count {
                                rail(stops: stops, size: proxy.size, generation: generation)
                            }
                        }
                    }
                }
                .opacity(isEnabled ? 1 : 0.45)
                .focusable(isEnabled)
                .onKeyPress(.upArrow) {
                    adjust(by: -1, generation: generation) ? .handled : .ignored
                }
                .onKeyPress(.downArrow) {
                    adjust(by: 1, generation: generation) ? .handled : .ignored
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(thinkingDepthTitle)
                .accessibilityValue(levels.contains(selection) ? label(selection) : String(selection))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: _ = adjust(by: 1, generation: generation)
                    case .decrement: _ = adjust(by: -1, generation: generation)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("hanlin-general-thinking-length-picker")
                .sensoryFeedback(.selection, trigger: feedbackTick)
                .transaction { transaction in
                    if !allowsMotion || isDragging {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
            }
        }
        .onAppear { renewInteraction() }
        .onChange(of: context) { _, _ in renewInteraction() }
        .onDisappear { mountedGeneration = nil }
    }

    private func rail(stops: [HanlinThinkingStop], size: CGSize, generation: UUID?) -> some View {
        let first = stops[0].center
        let last = stops[stops.count - 1].center
        let height = max(32, last - first + 32)
        #if HANLIN_UI_LAB
        let centerX = railWidth / 2
        #else
        let centerX = layoutDirection == .rightToLeft ? size.width - railWidth / 2 : railWidth / 2
        #endif
        return ZStack(alignment: .topLeading) {
            track
                .frame(width: 32, height: height)
                .position(x: railWidth / 2, y: (first + last) / 2)
            ForEach(stops, id: \.value) { stop in
                Circle()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 6, height: 6)
                    .position(x: railWidth / 2, y: stop.center)
            }
            if let stop = stops.first(where: { $0.value == selection }) {
                Capsule()
                    .fill(tint)
                    .frame(width: 24, height: 32)
                    .position(x: railWidth / 2, y: stop.center)
                    .animation(allowsMotion && !isDragging ? motion.updateAnimation : nil, value: selection)
            }
        }
        .frame(width: railWidth, height: size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named(coordinateSpace))
                .updating($isDragging) { _, dragging, _ in dragging = true }
                .onChanged { value in
                    if let level = HanlinThinkingStop.nearest(to: value.location.y, in: stops) {
                        commit(level, generation: generation)
                    }
                }
                .onEnded { value in
                    if let level = HanlinThinkingStop.nearest(to: value.predictedEndLocation.y, in: stops) {
                        commit(level, generation: generation)
                    }
                },
            including: context.permitsInput ? .all : .none
        )
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .named(coordinateSpace))
                .onEnded { value in
                    if let level = HanlinThinkingStop.nearest(to: value.location.y, in: stops) {
                        commit(level, generation: generation)
                    }
                },
            including: context.permitsInput ? .all : .none
        )
        .position(x: centerX, y: size.height / 2)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var track: some View {
        if reduceTransparency {
            Capsule().fill(Color(uiColor: .secondarySystemBackground))
        } else {
            Color.clear.glassEffect(.regular, in: Capsule())
        }
    }

    private func renewInteraction() {
        // A lifetime witness only. Selection remains in the original binding.
        // A rendered model/availability/scene change retires old input callbacks.
        mountedGeneration = context.permitsInput ? UUID() : nil
    }

    private func accepts(_ generation: UUID?) -> Bool {
        guard let generation, generation == mountedGeneration else { return false }
        return context.permitsInput
    }

    private func commit(_ value: Int, generation: UUID?) {
        guard accepts(generation), levels.contains(value), selection != value else { return }
        selection = value
        feedbackTick &+= 1
    }

    @discardableResult
    private func adjust(by direction: Int, generation: UUID?) -> Bool {
        guard accepts(generation) else { return false }
        // An unknown restored value is preserved until a deliberate interaction.
        let next = levels.contains(selection) ? min(max(selection + direction, 0), 3) : 0
        commit(next, generation: generation)
        return true
    }

    private var thinkingDepthTitle: String {
        #if HANLIN_UI_LAB
        if layoutDirection == .rightToLeft { return "עומק החשיבה" }
        #endif
        return localized("Thinking Depth")
    }

    private func label(_ level: Int) -> String {
        #if HANLIN_UI_LAB
        if layoutDirection == .rightToLeft, levels.contains(level) {
            return ["ברירת מחדל", "קצרה", "בינונית", "עמוקה"][level]
        }
        #endif
        switch level {
        case 0: return localized("Default")
        case 1: return localized("Brief")
        case 2: return localized("Medium")
        case 3: return localized("Deep")
        default: return String(level)
        }
    }

    private func localized(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: HanlinLocalization.bundle, locale: locale)
    }
}

private struct HanlinThinkingStopFrames: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, current in current })
    }
}

/// Measured native row centers preserve nonuniform Dynamic Type row heights.
/// Gesture projection clamps by the actual end stops; nonfinite input is ignored.
struct HanlinThinkingStop: Equatable {
    let value: Int
    let center: CGFloat

    static func nearest(to position: CGFloat, in stops: [Self]) -> Int? {
        guard position.isFinite, !stops.isEmpty,
              stops.allSatisfy({ $0.center.isFinite }) else { return nil }
        if let first = stops.min(by: { $0.center < $1.center }), position <= first.center {
            return first.value
        }
        if let last = stops.max(by: { $0.center < $1.center }), position >= last.center {
            return last.value
        }
        return stops.min { abs($0.center - position) < abs($1.center - position) }?.value
    }
}

#if !HANLIN_UI_LAB
/// The product supplies the original, application-only slider. No licensed
/// component source or second model/settings owner is exported by the SDK.
public struct HanlinApplicationThinkingLevelControl: Sendable {
    private let make: @MainActor @Sendable ([Int], Binding<Int>, Color, [Int: String]) -> AnyView

    public init(make: @escaping @MainActor @Sendable ([Int], Binding<Int>, Color, [Int: String]) -> AnyView) {
        self.make = make
    }

    @MainActor func content(options: [Int], selection: Binding<Int>, accent: Color,
                            labels: [Int: String]) -> AnyView {
        make(options, selection, accent, labels)
    }
}

extension EnvironmentValues {
    @Entry var hanlinApplicationThinkingLevelControl: HanlinApplicationThinkingLevelControl? = nil
    @Entry var hanlinOriginalThinkingOverlayController: HanlinThinkingOverlayController? = nil
    @Entry var hanlinOriginalThinkingControlEnabled = false
}

public extension View {
    /// Optional host-internal control provider for embedded full workspaces.
    /// The shared SDK never embeds or redistributes the slider implementation.
    @MainActor
    func hanlinApplicationThinkingLevelControl(_ provider: HanlinApplicationThinkingLevelControl?) -> some View {
        environment(\.hanlinApplicationThinkingLevelControl, provider)
    }
}

/// The same admitted values drive the SDK ring and the original picker.
enum HanlinQuickThinkingSelection {
    struct Value: Equatable {
        let enabled: Bool
        let length: Int
    }

    static func options(canDisable: Bool) -> [Int] {
        canDisable ? Array(-1...3) : Array(0...3)
    }

    static func display(_ value: Value, canDisable: Bool) -> Int {
        if canDisable && !value.enabled { return -1 }
        return (0...3).contains(value.length) ? value.length : 0
    }

    static func fraction(_ value: Value, canDisable: Bool) -> Double {
        let level = display(value, canDisable: canDisable)
        return level < 0 ? 0 : Double(level + 1) / 4
    }

    static func selecting(_ level: Int, current: Value,
                          canDisable: Bool, permitsInput: Bool) -> Value? {
        guard permitsInput, options(canDisable: canDisable).contains(level) else { return nil }
        if level == -1 { return .init(enabled: false, length: current.length) }
        // Do not change the reasoning switch for models that own it.
        return .init(enabled: canDisable ? true : current.enabled, length: level)
    }
}

/// Only the original app bindings own the selected effort and reasoning switch.
/// All window geometry, source tracking, blur and transition remain SDK-owned.
@MainActor
struct HanlinOriginalThinkingOverlayHost: ViewModifier {
    let conversationKey: String
    let model: AllModels?
    @Binding var ifThink: Bool
    @Binding var thinkingLength: Int
    let allowsInteraction: Bool

    @Environment(\.hanlinApplicationThinkingLevelControl) private var provider
    @Environment(\.scenePhase) private var phase
    @Environment(\.locale) private var locale
    @State private var controller = HanlinThinkingOverlayController()
    @State private var currentScope: Scope?
    @State private var presentationGeneration = UUID()

    private struct Scope: Equatable {
        let conversationKey: String
        let modelID: UUID?
        let capability: HanlinComposerActionBridge.ModelCapabilitySnapshot
        let permitsInput: Bool
    }

    private var capability: HanlinComposerActionBridge.ModelCapabilitySnapshot {
        HanlinComposerActionBridge.capabilitySnapshot(for: model)
    }

    private var supportsControl: Bool {
        provider != nil && capability.supportsReasoning && capability.supportsThinkingLengthMenu
    }

    private var scope: Scope {
        .init(conversationKey: conversationKey, modelID: model?.id, capability: capability,
              permitsInput: supportsControl && allowsInteraction && phase == .active)
    }

    private var options: [Int] { HanlinQuickThinkingSelection.options(canDisable: capability.supportReasoningChange) }

    private func localized(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: HanlinLocalization.bundle, locale: locale)
    }

    private var labels: [Int: String] {
        [-1: localized("Off"), 0: localized("Default"), 1: localized("Brief"),
         2: localized("Medium"), 3: localized("Deep")]
    }

    private var displayedLevel: Int {
        HanlinQuickThinkingSelection.display(.init(enabled: ifThink, length: thinkingLength),
                                             canDisable: capability.supportReasoningChange)
    }

    private func selection(snapshot: Scope, generation: UUID) -> Binding<Int> {
        Binding(get: { displayedLevel }, set: { level in
            guard currentScope == snapshot, snapshot.permitsInput,
                  controller.isPresented, presentationGeneration == generation,
                  let selected = HanlinQuickThinkingSelection.selecting(level,
                    current: .init(enabled: ifThink, length: thinkingLength),
                    canDisable: snapshot.capability.supportReasoningChange,
                    permitsInput: snapshot.permitsInput) else { return }
            if ifThink != selected.enabled { ifThink = selected.enabled }
            if thinkingLength != selected.length { thinkingLength = selected.length }
        })
    }

    func body(content: Content) -> some View {
        content
            .environment(\.hanlinOriginalThinkingOverlayController,
                         supportsControl ? controller : nil)
            .environment(\.hanlinOriginalThinkingControlEnabled, scope.permitsInput)
            .hanlinThinkingOverlay(controller, enabled: scope.permitsInput) {
                if let provider {
                    let snapshot = scope
                    let generation = presentationGeneration
                    HanlinThinkingDepthContent(
                        title: capability.displayName + " · " + (labels[displayedLevel] ?? ""),
                        closeLabel: localized("Close"), controller: controller
                    ) { accent in
                        provider.content(options: options,
                            selection: selection(snapshot: snapshot, generation: generation),
                            accent: accent, labels: labels)
                            .accessibilityLabel(localized("Thinking Depth"))
                            .accessibilityIdentifier("hanlin-quick-thinking-length-picker")
                    }
                }
            }
            .onChange(of: scope, initial: true) { _, next in
                if currentScope != next {
                    presentationGeneration = UUID()
                    controller.dismiss(reduceMotion: true)
                    currentScope = next
                }
            }
            .onChange(of: controller.isPresented) { _, _ in
                presentationGeneration = UUID()
            }
            .onDisappear {
                currentScope = nil
                presentationGeneration = UUID()
                controller.dismiss(reduceMotion: true)
            }
    }
}
#endif
