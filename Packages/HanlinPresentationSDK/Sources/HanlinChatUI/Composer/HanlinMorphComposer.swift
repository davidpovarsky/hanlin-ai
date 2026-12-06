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

public enum HanlinMorphGeometry {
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

    public static func layout(availableHeight: CGFloat, accessoryNaturalHeight: CGFloat,
                              capabilitiesHeight: CGFloat, naturalEditorHeight: CGFloat,
                              toolbarHeight: CGFloat, isPanelExpanded: Bool,
                              isEditorExpanded: Bool, minimumLineHeight: CGFloat = 0) -> Layout {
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
        let inner = HanlinMorphStyle.inputChromeHeight - HanlinMorphStyle.inputControlHitSize
        let fixed = capabilityOverhead + panelMinimum + HanlinMorphStyle.inputControlHitSize
        let line = finiteHeight(minimumLineHeight)
        let scale: CGFloat = isPanelExpanded || line == 0 ? 1
            : min(1, max(0, (available - fixed - line) / (outer + inner)))
        let editorAndAccessories = max(0, available - fixed - (outer + inner) * scale)
        let desiredEditor = isEditorExpanded
            ? max(HanlinMorphStyle.expandedEditorMinimumHeight, available * HanlinMorphStyle.expandedEditorFraction)
            : max(HanlinMorphStyle.editorMinimumHeight, finiteHeight(naturalEditorHeight))
        let editorHeight = max(HanlinMorphStyle.editorMinimumHeight, min(max(line, desiredEditor), editorAndAccessories))
        let accessoryLimit = max(0, editorAndAccessories - editorHeight - HanlinMorphStyle.hostSpacing)
        let measuredAccessory = min(finiteHeight(accessoryNaturalHeight), accessoryLimit)
        let accessoryHeight = measuredAccessory > 1 ? measuredAccessory : 0
        let accessoryOverhead = accessoryHeight > 0 ? accessoryHeight + HanlinMorphStyle.hostSpacing : 0
        return Layout(editorHeight: editorHeight,
            editorMaximumHeight: max(HanlinMorphStyle.editorMinimumHeight, editorAndAccessories - accessoryOverhead),
            inputHeight: editorHeight + HanlinMorphStyle.inputControlHitSize + inner * scale,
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

    /// Keep the original panel-to-launcher gap after controls or a long draft
    /// make the input taller than the 52-point launcher. This is material-only:
    /// the equal outer negative inset preserves the panel content's layout.
    public static func panelGlassExtension(inputHeight: CGFloat) -> CGFloat {
        max(0, finiteHeight(inputHeight) - HanlinMorphStyle.launcherSize)
    }

    public static func launcherPanelGap(inputHeight: CGFloat) -> CGFloat {
        HanlinMorphStyle.panelInputSpacing
            + max(0, finiteHeight(inputHeight) - HanlinMorphStyle.launcherSize)
            - panelGlassExtension(inputHeight: inputHeight)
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
        let desired = max(HanlinMorphStyle.expandedEditorMinimumHeight,
                          finiteHeight(availableHeight) * HanlinMorphStyle.expandedEditorFraction)
        return min(budget, desired)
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

/// Reference shell with caller-supplied, live content. This view owns no draft,
/// model, attachment or action state.
@MainActor
public struct HanlinMorphComposer<Page: Hashable, Home: View, Detail: View, Input: View>: View {
    @Binding var isExpanded: Bool
    @Binding var activePage: Page?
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
    @Namespace private var drawerHandoffNamespace
    @GestureState private var drawerReturning = false
    @State private var drawerReturnProgress: CGFloat = 0
    @State private var swipeOffset: CGFloat = 0
    @State private var measuredToolbarHeight: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    public init(
        isExpanded: Binding<Bool>,
        activePage: Binding<Page?>,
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
        activePage.map(HanlinMorphPageID.detail) ?? .home
    }

    public var body: some View {
        // The original OrganizerDock back/front ZStack is the layer owner.
        // Only the foreground's native action panel, launcher and editor
        // participate in Morph glass merging. The accessory drawer must
        // NEVER enter that GlassEffectContainer: merging erases its seam
        // and replaces the shape of the foreground message bubble.
        HanlinOrganizerDockLayers(
            panelHeight: isExpanded ? nil : composerRowHeight + visibleDrawerHeight,
            composerHeight: isExpanded ? nil : composerRowHeight
        ) {
            if let activeDrawer, visibleDrawerHeight > 0 {
                drawerLayer(activeDrawer)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        } composer: {
            foregroundGlass
        }
        .padding(.horizontal, HanlinMorphStyle.horizontalInset)
        .padding(.top, HanlinMorphStyle.topInset * spacingScale)
        .padding(.bottom, HanlinMorphStyle.bottomInset * spacingScale)
        .onChange(of: activePage) { _, _ in drawerReturnProgress = 0 }
        .onChange(of: isExpanded) { _, expanded in
            if !expanded { drawerReturnProgress = 0 }
        }
        .onChange(of: drawerReturning) { _, dragging in
            if !dragging && drawerReturnProgress > 0 {
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) {
                    drawerReturnProgress = 0
                }
            }
        }
    }

    private var foregroundGlass: some View {
        GlassEffectContainer(spacing: HanlinMorphStyle.glassMergeDistance) {
            VStack(spacing: HanlinMorphStyle.panelInputSpacing) {
                if isExpanded {
                    activePanel
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .bottom)),
                            removal: .opacity.combined(with: .scale(scale: 0.94, anchor: .bottom))
                        ))
                }
                composerRow
            }
        }
    }

