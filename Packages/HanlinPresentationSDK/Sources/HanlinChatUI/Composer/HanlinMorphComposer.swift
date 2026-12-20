#if targetEnvironment(simulator)
import Combine
#endif
import HanlinLocalization
// Adapted from Hanlin_Composer_MorphView_Bubble_Experiment.swift, SHA-256:
// 51bb10cdf71ee1c10cac8108f602eee4b34e78967de23dc437985aa89db9bbbb.
// The authorized ChatViewBottom host supplies live editor, action, navigation
// and session state; this component does not own those values.

import SwiftUI
import HanlinPresentationKit

public enum HanlinMorphPageID<Page: Hashable>: Hashable {
    case home
    case detail(Page)
}

/// Immutable render inputs from the owner of the composer navigation state.
/// The bindings still mutate that same owner; this value creates no local state.
public struct HanlinMorphPresentation<Page: Hashable> {
    public let isExpanded: Bool
    public let activePage: Page?

    public init(isExpanded: Bool, activePage: Page?) {
        self.isExpanded = isExpanded
        self.activePage = activePage
    }
}

public enum HanlinMorphGeometry {
    /// Reference panel spans the same outer bounds as the composer row.
    public static let panelTrailingInset: CGFloat = 0

    /// Reserve native action targets before asking the model label to fit.
    /// The parent width is the actual local row, after all shell insets.
    public struct ControlRowBudget: Equatable {
        public let modelMaximumWidth: CGFloat
        public let controlWidth: CGFloat
        public let spacing: CGFloat
    }

    public static func controlRowBudget(width: CGFloat, fixedControlCount: Int,
                                        spacing: CGFloat) -> ControlRowBudget {
        let width = finiteHeight(width)
        let count = CGFloat(max(0, fixedControlCount))
        guard count > 0 else {
            return .init(modelMaximumWidth: width, controlWidth: 0, spacing: 0)
        }
        let control = min(HanlinMorphStyle.inputControlHitSize, width / count)
        let gap = min(finiteHeight(spacing), max(0, width - control * count) / count)
        return .init(modelMaximumWidth: max(0, width - count * (control + gap)),
                     controlWidth: control, spacing: gap)
    }

    private static func finiteHeight(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(0, value) : 0
    }

    /// One local layout result owns the editor, its controls and their glass.
    /// Global origin changes never feed back into these heights. The native
    /// editor supplies only its content height; control chrome is a single row.
    public struct Layout: Equatable {
        public let editorHeight: CGFloat
        public let editorMaximumHeight: CGFloat
        public let inputHeight: CGFloat
        public let accessoryHeight: CGFloat
        public let hostOverhead: CGFloat
        public let inputSpacingScale: CGFloat
    }

    /// Move the original detached row beside the original composer only when
    /// their vertical stack cannot expose a full native font line. The decision
    /// uses the host viewport and fixed controls, never the resulting editor height.
    /// Wider groups retain their original horizontal scrolling in the bounded column.
    public static func capabilitySideWidth(availableWidth: CGFloat, availableHeight: CGFloat,
                                           capabilitiesHeight: CGFloat, capabilityCount: Int,
                                           minimumLineHeight: CGFloat, fixedControlCount: Int) -> CGFloat? {
        let width = finiteHeight(availableWidth)
        let height = finiteHeight(availableHeight)
        let capabilities = finiteHeight(capabilitiesHeight)
        let line = max(HanlinMorphStyle.editorMinimumHeight, finiteHeight(minimumLineHeight))
        let controls = HanlinMorphStyle.inputControlHitSize
        guard capabilityCount > 0, capabilities > 1,
              height < line + controls + capabilities + HanlinMorphStyle.hostSpacing else { return nil }

        let chipInsets = HanlinMorphStyle.capabilityHorizontalInset * 2
        let naturalWidth = CGFloat(capabilityCount) * controls
            + CGFloat(capabilityCount - 1) * HanlinMorphStyle.hostSpacing + chipInsets
        let composerMinimum = composerShellWidth + controlStripWidth(fixedControlCount: fixedControlCount)
        // In the shortest viewports, leave room for the editor and its actions
        // to share one row. Additional chips keep their horizontal scroll.
        let editorWidth = height < line + controls ? inlineEditorMinimumWidth : 0
        let column = min(naturalWidth, width / 3,
                         width - composerMinimum - editorWidth - HanlinMorphStyle.hostSpacing)
        return column >= controls + chipInsets ? column : nil
    }

    // The model label may compress to two action widths. Leave a further three
    // target widths for the editor, including its trailing expand button.
    private static var inlineEditorMinimumWidth: CGFloat {
        HanlinMorphStyle.inputControlHitSize * 3 + HanlinMorphStyle.inputEditorHorizontalInset * 2
            + HanlinMorphStyle.inputControlsSpacing
    }

    private static var composerShellWidth: CGFloat {
        HanlinMorphStyle.horizontalInset * 2 + HanlinMorphStyle.launcherSize
            + HanlinMorphStyle.launcherInputSpacing
    }

    private static func controlStripWidth(fixedControlCount: Int) -> CGFloat {
        let count = CGFloat(max(0, fixedControlCount))
        return (count + 2) * HanlinMorphStyle.inputControlHitSize
            + count * HanlinMorphStyle.inputControlsSpacing + HanlinMorphStyle.inputControlsInset * 2
    }

    public static func controlsSideWidth(availableWidth: CGFloat, availableHeight: CGFloat,
                                         minimumLineHeight: CGFloat, fixedControlCount: Int) -> CGFloat? {
        let line = max(HanlinMorphStyle.editorMinimumHeight, finiteHeight(minimumLineHeight))
        let height = finiteHeight(availableHeight)
        let controls = HanlinMorphStyle.inputControlHitSize
        let width = controlStripWidth(fixedControlCount: fixedControlCount)
        guard height > 0, height < line + controls,
              finiteHeight(availableWidth) >= composerShellWidth + width + inlineEditorMinimumWidth else { return nil }
        return width
    }

