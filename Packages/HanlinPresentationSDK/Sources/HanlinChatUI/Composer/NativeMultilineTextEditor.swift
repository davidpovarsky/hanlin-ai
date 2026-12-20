import HanlinLocalization
#if canImport(UIKit)
//
//  NativeMultilineTextEditor.swift
//  AI_HLY
//
//  Native multiline UITextView-backed composer editor embedded inside the
//  original BLUE ChatViewBottom.swift shell.
//

import SwiftUI
import HanlinPresentationKit
import UniformTypeIdentifiers
import UIKit

public struct ComposerHeightPreferenceKey: PreferenceKey {
    public static let defaultValue: CGFloat = 0
    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Reads the selection from the existing editor without taking over its delegate.
/// The host applies the returned edit to its authoritative draft and SelectionRequest.
@MainActor
public final class HanlinPromptEditorAnchor {
    private weak var editor: UITextView?

    public init() {}

    public func observe(_ view: UITextView, event: NativeMultilineTextEditor.LifecycleEvent) {
        switch event {
        case .attached, .focusChanged:
            editor = view
        case .detached:
            if editor === view { editor = nil }
        }
    }

    public func selection(in draft: String) -> NSRange? {
        guard let editor, editor.markedTextRange == nil,
              let shown = editor.text, shown.utf8.elementsEqual(draft.utf8),
              Range(editor.selectedRange, in: draft) != nil else { return nil }
        return editor.selectedRange
    }

    public func inserting(_ content: String, into draft: String) -> (text: String, selection: NSRange)? {
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard editor?.markedTextRange == nil else { return nil }
        var insertion = draft.endIndex
        if let editor, let shown = editor.text, shown.utf8.elementsEqual(draft.utf8),
           let selection = Range(editor.selectedRange, in: draft) {
            // A selected passage is often the text the prompt is meant to act on.
            // Insert before it instead of deleting it.
            insertion = selection.lowerBound
        }
        let before = draft[..<insertion]
        let after = draft[insertion...]
        let leading = before.last?.isWhitespace == false && content.first?.isWhitespace == false ? "\n" : ""
        let trailing = after.first?.isWhitespace == false && content.last?.isWhitespace == false ? "\n" : ""
        let prefix = String(before) + leading + content + trailing
        return (prefix + String(after), NSRange(location: prefix.utf16.count, length: 0))
    }
}

public struct NativeMultilineTextEditor: UIViewRepresentable {
    /// One host-owned draft value, with explicit ownership and write identity.
    /// A host changes revision for every authoritative write, including an
    /// explicit clear whose string equals the preceding rendered value.
    public struct TextState: Equatable, Sendable {
        public let ownerID: UUID
        public let revision: UUID
        public let text: String

        public init(ownerID: UUID, revision: UUID, text: String) {
            self.ownerID = ownerID
            self.revision = revision
            self.text = text
        }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.ownerID == rhs.ownerID && lhs.revision == rhs.revision
                && lhs.text.utf8.elementsEqual(rhs.text.utf8)
        }
    }

    /// One-shot caret placement after an explicit suggestion replacement.
    /// It is accepted only for the matching text and draft owner. A host can
    /// explicitly return keyboard focus to that same mounted editor.
    public struct SelectionRequest: Sendable {
        public let id: UUID
        public let ownerID: UUID?
        public let text: String
        public let range: NSRange
        public let requestsFocus: Bool

        public init(text: String, range: NSRange, ownerID: UUID? = nil,
                    requestsFocus: Bool = false) {
            self.id = UUID()
            self.ownerID = ownerID
            self.text = text
            self.range = range
            self.requestsFocus = requestsFocus
        }
    }

    /// Reports the existing native view to its owning host without changing text or focus.
    public enum LifecycleEvent: Sendable {
        case attached
        case focusChanged(Bool)
        case detached
    }

    var expandedInputConfiguration: ExpandedInputConfiguration?
    @Binding var text: String
    @Binding var textHeight: CGFloat
    var placeholderText: String = String(localized: "Message", bundle: HanlinLocalization.bundle)
    var minHeight: CGFloat = 38
    var maxHeight: CGFloat = 140
    var usesAutomaticLineLimits = false
    var onNaturalHeightChange: ((CGFloat) -> Void)?
    var onPasteImage: ((UIImage) -> Void)?
    var onPasteFile: ((URL) -> Void)?
    var onPasteFileData: ((Data, String) -> Void)?
    var onSendMessage: (() -> Void)?
    var onMentionTriggered: (() -> Void)?
    var onCapabilityQueryChange: ((HanlinComposerCapabilityQuery?) -> Void)?
    var selectionRequest: SelectionRequest?
    var onFocusChange: ((Bool) -> Void)? = nil
    var onLifecycleEvent: ((UITextView, LifecycleEvent) -> Void)? = nil
    /// Optional synchronous read of the same owner mutated by the text Binding.
    /// Hosts that retain bindings across independently rendered views provide
    /// this to avoid replaying a render snapshot over a newer native edit.
    var readCurrentTextState: (() -> TextState?)? = nil

    private var currentTextState: TextState? {
        readCurrentTextState?()
    }

    private var currentText: String {
        currentTextState?.text ?? text
    }