    private var composerRowHeight: CGFloat {
        max(HanlinMorphStyle.launcherSize, inputHeight)
    }

    private var visibleDrawerHeight: CGFloat {
        isExpanded ? 0 : (activeDrawer?.height ?? 0)
    }

    // Geometry is relative to the actual message-body HStack allocation.
    // The launcher is at semantic leading (right in RTL). Reserve its
    // width plus the original gap; inset both body edges by the same amount.
    private let drawerBodyInset: CGFloat = 10
    private var drawerLeadingInset: CGFloat {
        HanlinMorphStyle.launcherSize + HanlinMorphStyle.launcherInputSpacing + drawerBodyInset
    }
    private var isActiveDrawerPanel: Bool {
        isExpanded && activeDrawerPage != nil && activePage == activeDrawerPage
    }
    private var forwardProgress: CGFloat { isExpanded ? 0 : (activeDrawer?.morphProgress ?? 0) }
    private var launcherRotation: Double {
        45 * Double(isExpanded ? (isActiveDrawerPanel ? 1 - drawerReturnProgress : 1) : forwardProgress)
    }

    // The rear lower edge is buried inside the message body, never behind
    // the separate plus lobe. Use the body height, not the taller row.
    private var drawerUnderlap: CGFloat {
        let tucked = min(38, max(12, inputHeight - 14))
        return tucked * (1 - forwardProgress) + HanlinMorphStyle.panelCornerRadius * forwardProgress
    }

