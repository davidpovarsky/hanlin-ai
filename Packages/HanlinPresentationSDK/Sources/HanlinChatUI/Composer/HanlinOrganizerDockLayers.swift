import SwiftUI
import HanlinPresentationKit

/// The original HanlinOrganizerDock's bounded, bottom-aligned back/front
/// layer host, extracted from AI_HLY/Downstream/ChatInput/OrganizerDock/
/// HanlinOrganizerDock.swift (source c719439a; history 310fe81ed).
/// This is the single layer geometry used by the original app dock and
/// the SDK morph composer. Materials and content are supplied by the host.
@MainActor
public struct HanlinOrganizerDockLayers<Drawer: View, Composer: View>: View {
    private let panelHeight: CGFloat?
    private let composerHeight: CGFloat?
    private let drawerLayer: () -> Drawer
    private let composerLayer: () -> Composer

    public init(panelHeight: CGFloat?, composerHeight: CGFloat?,
                @ViewBuilder drawer: @escaping () -> Drawer,
                @ViewBuilder composer: @escaping () -> Composer) {
        self.panelHeight = panelHeight
        self.composerHeight = composerHeight
        self.drawerLayer = drawer
        self.composerLayer = composer
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            drawerLayer()
                .frame(height: panelHeight, alignment: .top)
            composerLayer()
                .frame(height: composerHeight, alignment: .top)
        }
        .frame(maxWidth: .infinity)
        .frame(height: panelHeight, alignment: .bottom)
    }
}

/// A continuous, bottom-anchored geometry shared by the accessory tray and
/// the native action-panel material. Endpoints are exact; no measured page
/// or view identity is exchanged when the gesture commits.
public struct HanlinDrawerMorphGeometry: Equatable {
    public static let handleHeight: CGFloat = 32
    public let progress: CGFloat
    public let height: CGFloat
    public let leadingInset: CGFloat
    public let trailingInset: CGFloat
    public let cornerRadius: CGFloat
    public let gap: CGFloat
    public let rearUnderlap: CGFloat
    public let nativeExtension: CGFloat
    public let nativeOwnsSurface: Bool
    public let foregroundMergeDistance: CGFloat
    public let toolbarReveal: CGFloat
    public let contentInset: CGFloat
    public let gripHeight: CGFloat

    public static func clamp(_ value: CGFloat) -> CGFloat {
        value.isFinite ? min(1, max(0, value)) : 0
    }
    public static func smooth(_ value: CGFloat) -> CGFloat {
        let t = clamp(value)
        return t * t * (3 - 2 * t)
    }
    public static func lerp(_ start: CGFloat, _ end: CGFloat, _ p: CGFloat) -> CGFloat {
        start + (end - start) * clamp(p)
    }
    public static func forwardProgress(upward: CGFloat, start: CGFloat, maximum: CGFloat) -> CGFloat {
        let onset = max(80, min(160, maximum - start))
        return clamp((upward - onset) / 140)
    }
    public static func reverseProgress(downward: CGFloat, start: CGFloat) -> CGFloat {
        clamp(start - downward / 140)
    }

    public init(progress: CGFloat, drawerHeight: CGFloat, naturalHeight: CGFloat,
                availableHeight: CGFloat, inputHeight: CGFloat, toolbarHeight: CGFloat,
                accessoryHeight: CGFloat = 0) {
        let p = Self.clamp(progress)
        self.progress = p
        let grip: CGFloat = 24
        let inset = HanlinMorphStyle.panelInset
        let spacing = HanlinMorphStyle.panelContentSpacing
        let contentBudget = max(0, HanlinMorphGeometry.pageBudget(
            availableHeight: availableHeight, accessoryHeight: accessoryHeight,
            inputHeight: inputHeight, toolbarHeight: toolbarHeight) - grip - spacing)
        let fullContent = min(max(0, naturalHeight - Self.handleHeight), contentBudget)
        let panelHeight = grip + toolbarHeight + 2 * spacing + 2 * inset + fullContent
        let base = max(0, drawerHeight)
        height = Self.lerp(base, max(base, panelHeight), p)
        leadingInset = (HanlinMorphStyle.launcherSize + HanlinMorphStyle.launcherInputSpacing + 10) * (1 - p)
        trailingInset = 10 * (1 - p)
        cornerRadius = Self.lerp(HanlinMorphStyle.inputCornerRadius, HanlinMorphStyle.panelCornerRadius, p)
        gap = HanlinMorphStyle.panelInputSpacing * p
        // Both hosts use the EXACT same rectangle at the transfer point.
        // No alpha blend: only one material is enabled at every sample.
        // At transfer the lower edge has cleared the input and the native
        // container's merge distance is zero. Increase proximity smoothly
        // afterwards to match the original plus-open glass effect.
        let transfer: CGFloat = 0.28
        let tuck = min(38, max(12, inputHeight - 14))
        let approach = Self.smooth((p - transfer) / (1 - transfer))
        let extensionHeight = p < transfer
            ? Self.lerp(tuck, 0, Self.smooth(p / transfer))
            : Self.lerp(0, HanlinMorphGeometry.panelGlassExtension(inputHeight: inputHeight), approach)
        rearUnderlap = extensionHeight
        nativeExtension = extensionHeight
        nativeOwnsSurface = p >= transfer
        foregroundMergeDistance = p < transfer
            ? HanlinMorphStyle.glassMergeDistance * (1 - Self.smooth(p / transfer))
            : HanlinMorphStyle.glassMergeDistance * approach
        toolbarReveal = Self.smooth((p - 0.42) / 0.58)
        contentInset = inset * p
        gripHeight = Self.lerp(Self.handleHeight, grip, p)
    }
}

/// Host-owned attachment data and resize state. The SDK owns the gesture,
/// material, grip and panel geometry; the same content is mounted at both
/// endpoints. This is an experimental API on the drawer-morph branch.
@MainActor
public struct HanlinOrganizerDrawer {
    public let height: CGFloat
    public let naturalHeight: CGFloat
    public let maximumHeight: CGFloat
    public let automaticHeight: CGFloat
    public let count: Int
    let onResize: (CGFloat?) -> Void
    let onMeasure: (CGFloat) -> Void
    let content: AnyView

    public init<Content: View>(height: CGFloat, naturalHeight: CGFloat, maximumHeight: CGFloat,
        automaticHeight: CGFloat, count: Int, onResize: @escaping (CGFloat?) -> Void,
        onMeasure: @escaping (CGFloat) -> Void, @ViewBuilder content: () -> Content) {
        self.height = height.isFinite ? max(0, height) : 0
        self.naturalHeight = naturalHeight.isFinite ? max(32, naturalHeight) : 32
        self.maximumHeight = maximumHeight.isFinite ? max(0, maximumHeight) : 0
        self.automaticHeight = automaticHeight
        self.count = count
        self.onResize = onResize
        self.onMeasure = onMeasure
        self.content = AnyView(content())
    }
}