    public init(text: Binding<String>, textHeight: Binding<CGFloat>,
                placeholderText: String = String(localized: "Message", bundle: HanlinLocalization.bundle),
                minHeight: CGFloat = 38, maxHeight: CGFloat = 140,
                usesAutomaticLineLimits: Bool = false,
                onNaturalHeightChange: ((CGFloat) -> Void)? = nil,
                onPasteImage: ((UIImage) -> Void)? = nil,
                onPasteFile: ((URL) -> Void)? = nil,
                onPasteFileData: ((Data, String) -> Void)? = nil,
                onSendMessage: (() -> Void)? = nil,
                onMentionTriggered: (() -> Void)? = nil,
                onFocusChange: ((Bool) -> Void)? = nil,
                onLifecycleEvent: ((UITextView, LifecycleEvent) -> Void)? = nil,
                readCurrentTextState: (() -> TextState?)? = nil,
                onCapabilityQueryChange: ((HanlinComposerCapabilityQuery?) -> Void)? = nil,
                selectionRequest: SelectionRequest? = nil) {
        _text = text; _textHeight = textHeight
        self.placeholderText = placeholderText
        self.minHeight = minHeight; self.maxHeight = maxHeight
        self.usesAutomaticLineLimits = usesAutomaticLineLimits
        self.onNaturalHeightChange = onNaturalHeightChange
        self.onPasteImage = onPasteImage; self.onPasteFile = onPasteFile
        self.onPasteFileData = onPasteFileData
        self.onSendMessage = onSendMessage; self.onMentionTriggered = onMentionTriggered
        self.onFocusChange = onFocusChange
        self.onLifecycleEvent = onLifecycleEvent
        self.readCurrentTextState = readCurrentTextState
        self.onCapabilityQueryChange = onCapabilityQueryChange
        self.selectionRequest = selectionRequest
    }

    static let mentionRegex = try! NSRegularExpression(pattern: "@[^\\s]+", options: [])

    public static func calculatedHeight(
        fittingHeight: CGFloat,
        minHeight: CGFloat = 38,
        maxHeight: CGFloat = 140
    ) -> CGFloat {
        min(maxHeight, max(minHeight, fittingHeight))
    }

    public static func shouldScrollInternally(
        fittingHeight: CGFloat,
        maxHeight: CGFloat = 140
    ) -> Bool {
        fittingHeight > maxHeight
    }