    public static func layout(availableHeight: CGFloat, accessoryNaturalHeight: CGFloat,
                              capabilitiesHeight: CGFloat, naturalEditorHeight: CGFloat,
                              toolbarHeight: CGFloat, isPanelExpanded: Bool,
                              isEditorExpanded: Bool, minimumLineHeight: CGFloat = 0,
                              controlsBesideEditor: Bool = false) -> Layout {
        let available = finiteHeight(availableHeight)
        let capabilities = finiteHeight(capabilitiesHeight)
        let capabilityOverhead = capabilities > 1 ? capabilities + HanlinMorphStyle.hostSpacing : 0
        let panelMinimum: CGFloat = isPanelExpanded
            ? HanlinMorphStyle.panelInset * 2 + HanlinMorphStyle.panelContentSpacing
                + HanlinMorphStyle.panelInputSpacing + finiteHeight(toolbarHeight) + HanlinMorphStyle.minimumPageHeight
            : 0
        // In a short keyboard viewport, spend decorative padding before
        // clipping the native editor's first line. Keep the action row intact.
        let outer = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        let controls = HanlinMorphStyle.inputControlHitSize
        let controlRow = controlsBesideEditor ? 0 : controls
        let inner = controlsBesideEditor ? max(HanlinMorphStyle.inputTopInset, HanlinMorphStyle.inputControlsInset)
            : HanlinMorphStyle.inputChromeHeight - controls
        let fixed = capabilityOverhead + panelMinimum + controlRow
        let editorMinimum = controlsBesideEditor ? max(HanlinMorphStyle.editorMinimumHeight, controls)
            : HanlinMorphStyle.editorMinimumHeight
        let measuredLine = finiteHeight(minimumLineHeight)
        let line = measuredLine > 0 ? max(editorMinimum, measuredLine) : 0
        let scale: CGFloat = isPanelExpanded || line == 0 ? 1
            : min(1, max(0, (available - fixed - line) / (outer + inner)))
        let editorAndAccessories = max(0, available - fixed - (outer + inner) * scale)
        let preservedAccessories = accessoryNaturalHeight > 1
            ? finiteHeight(accessoryNaturalHeight) + HanlinMorphStyle.hostSpacing : 0
        let desiredEditor = isEditorExpanded
            ? max(editorMinimum, editorAndAccessories - preservedAccessories)
            : max(HanlinMorphStyle.editorMinimumHeight, finiteHeight(naturalEditorHeight))
        let editorHeight = max(editorMinimum, min(max(line, desiredEditor), editorAndAccessories))
        let accessoryLimit = max(0, editorAndAccessories - editorHeight - HanlinMorphStyle.hostSpacing)
        let measuredAccessory = min(finiteHeight(accessoryNaturalHeight), accessoryLimit)
        let accessoryHeight = measuredAccessory > 1 ? measuredAccessory : 0
        let accessoryOverhead = accessoryHeight > 0 ? accessoryHeight + HanlinMorphStyle.hostSpacing : 0
        return Layout(editorHeight: editorHeight,
            editorMaximumHeight: max(editorMinimum, editorAndAccessories - accessoryOverhead),
            inputHeight: editorHeight + controlRow + inner * scale,
            accessoryHeight: accessoryHeight,
            hostOverhead: capabilityOverhead + accessoryOverhead, inputSpacingScale: scale)
    }

    public static func viewportLimit(availableHeight: CGFloat) -> CGFloat {
        max(HanlinMorphStyle.minimumPageHeight, finiteHeight(availableHeight) * 0.72)
    }

    public static func selectedHeight(naturalHeight: CGFloat?, maxHeight: CGFloat) -> CGFloat? {
        guard let naturalHeight, naturalHeight.isFinite, naturalHeight > 1,
              maxHeight.isFinite, maxHeight > 1 else { return nil }
        return min(naturalHeight, maxHeight)
    }

    /// The panel's lower material edge follows the *launcher*, not the top
    /// of a variable-height editor. Only the material extends; the page,
    /// scroll viewport and touch area stay above the editor.
    public static func panelGlassExtension(inputHeight: CGFloat) -> CGFloat {
        HanlinMorphStyle.panelInputSpacing
            + max(0, finiteHeight(inputHeight) - HanlinMorphStyle.launcherSize)
    }

    public static func launcherPanelGap(inputHeight: CGFloat) -> CGFloat {
        launcherShoulderClearance(extensionHeight: panelGlassExtension(inputHeight: inputHeight))
    }

    fileprivate static func launcherShoulderClearance(extensionHeight: CGFloat) -> CGFloat {
        min(max(0, extensionHeight), 2)
    }

    public static func pageBudget(availableHeight: CGFloat, accessoryHeight: CGFloat, inputHeight: CGFloat, toolbarHeight: CGFloat) -> CGFloat {
        let available = finiteHeight(availableHeight)
        // The caller accounts for visible accessory gaps once. The toolbar
        // inside the editor is already included in measured inputHeight.
        let chrome = HanlinMorphStyle.panelInset * 2 + HanlinMorphStyle.panelContentSpacing
            + HanlinMorphStyle.panelInputSpacing + HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        let remaining = available - finiteHeight(accessoryHeight)
            - max(HanlinMorphStyle.launcherSize, finiteHeight(inputHeight))
            - finiteHeight(toolbarHeight) - chrome
        return max(0, min(viewportLimit(availableHeight: available), remaining))
    }

    /// Under keyboard pressure reclaim decorative vertical space before
    /// reducing the scroll viewport. Keep the editor and toolbar hit targets.
    public static func panelSpacingScale(availableHeight: CGFloat, accessoryHeight: CGFloat,
                                         inputHeight: CGFloat, toolbarHeight: CGFloat) -> CGFloat {
        let verticalSpace = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
            + HanlinMorphStyle.panelContentSpacing + HanlinMorphStyle.panelInset * 2
        let remaining = finiteHeight(availableHeight) - finiteHeight(accessoryHeight)
            - max(HanlinMorphStyle.launcherSize, finiteHeight(inputHeight))
            - finiteHeight(toolbarHeight) - HanlinMorphStyle.panelInputSpacing
        return min(1, max(0, (remaining - HanlinMorphStyle.minimumPageHeight) / verticalSpace))
    }

    public static func accessoryBudget(availableHeight: CGFloat, inputHeight: CGFloat, toolbarHeight: CGFloat, isExpanded: Bool) -> CGFloat {
        let panelChrome: CGFloat = isExpanded
            ? HanlinMorphStyle.panelInset * 2 + HanlinMorphStyle.panelContentSpacing
                + HanlinMorphStyle.panelInputSpacing + finiteHeight(toolbarHeight) + HanlinMorphStyle.minimumPageHeight
            : 0
        let shellAndAccessoryGap = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset + HanlinMorphStyle.hostSpacing
        return max(0, finiteHeight(availableHeight) - max(HanlinMorphStyle.launcherSize, finiteHeight(inputHeight))
                   - panelChrome - shellAndAccessoryGap)
    }

    /// The editor and its enclosing bubble share the same remaining viewport.
    /// The input's other controls are measured, so Dynamic Type and chrome changes
    /// do not rely on a guessed fixed editor-to-bubble offset.
    public static func editorBudget(availableHeight: CGFloat, accessoryHeight: CGFloat, inputHeight: CGFloat, editorHeight: CGFloat, toolbarHeight: CGFloat, isExpanded: Bool) -> CGFloat {
        let inputChrome = max(0, finiteHeight(inputHeight) - finiteHeight(editorHeight))
        let panelChrome: CGFloat = isExpanded
            ? HanlinMorphStyle.panelInset * 2 + HanlinMorphStyle.panelContentSpacing
                + HanlinMorphStyle.panelInputSpacing + finiteHeight(toolbarHeight) + HanlinMorphStyle.minimumPageHeight
            : 0
        let shellInsets = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        return max(0, finiteHeight(availableHeight) - finiteHeight(accessoryHeight) - inputChrome - panelChrome - shellInsets)
    }

    /// Grow the existing native editor within the keyboard-adjusted budget.
    /// Even a short draft fills the expanded surface; longer text scrolls there.
    public static func expandedEditorHeight(availableHeight: CGFloat, editorBudget: CGFloat) -> CGFloat {
        let budget = finiteHeight(editorBudget)
        return min(budget, finiteHeight(availableHeight))
    }

    public enum PanelIntent: Equatable, Sendable { case close, back }

    /// Lock the initial direction before the native scroll view starts moving.
    /// A reversal or a short release never commits the captured intent.
    public static func panelIntent(translation: CGSize, fromHeader: Bool, hasParent: Bool,
                                   layoutDirection: LayoutDirection, committing: Bool) -> PanelIntent? {
        let x = translation.width, y = translation.height
        guard x.isFinite, y.isFinite else { return nil }
        if fromHeader, y > (committing ? 54 : 0), y > abs(x) * 1.35 { return .close }
        guard hasParent else { return nil }
        // An unreserved part of a nested page has only one horizontal
        // destination. Both physical directions return exactly one level.
        let travel = abs(x)
        guard travel > abs(y) * 1.2 else { return nil }
        return !committing || travel > 65 ? .back : nil
    }

