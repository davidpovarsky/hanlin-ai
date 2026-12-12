#if canImport(SwiftUI)
import SwiftUI
import Foundation
import Sliders
#if canImport(Reorderable)
import Reorderable
#endif
import HanlinPresentationKit
import HanlinLocalization

/// Adapter for the exact, provenance-pinned SwiftUI Motion Library source.
/// Every animated/rendering implementation is the original MotionLab code.
/// Only presentation properties, bounds, labels and original bridge actions
/// are adapted here. Invalid or incomplete model data is not rendered.
@MainActor struct HanlinMotionOriginalNode: View {
    let element: OpenUINativeElement
    let actions: OpenUINativeActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale

    static let names: Set<String> = [
        "MotionNumber","MotionGauge","MotionTicker","MotionBars","MotionLine",
        "MotionRating","MotionCheck","MotionBoard","MotionMorphText","MotionDownload","MotionFan","MotionProgressRing","MotionStudyCard","MotionToggle","MotionConfirm","MotionTabs","MotionScratch","MotionPullCord","MotionRange","MotionVerticalSlider","MotionPoint","MotionReorder","MotionHoldConfirm","MotionReadingProgress","MotionStackingCards"
    ]

    private var p: [String: PresentationValue] { element.properties }
    private func text(_ key: String, maxLength: Int = 160) -> String? {
        guard let value = p[key]?.string, value.count <= maxLength else { return nil }
        return value
    }
    private func number(_ key: String, in range: ClosedRange<Double> = -1e12...1e12) -> Double? {
        bounded(p[key]?.number, range)
    }
    private func bounded(_ value: Double?, _ range: ClosedRange<Double>) -> Double? {
        guard let value, value.isFinite, range.contains(value) else { return nil }
        return value
    }
    private func integer(_ value: Double?, _ range: ClosedRange<Int>) -> Int? {
        guard let n = bounded(value, Double(range.lowerBound)...Double(range.upperBound)),
              n.rounded(.towardZero) == n else { return nil }
        return Int(n)
    }
    private var digits: Int { integer(p["fractionDigits"]?.number, 0...4) ?? 0 }
    private func series(nonnegative: Bool) -> [Double]? {
        guard let values = p["values"]?.array, (2...64).contains(values.count) else { return nil }
        let range: ClosedRange<Double> = nonnegative ? 0...1e12 : -1e12...1e12
        let numbers = values.compactMap { bounded($0.number, range) }
        return numbers.count == values.count ? numbers : nil
    }

    @ViewBuilder private func caption(_ value: String?) -> some View {
        if let value, !value.isEmpty { Text(value).font(HanlinTypography.subheadline).foregroundStyle(.secondary) }
    }
    @ViewBuilder private var unavailable: some View {
        Text("—").foregroundStyle(.secondary)
            .accessibilityLabel(Text("Preview unavailable", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle))
    }