    private static let editorInsets = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)

    @MainActor private static func editorFont(surface: HanlinHostSurface, dynamicTypeSize: DynamicTypeSize) -> UIFont {
        surface.uiFont(for: .composer, dynamicTypeSize: dynamicTypeSize)
            ?? HanlinTypography.uiFont(.body, compatibleWith:
                UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize)))
    }

    @MainActor public static func minimumLineHeight(surface: HanlinHostSurface, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let font = editorFont(surface: surface, dynamicTypeSize: dynamicTypeSize)
        return ceil(font.lineHeight + editorInsets.top + editorInsets.bottom)
    }

    public static func automaticHeightBounds(for textView: UITextView, isEmpty: Bool, availableHeight: CGFloat) -> (min: CGFloat, max: CGFloat) {
        let font = textView.font ?? HanlinTypography.uiFont(.body)
        let insets = textView.textContainerInset.top + textView.textContainerInset.bottom
        // This is only the one/two-line minimum. The six-line maximum comes
        // from actual visual fragments in automaticLimit, not this estimate.
        let sample = NSAttributedString(string: isEmpty ? "M" : "M\nM", attributes: [.font: font])
        let sampleHeight = sample.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        ).height
        let available = max(0, availableHeight)
        let minimum = min(available, ceil(insets + sampleHeight))
        return (minimum, isEmpty ? minimum : available)
    }

    /// Accept only ordered, contiguous document coverage. An empty final range
    /// can represent the legitimate extra line after the document end.
    public static func hasContiguousCoverage(_ ranges: [Range<Int>], documentLength: Int) -> Bool {
        guard documentLength >= 0, !ranges.isEmpty else { return false }
        var expected = 0
        var sawExtra = false
        for range in ranges {
            guard range.lowerBound == expected, range.upperBound <= documentLength, !sawExtra else { return false }
            if range.isEmpty {
                guard expected == documentLength else { return false }
                sawExtra = true
            } else {
                expected = range.upperBound
            }
        }
        return expected == documentLength
    }

    /// Reads visual line fragments without switching a TextKit 2 editor to TextKit 1.
    public static func visualLineLimit(for textView: UITextView, fittingHeight: CGFloat? = nil,
                                observeDiagnostic: ((String) -> Void)? = nil) -> (count: Int, sixthBottom: CGFloat?, complete: Bool) {
        var count = 0
        var sixthBottom: CGFloat?
        if let manager = textView.textLayoutManager {
            observeDiagnostic?("TextKit2")
            guard let content = manager.textContentManager else {
                observeDiagnostic?("missing textContentManager")
                return (0, nil, false)
            }
            let document = content.documentRange
            let documentLength = content.offset(from: document.location, to: document.endLocation)
            guard documentLength >= 0 else {
                observeDiagnostic?("negative document length \(documentLength)")
                return (0, nil, false)
            }
            var ranges: [Range<Int>] = []
            var validRanges = true
            var lastBottom: CGFloat = 0
            var expectedStart = 0
            var reachedVisibleLimit = false
            manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
                let range = fragment.rangeInElement
                let start = content.offset(from: document.location, to: range.location)
                let end = content.offset(from: document.location, to: range.endLocation)
                guard start == expectedStart, end >= start, end <= documentLength else {
                    validRanges = false
                    return false
                }
                ranges.append(start..<end)
                expectedStart = end
                guard start == end || !fragment.textLineFragments.isEmpty else {
                    validRanges = false
                    return false
                }
                for line in fragment.textLineFragments {
                    let bottom = fragment.layoutFragmentFrame.minY + line.typographicBounds.maxY
                    guard bottom.isFinite, bottom >= lastBottom else {
                        validRanges = false
                        return false
                    }
                    lastBottom = bottom
                    count += 1
                    if count == 6 { sixthBottom = bottom }
                    if count == 7 {
                        // A contiguous prefix with seven native visual lines is
                        // sufficient to cap the editor at six. Do not lay out
                        // and enumerate every following paragraph per keystroke.
                        reachedVisibleLimit = true
                        return false
                    }
                }
                return true
            }
            guard validRanges, reachedVisibleLimit || Self.hasContiguousCoverage(ranges, documentLength: documentLength) else {
                observeDiagnostic?("invalid/partial fragments valid=\(validRanges) ranges=\(ranges) documentLength=\(documentLength) counted=\(count)")
                return (0, nil, false)
            }
        } else {
            // Access only when the view is already using TextKit 1.
            observeDiagnostic?("TextKit1")
            let manager = textView.layoutManager
            let container = textView.textContainer
            let priorSize = container.size
            let priorHeightTracking = container.heightTracksTextView
            let expandsForMeasurement = fittingHeight.map { $0.isFinite && $0 > priorSize.height } ?? false
            // sizeThatFits can leave the compatibility container at viewport
            // height after scrolling changes. Give the same native layout enough
            // measured content space to count its lines, then restore its state.
            if expandsForMeasurement, let fittingHeight {
                container.heightTracksTextView = false
                container.size = CGSize(width: priorSize.width, height: fittingHeight)
                observeDiagnostic?("native fitting container height \(priorSize.height) -> \(fittingHeight); priorHeightTracking=\(priorHeightTracking)")
            }
            defer {
                if expandsForMeasurement {
                    container.size = priorSize
                    container.heightTracksTextView = priorHeightTracking
                }
            }
            manager.ensureLayout(for: container)
            let glyphs = manager.glyphRange(for: container)
            guard glyphs.location == 0 else {
                observeDiagnostic?("nonzero first glyph range=\(glyphs) containerSize=\(textView.textContainer.size)")
                return (0, nil, false)
            }
            manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, stop in
                count += 1
                if count == 6 { sixthBottom = rect.maxY }
                if count >= 7 { stop.pointee = true }
            }
            if count < 7 && NSMaxRange(glyphs) < manager.numberOfGlyphs {
                observeDiagnostic?("partial container coverage range=\(glyphs) total=\(manager.numberOfGlyphs) counted=\(count) containerSize=\(textView.textContainer.size)")
                return (0, nil, false)
            }
            if count < 7 && manager.extraLineFragmentTextContainer === textView.textContainer {
                count += 1
                if count == 6 { sixthBottom = manager.extraLineFragmentRect.maxY }
            }
        }
        return (count, sixthBottom, true)
    }

    public static func automaticLimit(
        fittingHeight: CGFloat, availableHeight: CGFloat, minimumHeight: CGFloat,
        verticalInsets: CGFloat, count: Int, sixthBottom: CGFloat?, complete: Bool
    ) -> (maximum: CGFloat, forceScroll: Bool) {
        guard complete && count > 0 else { return (minimumHeight, true) }
        if count <= 6 { return (min(max(0, availableHeight), max(minimumHeight, fittingHeight)), false) }
        guard let bottom = sixthBottom else { return (minimumHeight, true) }
        return (min(max(0, availableHeight), max(minimumHeight, ceil(bottom + verticalInsets))), false)
    }

    public struct MeasurementTrace {
        public let fitting: CGFloat
        public let minimum: CGFloat
        public let maximum: CGFloat
        public let lineCount: Int?
        public let sixthBottom: CGFloat?
        public let complete: Bool?
        public let forcedScroll: Bool
        public let height: CGFloat
        public let scrolling: Bool
        public let layoutDiagnostics: [String]
    }

    public func measuredHeight(for textView: UITextView, isEmpty: Bool,
                        observeMeasurement: ((MeasurementTrace) -> Void)? = nil) -> CGFloat {
        let width = Self.effectiveMeasurementWidth(for: textView)
        let fitting = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        var bounds = usesAutomaticLineLimits
            ? Self.automaticHeightBounds(for: textView, isEmpty: isEmpty, availableHeight: maxHeight)
            : (min: minHeight, max: max(minHeight, maxHeight))
        var incompleteLayout = false
        var layoutDiagnostics: [String] = []
        let layoutObserver: ((String) -> Void)? = observeMeasurement.map { _ in
            { detail in layoutDiagnostics.append(detail) }
        }
        var measuredLines: (count: Int, sixthBottom: CGFloat?, complete: Bool)? = nil
        if usesAutomaticLineLimits && !isEmpty {
            let lines = Self.visualLineLimit(for: textView, fittingHeight: fitting, observeDiagnostic: layoutObserver)
            measuredLines = lines
            let limit = Self.automaticLimit(fittingHeight: fitting, availableHeight: maxHeight, minimumHeight: bounds.min,
                verticalInsets: textView.textContainerInset.top + textView.textContainerInset.bottom,
                count: lines.count, sixthBottom: lines.sixthBottom, complete: lines.complete)
            bounds.max = limit.maximum
            incompleteLayout = limit.forceScroll
        }
        let shouldScroll = !isEmpty && (incompleteLayout || Self.shouldScrollInternally(fittingHeight: fitting, maxHeight: bounds.max))
        if textView.isScrollEnabled != shouldScroll {
            textView.isScrollEnabled = shouldScroll
        }
        let height = Self.calculatedHeight(fittingHeight: fitting, minHeight: bounds.min, maxHeight: bounds.max)
        observeMeasurement?(.init(fitting: fitting, minimum: bounds.min, maximum: bounds.max,
            lineCount: measuredLines?.count, sixthBottom: measuredLines?.sixthBottom,
            complete: measuredLines?.complete, forcedScroll: incompleteLayout, height: height,
            scrolling: textView.isScrollEnabled, layoutDiagnostics: layoutDiagnostics))
        return height
    }

    public static func effectiveMeasurementWidth(for textView: UITextView, fallbackWidth: CGFloat = 240) -> CGFloat {
        let boundsWidth = textView.bounds.width
        if boundsWidth > 20 {
            return boundsWidth
        }
        let frameWidth = textView.frame.width
        if frameWidth > 20 {
            return frameWidth
        }
        return fallbackWidth
    }

    public func makeUIView(context: Context) -> HanlinEditorMount {
        let textView = MultilineInnerTextView()
        textView.delegate = context.coordinator
        context.coordinator.updatePreferredFont(Self.editorFont(surface: context.environment.hanlinHostSurface,
            dynamicTypeSize: context.environment.dynamicTypeSize), in: textView)
        textView.onCompositionEnded = { [weak coordinator = context.coordinator] view in
            coordinator?.compositionEnded(in: view)
        }
        textView.onLayoutWidthChange = { [weak coordinator = context.coordinator] view in
            Task { @MainActor [weak coordinator, weak view] in
                guard let view else { return }
                coordinator?.remeasureWidthIfNeeded(in: view)
            }
        }
        textView.adjustsFontForContentSizeCategory = true
        textView.backgroundColor = .clear
        textView.textContainerInset = Self.editorInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.tintColor = UIColor.tintColor
        textView.isScrollEnabled = false
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        textView.onPasteImage = onPasteImage
        textView.onPasteFile = onPasteFile
        textView.onPasteFileData = onPasteFileData
        textView.onSendMessage = onSendMessage
        textView.accessibilityIdentifier = "hanlin-chat-input"
        textView.isAccessibilityElement = true
        textView.isUserInteractionEnabled = context.environment.isEnabled

        let initialText = currentText
        if initialText.isEmpty {
            textView.text = placeholderText
            textView.textColor = .placeholderText
        } else {
            textView.text = initialText
            textView.textColor = .label
        }

        onLifecycleEvent?(textView, .attached)
        return HanlinEditorMount(editor: textView)
    }

    public func updateUIView(_ mount: HanlinEditorMount, context: Context) {
        let uiView = mount.editor
        var configuration = expandedInputConfiguration
        configuration?.environment = context.environment
        mount.update(configuration)
        // Honor SwiftUI interaction ownership even while an IME composition is active.
        uiView.isUserInteractionEnabled = context.environment.isEnabled
        context.coordinator.rebind(to: self, in: uiView)
        onLifecycleEvent?(uiView, .attached)
        uiView.onPasteImage = onPasteImage
        uiView.onPasteFile = onPasteFile
        uiView.onPasteFileData = onPasteFileData
        uiView.onSendMessage = onSendMessage
        uiView.focusedPlaceholder = context.environment.hanlinPanelShowsPlaceholder ? placeholderText : nil

        // Remember the latest font even while an IME owns marked text. A real
        // composition end applies it even when cancellation makes no Binding write.
        context.coordinator.updatePreferredFont(Self.editorFont(surface: context.environment.hanlinHostSurface,
            dynamicTypeSize: context.environment.dynamicTypeSize), in: uiView)

        guard uiView.markedTextRange == nil else { return }

        context.coordinator.synchronizeText(in: uiView)
        context.coordinator.applySelectionRequest(in: uiView)

        context.coordinator.updateHeight(in: uiView, deferred: true)
    }

    public static func dismantleUIView(_ mount: HanlinEditorMount, coordinator: Coordinator) {
        mount.detach()
        dismantleUIView(mount.editor, coordinator: coordinator)
    }

    public static func dismantleUIView(_ uiView: MultilineInnerTextView, coordinator: Coordinator) {
        uiView.onCompositionEnded = nil
        uiView.onLayoutWidthChange = nil
        coordinator.detach()
        coordinator.parent.onLifecycleEvent?(uiView, .detached)
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public final class Coordinator: NSObject, UITextViewDelegate {
        private struct PendingVersionedEcho {
            let ownerID: UUID
            let baselineRevision: UUID
            let publishedText: String
        }

        var parent: NativeMultilineTextEditor
        public var isEditing = false
        private var lastSynchronizedModelText: String
        private var lastSynchronizedTextState: TextState?
        private var pendingVersionedEcho: PendingVersionedEcho?
        private var publicationBaseline: TextState?
        private var isRebindingOwner = false
        private var isSynchronizingText = false
        private var appliedSelectionRequestID: UUID?
        private var isApplyingSelectionRequest = false
        private var isAttached = true
        private var measurementGeneration: UInt64 = 0
        private var heightUpdateTask: Task<Void, Never>?
        private var preferredFont: UIFont?
        private struct MeasurementKey: Equatable {
            let generation: UInt64
            let width: CGFloat
            let minimum: CGFloat
            let maximum: CGFloat
            let automatic: Bool
            let isEmpty: Bool
            let font: UIFont?
            let insets: UIEdgeInsets
        }
        private var cachedMeasurement: (key: MeasurementKey, height: CGFloat, scrolling: Bool, natural: CGFloat)?
        private var publishedNaturalHeight: CGFloat?

        private func publishNaturalHeight(_ height: CGFloat) {
            guard let publish = parent.onNaturalHeightChange, height != publishedNaturalHeight else { return }
            publishedNaturalHeight = height
            publish(height)
        }

        fileprivate func updatePreferredFont(_ font: UIFont, in textView: UITextView) {
            preferredFont = font
            _ = applyPreferredFont(in: textView)
        }

        private func applyPreferredFont(in textView: UITextView) -> Bool {
            guard isAttached, textView.markedTextRange == nil,
                  let preferredFont, textView.font != preferredFont else { return false }
            textView.font = preferredFont
            return true
        }

        fileprivate func compositionEnded(in textView: UITextView) {
            let changedFont = applyPreferredFont(in: textView)
            guard changedFont || cachedMeasurement?.key != measurementKey(for: textView) else { return }
            // Measurement already keys on UIFont; keep the same text, selection
            // and responder and defer only the existing height publication.
            updateHeight(in: textView, deferred: true)
        }

        // updateUIView may precede the final UIKit layout (rotation, split view,
        // or the editor control appearing). Never publish a stale wrapping height.
        fileprivate func remeasureWidthIfNeeded(in textView: UITextView) {
            guard isAttached, textView.markedTextRange == nil,
                  cachedMeasurement?.key != measurementKey(for: textView) else { return }
            updateHeight(in: textView, deferred: true)
        }

        private func measurementKey(for textView: UITextView) -> MeasurementKey {
            MeasurementKey(generation: measurementGeneration,
                width: NativeMultilineTextEditor.effectiveMeasurementWidth(for: textView),
                minimum: parent.minHeight, maximum: parent.maxHeight,
                automatic: parent.usesAutomaticLineLimits,
                isEmpty: textView.textColor == .placeholderText || (textView.text ?? "").isEmpty,
                font: textView.font, insets: textView.textContainerInset)
        }

        private func invalidateMeasurement() {
            measurementGeneration &+= 1
            cachedMeasurement = nil
            heightUpdateTask?.cancel()
            heightUpdateTask = nil
        }

        fileprivate func detach() {
            isAttached = false
            invalidateMeasurement()
        }

        /// A native edit and its SwiftUI acknowledgement share one measurement.
        /// Unrelated streaming/tool updates cannot force the same TextKit layout.
        fileprivate func updateHeight(in textView: UITextView, deferred: Bool) {
            guard (textView as? MultilineInnerTextView)?.usesExpandedViewport != true else {
                heightUpdateTask?.cancel()
                return
            }
            let key = measurementKey(for: textView)
            let height: CGFloat
            if let cachedMeasurement, cachedMeasurement.key == key {
                height = cachedMeasurement.height
                if textView.isScrollEnabled != cachedMeasurement.scrolling {
                    textView.isScrollEnabled = cachedMeasurement.scrolling
                }
            } else {
                var natural: CGFloat = 0
                let observe: ((MeasurementTrace) -> Void)? = parent.onNaturalHeightChange == nil ? nil : { trace in
                    if !key.isEmpty { natural = trace.fitting }
                }
                height = parent.measuredHeight(for: textView, isEmpty: key.isEmpty, observeMeasurement: observe)
                cachedMeasurement = (key, height, textView.isScrollEnabled, natural)
            }
            heightUpdateTask?.cancel()
            heightUpdateTask = nil
            let natural = cachedMeasurement?.natural ?? 0
            let changed = abs(parent.textHeight - height) > 1
            guard changed || (parent.onNaturalHeightChange != nil && publishedNaturalHeight != natural) else { return }
            if !deferred {
                publishNaturalHeight(natural)
                if changed { parent.textHeight = height }
                return
            }
            // Never write SwiftUI state during updateUIView. Re-check the native
            // owner/layout after yielding so an old measurement cannot resize a
            // replacement conversation, or a view already removed from the tree.
            heightUpdateTask = Task { @MainActor [weak self, weak textView] in
                await Task.yield()
                guard !Task.isCancelled, let self, let textView, self.isAttached,
                      self.measurementKey(for: textView) == key else { return }
                self.publishNaturalHeight(natural)
                if abs(self.parent.textHeight - height) > 1 { self.parent.textHeight = height }
                self.heightUpdateTask = nil
            }
        }
        #if DEBUG || HANLIN_TESTING
        private let editDiagnosticsEnabled = ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1"
        private var editDiagnosticSequence = 0
        // Long, uninterrupted XCUI typing can exhaust the ordinary trace
        // before the first hundred characters. Compare delivered delegate
        // deltas against native storage and the bound draft without text.
        private let measuresDelivery = ProcessInfo.processInfo.environment["HANLIN_COMPOSER_DELIVERY_COUNTS"] == "1"
        private var deliveredChanges = 0
        private var deliveredUTF16Delta = 0
        private var publishedChanges = 0
        private var sampleScheduled = false

        private func scheduleDeliverySample(in view: UITextView) {
            guard editDiagnosticsEnabled, measuresDelivery, !sampleScheduled else { return }
            sampleScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak view] in
                guard let self, let view else { return }
                self.sampleScheduled = false
                self.traceEdit("delivery-sample", in: view)
            }
        }
        private let editDiagnosticID = UUID().uuidString

        /// Opt-in native acceptance trace. Never includes text, prompts or hashes.
        private func traceEdit(_ event: String, in textView: UITextView,
                               detail: String = "") {
            guard editDiagnosticsEnabled, editDiagnosticSequence < 512 else { return }
            if measuresDelivery {
                guard ["delivery-sample", "focus-begin", "focus-end", "model-reconcile"].contains(event) else { return }
            }
            editDiagnosticSequence += 1
            let native = textView.text ?? ""
            let model = parent.currentText
            let selection = textView.selectedRange
            print("HANLIN_COMPOSER_EDIT id=\(editDiagnosticID) nativeID=\(ObjectIdentifier(textView)) sequence=\(editDiagnosticSequence) event=\(event) nativeUTF16=\(native.utf16.count) modelUTF16=\(model.utf16.count) renderedUTF16=\(parent.text.utf16.count) synchronizedUTF16=\(lastSynchronizedModelText.utf16.count) nativeEqualsModel=\(native.utf8.elementsEqual(model.utf8)) selection=\(selection.location):\(selection.length) editing=\(isEditing) firstResponder=\(textView.isFirstResponder) marked=\(textView.markedTextRange != nil) deliveredChanges=\(deliveredChanges) deliveredUTF16Delta=\(deliveredUTF16Delta) publishedChanges=\(publishedChanges) \(detail)")
        }
        #endif

        public init(_ parent: NativeMultilineTextEditor) {
            self.parent = parent
            let state = parent.currentTextState
            self.lastSynchronizedTextState = state
            self.lastSynchronizedModelText = state?.text ?? parent.text
        }

        /// Keep one native editor and its focus while changing the draft owner.
        /// A pending edit belongs to the old owner even when A and B contain
        /// identical strings. An intervening authoritative write wins over it.
        public func rebind(to newParent: NativeMultilineTextEditor, in textView: UITextView) {
            isAttached = true
            let oldOwner = parent.currentTextState?.ownerID
            let newOwner = newParent.currentTextState?.ownerID
            guard oldOwner != newOwner else {
                parent = newParent
                return
            }

            isRebindingOwner = true
            invalidateMeasurement()
            defer { isRebindingOwner = false }
            // UIKit's unmarkText finishes the existing composition. Keep its
            // original owner installed until the native value is committed.
            if textView.markedTextRange != nil {
                textView.unmarkText()
            }
            if isEditing, textView.textColor != .placeholderText,
               ownerMatchesLastSynchronization() {
                publishNativeTextIfChanged(textView.text ?? "")
            }
            pendingVersionedEcho = nil
            parent = newParent
            synchronizeText(in: textView)
        }

        private func ownerMatchesLastSynchronization() -> Bool {
            let state = parent.currentTextState
            if let pending = pendingVersionedEcho, let state {
                if state.ownerID == pending.ownerID && state.revision == pending.baselineRevision {
                    return true
                }
                pendingVersionedEcho = nil
            }
            return state == lastSynchronizedTextState
                && (state?.text ?? parent.text).utf8.elementsEqual(lastSynchronizedModelText.utf8)
        }

        @discardableResult
        private func publishNativeTextIfChanged(_ nativeText: String) -> Bool {
            let beforeState = parent.currentTextState
            let beforeText = beforeState?.text ?? parent.text
            let changed = !nativeText.utf8.elementsEqual(beforeText.utf8)
            // Keep the native acknowledgement before publication so a newer
            // authoritative write made by the host during the setter can win.
            lastSynchronizedModelText = nativeText
            if changed {
                // Observation can reenter before the host stores the new value.
                // Suppress only an unchanged versioned baseline in this setter;
                // a new revision, owner or text must still reconcile immediately.
                let previousBaseline = publicationBaseline
                publicationBaseline = beforeState
                defer { publicationBaseline = previousBaseline }
                parent.text = nativeText
            }
            let afterState = parent.currentTextState
            if let beforeState, let afterState,
               changed,
               beforeState.ownerID == afterState.ownerID,
               beforeState.revision == afterState.revision,
               !afterState.text.utf8.elementsEqual(nativeText.utf8) {
                pendingVersionedEcho = PendingVersionedEcho(
                    ownerID: afterState.ownerID,
                    baselineRevision: afterState.revision,
                    publishedText: nativeText
                )
            } else {
                pendingVersionedEcho = nil
            }
            lastSynchronizedTextState = afterState
            return changed
        }

        /// The binding also receives programmatic sends, restored drafts and
        /// navigation changes while UIKit can still own first responder. Reconcile
        /// those changes without replacing an unchanged selection or marked text.
        public func synchronizeText(in textView: UITextView) {
            guard textView.markedTextRange == nil else { return }
            isSynchronizingText = true
            defer { isSynchronizingText = false }
            let incomingState = parent.currentTextState
            if let baseline = publicationBaseline, incomingState == baseline {
                #if DEBUG || HANLIN_TESTING
                traceEdit("model-publication-baseline", in: textView)
                #endif
                return
            }
            if let pending = pendingVersionedEcho {
                if let incomingState,
                   incomingState.ownerID == pending.ownerID,
                   incomingState.revision == pending.baselineRevision,
                   isEditing,
                   textView.textColor != .placeholderText {
                    #if DEBUG || HANLIN_TESTING
                    traceEdit("model-pending-versioned-echo", in: textView)
                    #endif
                    return
                }
                pendingVersionedEcho = nil
            }
            let incoming = incomingState?.text ?? parent.text
            let modelChanged = !incoming.utf8.elementsEqual(lastSynchronizedModelText.utf8)
                || incomingState != lastSynchronizedTextState
            #if DEBUG || HANLIN_TESTING
            traceEdit("model-update", in: textView, detail: "modelChanged=\(modelChanged)")
            #endif
            lastSynchronizedModelText = incoming
            lastSynchronizedTextState = incomingState
            let placeholder = incoming.isEmpty && !isEditing
            let desired = placeholder ? parent.placeholderText : incoming
            let wasPlaceholder = textView.textColor == .placeholderText
            // UIKit can have changed its text storage before its delegate publishes
            // the binding. An unrelated SwiftUI layout update must not replay the
            // unchanged model value over that edit and move the insertion point.
            // Actual sends, restored drafts and conversation changes still reconcile.
            let shouldReconcile = modelChanged || wasPlaceholder != placeholder
                || (placeholder && wasPlaceholder && textView.text != parent.placeholderText)
            if shouldReconcile && (!(textView.text ?? "").utf8.elementsEqual(desired.utf8) || (wasPlaceholder && !placeholder)) {
                #if DEBUG || HANLIN_TESTING
                traceEdit("model-reconcile", in: textView, detail: "placeholder=\(placeholder) wasPlaceholder=\(wasPlaceholder)")
                #endif
                let selection = textView.selectedRange
                textView.text = desired
                invalidateMeasurement()
                if isEditing {
                    let count = (desired as NSString).length
                    let start = min(selection.location, count)
                    textView.selectedRange = NSRange(location: start,
                        length: min(selection.length, count - start))
                }
            }
            let desiredColor: UIColor = placeholder ? .placeholderText : .label
            if textView.textColor != desiredColor { textView.textColor = desiredColor }
        }

        func applySelectionRequest(in textView: UITextView) {
            guard !isApplyingSelectionRequest, let request = parent.selectionRequest,
                  appliedSelectionRequestID != request.id,
                  selectionRequestMatches(request, in: textView,
                                          allowingEmptyPlaceholder: request.requestsFocus) else { return }
            isApplyingSelectionRequest = true
            defer { isApplyingSelectionRequest = false }
            if request.requestsFocus {
                guard isAttached, textView.window?.isKeyWindow == true,
                      textView.isUserInteractionEnabled, textView.isEditable,
                      textView.markedTextRange == nil,
                      request.text.utf8.elementsEqual(parent.currentText.utf8),
                      textView.isFirstResponder || textView.becomeFirstResponder() else { return }
                // Becoming first responder calls the host synchronously. A host
                // may replace its draft or request during that callback.
                guard isAttached, textView.isFirstResponder,
                      textView.window?.isKeyWindow == true,
                      textView.isUserInteractionEnabled, textView.isEditable,
                      textView.markedTextRange == nil,
                      request.text.utf8.elementsEqual(parent.currentText.utf8),
                      selectionRequestMatches(request, in: textView) else { return }
            }
            appliedSelectionRequestID = request.id
            isSynchronizingText = true
            textView.selectedRange = request.range
            isSynchronizingText = false
        }

        private func selectionRequestMatches(_ request: SelectionRequest, in textView: UITextView,
                                             allowingEmptyPlaceholder: Bool = false) -> Bool {
            let nativeText = textView.text ?? ""
            // A resigned empty editor displays its original placeholder. Only an
            // explicit focus return can pass that preflight; didBeginEditing must
            // remove the placeholder before the strict post-focus check.
            let displaysEmptyPlaceholder = allowingEmptyPlaceholder && request.requestsFocus
                && request.text.isEmpty && parent.currentText.isEmpty
                && textView.textColor == .placeholderText
                && nativeText.utf8.elementsEqual(parent.placeholderText.utf8)
            return parent.selectionRequest?.id == request.id
                && (request.ownerID == nil || request.ownerID == parent.currentTextState?.ownerID)
                && (request.text.utf8.elementsEqual(nativeText.utf8) || displaysEmptyPlaceholder)
                && Range(request.range, in: request.text) != nil
        }

        private func publishCapabilityQuery(in textView: UITextView) {
            guard !isRebindingOwner, !isSynchronizingText, isEditing else { return }
            let query = HanlinComposerCapabilityQuery.parse(
                text: textView.textColor == .placeholderText ? "" : (textView.text ?? ""),
                selection: textView.selectedRange, hasMarkedText: textView.markedTextRange != nil)
            parent.onCapabilityQueryChange?(query)
        }

        public func textViewDidBeginEditing(_ textView: UITextView) {
            isEditing = true
            if textView.textColor == .placeholderText {
                textView.text = ""
                textView.textColor = .label
                invalidateMeasurement()
            }
            #if DEBUG || HANLIN_TESTING
            traceEdit("focus-begin", in: textView)
            #endif
            parent.onFocusChange?(true)
            parent.onLifecycleEvent?(textView, .focusChanged(true))
        }

        public func textViewDidEndEditing(_ textView: UITextView) {
            isEditing = false
            #if DEBUG || HANLIN_TESTING
            traceEdit("focus-end", in: textView)
            #endif
            parent.onFocusChange?(false)
            parent.onLifecycleEvent?(textView, .focusChanged(false))
            if parent.currentText.isEmpty {
                textView.text = parent.placeholderText
                textView.textColor = .placeholderText
                invalidateMeasurement()
            }
        }

        public func textViewDidChange(_ textView: UITextView) {
            textView.setNeedsLayout()
            invalidateMeasurement()
            guard !isRebindingOwner else { return }
            guard textView.markedTextRange == nil else {
                parent.onCapabilityQueryChange?(nil)
                return
            }
            // An explicit clear/replacement can arrive before the delegate for
            // an older native mutation. Do not resurrect that older value.
            if parent.currentTextState != nil, !ownerMatchesLastSynchronization() {
                synchronizeText(in: textView)
                return
            }
            if textView.textColor != .placeholderText {
                let nativeText = textView.text ?? ""
                #if DEBUG || HANLIN_TESTING
                traceEdit("native-before-publish", in: textView)
                #endif
                let changed = publishNativeTextIfChanged(nativeText)
                #if DEBUG || HANLIN_TESTING
                if measuresDelivery {
                    publishedChanges += 1
                    scheduleDeliverySample(in: textView)
                }
                traceEdit("native-after-publish", in: textView)
                #endif
                if changed && nativeText.hasSuffix("@") {
                    parent.onMentionTriggered?()
                }
                publishCapabilityQuery(in: textView)
                updateHeight(in: textView, deferred: false)
            }
        }

        public func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            #if DEBUG || HANLIN_TESTING
            if measuresDelivery {
                deliveredChanges += 1
                deliveredUTF16Delta += text.utf16.count - range.length
                scheduleDeliverySample(in: textView)
            }
            traceEdit("native-should-change", in: textView,
                      detail: "range=\(range.location):\(range.length) replacementUTF16=\(text.utf16.count)")
            #endif
            guard text.isEmpty else { return true }
            return !deleteMentionIfNeeded(in: textView, range: range)
        }

        /// One policy serves both delegate-driven edits and UIKit's direct
        /// UIKeyInput deletion, which can publish didChange without shouldChange.
        fileprivate func deleteMentionIfNeeded(in textView: UITextView, range: NSRange) -> Bool {
            guard textView.markedTextRange == nil, textView.textColor != .placeholderText,
                  range.length > 0 else { return false }
            let raw = textView.text ?? ""
            guard Range(range, in: raw) != nil,
                  let match = Self.matchContaining(index: range.location, in: raw) else { return false }
            let deletionRange = NSUnionRange(range, match.range)
            textView.text = (raw as NSString).replacingCharacters(in: deletionRange, with: "")
            textView.selectedRange = NSRange(location: deletionRange.location, length: 0)
            textViewDidChange(textView)
            return true
        }

        public func textViewDidChangeSelection(_ textView: UITextView) {
            #if DEBUG || HANLIN_TESTING
            traceEdit("selection-change", in: textView)
            #endif
            publishCapabilityQuery(in: textView)
        }

        private static func matchContaining(index: Int, in text: String) -> NSTextCheckingResult? {
            let ns = text as NSString
            let full = NSRange(location: 0, length: ns.length)
            return NativeMultilineTextEditor.mentionRegex
                .matches(in: text, options: [], range: full)
                .first { NSLocationInRange(index, $0.range) }
        }
    }
}

