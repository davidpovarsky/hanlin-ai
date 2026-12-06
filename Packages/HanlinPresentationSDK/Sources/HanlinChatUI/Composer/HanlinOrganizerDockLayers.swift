import SwiftUI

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

/// Optional, host-owned active accessory content. The shell supplies its
/// material and layer geometry; this value is only an extension point.
/// Type erasure keeps the established four-generic-parameter public
/// HanlinMorphComposer API compatible with existing SDK consumers.
@MainActor
public struct HanlinOrganizerDrawer {
    public let height: CGFloat
    public let morphProgress: CGFloat
    let content: AnyView

    public init<Content: View>(height: CGFloat, morphProgress: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.height = height.isFinite ? max(0, height) : 0
        self.morphProgress = morphProgress.isFinite ? min(1, max(0, morphProgress)) : 0
        self.content = AnyView(content())
    }
}