    var body: some View {
        Group {
            switch element.typeName {
            case "MotionNumber":
                if let value = number("value") {
                    VStack(alignment: .leading, spacing: 4) {
                        caption(text("label"))
                        RollingNumber(value: value, format: .number.precision(.fractionLength(digits)),
                                      animation: reduceMotion ? .linear(duration: 0) : .snappy)
                            .font(HanlinTypography.largeTitle.weight(.semibold))
                            .minimumScaleFactor(0.6).lineLimit(1)
                    }
                } else { unavailable }
            case "MotionGauge":
                if let value = number("value", in: 0...1) {
                    NeedleGauge(value: value, colors: [.accentColor.opacity(0.45), .accentColor],
                                label: text("label"))
                        .frame(maxWidth: 220).frame(height: 170)
                } else { unavailable }
            case "MotionTicker":
                if let value = number("value") {
                    PriceTicker(value: value, fractionDigits: integer(p["fractionDigits"]?.number, 0...4) ?? 2,
                                prefix: text("prefix", maxLength: 12) ?? "")
                        .font(HanlinTypography.title2.weight(.semibold))
                } else { unavailable }
            case "MotionBars":
                if let values = series(nonnegative: true) {
                    VStack(alignment: .leading, spacing: 8) {
                        caption(text("label"))
                        GrowingBarChart(values: values).frame(height: 126)
                    }
                } else { unavailable }
            case "MotionLine":
                if let values = series(nonnegative: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        caption(text("label"))
                        DrawingLineChart(values: values).frame(height: 126)
                    }
                } else { unavailable }
            case "MotionRating":
                if let maximum = integer(p["maximum"]?.number, 1...7), let _ = text("name", maxLength: 80) {
                    let rating = Binding(get: {
                        integer(actions.value(fallback: p["currentValue"])?.number, 0...maximum)
                        ?? integer(p["defaultValue"]?.number, 0...maximum) ?? 0
                    }, set: { value in
                        guard element.isEnabled, (0...maximum).contains(value) else { return }
                        actions.setValue(.number(Double(value)))
                    })
                    StarRating(rating: rating, maximum: maximum, color: .accentColor, size: 24)
                        // Keep the original adjustable element and actions.
                        // Each locale controls the number formatting and order.
                        .accessibilityLabel(Text("Rating", tableName: "MotionAccessibility",
                                                 bundle: HanlinLocalization.bundle))
                        .accessibilityValue(Text(
                            "\(rating.wrappedValue.formatted(.number.locale(locale))) of \(maximum.formatted(.number.locale(locale)))",
                            tableName: "MotionAccessibility", bundle: HanlinLocalization.bundle))
                        .disabled(!element.isEnabled)
                } else { unavailable }
            case "MotionToggle":
                if let name = text("name", maxLength: 80), !name.isEmpty,
                   let label = text("label"), !label.isEmpty,
                   p["defaultValue"] == nil || p["defaultValue"] == .null || p["defaultValue"]?.bool != nil,
                   p["currentValue"] == nil || p["currentValue"] == .null || p["currentValue"]?.bool != nil {
                    let value = Binding(get: {
                        // Read the original pending owner so rapid edits cannot
                        // toggle a stale evaluated snapshot.
                        actions.value(fallback: p["currentValue"])?.bool
                            ?? p["defaultValue"]?.bool ?? false
                    }, set: { value in
                        guard element.isEnabled else { return }
                        actions.setValue(.bool(value))
                    })
                    Toggle(isOn: value) {
                        Text(verbatim: label).font(HanlinTypography.body)
                            .accessibilityHidden(true)
                    }
                    .toggleStyle(LiquidToggleStyle(color: .accentColor))
                    // Keep the original LiquidSwitch button as the single
                    // semantic child, with the host's label and localized state.
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityValue(value.wrappedValue
                        ? Text("On", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle)
                        : Text("Off", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle))
                    .disabled(!element.isEnabled)
                } else { unavailable }
            case "MotionReorder":
                #if canImport(Reorderable)
                if let reorder = reorderConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: reorder.label).font(HanlinTypography.body)
                        originalReorder(reorder)
                    }
                } else { unavailable }
                #else
                // The pinned original package contains UIKit-only sample
                // declarations. Native macOS has no substitute renderer.
                unavailable
                #endif
            case "MotionPoint":
                if let point = pointSliderConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: point.label).font(HanlinTypography.body)
                        originalPointSlider(point)
                        Text(verbatim: pointValueLabel(point))
                            .font(HanlinTypography.caption).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                } else { unavailable }
            case "MotionVerticalSlider":
                if let slider = verticalSliderConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: slider.label).font(HanlinTypography.body)
                        originalVerticalSlider(slider)
                        Text(verbatim: slider.value.formatted(.number.locale(locale)))
                            .font(HanlinTypography.caption).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                } else { unavailable }
            case "MotionRange":
                if let range = rangeConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: range.label).font(HanlinTypography.body)
                        originalRangeSlider(range)
                        HStack {
                            Text(verbatim: range.lowerLabel + ": " + range.value.lowerBound.formatted(.number.locale(locale)))
                            Spacer()
                            Text(verbatim: range.upperLabel + ": " + range.value.upperBound.formatted(.number.locale(locale)))
                        }
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    }
                } else { unavailable }
            case "MotionPullCord":
                if let cord = pullCordConfiguration {
                    HStack(alignment: .top, spacing: 16) {
                        Text(verbatim: cord.label).font(HanlinTypography.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityHidden(true)
                        PullCord(isOn: Binding(get: {
                            // Keep rapid original taps/pulls on the existing
                            // pending Boolean owner, never a second local value.
                            actions.value(fallback: p["currentValue"])?.bool
                                ?? p["defaultValue"]?.bool ?? false
                        }, set: { value in
                            guard element.isEnabled else { return }
                            actions.setValue(.bool(value))
                        }), color: .accentColor)
                        .allowsHitTesting(element.isEnabled)
                        .disabled(!element.isEnabled)
                        .accessibilityLabel(Text(verbatim: cord.label))
                        .accessibilityValue(Text(verbatim: cord.isOn ? cord.onLabel : cord.offLabel))
                    }
                } else { unavailable }
            case "MotionTabs":
                if let name = text("name", maxLength: 80), !name.isEmpty,
                   let items = tabItems,
                   p["defaultValue"] == nil || p["defaultValue"] == .null
                       || integer(p["defaultValue"]?.number, 0...(items.count - 1)) != nil,
                   p["currentValue"] == nil || p["currentValue"] == .null
                       || integer(p["currentValue"]?.number, 0...(items.count - 1)) != nil {
                    BouncyTabBar(selection: Binding(get: {
                        // The original shared owner supplies the selected index;
                        // zero is a real selection, not an absent default.
                        integer(actions.value(fallback: p["currentValue"])?.number, 0...(items.count - 1))
                            ?? integer(p["defaultValue"]?.number, 0...(items.count - 1)) ?? 0
                    }, set: { value in
                        guard element.isEnabled, items.indices.contains(value) else { return }
                        actions.setValue(.number(Double(value)))
                    }), items: items, color: .accentColor)
                    .disabled(!element.isEnabled)
                } else { unavailable }
            case "MotionScratch":
                if let card = scratchConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: card.label).font(HanlinTypography.subheadline)
                        Group {
                            if card.revealed {
                                scratchAnswer(card.answer)
                            } else {
                                scratchAnswer(card.answer)
                                    .scratchToReveal(Color.accentColor, onReveal: revealScratch)
                            }
                        }
                        // Only the original ephemeral cover/answer subtree is
                        // recreated. The message's shared field owner survives.
                        .id(ScratchIdentity(revealed: card.revealed, resetRevision: card.resetRevision))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .allowsHitTesting(element.isEnabled)
                    }
                    .accessibilityRepresentation {
                        if card.revealed {
                            Text(verbatim: card.label)
                                .accessibilityValue(Text(verbatim: card.answer))
                                .accessibilityIdentifier("hanlin-motion-scratch-\(element.id)")
                        } else {
                            Button(action: revealScratch) {
                                Text(verbatim: card.label)
                            }
                            .disabled(!element.isEnabled)
                            .accessibilityIdentifier("hanlin-motion-scratch-\(element.id)")
                        }
                    }
                    .disabled(!element.isEnabled)
                    .transaction { transaction in
                        if reduceMotion {
                            transaction.disablesAnimations = true
                            transaction.animation = nil
                        }
                    }
                } else { unavailable }
            case "MotionCheck":
                if let checked = p["checked"]?.bool {
                    let label = text("label").flatMap { $0.isEmpty ? nil : $0 }
                    HStack(spacing: 12) {
                        AnimatedCheckmark(isChecked: checked).frame(width: 40, height: 40)
                        caption(label)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label.map { Text(verbatim: $0) }
                        ?? Text("Status", bundle: HanlinLocalization.bundle))
                    .accessibilityValue(checked
                        ? Text("Completed", bundle: HanlinLocalization.bundle)
                        : Text("Not completed", bundle: HanlinLocalization.bundle))
                } else { unavailable }
            case "MotionBoard":
                if let value = text("text", maxLength: 12), !value.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        SplitFlapText(value, size: 22)
                        SplitFlapText(value, size: 15)
                        SplitFlapText(value, size: 10)
                    }
                } else { unavailable }
            case "MotionMorphText":
                if let words = p["words"]?.array?.compactMap(\.string), !words.isEmpty, words.count <= 5,
                   words.count == p["words"]?.array?.count, words.allSatisfy({ $0.count <= 36 }),
                   let index = integer(p["selectedIndex"]?.number, 0...(words.count - 1)) {
                    MorphingText(words, color: .primary, selectedIndex: index)
                        .font(HanlinTypography.title2.weight(.medium))
                        .accessibilityLabel(words[index])
                } else { unavailable }
            case "MotionHoldConfirm":
                if let label = text("label"), !label.isEmpty,
                   let hint = text("hint"), !hint.isEmpty {
                    HoldToConfirmButton(label, color: .accentColor) {
                        guard element.isEnabled, p["hasAction"] == .bool(true) else { return }
                        actions.performAction()
                    }
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityHint(Text(verbatim: hint))
                    .accessibilityIdentifier("hanlin-motion-hold-confirm-\(element.id)")
                    .allowsHitTesting(element.isEnabled && p["hasAction"] == .bool(true))
                    .disabled(!element.isEnabled || p["hasAction"] != .bool(true))
                } else { unavailable }
            case "MotionConfirm":
                if let label = text("label"), !label.isEmpty {
                    SlideToConfirm(label) {
                        guard element.isEnabled, p["hasAction"] == .bool(true) else { return }
                        actions.performAction()
                    }
                    .disabled(!element.isEnabled || p["hasAction"] != .bool(true))
                    .transaction { transaction in
                        if reduceMotion {
                            transaction.disablesAnimations = true
                            transaction.animation = nil
                        }
                    }
                } else { unavailable }
            case "MotionDownload":
                if let label = text("label", maxLength: 30), p["progress"] == .null || number("progress", in: 0...1) != nil {
                    let progress = number("progress", in: 0...1)
                    DownloadButton(label, progress: progress) {
                        guard element.isEnabled, p["hasAction"] == .bool(true) else { return }
                        actions.performAction()
                    }
                    // Keep the host's action name while the original button
                    // morphs; progress belongs in its localized value.
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityValue(progress.map { value in
                        value >= 1
                            ? Text("Completed", bundle: HanlinLocalization.bundle)
                            : Text(verbatim: (Double(Int(value * 100)) / 100)
                                .formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                    } ?? Text(verbatim: ""))
                    .disabled(!element.isEnabled || p["hasAction"] != .bool(true))
                } else { unavailable }
            case "MotionProgressRing":
                if let value = number("value", in: 0...1) {
                    VStack(spacing: 6) {
                        ProgressRing(progress: value, colors: [.accentColor.opacity(0.5),.accentColor])
                            .frame(width: 108,height:108)
                        caption(text("label"))
                    }
                } else { unavailable }
            case "MotionStudyCard":
                if let front=text("front",maxLength:500), let back=text("back",maxLength:1000), text("name",maxLength:80) != nil {
                    let flipped = actions.value(fallback:p["currentValue"])?.bool ?? false
                    Button {
                        guard element.isEnabled else { return }
                        // Multiple activations can precede the next evaluated
                        // view. Read the original synchronous pending owner now.
                        let current = actions.value(fallback:p["currentValue"])?.bool ?? false
                        actions.setValue(.bool(!current))
                    } label: {
                        FlipCard(isFlipped:flipped) {
                            Text(front).font(HanlinTypography.body.weight(.medium)).padding(16)
                                .frame(maxWidth:.infinity,minHeight:120)
                                .background(.quaternary,in:RoundedRectangle(cornerRadius:14))
                        } back: {
                            Text(back).font(HanlinTypography.body).padding(16)
                                .frame(maxWidth:.infinity,minHeight:120)
                                .background(.quaternary,in:RoundedRectangle(cornerRadius:14))
                        }
                    }.buttonStyle(.plain).disabled(!element.isEnabled)
                    .accessibilityLabel(Text(verbatim:flipped ? back : front))
                    .accessibilityIdentifier("hanlin-study-card")
                } else { unavailable }
            case "MotionFan":
                if let items = fanItems, let spread = p["spread"]?.bool {
                    FanStack(items, isSpread: spread, angle: 8, spacing: 28) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.title).font(HanlinTypography.caption).foregroundStyle(.secondary).lineLimit(2)
                            Text(item.value).font(HanlinTypography.title3.weight(.semibold)).lineLimit(2)
                        }
                        .padding(12).frame(width: 104, height: 112, alignment: .leading)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.secondary.opacity(0.18)) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 156)
                } else { unavailable }
            case "MotionReadingProgress":
                if let reading = readingProgressConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: reading.label)
                            .font(HanlinTypography.subheadline)
                            .accessibilityAddTraits(.isHeader)
                        ReadingProgressScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(reading.paragraphs.indices, id: \.self) { index in
                                    Text(verbatim: reading.paragraphs[index])
                                        .font(HanlinTypography.body)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .accessibilityIdentifier("hanlin-motion-reading-paragraph-\(element.id)-\(index)")
                                }
                            }
                            .padding(12)
                        }
                        .frame(height: reading.height)
                        .scrollDisabled(!element.isEnabled)
                        .accessibilityIdentifier("hanlin-motion-reading-\(element.id)")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else { unavailable }
            case "MotionStackingCards":
                if let deck = stackingCardsConfiguration {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: deck.label)
                            .font(HanlinTypography.subheadline)
                            .accessibilityAddTraits(.isHeader)
                        GeometryReader { viewport in
                            ScrollView {
                                VStack(spacing: 16) {
                                    ForEach(deck.cards) { card in
                                        StackingCardSurface(card: card, elementID: element.id,
                                                            viewport: viewport.size)
                                    }
                                }
                                .padding(16)
                            }
                            .scrollDisabled(!element.isEnabled)
                            .accessibilityIdentifier("hanlin-motion-stacking-\(element.id)")
                        }
                        .frame(height: deck.height)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else { unavailable }
            default: unavailable
            }
        }
    }

    private struct ReadingProgressConfiguration {
        let label: String
        let paragraphs: [String]
        let height: CGFloat
    }

    private var readingProgressConfiguration: ReadingProgressConfiguration? {
        guard let label = text("label"), !label.isEmpty, label.utf16.count <= 160,
              let values = p["paragraphs"]?.array, (1...16).contains(values.count) else { return nil }
        let paragraphs = values.compactMap(\.string)
        guard paragraphs.count == values.count,
              paragraphs.allSatisfy({ !$0.isEmpty && $0.utf16.count <= 800 }) else { return nil }
        let height: Double
        if let supplied = p["height"], supplied != .null {
            guard let value = bounded(supplied.number, 120...480) else { return nil }
            height = value
        } else {
            height = 240
        }
        return ReadingProgressConfiguration(label: label, paragraphs: paragraphs, height: CGFloat(height))
    }

    private struct StackingCard: Identifiable {
        let key: String
        let title: String
        let body: String
        // Match JavaScript's exact IDs rather than Swift's canonical-equivalent
        // String equality. This is identity only, not another state owner.
        var id: Data { Data(key.utf8) }
    }

    private struct StackingCardsConfiguration {
        let label: String
        let cards: [StackingCard]
        let height: CGFloat
    }

    private var stackingCardsConfiguration: StackingCardsConfiguration? {
        func literal(_ value: PresentationValue?, limit: Int) -> String? {
            guard let text = value?.string, !text.isEmpty,
                  text.utf16.count <= limit else { return nil }
            return text
        }
        guard let label = literal(p["label"], limit: 160),
              let values = p["cards"]?.array, (1...12).contains(values.count) else { return nil }
        var cards: [StackingCard] = []
        for value in values {
            guard let row = value.object,
                  let key = literal(row["id"], limit: 80),
                  let title = literal(row["title"], limit: 160),
                  let body = literal(row["body"], limit: 1000) else { return nil }
            cards.append(StackingCard(key: key, title: title, body: body))
        }
        guard Set(cards.map(\.id)).count == cards.count else { return nil }
        let height: Double
        if let supplied = p["height"], supplied != .null {
            guard let value = bounded(supplied.number, 120...480) else { return nil }
            height = value
        } else {
            height = 240
        }
        return StackingCardsConfiguration(label: label, cards: cards, height: CGFloat(height))
    }

    /// The original pin effect assumes a card fits in its viewport. Tall text
    /// must keep ordinary scrolling so no lower lines become unreachable.
    /// This measurement is transient layout state local to the stable card.
    private struct StackingCardSurface: View {
        let card: StackingCard
        let elementID: String
        let viewport: CGSize
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        @Environment(\.layoutDirection) private var layoutDirection
        @Environment(\.locale) private var locale
        @State private var measurement: Measurement?

        private struct Layout: Equatable {
            let title: Data
            let body: Data
            let width: CGFloat
            let dynamicTypeSize: DynamicTypeSize
            let layoutDirection: LayoutDirection
            let localeIdentifier: String
        }

        private struct Measurement: Equatable {
            let layout: Layout
            let height: CGFloat
        }

        private var layout: Layout {
            Layout(title: Data(card.title.utf8), body: Data(card.body.utf8),
                   width: viewport.width, dynamicTypeSize: dynamicTypeSize,
                   layoutDirection: layoutDirection, localeIdentifier: locale.identifier)
        }

        private var fitsViewport: Bool {
            guard viewport.width.isFinite, viewport.width > 0,
                  viewport.height.isFinite, viewport.height > 32,
                  let measurement, measurement.layout == layout,
                  measurement.height.isFinite, measurement.height > 0 else { return false }
            return measurement.height <= viewport.height - 32
        }

        @ViewBuilder var body: some View {
            if fitsViewport {
                measuredContent.stackingCard()
            } else {
                measuredContent
            }
        }

        private var measuredContent: some View {
            let currentLayout = layout
            return VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: card.title)
                    .font(HanlinTypography.body.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: card.body)
                    .font(HanlinTypography.body)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 180, alignment: .topLeading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.secondary.opacity(0.18)) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-motion-stacking-card-\(elementID)-\(card.key)")
            .onGeometryChange(for: Measurement.self) { proxy in
                Measurement(layout: currentLayout, height: proxy.size.height)
            } action: { next in
                measurement = next.height.isFinite && next.height > 0 ? next : nil
            }
        }
    }

    #if canImport(Reorderable)
    private struct ReorderItem: Identifiable {
        let key: String
        let label: String
        // Preserve the original JS string identity, including distinct UTF-8
        // spellings that Swift String otherwise compares canonically.
        var id: Data { Data(key.utf8) }
    }

    private struct ReorderConfiguration {
        let label: String
        let positionLabel: String
        let earlierLabel: String
        let laterLabel: String
        let items: [ReorderItem]
        let value: [String]
        let ordered: [ReorderItem]
    }

    private func reorderValue(_ value: PresentationValue?, items: [ReorderItem]) -> [String]? {
        guard let values = value?.array, values.count == items.count else { return nil }
        let keys = values.compactMap(\.string)
        guard keys.count == values.count else { return nil }
        let identities = keys.map { Data($0.utf8) }
        guard Set(identities).count == identities.count,
              Set(identities) == Set(items.map(\.id)) else { return nil }
        return keys
    }

    private var reorderConfiguration: ReorderConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let positionLabel = text("positionLabel", maxLength: 80), !positionLabel.isEmpty,
              let earlierLabel = text("moveEarlierLabel", maxLength: 80), !earlierLabel.isEmpty,
              let laterLabel = text("moveLaterLabel", maxLength: 80), !laterLabel.isEmpty,
              !earlierLabel.utf8.elementsEqual(laterLabel.utf8),
              let rows = p["items"]?.array else { return nil }
        let items = rows.compactMap { value -> ReorderItem? in
            guard let row = value.object,
                  let key = row["id"]?.string, !key.isEmpty, key.count <= 80,
                  let label = row["label"]?.string, !label.isEmpty, label.count <= 160 else { return nil }
            return ReorderItem(key: key, label: label)
        }
        guard items.count == rows.count, Set(items.map(\.id)).count == items.count,
              let fallback = reorderValue(p["defaultValue"], items: items),
              p["currentValue"] == nil || p["currentValue"] == .null
                  || reorderValue(p["currentValue"], items: items) != nil else { return nil }
        let pending = actions.value(fallback: p["currentValue"])
        let value: [String]
        if pending == nil || pending == .null { value = fallback }
        else {
            guard let current = reorderValue(pending, items: items) else { return nil }
            value = current
        }
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let ordered = value.compactMap { byID[Data($0.utf8)] }
        guard ordered.count == items.count else { return nil }
        return ReorderConfiguration(label: label, positionLabel: positionLabel,
            earlierLabel: earlierLabel, laterLabel: laterLabel, items: items, value: value, ordered: ordered)
    }

    private func currentReorderValue(_ configuration: ReorderConfiguration) -> [String]? {
        let pending = actions.value(fallback: p["currentValue"])
        if pending == nil || pending == .null { return configuration.value }
        return reorderValue(pending, items: configuration.items)
    }

    private func moveReorderItem(_ key: String, relativeTo target: String, after: Bool,
                                 configuration: ReorderConfiguration) {
        guard element.isEnabled, let current = currentReorderValue(configuration),
              let from = current.firstIndex(where: { $0.utf8.elementsEqual(key.utf8) }),
              let to = current.firstIndex(where: { $0.utf8.elementsEqual(target.utf8) }),
              from != to else { return }
        var next = current
        // Exactly the original .move insertion convention. Stable IDs map the
        // callback's rendered indices onto the latest pending owner. A repeated
        // crossing remains before/after its target instead of toggling a stale
        // pair, and a later callback never moves a different card by accident.
        next.move(fromOffsets: IndexSet(integer: from), toOffset: after ? to + 1 : to)
        guard !zip(next, current).allSatisfy({ pair in pair.0.utf8.elementsEqual(pair.1.utf8) }) else { return }
        actions.setValue(.array(next.map { .string($0) }))
    }

    private func moveReorderItem(_ key: String, by distance: Int, configuration: ReorderConfiguration) {
        guard element.isEnabled, let current = currentReorderValue(configuration),
              let from = current.firstIndex(where: { $0.utf8.elementsEqual(key.utf8) }),
              current.indices.contains(from + distance) else { return }
        moveReorderItem(key, relativeTo: current[from + distance], after: distance > 0,
                        configuration: configuration)
    }

    private func reorderPosition(_ key: String, configuration: ReorderConfiguration) -> String {
        guard let current = currentReorderValue(configuration),
              let index = current.firstIndex(where: { $0.utf8.elementsEqual(key.utf8) }) else { return "" }
        return configuration.positionLabel + " " + (index + 1).formatted(.number.locale(locale))
            + " / " + current.count.formatted(.number.locale(locale))
    }

    private func originalReorder(_ configuration: ReorderConfiguration) -> some View {
        ScrollView(.horizontal) {
            ReorderableHStack(configuration.ordered, onMove: { from, to in
                guard configuration.ordered.indices.contains(from),
                      configuration.ordered.indices.contains(to), from != to else { return }
                moveReorderItem(configuration.ordered[from].key,
                    relativeTo: configuration.ordered[to].key, after: to > from,
                    configuration: configuration)
            }) { item in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal")
                        .foregroundStyle(.secondary).padding(10)
                        .dragHandle().accessibilityHidden(true)
                    Text(verbatim: item.label).font(HanlinTypography.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 176, alignment: .leading).padding(8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .padding(4)
                // Labels keep the host language. The original drag axis remains
                // physically left-to-right; mirrored RTL dragging is not claimed.
                .environment(\.layoutDirection, layoutDirection)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: configuration.label + ", " + item.label))
                .accessibilityValue(Text(verbatim: reorderPosition(item.key, configuration: configuration)))
                .accessibilityAction(named: Text(verbatim: configuration.earlierLabel)) {
                    moveReorderItem(item.key, by: -1, configuration: configuration)
                }
                .accessibilityAction(named: Text(verbatim: configuration.laterLabel)) {
                    moveReorderItem(item.key, by: 1, configuration: configuration)
                }
                .disabled(!element.isEnabled)
            }
            // Only true membership changes reset upstream transient drag state.
            // Order edits, label changes, Set/Reset and equal hydration retain it.
            .id(Set(configuration.items.map(\.id)))
            .dragDisabled(!element.isEnabled)
            .allowsHitTesting(element.isEnabled)
            .disabled(!element.isEnabled)
            .transaction { transaction in
                if reduceMotion { transaction.animation = nil; transaction.disablesAnimations = true }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .contain)
        // Use the original default manual scrolling. The optional upstream
        // edge-autoscroll task is not started by this adapter.
    }
    #endif

    private enum PointAxis: Equatable { case x, y }

    private struct PointValue {
        let x: Double
        let y: Double
    }

    private struct PointSliderConfiguration {
        let label: String
        let xLabel: String
        let yLabel: String
        let increaseYLabel: String
        let decreaseYLabel: String
        let xBounds: ClosedRange<Double>
        let yBounds: ClosedRange<Double>
        let xStep: Double
        let yStep: Double
        let value: PointValue
    }

    private func pointBounds(_ minimumKey: String, _ maximumKey: String) -> ClosedRange<Double>? {
        guard let minimum = p[minimumKey]?.number, let maximum = p[maximumKey]?.number,
              minimum.isFinite, maximum.isFinite, minimum < maximum,
              (maximum - minimum).isFinite else { return nil }
        return minimum...maximum
    }

    private func pointValue(_ value: PresentationValue?, xBounds: ClosedRange<Double>,
                            yBounds: ClosedRange<Double>) -> PointValue? {
        guard let pair = value?.array, pair.count == 2,
              let x = bounded(pair[0].number, xBounds),
              let y = bounded(pair[1].number, yBounds) else { return nil }
        // Coordinates are independent: x > y is valid and never reordered.
        return PointValue(x: x, y: y)
    }

    private var pointSliderConfiguration: PointSliderConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let xLabel = text("xLabel", maxLength: 80), !xLabel.isEmpty,
              let yLabel = text("yLabel", maxLength: 80), !yLabel.isEmpty,
              let increaseYLabel = text("increaseYLabel", maxLength: 80), !increaseYLabel.isEmpty,
              let decreaseYLabel = text("decreaseYLabel", maxLength: 80), !decreaseYLabel.isEmpty,
              increaseYLabel != decreaseYLabel,
              let xBounds = pointBounds("xMinimum", "xMaximum"),
              let yBounds = pointBounds("yMinimum", "yMaximum"),
              p["xStep"] == nil || p["xStep"] == .null || p["xStep"]?.number != nil,
              p["yStep"] == nil || p["yStep"] == .null || p["yStep"]?.number != nil else { return nil }
        let xStep = p["xStep"]?.number ?? 0.001
        let yStep = p["yStep"]?.number ?? 0.001
        guard xStep.isFinite, xStep > 0, yStep.isFinite, yStep > 0,
              let fallback = pointValue(p["defaultValue"], xBounds: xBounds, yBounds: yBounds),
              p["currentValue"] == nil || p["currentValue"] == .null
                  || pointValue(p["currentValue"], xBounds: xBounds, yBounds: yBounds) != nil else { return nil }
        let pending = actions.value(fallback: p["currentValue"])
        let value: PointValue
        if pending == nil || pending == .null {
            value = fallback
        } else {
            guard let current = pointValue(pending, xBounds: xBounds, yBounds: yBounds) else { return nil }
            value = current
        }
        return PointSliderConfiguration(label: label, xLabel: xLabel, yLabel: yLabel,
            increaseYLabel: increaseYLabel, decreaseYLabel: decreaseYLabel,
            xBounds: xBounds, yBounds: yBounds, xStep: xStep, yStep: yStep, value: value)
    }

    private func currentPointValue(_ configuration: PointSliderConfiguration) -> PointValue? {
        let pending = actions.value(fallback: p["currentValue"])
        if pending == nil || pending == .null { return configuration.value }
        return pointValue(pending, xBounds: configuration.xBounds, yBounds: configuration.yBounds)
    }

    private func pointBinding(_ configuration: PointSliderConfiguration, axis: PointAxis) -> Binding<Double> {
        Binding(get: {
            let pair = currentPointValue(configuration) ?? configuration.value
            return axis == .x ? pair.x : pair.y
        }, set: { value in
            let bounds = axis == .x ? configuration.xBounds : configuration.yBounds
            guard element.isEnabled, value.isFinite, bounds.contains(value),
                  let pair = currentPointValue(configuration) else { return }
            // Upstream drag writes x then y. Each setter must merge into the
            // latest original pending pair, never the previous render snapshot.
            let next = axis == .x ? PointValue(x: value, y: pair.y) : PointValue(x: pair.x, y: value)
            actions.setValue(.array([.number(next.x), .number(next.y)]))
        })
    }

    private func pointValueLabel(_ configuration: PointSliderConfiguration) -> String {
        configuration.xLabel + ": " + configuration.value.x.formatted(.number.locale(locale))
            + ", " + configuration.yLabel + ": " + configuration.value.y.formatted(.number.locale(locale))
    }

    private func originalPointSlider(_ configuration: PointSliderConfiguration) -> some View {
        Sliders.PointSlider(
            x: pointBinding(configuration, axis: .x), xBounds: configuration.xBounds, xStep: configuration.xStep,
            y: pointBinding(configuration, axis: .y), yBounds: configuration.yBounds, yStep: configuration.yStep)
            .pointSliderStyle(Sliders.RectangularPointSliderStyle(
                thumb: Sliders.DefaultThumb()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: configuration.label + ", " + configuration.xLabel))
                    .accessibilityValue(Text(verbatim: pointValueLabel(configuration)))
                    .accessibilityAdjustableAction { direction in
                        adjustPointThumb(axis: .x, direction: direction)
                    }
                    .accessibilityAction(named: Text(verbatim: configuration.increaseYLabel)) {
                        adjustPointThumb(axis: .y, direction: .increment)
                    }
                    .accessibilityAction(named: Text(verbatim: configuration.decreaseYLabel)) {
                        adjustPointThumb(axis: .y, direction: .decrement)
                    }
            ))
            // Only the original control is mirrored for RTL. Upstream local
            // coordinates, thumb drag/snap math and default empty options stay
            // unchanged; y still increases upward. Text is outside this mirror.
            .frame(height: 180)
            .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1, y: 1)
            .allowsHitTesting(element.isEnabled)
            .disabled(!element.isEnabled)
    }

    private func adjustPointThumb(axis: PointAxis, direction: AccessibilityAdjustmentDirection) {
        guard element.isEnabled, let configuration = pointSliderConfiguration else { return }
        let old = axis == .x ? configuration.value.x : configuration.value.y
        let bounds = axis == .x ? configuration.xBounds : configuration.yBounds
        let step = axis == .x ? configuration.xStep : configuration.yStep
        let proposed: Double
        switch direction {
        case .increment: proposed = min(bounds.upperBound, old + step)
        case .decrement: proposed = max(bounds.lowerBound, old - step)
        @unknown default: return
        }
        guard proposed.isFinite else { return }
        // Public axis actions take one bounded step through the same Binding.
        // They do not claim to reproduce upstream off-grid pointer snapping.
        pointBinding(configuration, axis: axis).wrappedValue = proposed
    }

    private struct VerticalSliderConfiguration {
        let label: String
        let bounds: ClosedRange<Double>
        let step: Double
        let value: Double
    }

    private var verticalSliderConfiguration: VerticalSliderConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let minimum = p["minimum"]?.number, let maximum = p["maximum"]?.number,
              minimum.isFinite, maximum.isFinite, minimum < maximum,
              (maximum - minimum).isFinite,
              p["step"] == nil || p["step"] == .null || p["step"]?.number != nil else { return nil }
        let step = p["step"]?.number ?? 0.001 // Original floating-point initializer default.
        guard step.isFinite, step > 0 else { return nil }
        let bounds = minimum...maximum
        guard let fallback = bounded(p["defaultValue"]?.number, bounds),
              p["currentValue"] == nil || p["currentValue"] == .null
                  || bounded(p["currentValue"]?.number, bounds) != nil else { return nil }
        let pending = actions.value(fallback: p["currentValue"])
        let value: Double
        if pending == nil || pending == .null {
            value = fallback
        } else {
            guard let current = bounded(pending?.number, bounds) else { return nil }
            value = current
        }
        return VerticalSliderConfiguration(label: label, bounds: bounds, step: step, value: value)
    }

    private func verticalSliderBinding(_ configuration: VerticalSliderConfiguration) -> Binding<Double> {
        Binding(get: {
            // Original pointer and adjustable actions use the same pending
            // scalar owner, including zero and successive edits before render.
            bounded(actions.value(fallback: p["currentValue"])?.number, configuration.bounds)
                ?? configuration.value
        }, set: { value in
            guard element.isEnabled, value.isFinite, configuration.bounds.contains(value) else { return }
            actions.setValue(.number(value))
        })
    }

    private func originalVerticalSlider(_ configuration: VerticalSliderConfiguration) -> some View {
        Sliders.ValueSlider(value: verticalSliderBinding(configuration),
                            in: configuration.bounds, step: configuration.step)
            .valueSliderStyle(Sliders.VerticalValueSliderStyle(
                thumb: Sliders.DefaultThumb()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: configuration.label))
                    .accessibilityValue(Text(verbatim: configuration.value.formatted(.number.locale(locale))))
                    .accessibilityAdjustableAction { direction in
                        adjustVerticalThumb(direction: direction)
                    }
            ))
            // Preserve the original 44-point thumb interaction width and
            // upward value direction in both host locales. Options stay at
            // the original empty default: no interactive-track gesture added.
            .frame(width: 44, height: 180)
            .allowsHitTesting(element.isEnabled)
            .disabled(!element.isEnabled)
    }

    private func adjustVerticalThumb(direction: AccessibilityAdjustmentDirection) {
        guard element.isEnabled, let configuration = verticalSliderConfiguration else { return }
        let proposed: Double
        switch direction {
        case .increment: proposed = min(configuration.bounds.upperBound, configuration.value + configuration.step)
        case .decrement: proposed = max(configuration.bounds.lowerBound, configuration.value - configuration.step)
        @unknown default: return
        }
        guard proposed.isFinite else { return }
        // One public adjustable step, bounded by the supplied domain. Original
        // pointer drag and its snapping math remain entirely upstream.
        verticalSliderBinding(configuration).wrappedValue = proposed
    }

    private struct RangeConfiguration {
        let label: String
        let lowerLabel: String
        let upperLabel: String
        let bounds: ClosedRange<Double>
        let step: Double
        let value: ClosedRange<Double>
    }

    private func rangeValue(_ value: PresentationValue?, in bounds: ClosedRange<Double>) -> ClosedRange<Double>? {
        guard let pair = value?.array, pair.count == 2,
              let lower = pair[0].number, let upper = pair[1].number,
              lower.isFinite, upper.isFinite, lower <= upper,
              bounds.contains(lower), bounds.contains(upper) else { return nil }
        return lower...upper
    }

    private var rangeConfiguration: RangeConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let lowerLabel = text("lowerLabel", maxLength: 80), !lowerLabel.isEmpty,
              let upperLabel = text("upperLabel", maxLength: 80), !upperLabel.isEmpty,
              let minimum = p["minimum"]?.number, let maximum = p["maximum"]?.number,
              minimum.isFinite, maximum.isFinite, minimum < maximum,
              (maximum - minimum).isFinite,
              p["step"] == nil || p["step"] == .null || p["step"]?.number != nil else { return nil }
        let step = p["step"]?.number ?? 0.001 // Original floating-point initializer default.
        guard step.isFinite, step > 0 else { return nil }
        let bounds = minimum...maximum
        guard let fallback = rangeValue(p["defaultValue"], in: bounds),
              p["currentValue"] == nil || p["currentValue"] == .null
                  || rangeValue(p["currentValue"], in: bounds) != nil else { return nil }
        let pending = actions.value(fallback: p["currentValue"])
        let value: ClosedRange<Double>
        if pending == nil || pending == .null {
            value = fallback
        } else {
            guard let current = rangeValue(pending, in: bounds) else { return nil }
            value = current
        }
        return RangeConfiguration(label: label, lowerLabel: lowerLabel, upperLabel: upperLabel,
                                  bounds: bounds, step: step, value: value)
    }

    private func rangeBinding(_ configuration: RangeConfiguration) -> Binding<ClosedRange<Double>> {
        Binding(get: {
            // Both original handles read the same pending field owner. There is
            // no separate lower/upper store and no delayed snapshot overwrite.
            rangeValue(actions.value(fallback: p["currentValue"]), in: configuration.bounds)
                ?? configuration.value
        }, set: { value in
            guard element.isEnabled, value.lowerBound.isFinite, value.upperBound.isFinite,
                  configuration.bounds.contains(value.lowerBound),
                  configuration.bounds.contains(value.upperBound) else { return }
            actions.setValue(.array([.number(value.lowerBound), .number(value.upperBound)]))
        })
    }

    private func originalRangeSlider(_ configuration: RangeConfiguration) -> some View {
        Sliders.RangeSlider(range: rangeBinding(configuration), in: configuration.bounds, step: configuration.step)
            .rangeSliderStyle(Sliders.HorizontalRangeSliderStyle(
                lowerThumb: rangeThumb(configuration, lower: true),
                upperThumb: rangeThumb(configuration, lower: false)
            ))
            .frame(height: 44) // Original default thumb interaction height.
            // The original track and gesture operate in local x coordinates.
            // Only the visual control is mirrored; labels and values retain
            // the host's normal text direction.
            .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1, y: 1)
            .allowsHitTesting(element.isEnabled)
            .disabled(!element.isEnabled)
    }

    private func rangeThumb(_ configuration: RangeConfiguration, lower: Bool) -> some View {
        Sliders.DefaultThumb()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: lower ? configuration.lowerLabel : configuration.upperLabel))
            .accessibilityValue(Text(verbatim: (lower ? configuration.value.lowerBound : configuration.value.upperBound)
                .formatted(.number.locale(locale))))
            .accessibilityAdjustableAction { direction in
                adjustRangeThumb(lower: lower, direction: direction)
            }
    }

    private func adjustRangeThumb(lower: Bool, direction: AccessibilityAdjustmentDirection) {
        guard element.isEnabled, let configuration = rangeConfiguration else { return }
        let value = configuration.value
        let old = lower ? value.lowerBound : value.upperBound
        let proposed: Double
        switch direction {
        case .increment: proposed = min(configuration.bounds.upperBound, old + configuration.step)
        case .decrement: proposed = max(configuration.bounds.lowerBound, old - configuration.step)
        @unknown default: return
        }
        guard proposed.isFinite else { return }
        // The original default style uses forceAdjacentValue and distance
        // 0...infinity. Crossing pushes the other endpoint, rather than swapping
        // handle identities. The public thumb action uses that same Binding.
        let next = lower
            ? proposed...max(proposed, value.upperBound)
            : min(value.lowerBound, proposed)...proposed
        rangeBinding(configuration).wrappedValue = next
    }

    private struct PullCordConfiguration {
        let label: String
        let onLabel: String
        let offLabel: String
        let isOn: Bool
    }

    private var pullCordConfiguration: PullCordConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let onLabel = text("onLabel", maxLength: 80), !onLabel.isEmpty,
              let offLabel = text("offLabel", maxLength: 80), !offLabel.isEmpty,
              p["defaultValue"] == nil || p["defaultValue"] == .null
                  || p["defaultValue"]?.bool != nil,
              p["currentValue"] == nil || p["currentValue"] == .null
                  || p["currentValue"]?.bool != nil else { return nil }
        let current = actions.value(fallback: p["currentValue"])
        guard current == nil || current == .null || current?.bool != nil else { return nil }
        return PullCordConfiguration(label: label, onLabel: onLabel, offLabel: offLabel,
                                     isOn: current?.bool ?? p["defaultValue"]?.bool ?? false)
    }

    private struct ScratchIdentity: Hashable {
        let revealed: Bool
        let resetRevision: Int
    }

    private struct ScratchConfiguration {
        let label: String
        let answer: String
        let revealed: Bool
        let resetRevision: Int
    }

    private var scratchConfiguration: ScratchConfiguration? {
        guard let name = text("name", maxLength: 80), !name.isEmpty,
              let label = text("label"), !label.isEmpty,
              let answer = text("answer", maxLength: 1000), !answer.isEmpty,
              let resetRevision = integer(p["scratchResetRevision"]?.number, 0...9_007_199_254_740_991),
              p["defaultValue"] == nil || p["defaultValue"] == .null
                  || p["defaultValue"]?.bool != nil,
              p["currentValue"] == nil || p["currentValue"] == .null
                  || p["currentValue"]?.bool != nil else { return nil }
        let current = actions.value(fallback: p["currentValue"])
        guard current == nil || current == .null || current?.bool != nil else { return nil }
        return ScratchConfiguration(label: label, answer: answer,
                                    revealed: current?.bool ?? p["defaultValue"]?.bool ?? false,
                                    resetRevision: resetRevision)
    }

    // The original ScratchModifier.onReveal and the accessible reveal Button
    // share this production callback; neither owns a second application value.
    private func revealScratch() {
        guard element.typeName == "MotionScratch", element.isEnabled,
              let card = scratchConfiguration, !card.revealed else { return }
        actions.setValue(.bool(true))
    }

    private func scratchAnswer(_ answer: String) -> some View {
        Text(verbatim: answer).font(HanlinTypography.body)
            .padding(16).frame(maxWidth: .infinity, minHeight: 120)
            .background(.quaternary)
    }

    private var tabItems: [BouncyTabBar.Item]? {
        guard let array = p["items"]?.array, (2...5).contains(array.count) else { return nil }
        let items = array.compactMap { item -> BouncyTabBar.Item? in
            guard let object = item.object,
                  let symbol = object["symbol"]?.string, !symbol.isEmpty, symbol.count <= 80,
                  let title = object["title"]?.string, !title.isEmpty, title.count <= 32 else { return nil }
            return .init(symbol, title)
        }
        return items.count == array.count ? items : nil
    }

    private struct FanItem: Identifiable {
        let id: Int; let title: String; let value: String
    }
    private var fanItems: [FanItem]? {
        guard let array = p["items"]?.array, (1...5).contains(array.count) else { return nil }
        let items = array.enumerated().compactMap { index, item -> FanItem? in
            guard let object = item.object, let title = object["title"]?.string,
                  let value = object["value"]?.string, title.count <= 50, value.count <= 30 else { return nil }
            return .init(id: index, title: title, value: value)
        }
        return items.count == array.count ? items : nil
    }
}
#endif