    private func drawerLayer(_ drawer: HanlinOrganizerDrawer) -> some View {
        let progress = forwardProgress
        let radius = HanlinMorphStyle.inputCornerRadius + (HanlinMorphStyle.panelCornerRadius - HanlinMorphStyle.inputCornerRadius) * progress
        return GlassEffectContainer(spacing: 0) {
            VStack(spacing: 0) {
                drawer.content
                    .frame(maxWidth: .infinity)
                    .frame(height: visibleDrawerHeight, alignment: .top)
                    .clipped()
                Color.clear.frame(height: drawerUnderlap)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .frame(height: visibleDrawerHeight + drawerUnderlap, alignment: .top)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(blue.opacity(0.22), lineWidth: 0.8)
                    // Hide the rear bottom seam where it slides inside the
                    // front; preserve the visible upper outline.
                    .mask { Rectangle().padding(.bottom, max(0, drawerUnderlap - 5)) }
                    .allowsHitTesting(false)
            }
            .shadow(color: blue.opacity(0.10), radius: 5, y: 1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-organizer-drawer")
            .padding(.leading, drawerLeadingInset * (1 - progress))
            .padding(.trailing, drawerBodyInset * (1 - progress))
        }
        .matchedGeometryEffect(id: "active-drawer-surface", in: drawerHandoffNamespace, properties: .frame)
    }

    @ViewBuilder private var activePanel: some View {
        if isActiveDrawerPanel {
            panel
                .matchedGeometryEffect(id: "active-drawer-surface", in: drawerHandoffNamespace, properties: .frame)
        } else {
            panel
        }
    }

    private var composerRow: some View {
        HStack(alignment: .bottom, spacing: HanlinMorphStyle.launcherInputSpacing) {
            Button(action: toggleLauncher) {
                Image(systemName: "plus")
                    .font(HanlinTypography.fixed(size: 21, weight: .semibold))
                    .rotationEffect(.degrees(launcherRotation))
                    .frame(width: HanlinMorphStyle.launcherSize, height: HanlinMorphStyle.launcherSize)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .glassEffectID("composer-launcher", in: glassNamespace)
            .overlay { Circle().strokeBorder(blue.opacity(0.30), lineWidth: 0.8).allowsHitTesting(false) }
            // After a keyboard/drawer transition, the merged glass
            // can expose the entire composer as the launcher's frame.
            // Scope VoiceOver to this circle and the same button action.
            .frame(width: HanlinMorphStyle.launcherSize, height: HanlinMorphStyle.launcherSize)
            .accessibilityRepresentation {
                Button(action: toggleLauncher) {
                    // AX measures the rendered label, so a padded SF
                    // Symbol exposes just its glyph. This nonvisual
                    // representation fills the actual circular target.
                    Circle().fill(.primary)
                        .frame(width: HanlinMorphStyle.launcherSize, height: HanlinMorphStyle.launcherSize)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded
                    ? String(localized: "Close action center", bundle: HanlinLocalization.bundle)
                    : String(localized: "Open action center", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-composer-general-menu")
            }
            .disabled(!isEnabled)

            // The host supplies the actual editor and send/stop controls.
            input()
                .frame(minWidth: 0, maxWidth: .infinity)
                .frame(height: inputHeight, alignment: .top)
                .layoutPriority(1)
                .background {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: onBackgroundTap)
                }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: HanlinMorphStyle.inputCornerRadius, style: .continuous))
                .glassEffectID("composer-input", in: glassNamespace)
                .overlay {
                    RoundedRectangle(cornerRadius: HanlinMorphStyle.inputCornerRadius, style: .continuous)
                        .strokeBorder(blue.opacity(0.30), lineWidth: 0.8)
                        // An overlapping material must not draw a second
                        // border through the editor's text and controls.
                        .mask {
                            Rectangle().padding(.top, isExpanded
                                ? max(0, panelGlassExtension - HanlinMorphStyle.panelInputSpacing) : 0)
                        }
                        .allowsHitTesting(false)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hanlin-organizer-input-body")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-organizer-foreground-row")
    }

    private func toggleLauncher() {
        let opening = !isExpanded
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.79)) {
            isExpanded.toggle()
            if !isExpanded { activePage = nil; swipeOffset = 0 }
        }
        if opening { onOpen() }
    }

    private var panelGlassExtension: CGFloat {
        HanlinMorphGeometry.panelGlassExtension(inputHeight: inputHeight)
    }

    private var spacingScale: CGFloat {
        guard isExpanded else { return inputSpacingScale }
        return HanlinMorphGeometry.panelSpacingScale(availableHeight: availableHeight,
            accessoryHeight: accessoryHeight, inputHeight: inputHeight, toolbarHeight: measuredToolbarHeight)
    }