    public static func isBackSwipe(horizontal: CGFloat, vertical: CGFloat) -> Bool {
        horizontal < -65 && abs(horizontal) > abs(vertical) * 1.2
    }

    /// The original threshold uses the reference's leftward RTL movement.
    /// Resolve physical movement from the same leading edge in either layout.
    public static func isBackSwipe(horizontal: CGFloat, vertical: CGFloat,
                                   layoutDirection: LayoutDirection) -> Bool {
        isBackSwipe(horizontal: layoutDirection == .rightToLeft ? horizontal : -horizontal,
                    vertical: vertical)
    }
}

/// One bounded row for both the app and the Lab. First child is the
/// compressible model source, last child is the anchored send/stop action.
/// Optional intermediate controls can sit next to the model (Lab thinking)
/// or in the trailing action group (app tools/microphone).
public struct HanlinComposerControlLayout: Layout {
    public let spacing: CGFloat
    public let adjacentToModel: Int

    public init(spacing: CGFloat = HanlinMorphStyle.inputControlsSpacing,
                adjacentToModel: Int = 0) {
        self.spacing = spacing
        self.adjacentToModel = max(0, adjacentToModel)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                             cache: inout ()) -> CGSize {
        let height = HanlinMorphStyle.inputControlHitSize
        guard let model = subviews.first else { return .zero }
        if let width = proposal.width, width.isFinite {
            return CGSize(width: max(0, width), height: height)
        }
        let ideal = model.sizeThatFits(.init(width: nil, height: height)).width
        let natural = max(0, ideal.isFinite ? ideal : 0)
            + CGFloat(max(0, subviews.count - 1)) * (height + spacing)
        return CGSize(width: natural, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                              subviews: Subviews, cache: inout ()) {
        guard let model = subviews.first else { return }
        let height = HanlinMorphStyle.inputControlHitSize
        let fixedCount = max(0, subviews.count - 1)
        let budget = HanlinMorphGeometry.controlRowBudget(width: bounds.width,
            fixedControlCount: fixedCount, spacing: spacing)
        let maxWidth = budget.modelMaximumWidth
        let modelSize = model.sizeThatFits(.init(width: maxWidth, height: height))
        let modelWidth = min(maxWidth, max(0, modelSize.width.isFinite ? modelSize.width : 0))
        model.place(at: CGPoint(x: bounds.minX + modelWidth / 2, y: bounds.midY),
                    anchor: .center, proposal: .init(width: modelWidth, height: height))
        let adjacent = min(adjacentToModel, max(0, fixedCount - 1))
        let trailingCount = fixedCount - adjacent
        for (index, child) in subviews.dropFirst().enumerated() {
            let x: CGFloat
            if index < adjacent {
                x = bounds.minX + modelWidth + budget.spacing
                    + CGFloat(index) * (budget.controlWidth + budget.spacing)
            } else {
                x = bounds.maxX - CGFloat(trailingCount - (index - adjacent)) * budget.controlWidth
                    - CGFloat(trailingCount - (index - adjacent) - 1) * budget.spacing
            }
            // SwiftUI mirrors custom Layout placements in RTL. Use the
            // center anchor so native hit targets share the same frame.
            child.place(at: CGPoint(x: x + budget.controlWidth / 2, y: bounds.midY),
                        anchor: .center,
                        proposal: .init(width: budget.controlWidth, height: height))
        }
    }
}

private enum PanelCoordinateSpace: Hashable { case content }

private struct PanelControlFrames: PreferenceKey {
    static var defaultValue: [CGRect] { [] }
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

public extension View {
    /// Give a nested slider, text field or horizontal list ownership of its drags.
    func hanlinPanelDragControl() -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: PanelControlFrames.self,
                    value: [proxy.frame(in: .named(PanelCoordinateSpace.content))])
            }
            .allowsHitTesting(false)
        }
    }
}

/// Reference shell with caller-supplied, live content. This view owns no draft,
/// model, attachment or action state.
@MainActor
public struct HanlinMorphComposer<Page: Hashable, Home: View, Detail: View, Input: View>: View {
    @Binding var isExpanded: Bool
    @Binding var activePage: Page?
    // The owner can supply its render values directly, without reading them
    // back through a projected Binding. Bindings remain the mutation path to
    // that same owner; no separate state or editor identity is introduced.
    private let renderedIsExpanded: Bool
    private let renderedActivePage: Page?
    let availableHeight: CGFloat
    let accessoryHeight: CGFloat
    let inputHeight: CGFloat
    let inputSpacingScale: CGFloat
    let title: (Page?) -> String
    let subtitle: (Page?) -> String
    let backIdentifier: (Page) -> String
    let onOpen: () -> Void
    let onBackgroundTap: () -> Void
    let onToolbarHeightChange: (CGFloat) -> Void
    let onInputFrameChange: ((CGRect) -> Void)?
    let sendOverlay: AnyView?
    let sendMaterial: AnyView?
    var isEnabled: Bool = true
    let capabilityConfirmation: HanlinCapabilityConfirmation?
    let activeDrawer: HanlinOrganizerDrawer?
    let activeDrawerPage: Page?
    let drawerReturnHeight: CGFloat?
    let onReturnToDrawer: (() -> Void)?
    @ViewBuilder let home: () -> Home
    @ViewBuilder let detail: (Page) -> Detail
    @ViewBuilder let input: () -> Input

    @Namespace private var glassNamespace
    @State private var drawerProgress: CGFloat = 0
    @State private var drawerDrag: DrawerDrag?
    @State private var drawerSettling = false
    @State private var lastDrawerMeasurement: CGFloat = 0
    @State private var qaRearFrame: CGRect = .zero
    @State private var qaInputFrame: CGRect = .zero
    @State private var qaLauncherFrame: CGRect = .zero
    @GestureState private var drawerGestureActive = false