extension EnvironmentValues {
    @Entry var hanlinPanelShowsPlaceholder: Bool = false
}

public final class MultilineInnerTextView: UITextView {
    // Focus clears the native placeholder text to protect draft and IME state.
    // While the panel stays open, draw the hint without inserting it into text.
    fileprivate var focusedPlaceholder: String? {
        didSet { if oldValue != focusedPlaceholder { setNeedsLayout() } }
    }
    private var focusedHint: UILabel?

    private func layoutFocusedHint() {
        guard let hint = focusedPlaceholder, isFirstResponder, !usesExpandedViewport,
              !hasText, markedTextRange == nil else {
            focusedHint?.isHidden = true
            return
        }
        let label: UILabel
        if let focusedHint { label = focusedHint } else {
            label = UILabel()
            label.isAccessibilityElement = false
            label.isUserInteractionEnabled = false
            label.textColor = .placeholderText
            addSubview(label)
            focusedHint = label
        }
        label.text = hint
        label.font = font
        label.textAlignment = textAlignment
        label.frame = CGRect(x: textContainerInset.left, y: textContainerInset.top,
            width: max(0, bounds.width - textContainerInset.left - textContainerInset.right),
            height: ceil(label.font.lineHeight))
        label.isHidden = false
    }

    var usesExpandedViewport = false {
        didSet { if !usesExpandedViewport { lastLayoutWidth = 0 } }
    }
    var onPasteImage: ((UIImage) -> Void)?
    var onPasteFile: ((URL) -> Void)?
    var onPasteFileData: ((Data, String) -> Void)?
    var onSendMessage: (() -> Void)?
    var onCompositionEnded: ((UITextView) -> Void)?