    private var panel: some View {
        let recovered = (1 - spacingScale) * (HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
            + HanlinMorphStyle.panelContentSpacing + HanlinMorphStyle.panelInset * 2)
        let normalBudget = HanlinMorphGeometry.pageBudget(
            availableHeight: availableHeight + recovered, accessoryHeight: accessoryHeight,
            inputHeight: inputHeight, toolbarHeight: measuredToolbarHeight
        )
        let returnBudget = min(normalBudget, max(32, (drawerReturnHeight ?? 160) - 32))
        let budget = isActiveDrawerPanel
            ? normalBudget + (returnBudget - normalBudget) * drawerReturnProgress : normalBudget
        return VStack(alignment: .leading, spacing: HanlinMorphStyle.panelContentSpacing * spacingScale) {
            if isActiveDrawerPanel, onReturnToDrawer != nil {
                activeDrawerReturnHandle
            }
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
                if let page = activePage {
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
            .overlay(alignment: .leading) {
                if activePage != nil {
                    Color.clear.frame(width: 24).contentShape(Rectangle())
                        .highPriorityGesture(edgeBackGesture)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, HanlinMorphStyle.panelInset)
        .padding(.vertical, HanlinMorphStyle.panelInset * spacingScale)
        // Only the existing native material reaches down to the original
        // bottom-aligned plus. Content stays above the editor and keeps its
        // measured page budget. No fourth glass surface or enlarged merge
        // radius is introduced, and the launcher does not move.
        .padding(.bottom, panelGlassExtension)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: HanlinMorphStyle.panelCornerRadius - 2 * drawerReturnProgress, style: .continuous))
        .glassEffectID("composer-panel", in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)
        .overlay {
            RoundedRectangle(cornerRadius: HanlinMorphStyle.panelCornerRadius, style: .continuous)
                .strokeBorder(blue.opacity(0.26), lineWidth: 0.7)
                .mask { Rectangle().padding(.bottom, panelGlassExtension) }
                .allowsHitTesting(false)
        }
        .padding(.bottom, -panelGlassExtension)
        .padding(.leading, isActiveDrawerPanel ? drawerLeadingInset * drawerReturnProgress : 0)
        .padding(.trailing, isActiveDrawerPanel ? drawerBodyInset * drawerReturnProgress : 0)
        // Keep the panel addressable without replacing the native toolbar and
        // page controls' own identifiers in the accessibility hierarchy.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("morphing-action-panel")
    }

    private var activeDrawerReturnHandle: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                onReturnToDrawer?()
                drawerReturnProgress = 0
            }
        } label: {
            Capsule()
                .fill(Color.primary.opacity(0.24))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($drawerReturning) { _, state, _ in state = true }
            .onChanged { value in
                guard abs(value.translation.height) >= abs(value.translation.width) else { return }
                drawerReturnProgress = min(1, max(0, value.translation.height / 136))
            }
            .onEnded { value in
                let shouldReturn = value.translation.height >= 90
                    && abs(value.translation.height) >= abs(value.translation.width)
                withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.84)) {
                    if shouldReturn { onReturnToDrawer?() }
                    drawerReturnProgress = 0
                }
            })
        .accessibilityLabel(String(localized: "Collapse organizer panel", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-active-drawer-return-handle")
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            if activePage != nil {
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
                .accessibilityIdentifier(activePage.map(backIdentifier) ?? "composer-toolbar-back")
                .id(activePage)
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
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                    isExpanded = false
                    activePage = nil
                    swipeOffset = 0
                }
            } label: {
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
            Text(title(activePage)).font(HanlinTypography.headline.weight(.semibold)).lineLimit(2)
            if !subtitle(activePage).isEmpty {
                Text(subtitle(activePage)).font(HanlinTypography.caption).foregroundStyle(.secondary)
            }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }

    private func goBack() {
        swipeOffset = 0
        activePage = nil
    }

    private var edgeBackGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .local)
            .onChanged { value in
                let dx = layoutDirection == .rightToLeft
                    ? value.translation.width : -value.translation.width
                if dx < 0 && abs(dx) > abs(value.translation.height) * 1.2 {
                    let offset = max(-180, dx)
                    swipeOffset = layoutDirection == .rightToLeft ? offset : -offset
                }
            }
            .onEnded { value in
                if HanlinMorphGeometry.isBackSwipe(horizontal: value.translation.width,
                    vertical: value.translation.height, layoutDirection: layoutDirection) {
                    goBack()
                } else {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.84)) {
                        swipeOffset = 0
                    }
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
                        .padding(.vertical, 2)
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