    private struct DrawerDrag {
        let id = UUID()
        let progress: CGFloat
        let height: CGFloat
        let natural: CGFloat
        let maximum: CGFloat
        let returning: Bool
    }
    @State private var controlFrames: [CGRect] = []
    private struct PanelDrag {
        let id = UUID()
        let route: HanlinMorphPageID<Page>
        let intent: HanlinMorphGeometry.PanelIntent?
        let initialX: CGFloat
        var offset: CGFloat = 0
    }
    @GestureState private var panelGestureActive = false
    @State private var panelDrag: PanelDrag?
    private var swipeOffset: CGFloat {
        guard let drag = panelDrag, drag.route == pageID, !reduceMotion else { return 0 }
        return drag.offset
    }
    @State private var measuredToolbarHeight: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    public init(
        isExpanded: Binding<Bool>,
        activePage: Binding<Page?>,
        presentation: HanlinMorphPresentation<Page>? = nil,
        availableHeight: CGFloat,
        accessoryHeight: CGFloat,
        inputHeight: CGFloat,
        inputSpacingScale: CGFloat = 1,
        title: @escaping (Page?) -> String,
        subtitle: @escaping (Page?) -> String,
        backIdentifier: @escaping (Page) -> String,
        onOpen: @escaping () -> Void,
        onBackgroundTap: @escaping () -> Void,
        onToolbarHeightChange: @escaping (CGFloat) -> Void,
        onInputFrameChange: ((CGRect) -> Void)? = nil,
        sendOverlay: AnyView? = nil,
        sendMaterial: AnyView? = nil,
        isEnabled: Bool = true,
        capabilityConfirmation: HanlinCapabilityConfirmation? = nil,
        activeDrawer: HanlinOrganizerDrawer? = nil,
        activeDrawerPage: Page? = nil,
        drawerReturnHeight: CGFloat? = nil,
        onReturnToDrawer: (() -> Void)? = nil,
        @ViewBuilder home: @escaping () -> Home,
        @ViewBuilder detail: @escaping (Page) -> Detail,
        @ViewBuilder input: @escaping () -> Input
    ) {
        self._isExpanded = isExpanded
        self._activePage = activePage
        let rendered = presentation ?? HanlinMorphPresentation(
            isExpanded: isExpanded.wrappedValue, activePage: activePage.wrappedValue)
        self.renderedIsExpanded = rendered.isExpanded
        self.renderedActivePage = rendered.activePage
        self.availableHeight = availableHeight
        self.accessoryHeight = accessoryHeight
        self.inputHeight = inputHeight
        self.inputSpacingScale = inputSpacingScale
        self.title = title
        self.subtitle = subtitle
        self.backIdentifier = backIdentifier
        self.onOpen = onOpen
        self.onBackgroundTap = onBackgroundTap
        self.onToolbarHeightChange = onToolbarHeightChange
        self.onInputFrameChange = onInputFrameChange
        self.sendOverlay = sendOverlay
        self.sendMaterial = sendMaterial
        self.isEnabled = isEnabled
        self.capabilityConfirmation = capabilityConfirmation
        self.activeDrawer = activeDrawer
        self.activeDrawerPage = activeDrawerPage
        self.drawerReturnHeight = drawerReturnHeight
        self.onReturnToDrawer = onReturnToDrawer
        self.home = home
        self.detail = detail
        self.input = input
    }

    @Environment(\.hanlinChatAppearance) private var appearance
    private var blue: Color { appearance.composerAccent ?? HanlinMorphStyle.blue }
    private var azure: Color { appearance.composerHighlight ?? HanlinMorphStyle.azure }

    private var pageID: HanlinMorphPageID<Page> {
        renderedActivePage.map(HanlinMorphPageID.detail) ?? .home
    }

    private var activeRoute: Bool {
        renderedIsExpanded && activeDrawerPage != nil && renderedActivePage == activeDrawerPage
    }

    private var presentsDrawer: Bool {
        activeDrawer != nil && activeDrawerPage != nil && (!renderedIsExpanded || activeRoute)
    }

    private func drawerGeometry(at progress: CGFloat) -> HanlinDrawerMorphGeometry? {
        guard presentsDrawer, let drawer = activeDrawer else { return nil }
        return HanlinDrawerMorphGeometry(progress: progress,
            drawerHeight: drawer.height, naturalHeight: drawerDrag?.natural ?? drawer.naturalHeight,
            availableHeight: availableHeight, inputHeight: inputHeight,
            toolbarHeight: measuredToolbarHeight, accessoryHeight: accessoryHeight)
    }