    var onLayoutWidthChange: ((UITextView) -> Void)?
    private var lastLayoutWidth: CGFloat = 0

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutFocusedHint()
        guard bounds.width > 20, bounds.width != lastLayoutWidth else { return }
        lastLayoutWidth = bounds.width
        onLayoutWidthChange?(self)
    }

    public override func unmarkText() {
        let wasComposing = markedTextRange != nil
        super.unmarkText()
        if wasComposing, markedTextRange == nil { onCompositionEnded?(self) }
    }

    public override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        let wasComposing = markedTextRange != nil
        super.setMarkedText(markedText, selectedRange: selectedRange)
        if wasComposing, markedTextRange == nil { onCompositionEnded?(self) }
    }

    #if DEBUG || HANLIN_TESTING
    // Observe the real responder caller only when the existing edit diagnostic is enabled.
    // Bound both frame count and symbol length; never record draft text or selection content.
    public override func resignFirstResponder() -> Bool {
        let recordsDiagnostics = ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1"
        let wasFirstResponder = isFirstResponder
        let callerFrames = recordsDiagnostics
            ? Thread.callStackSymbols.prefix(24).map { String($0.prefix(512)) }
            : []
        let result = super.resignFirstResponder()
        if recordsDiagnostics {
            print("HANLIN_COMPOSER_RESPONDER nativeID=\(ObjectIdentifier(self)) action=resign before=\(wasFirstResponder) after=\(isFirstResponder) result=\(result) callers=\(callerFrames.joined(separator: " | "))")
        }
        return result
    }
    #endif

    public override func deleteBackward() {
        // Keep marked text under UIKit/IME ownership. Ordinary text and editors
        // without the original coordinator retain their native deletion path.
        if markedTextRange == nil,
           let coordinator = delegate as? NativeMultilineTextEditor.Coordinator {
            let nativeText = (text ?? "") as NSString
            var range = selectedRange
            if range.length == 0, range.location > 0, range.location <= nativeText.length {
                range = nativeText.rangeOfComposedCharacterSequence(at: range.location - 1)
            }
            if coordinator.deleteMentionIfNeeded(in: self, range: range) { return }
        }
        super.deleteBackward()
    }

    public override var keyCommands: [UIKeyCommand]? {
        let returnCommand = UIKeyCommand(
            input: "\r",
            modifierFlags: [],
            action: #selector(handleHardwareReturn)
        )
        returnCommand.wantsPriorityOverSystemBehavior = true

        let shiftReturnCommand = UIKeyCommand(
            input: "\r",
            modifierFlags: .shift,
            action: #selector(handleHardwareShiftReturn)
        )
        shiftReturnCommand.wantsPriorityOverSystemBehavior = true

        // Keep the standard native selection action reachable from hardware
        // keyboards while this editor owns Return and Shift-Return.
        let selectAllCommand = UIKeyCommand(
            input: "a",
            modifierFlags: .command,
            action: #selector(selectAll(_:))
        )
        selectAllCommand.wantsPriorityOverSystemBehavior = true

        return [returnCommand, shiftReturnCommand, selectAllCommand]
    }

    @objc private func handleHardwareReturn() {
        guard markedTextRange == nil else { return }
        let currentText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !currentText.isEmpty && textColor != .placeholderText {
            onSendMessage?()
        }
    }

    @objc private func handleHardwareShiftReturn() {
        insertText("\n")
    }

    public override func paste(_ sender: Any?) {
        let pasteboard = UIPasteboard.general

        if let img = pasteboard.image {
            onPasteImage?(img)
            return
        }

        if let fileURL = pasteboard.url {
            if let onPasteFile {
                onPasteFile(fileURL)
            } else {
                // Compact hosts can accept URL text without importing files.
                // Let UIKit preserve the native paste selection and delegate path.
                super.paste(sender)
            }
            return
        }

        if pasteboard.hasStrings {
            super.paste(sender)
            return
        }

        // Only a registered host can consume a staged file. Without one,
        // retain UIKit's ordinary text paste behavior and create no temporary import.
        guard let onPasteFile else {
            super.paste(sender)
            return
        }

        let extMapping: [String: String] = [
            UTType.pdf.identifier: "pdf",
            UTType.commaSeparatedText.identifier: "csv",
            UTType.pythonScript.identifier: "py",
            UTType.plainText.identifier: "txt",
            UTType.json.identifier: "json",
            UTType.log.identifier: "log",
            UTType.html.identifier: "html",
            UTType(filenameExtension: "docx")?.identifier ?? "org.openxmlformats.wordprocessingml.document": "docx",
            UTType(filenameExtension: "xlsx")?.identifier ?? "org.openxmlformats.spreadsheetml.sheet": "xlsx",
            UTType(filenameExtension: "pptx")?.identifier ?? "org.openxmlformats.presentationml.presentation": "pptx",
            UTType(filenameExtension: "md")?.identifier ?? "net.daringfireball.markdown": "md"
        ]

        for item in pasteboard.items {
            for (uti, value) in item {
                guard let data = value as? Data,
                      let ext = extMapping[uti] else { continue }

                // A private host stages bytes directly inside its own session.
                if let onPasteFileData {
                    onPasteFileData(data, ext)
                    return
                }
                let tmpURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("\(UUID().uuidString).\(ext)")
                do {
                    try data.write(to: tmpURL)
                    DispatchQueue.main.async {
                        onPasteFile(tmpURL)
                    }
                } catch {
                    print("写入临时文件失败：\(error)")
                }
                return
            }
        }

        super.paste(sender)
    }

    public override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)) {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }
}

#endif