    public var body: some View {
        // Animate the presentation value itself, not an assortment of
        // independently interpolated frames. The content of this driver
        // is identical before, during and after a committed pull.
        HanlinDrawerProgressView(progress: drawerProgress,
            directGeometry: drawerSettling || drawerDrag != nil) { progress in
            let geometry = drawerGeometry(at: progress)
            let totalHeight = geometry.map { $0.height + $0.gap + composerRowHeight }
            return ZStack(alignment: .top) {
                // With no tray the foreground has its own intrinsic height.
                // Switching to a fixed row-sized frame on the first close
                // sample repositions the outgoing page behind the launcher.
                // Only a real tray needs the shared, explicit layer bounds.
                HanlinOrganizerDockLayers(
                    panelHeight: totalHeight,
                    composerHeight: totalHeight
                ) {
                    if let geometry { rearDrawerMaterial(geometry) }
                } composer: {
                    foregroundGlass(geometry: geometry, progress: progress)
                }
                if let geometry, let drawer = activeDrawer {
                    activeDrawerContent(drawer, geometry: geometry)
                        .zIndex(1)
                }
            }
        }
        .padding(.horizontal, HanlinMorphStyle.horizontalInset)
        .padding(.top, HanlinMorphStyle.topInset * spacingScale)
        .padding(.bottom, HanlinMorphStyle.bottomInset * spacingScale)
        #if targetEnvironment(simulator)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("HanlinLabMorphQA"))) { _ in
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-LabMorphFixture") || (arguments.contains("-LabPanelOpen5913") && !renderedIsExpanded) { toggleLauncher() }
        }
        #endif
        .onChange(of: renderedActivePage) { _, page in
            if page != activeDrawerPage && drawerDrag == nil && !drawerSettling {
                drawerProgress = 0
            }
        }
        .onChange(of: renderedIsExpanded) { _, expanded in
            if !expanded && drawerDrag == nil && !drawerSettling { drawerProgress = 0 }
        }
        .onChange(of: panelGestureActive) { _, active in
            // Keep the initial route and axis alive until onEnded runs. If UIKit
            // cancels, restore just this drag on the next main-actor turn.
            guard !active, let id = panelDrag?.id else { return }
            Task { @MainActor in
                await Task.yield()
                guard !panelGestureActive, panelDrag?.id == id else { return }
                resetPanelDrag()
            }
        }
        .onChange(of: drawerGestureActive) { _, active in
            // GestureState may reset just before onEnded. Defer cancellation
            // one turn and use the gesture identity so it cannot reset a
            // successfully committed or subsequently started gesture.
            guard !active, let snapshot = drawerDrag else { return }
            Task { @MainActor in
                await Task.yield()
                guard drawerDrag?.id == snapshot.id else { return }
                drawerDrag = nil
                activeDrawer?.onResize(snapshot.height)
                settleDrawer(open: snapshot.returning)
            }
        }
    }

    private func foregroundGlass(geometry: HanlinDrawerMorphGeometry?, progress: CGFloat) -> some View {
        let useDrawer = geometry != nil && (progress > 0 || activeRoute || drawerDrag != nil || drawerSettling)
        // The page owns the dock's intrinsic height. Its clip ends at the top
        // of the input slot, outside all matched-geometry transformations.
        return VStack(spacing: geometry?.gap ?? 0) {
            if !useDrawer { anchoredPanel }
            if let geometry, useDrawer {
                Color.clear.frame(height: geometry.height).allowsHitTesting(false).accessibilityHidden(true)
            }
            Color.clear
                .frame(height: (useDrawer ? 0 : (geometry?.height ?? 0)) + composerRowHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .background {
            // Only materials participate in the glass merge. Keep the editor,
            // button and panel surface together in the original container.
            GlassEffectContainer(spacing: geometry?.foregroundMergeDistance ?? HanlinMorphStyle.glassMergeDistance) {
                VStack(spacing: geometry?.gap ?? 0) {
                    if let geometry, useDrawer {
                        nativeDrawerMaterial(geometry)
                    } else {
                        panelSurface
                            .padding(.top, geometry?.height ?? 0)
                    }
                    composerRow(progress: progress)
                        .environment(\.hanlinPanelShowsPlaceholder, renderedIsExpanded)
                }
            }
        }
        .overlay {
            if let sendOverlay { sendOverlay }
        }
        .overlay(alignment: .bottomLeading) {
            composerLauncher(progress: progress)
        }
    }

    private var anchoredPanel: some View {
        let open = renderedIsExpanded
        return VStack(spacing: 0) {
            if open {
                panel
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .bottom)),
                        removal: .opacity.combined(with: .scale(scale: 0.94, anchor: .bottom))
                    ))
            }
        }
        .frame(maxWidth: .infinity)
        // This is the first child of the dock VStack. Its bottom is the
        // editor's top, even while the input height or keyboard changes.
        // Clip the transitioning page in that slot before adding the material.
        // Only the glass can extend past the slot and merge with the launcher.
        .clipped()
        // Match the moving horizontal edges without resizing the page or
        // its controls. The vertical boundary remains the fixed input slot.
        .mask { Rectangle().padding(panelSideInsets) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16)) { content in
            content.opacity(open ? 1 : 0)
        }
        .allowsHitTesting(open)
        .accessibilityHidden(!open)
    }

    private var collapsedPanelInset: CGFloat { min(12, inputHeight * 0.25) }

    private var panelSideInsets: EdgeInsets {
        let open = renderedIsExpanded
        return EdgeInsets(
            top: 0,
            leading: open ? 0 : HanlinMorphStyle.launcherSize + HanlinMorphStyle.launcherInputSpacing + collapsedPanelInset,
            bottom: 0,
            trailing: open ? HanlinMorphGeometry.panelTrailingInset : collapsedPanelInset
        )
    }

    private var panelSurface: some View {
        let open = renderedIsExpanded
        let inset = collapsedPanelInset
        let extra = open ? HanlinMorphGeometry.panelGlassExtension(inputHeight: inputHeight)
                         : max(0, inputHeight - 2 * inset)
        let gap = open ? HanlinMorphStyle.panelInputSpacing : 0
        let top = open ? 0 : inset
        return Color.clear
            .glassEffect(!open && sendMaterial != nil ? .identity : .regular,
                         in: HanlinPanelMaterialShape(extensionHeight: open ? extra : 0,
                                                      rightToLeft: layoutDirection == .rightToLeft))
            .glassEffectID("composer-panel", in: glassNamespace)
            .glassEffectTransition(.matchedGeometry)
            .padding(.top, top)
            .padding(.bottom, gap - extra - top)
            .padding(panelSideInsets)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var composerRowHeight: CGFloat { max(HanlinMorphStyle.launcherSize, inputHeight) }
    private func launcherRotation(at progress: CGFloat) -> Double {
        45 * Double(presentsDrawer ? HanlinDrawerMorphGeometry.clamp(progress) : (renderedIsExpanded ? 1 : 0))
    }

    private var drawerGeometryQA: Bool {
        #if targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-LabDrawerGeometryQA")
        #else
        false
        #endif
    }

    // A single geometric surface, with mutually exclusive material owners.
    // Keep both layout hosts mounted, but never render two glass effects,
    // borders or shadows at once. Their outer rectangle and corner radius
    // are identical at the non-merging transfer sample.
    private func drawerOutline(_ g: HanlinDrawerMorphGeometry) -> some View {
        RoundedRectangle(cornerRadius: g.cornerRadius, style: .continuous)
            .strokeBorder(blue.opacity(0.26), lineWidth: 0.7)
            .mask { Rectangle().padding(.bottom, max(0, g.nativeExtension - (g.nativeOwnsSurface ? 0 : 5))) }
            .opacity(1 - g.foregroundMergeDistance / HanlinMorphStyle.glassMergeDistance * (g.nativeOwnsSurface ? 1 : 0))
    }

    private func rearDrawerMaterial(_ g: HanlinDrawerMorphGeometry) -> some View {
        GlassEffectContainer(spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: g.height + g.nativeExtension)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    if drawerGeometryQA && drawerProgress == 0 && drawerDrag == nil { qaRearFrame = frame }
                }
                .glassEffect(g.nativeOwnsSurface ? .identity : .regular,
                    in: RoundedRectangle(cornerRadius: g.cornerRadius, style: .continuous))
                .overlay {
                    if !g.nativeOwnsSurface { drawerOutline(g) }
                }
                .shadow(color: g.nativeOwnsSurface ? .clear : blue.opacity(0.10 * (1 - HanlinDrawerMorphGeometry.smooth(g.progress / 0.28))), radius: 5, y: 1)
                .accessibilityHidden(true)
                .padding(.leading, g.leadingInset)
                .padding(.trailing, g.trailingInset)
        }
        .allowsHitTesting(false)
    }

    private func nativeDrawerMaterial(_ g: HanlinDrawerMorphGeometry) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: g.height + g.nativeExtension)
            .glassEffect(g.nativeOwnsSurface ? .regular : .identity,
                in: HanlinPanelMaterialShape(extensionHeight: g.nativeExtension, radius: g.cornerRadius,
                                             rightToLeft: layoutDirection == .rightToLeft))
            .glassEffectID("composer-panel", in: glassNamespace)
            .overlay {
                if g.nativeOwnsSurface { drawerOutline(g) }
            }
            .padding(.bottom, -g.nativeExtension)
            .padding(.leading, g.leadingInset)
            .padding(.trailing, g.trailingInset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func activeDrawerContent(_ drawer: HanlinOrganizerDrawer, geometry g: HanlinDrawerMorphGeometry) -> some View {
        let toolbarSpace = (measuredToolbarHeight + HanlinMorphStyle.panelContentSpacing) * g.toolbarReveal
        let viewport = max(0, g.height - g.gripHeight - toolbarSpace - 2 * g.contentInset)
        return VStack(spacing: 0) {
            // Retain the forward grip only while its gesture or visible
            // transition is alive. A committed action-center endpoint has
            // no grip view (including accessibility), not an invisible
            // button with a zero-height frame.
            if !activeRoute || drawerDrag != nil || g.gripHeight > 0.01 {
                drawerGrip(drawer, geometry: g)
                    .opacity(1 - g.toolbarReveal)
                    .clipped()
                    .allowsHitTesting(!activeRoute)
                    .accessibilityHidden(activeRoute)
            }
            if activeRoute || g.toolbarReveal > 0.0001 {
                drawerToolbar(drawer)
                    .opacity(g.toolbarReveal)
                    .frame(height: toolbarSpace, alignment: .top)
                    .clipped()
                    .allowsHitTesting(activeRoute)
                    .accessibilityHidden(!activeRoute)
                    .zIndex(2)
            }
            ScrollView(.vertical) {
                drawer.content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { value in
                        guard value.isFinite, value > 0 else { return }
                        lastDrawerMeasurement = value + HanlinDrawerMorphGeometry.handleHeight
                        if drawerDrag == nil && !drawerSettling && drawerProgress == 0 {
                            drawer.onMeasure(lastDrawerMeasurement)
                        }
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(drawerDrag != nil)
            .scrollDismissesKeyboard(.interactively)
            .frame(height: viewport, alignment: .top)
            .clipped()
            .allowsHitTesting(viewport > 4 && drawerDrag == nil)
            .accessibilityHidden(viewport <= 4)
        }
        .padding(g.contentInset)
        .coordinateSpace(name: PanelCoordinateSpace.content)
        .onPreferenceChange(PanelControlFrames.self) { [$controlFrames] frames in $controlFrames.wrappedValue = frames }
        .simultaneousGesture(panelGesture(headerHeight: 0), isEnabled: activeRoute && !drawerSettling)
        .frame(height: g.height, alignment: .top)
        .frame(maxWidth: .infinity)
        // Content stops above the foreground. The material underneath
        // has a distinct actual frame, exposed only to simulator QA.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(activeRoute ? "morphing-action-panel" : "hanlin-organizer-drawer")
        .padding(.leading, g.leadingInset)
        .padding(.trailing, g.trailingInset)
    }

    private func returnFromDrawer() {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.30)) {
            activePage = nil
            isExpanded = true
            drawerProgress = 0
        }
        onOpen()
    }

    private func drawerToolbar(_ drawer: HanlinOrganizerDrawer) -> some View {
        HStack(spacing: 10) {
            Button(action: returnFromDrawer) {
                Image(systemName: "chevron.backward")
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .frame(width: HanlinControlMetrics.minimumHitTarget, height: HanlinControlMetrics.minimumHitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(azure)
            .accessibilityLabel(String(localized: "Back", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier(activeDrawerPage.map(backIdentifier) ?? "composer-toolbar-back")
            // The original title region doubles as an invisible return
            // drag target. There is NO extra grip or row in the open bubble.
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(activeDrawerPage)).font(HanlinTypography.headline.weight(.semibold)).lineLimit(2)
                    if !subtitle(activeDrawerPage).isEmpty {
                        Text(subtitle(activeDrawerPage)).font(HanlinTypography.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: HanlinControlMetrics.minimumHitTarget, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(drawerGesture(drawer))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hanlin-active-drawer-return-region")
            .accessibilityAction(named: Text(String(localized: "Collapse organizer panel", bundle: HanlinLocalization.bundle))) {
                settleDrawer(open: false)
            }
            Button { settleDrawer(open: false) } label: {
                Image(systemName: "chevron.down")
                    .font(HanlinTypography.subheadline.weight(.medium))
                    .frame(width: HanlinControlMetrics.minimumHitTarget, height: HanlinControlMetrics.minimumHitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(azure)
            .accessibilityLabel(String(localized: "Close action center", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("composer-toolbar-close")
        }
        .padding(.horizontal, 3)
        .frame(height: measuredToolbarHeight)
    }

    private func drawerGrip(_ drawer: HanlinOrganizerDrawer, geometry g: HanlinDrawerMorphGeometry) -> some View {
        Button {
            if activeRoute { settleDrawer(open: false) }
            else {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.30)) {
                    if drawer.height <= HanlinDrawerMorphGeometry.handleHeight + 1 {
                        drawer.onResize(nil)
                    } else if drawer.height < drawer.maximumHeight - 1 {
                        drawer.onResize(drawer.maximumHeight)
                    } else { drawer.onResize(HanlinDrawerMorphGeometry.handleHeight) }
                }
            }
        } label: {
            ZStack {
                Capsule().fill(Color.primary.opacity(0.24)).frame(width: 36, height: 4)
                if drawer.height <= HanlinDrawerMorphGeometry.handleHeight + 1 || drawer.naturalHeight > drawer.height + 1 {
                    HStack {
                        Spacer()
                        Text(drawer.height <= HanlinDrawerMorphGeometry.handleHeight + 1
                            ? String(drawer.count)
                            : (layoutDirection == .rightToLeft ? "גרור להרחבה" : "Drag to expand"))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 13)
                    .opacity(1 - g.toolbarReveal)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: g.gripHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(drawerGesture(drawer))
        .accessibilityLabel(activeRoute
            ? String(localized: "Collapse organizer panel", bundle: HanlinLocalization.bundle)
            : (layoutDirection == .rightToLeft ? "ידית מגירת פריטים פעילים" : "Active items drawer handle"))
        .accessibilityValue(drawerAccessibilityValue(drawer.height))
        .accessibilityIdentifier(activeRoute ? "hanlin-active-drawer-return-handle" : "lab-drawer-handle")
        .accessibilityAction(named: Text(title(activeDrawerPage))) {
            settleDrawer(open: true)
        }
        .accessibilityAdjustableAction { adjustment in
            if activeRoute {
                if adjustment == .decrement { settleDrawer(open: false) }
            } else {
                switch adjustment {
                case .increment: drawer.onResize(min(drawer.maximumHeight, drawer.height + 72))
                case .decrement: drawer.onResize(max(HanlinDrawerMorphGeometry.handleHeight, drawer.height - 72))
                @unknown default: break
                }
            }
        }
    }

    private func drawerGesture(_ drawer: HanlinOrganizerDrawer) -> some Gesture {
        DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($drawerGestureActive) { _, active, _ in active = true }
            .onChanged { value in
                guard !drawerSettling else { return }
                if drawerDrag == nil {
                    guard abs(value.translation.height) >= abs(value.translation.width) else { return }
                    drawerDrag = DrawerDrag(progress: drawerProgress, height: drawer.height,
                        natural: drawer.naturalHeight, maximum: drawer.maximumHeight, returning: activeRoute)
                }
                guard let start = drawerDrag else { return }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    if start.returning {
                        drawerProgress = HanlinDrawerMorphGeometry.reverseProgress(downward: value.translation.height, start: start.progress)
                    } else {
                        let upward = -value.translation.height
                        drawer.onResize(min(start.maximum, max(HanlinDrawerMorphGeometry.handleHeight, start.height + upward)))
                        drawerProgress = HanlinDrawerMorphGeometry.forwardProgress(upward: upward, start: start.height, maximum: start.maximum)
                    }
                }
            }
            .onEnded { value in
                guard let start = drawerDrag else { return }
                let destination: Bool
                if start.returning {
                    destination = drawerProgress > 0.42
                } else {
                    // Use actual progress rather than an early predicted
                    // route switch. A deliberate long pull commits.
                    destination = drawerProgress >= 0.65
                }
                drawerDrag = nil
                settleDrawer(open: destination)
            }
    }

    private func drawerAccessibilityValue(_ height: CGFloat) -> String {
        let normal = "\(Int(height.rounded())) pt"
        guard drawerGeometryQA else { return normal }
        func describe(_ r: CGRect) -> String {
            [r.minX,r.minY,r.width,r.height].map { String(Double($0)) }.joined(separator: ",")
        }
        return normal + "|" + describe(qaRearFrame) + "|" + describe(qaInputFrame) + "|" + describe(qaLauncherFrame)
    }

    private func settleDrawer(open: Bool) {
        guard let page = activeDrawerPage else { return }
        drawerSettling = true
        // Route commit and scalar target change in the same transaction.
        // presentsDrawer remains true on both sides; neither the content
        // nor either native material is removed and reinserted.
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.34, extraBounce: 0),
                      completionCriteria: .logicallyComplete) {
            drawerProgress = open ? 1 : 0
            isExpanded = open
            activePage = open ? page : nil
        } completion: {
            drawerSettling = false
            if !open && lastDrawerMeasurement > 0 {
                activeDrawer?.onMeasure(lastDrawerMeasurement)
            }
        }
        if !open { onReturnToDrawer?() }
    }

    private func composerLauncher(progress: CGFloat) -> some View {
        Button(action: toggleLauncher) {
            Image(systemName: "plus")
                .font(HanlinTypography.fixed(size: 21, weight: .semibold))
                .foregroundStyle(.primary)
                .rotationEffect(.degrees(launcherRotation(at: progress)))
                .frame(width: HanlinMorphStyle.launcherSize, height: HanlinMorphStyle.launcherSize)
                .contentShape(.interaction, Circle())
        }
        .buttonStyle(.plain)
        .contentShape(.accessibility, Circle())
        .accessibilityLabel(renderedIsExpanded
            ? String(localized: "Close action center", bundle: HanlinLocalization.bundle)
            : String(localized: "Open action center", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-composer-general-menu")
        .disabled(!isEnabled)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if drawerGeometryQA && drawerProgress == 0 && drawerDrag == nil { qaLauncherFrame = frame }
        }
    }

    private func composerRow(progress: CGFloat) -> some View {
        // Native glass owns the entire joined contour. Fade independent
        // outlines before they can draw through an adjacent glass surface.
        let outline = presentsDrawer
            ? 1 - HanlinDrawerMorphGeometry.smooth((progress - 0.28) / 0.72)
            : (renderedIsExpanded ? CGFloat.zero : 1)
        return HStack(alignment: .bottom, spacing: HanlinMorphStyle.launcherInputSpacing) {
            Circle().fill(.clear)
                .frame(width: HanlinMorphStyle.launcherSize, height: HanlinMorphStyle.launcherSize)
                .glassEffect(.regular, in: Circle())
                .glassEffectID("composer-launcher", in: glassNamespace)
                .overlay { Circle().strokeBorder(blue.opacity(0.30), lineWidth: 0.8).opacity(outline) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // The host supplies the actual editor and send/stop controls.
            input()
                .frame(minWidth: 0, maxWidth: .infinity)
                .frame(height: inputHeight, alignment: .top)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    onInputFrameChange?(frame)
                    if drawerGeometryQA && drawerProgress == 0 && drawerDrag == nil { qaInputFrame = frame }
                }
                .layoutPriority(1)
                .background {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: onBackgroundTap)
                }
                .background {
                    // Anchor the union to this exact editor body, not to
                    // the foreground stack or a cached keyboard position.
                    if let sendMaterial { sendMaterial }
                }
                .glassEffect(sendMaterial == nil ? .regular : .identity,
                             in: RoundedRectangle(cornerRadius: HanlinMorphStyle.inputCornerRadius, style: .continuous))
                .glassEffectID("composer-input", in: glassNamespace)
                .overlay {
                    if sendMaterial == nil {
                    RoundedRectangle(cornerRadius: HanlinMorphStyle.inputCornerRadius, style: .continuous)
                        .strokeBorder(blue.opacity(0.30), lineWidth: 0.8)
                        .opacity(outline)
                        .allowsHitTesting(false)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hanlin-organizer-input-body")
        }
        // The row spans both glass surfaces. Deriving its AX bounds from the
        // launcher alone can put the native editor outside its parent.
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-organizer-foreground-row")
    }

    private func toggleLauncher() {
        if activeRoute {
            settleDrawer(open: false)
            return
        }
        let opening = !renderedIsExpanded
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.79)) {
            isExpanded = opening
            if !opening { activePage = nil }
        }
        if opening { onOpen() }
    }

    private var spacingScale: CGFloat {
        guard renderedIsExpanded && !presentsDrawer else { return inputSpacingScale }
        return HanlinMorphGeometry.panelSpacingScale(availableHeight: availableHeight,
            accessoryHeight: accessoryHeight, inputHeight: inputHeight, toolbarHeight: measuredToolbarHeight)
    }

    private var panel: some View {
        let recovered = HanlinMorphStyle.panelInset + HanlinMorphStyle.panelInputSpacing
            + (1 - spacingScale) * (HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
                + HanlinMorphStyle.panelContentSpacing + HanlinMorphStyle.panelInset)
        let normalBudget = HanlinMorphGeometry.pageBudget(
            availableHeight: availableHeight + recovered, accessoryHeight: accessoryHeight,
            inputHeight: inputHeight, toolbarHeight: measuredToolbarHeight
        )
        let budget = normalBudget
        return VStack(alignment: .leading, spacing: HanlinMorphStyle.panelContentSpacing * spacingScale) {
            toolbar
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    guard height.isFinite, height > 1, abs(height - measuredToolbarHeight) > 1 else { return }
                    measuredToolbarHeight = height
                    onToolbarHeightChange(height)
                }
            HanlinMorphMeasuredPages(id: pageID, maxHeight: budget) {
                VStack(alignment: .leading, spacing: 14) {
                    if dynamicTypeSize.isAccessibilitySize { toolbarText }
                    home()
                }
                .tag(HanlinMorphPageID<Page>.home)
                if let page = renderedActivePage {
                    VStack(alignment: .leading, spacing: 14) {
                        if dynamicTypeSize.isAccessibilitySize { toolbarText }
                        detail(page)
                    }
                    .offset(x: swipeOffset)
                    .tag(HanlinMorphPageID<Page>.detail(page))
                }
            }
            .environment(\.hanlinPinnedCapabilityConfirmation, capabilityConfirmation != nil)
            .id(capabilityConfirmation?.id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, HanlinMorphStyle.panelInset)
        .padding(.top, HanlinMorphStyle.panelInset * spacingScale)
        .contentShape(Rectangle())
        .coordinateSpace(name: PanelCoordinateSpace.content)
        .onPreferenceChange(PanelControlFrames.self) { [$controlFrames] frames in $controlFrames.wrappedValue = frames }
        .simultaneousGesture(panelGesture(headerHeight: measuredToolbarHeight + HanlinMorphStyle.panelInset * spacingScale))
        // Keep the panel addressable without replacing the native toolbar and
        // page controls' own identifiers in the accessibility hierarchy.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("morphing-action-panel")
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            if renderedActivePage != nil {
                Button(action: goBack) {
                    Image(systemName: "chevron.backward")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                        .frame(width: HanlinControlMetrics.minimumHitTarget,
                               height: HanlinControlMetrics.minimumHitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(azure)
                .accessibilityLabel(String(localized: "Back", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier(renderedActivePage.map(backIdentifier) ?? "composer-toolbar-back")
                .id(renderedActivePage)
            } else {
                Image(systemName: "square.grid.3x2.fill").foregroundStyle(azure)
            }
            // Accessibility text participates in the page's native scrolling.
            // A fixed multi-line heading must not consume its entire viewport.
            if !dynamicTypeSize.isAccessibilitySize { toolbarText }
            Spacer(minLength: 0)
            if let capabilityConfirmation {
                capabilityConfirmation
            }
            Button(action: closePanel) {
                Image(systemName: "chevron.down").font(HanlinTypography.subheadline.weight(.medium))
                    .frame(width: HanlinControlMetrics.minimumHitTarget,
                           height: HanlinControlMetrics.minimumHitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(azure)
            .accessibilityLabel(String(localized: "Close action center", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("composer-toolbar-close")
        }
        .padding(.horizontal, 3)
    }

    private var toolbarText: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title(renderedActivePage)).font(HanlinTypography.headline.weight(.semibold)).lineLimit(2)
            if !subtitle(renderedActivePage).isEmpty {
                Text(subtitle(renderedActivePage)).font(HanlinTypography.caption).foregroundStyle(.secondary)
            }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }

    private func closePanel() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
            isExpanded = false
            activePage = nil
        }
    }

    private func goBack() {
        if activeRoute { returnFromDrawer() }
        else { activePage = nil }
    }

    private func resetPanelDrag() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.84)) {
            panelDrag = nil
        }
    }

    // The organizer's original pull recognizer owns vertical motion on that route.
    // Observe the regular panel alongside its scroll views, without an edge overlay.
    private func panelGesture(headerHeight: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .local)
            .updating($panelGestureActive) { _, active, _ in active = true }
            .onChanged { value in
                if panelDrag == nil {
                    // Capture ownership once. A carousel moving under the finger
                    // must not turn a scroll into navigation midway through.
                    let reserved = controlFrames.contains { $0.contains(value.startLocation) }
                    let intent = reserved ? nil : HanlinMorphGeometry.panelIntent(translation: value.translation,
                        fromHeader: headerHeight > 0 && value.startLocation.y <= headerHeight,
                        hasParent: renderedActivePage != nil, layoutDirection: layoutDirection, committing: false)
                    panelDrag = PanelDrag(route: pageID, intent: intent, initialX: value.translation.width)
                }
                guard panelDrag?.route == pageID, panelDrag?.intent == .back else { return }
                // SwiftUI mirrors offset(x:) in RTL, while DragGesture gives
                // the physical delta. Compensate once, at the rendering edge.
                panelDrag?.offset = layoutDirection == .rightToLeft ? -value.translation.width : value.translation.width
            }
            .onEnded { value in
                guard isEnabled, isExpanded, activePage == renderedActivePage,
                      let drag = panelDrag, drag.route == pageID, let intent = drag.intent,
                      intent != .back || drag.initialX * value.translation.width > 0,
                      HanlinMorphGeometry.panelIntent(translation: value.translation,
                        fromHeader: headerHeight > 0 && value.startLocation.y <= headerHeight,
                        hasParent: renderedActivePage != nil, layoutDirection: layoutDirection,
                        committing: true) == intent else {
                    resetPanelDrag()
                    return
                }
                panelDrag = nil
                switch intent {
                case .close: closePanel()
                case .back: goBack()
                }
            }
    }
}

/// The page ends above the editor. Only its launcher-side shoulder descends
/// to meet the circle. Extending the entire width erases the opposite waist.
private struct HanlinPanelMaterialShape: Shape {
    var extensionHeight: CGFloat
    var radius: CGFloat = HanlinMorphStyle.panelCornerRadius
    // Glass material can consume the path outside SwiftUI's mirroring pass.
    // Reflect it once in local coordinates for both hosts.
    let rightToLeft: Bool
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(extensionHeight, radius) }
        set { extensionHeight = newValue.first; radius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let extra = min(max(0, extensionHeight), max(0, rect.height - 2 * radius))
        let r = min(max(0, radius), rect.height / 2, rect.width / 4)
        let left = rect.minX, right = rect.maxX, top = rect.minY
        let clearance = HanlinMorphGeometry.launcherShoulderClearance(extensionHeight: extra)
        // The circular launcher needs tighter contact at the three-way join
        // than the wide editor. Keep the center underneath its upper edge.
        let bottom = rect.maxY - max(clearance, extra - HanlinMorphStyle.panelInputSpacing + 5)
        let shoulder = rect.maxY - clearance
        let reach = max(2 * r, rect.width - 3 * r)
        let bend = min(r, (shoulder - bottom) / 2)
        var path = Path()
        path.move(to: CGPoint(x: left + r, y: top))
        path.addArc(tangent1End: CGPoint(x: right, y: top),
                    tangent2End: CGPoint(x: right, y: bottom), radius: r)
        path.addArc(tangent1End: CGPoint(x: right, y: bottom),
                    tangent2End: CGPoint(x: left, y: bottom), radius: r)
        if bend > 0 {
            let x = left + reach
            path.addArc(tangent1End: CGPoint(x: x, y: bottom),
                        tangent2End: CGPoint(x: x, y: shoulder), radius: bend)
            path.addArc(tangent1End: CGPoint(x: x, y: shoulder),
                        tangent2End: CGPoint(x: left, y: shoulder), radius: bend)
        }
        path.addArc(tangent1End: CGPoint(x: left, y: shoulder),
                    tangent2End: CGPoint(x: left, y: top), radius: r)
        path.addArc(tangent1End: CGPoint(x: left, y: top),
                    tangent2End: CGPoint(x: right, y: top), radius: r)
        path.closeSubpath()
        guard rightToLeft else { return path }
        return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1,
                                               tx: rect.minX + rect.maxX, ty: 0))
    }
}

/// SwiftUI interpolates this single scalar at the display's animation
/// cadence. Child geometry is applied directly for the interactive surface,
/// so native merging sees one coherent position at every animation sample.
private struct HanlinDrawerProgressView<Content: View>: View, Animatable {
    nonisolated var progress: CGFloat
    let directGeometry: Bool
    let content: (CGFloat) -> Content

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        content(HanlinDrawerMorphGeometry.clamp(progress))
            .transaction { transaction in
                if directGeometry {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
    }
}

/// The reference's tagged-child measurement: only the outer viewport animates;
/// page content switches immediately and keeps its natural size.
private struct HanlinMorphMeasuredPages<ID: Hashable, Content: View>: View {
    let id: ID
    let maxHeight: CGFloat
    let content: Content
    @State private var measuredHeights: [ID: CGFloat] = [:]
    @State private var animatedHeight: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(id: ID, maxHeight: CGFloat, @ViewBuilder content: () -> Content) {
        self.id = id
        self.maxHeight = maxHeight
        self.content = content()
    }

    private var naturalHeight: CGFloat? { measuredHeights[id] }
    private var selectedHeight: CGFloat? {
        HanlinMorphGeometry.selectedHeight(naturalHeight: naturalHeight, maxHeight: maxHeight)
    }

    @ViewBuilder
    var body: some View {
        // Window/keyboard changes can briefly leave no space for a page.
        // Do not attach a HostingScrollView with zero or non-finite bounds.
        if maxHeight.isFinite, maxHeight > 1 {
            measuredScrollView
        }
    }

    private var measuredScrollView: some View {
        ScrollView(.vertical, showsIndicators: (naturalHeight ?? 0) > maxHeight) {
            // Only the selected page contributes to the scroll extent. In particular,
            // replacing a long picker with a short form on the same route must not
            // retain the hidden home's size or the previous page's scroll offset.
            ForEach(subviews: content) { child in
                if child.containerValues.tag(for: ID.self) == id {
                    child
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { value in
                            guard value.isFinite, value > 1 else { return }
                            if abs(value - (measuredHeights[id] ?? 0)) > 0.5 {
                                measuredHeights[id] = value
                            }
                        }
                        .transaction(value: id) { $0.animation = nil }
                }
            }
        }
        .id(id)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("hanlin-composer-page-scroll")
        .frame(height: HanlinMorphGeometry.selectedHeight(naturalHeight: animatedHeight, maxHeight: maxHeight) ?? maxHeight,
               alignment: .top)
        .onChange(of: selectedHeight) { _, target in adoptHeight(target) }
        .onChange(of: id) { _, _ in adoptHeight(selectedHeight) }
        .onChange(of: maxHeight) { _, _ in adoptHeight(selectedHeight) }
        .onAppear { adoptHeight(selectedHeight) }
    }

    private func adoptHeight(_ target: CGFloat?) {
        guard let target, target.isFinite, target > 1 else { return }
        if let previous = animatedHeight {
            guard abs(target - previous) > 0.5 else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.54, dampingFraction: 0.84)) {
                animatedHeight = target
            }
        } else {
            animatedHeight = target
        }
    }
}
