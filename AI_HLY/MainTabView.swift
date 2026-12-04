import HanlinChatUI
import HanlinLocalization
//
//  MainTabView.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 10/2/25.
//

import SwiftUI
import UIKit
import SwiftData
import HanlinProductSplit
import HanlinChatUI

struct MainTabView: View {
    @Binding var deepLinkTarget: String?
    @Environment(\.hanlinAIReceivingWindowID) private var receivingWindowID
    @Environment(\.openURL) private var openURL
    private let splitCoordinator = HanlinAppSplitOriginCoordinator.shared
    @ObservedObject private var torahRouter = TorahStudyNavigationRouter.shared
    @State private var requestedConversation: HanlinConversationSelection?
    @State private var sessionBridge = HanlinActiveComposerSessionBridge()
    @State private var navigationEpoch = UUID()
    @State private var showsVision = false
    @State private var companionUnavailable = false
    @State private var opensCompanionAfterDismissal = false
    @State private var modal: WorkspaceModal? = {
        #if DEBUG || (HANLIN_TESTING && targetEnvironment(simulator))
        let env = ProcessInfo.processInfo.environment
        if env["HANLIN_RUNTIME_INSTALL_ACCEPTANCE"] != nil { return .profile }
        // Existing engine-specific component probes still exercise the original
        // host. Product navigation uses the separate companion in every build.
        if ["HANLIN_SCRIPT_RESTART_REPRO_PHASE", "HANLIN_NATIVESCRIPT_E2E",
            "HANLIN_EXPO_E2E", "HANLIN_SCRIPTUI_E2E"].contains(where: { env[$0] != nil }) {
            return .runtimeComponent
        }
        #endif
        return nil
    }()

    private enum WorkspaceModal: String, Identifiable {
        case profile, library
        #if DEBUG || (HANLIN_TESTING && targetEnvironment(simulator))
        case runtimeComponent
        #endif
        var id: String { rawValue }
    }

    var body: some View {
        // One workspace owns the entire scene. Sidebar destinations do not
        // reserve a second top or bottom navigation bar around the chat.
        ListView(requestedSelection: $requestedConversation, sessionBridge: sessionBridge,
            onOpenProfile: { modal = .profile }, onOpenMiniApps: openCompanion,
            onOpenVision: { showsVision = true },
            onOpenLibrary: { modal = .library })
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            HanlinRootContentIdentityProbe()
                // Measure the scene independently of the keyboard; only this
                // background probe extends underneath it. Chat keeps its avoidance.
                .ignoresSafeArea(.all)
            #if targetEnvironment(simulator)
            if HanlinDynamicTypeAcceptanceProbe.isEnabled {
                HanlinDynamicTypeAcceptanceProbe()
            }
            #endif
        }
        .fullScreenCover(item: $modal, onDismiss: {
            // Finish dismissing Settings before opening the companion or
            // reporting an unavailable companion in the original workspace.
            if opensCompanionAfterDismissal {
                opensCompanionAfterDismissal = false
                openCompanion()
            }
        }) { destination in
            switch destination {
            case .profile:
                SettingsView(onDone: { modal = nil },
                    onOpenLibrary: { modal = .library },
                    onOpenMiniApps: openCompanion)
            case .library:
                HanlinPersonalLibraryView(onOpenProfile: { modal = .profile },
                    onOpenMiniApps: openCompanion, onOpenVision: { showsVision = true },
                    onOpenConversation: { request in
                        requestedConversation = request
                        modal = nil
                    }, onDone: { modal = nil })
            #if DEBUG || (HANLIN_TESTING && targetEnvironment(simulator))
            case .runtimeComponent:
                NativeAppsHubView()
            #endif
            }
        }
        .fullScreenCover(isPresented: $showsVision) {
            VisionView(selectedTab: Binding(get: { 1 }, set: { if $0 != 1 { showsVision = false } }))
        }
        .onReceive(NotificationCenter.default.publisher(for: .openVisionView)) { _ in
            navigate { showsVision = true }
        }
        .onChange(of: splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID)?.id, initial: true) {
            if splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID) != nil { modal = nil }
        }
        .onChange(of: MiniAppRepairCoordinator.shared.destination(for: receivingWindowID), initial: true) {
            if MiniAppRepairCoordinator.shared.destination(for: receivingWindowID) != nil { modal = nil }
        }
        .alert(Text("MiniApp repair unavailable", bundle: HanlinLocalization.bundle), isPresented: Binding(
            get: { MiniAppRepairCoordinator.shared.failure(for: receivingWindowID) != nil },
            set: { if !$0 { MiniAppRepairCoordinator.shared.dismissFailure(for: receivingWindowID) } }
        )) {
            Button(hanlin: "OK") { MiniAppRepairCoordinator.shared.dismissFailure(for: receivingWindowID) }
        } message: {
            Text(MiniAppRepairCoordinator.shared.failure(for: receivingWindowID) ?? "")
        }
        .onChange(of: deepLinkTarget) {
            if deepLinkTarget == "vision" {
                let target = $deepLinkTarget
                navigate(validating: {
                    guard target.wrappedValue == "vision" else { throw HanlinComposerInputCommitError.replaced }
                }) {
                    showsVision = true
                    deepLinkTarget = nil
                }
            }
        }
        .onDisappear {
            navigationEpoch = UUID()
            sessionBridge.cancelNavigationPreparation()
        }
        .alert(Text("MiniApps unavailable", bundle: HanlinLocalization.bundle), isPresented: $companionUnavailable) {
            Button(hanlin: "OK", role: .cancel) {}
        } message: {
            Text("Install Hanlin MiniApps to open its catalog. Your conversation stays here.", bundle: HanlinLocalization.bundle)
        }
        .alert(Text("Mini App result unavailable", bundle: HanlinLocalization.bundle), isPresented: Binding(
            get: { splitCoordinator.failure(forReceivingWindowID: receivingWindowID) != nil },
            set: { if !$0 { splitCoordinator.dismissFailure(forReceivingWindowID: receivingWindowID) } }
        )) { Button(hanlin: "OK") { splitCoordinator.dismissFailure(forReceivingWindowID: receivingWindowID) } }
        message: { Text("Open the original conversation to check this request. Its result could not be returned to this window.", bundle: HanlinLocalization.bundle) }
        .sheet(isPresented: $torahRouter.isPresentingReader) {
            if let link = torahRouter.activeDeepLink {
                TorahSourceReaderView(deepLink: link)
            }
        }
    }

    private func navigate(validating: @escaping @MainActor () throws -> Void = {},
                          perform: @escaping @MainActor () throws -> Void) {
        let epoch = $navigationEpoch, expectedEpoch = navigationEpoch
        let currentModal = $modal, expectedModal = modal
        let vision = $showsVision, expectedVision = showsVision
        sessionBridge.requestNavigationWithRecovery(
            expectedSessionID: sessionBridge.activeEndpoint?.sessionID ?? sessionBridge.expectedActiveSessionID,
            validating: {
                guard epoch.wrappedValue == expectedEpoch, currentModal.wrappedValue == expectedModal,
                      vision.wrappedValue == expectedVision else { throw HanlinComposerInputCommitError.replaced }
                try validating()
            }, perform: perform)
    }

    private func openCompanion() {
        if modal != nil {
            opensCompanionAfterDismissal = true
            modal = nil
            return
        }
        openURL(SplitCompanionCatalogRoute.url) { accepted in
            if !accepted { companionUnavailable = true }
        }
    }
}

// Bind the scene identity to its existing native container. A SwiftUI identifier
// on ListView can rename the compact workspace's accessibility container.
@MainActor
private struct HanlinRootContentIdentityProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> HanlinRootContentIdentityView {
        HanlinRootContentIdentityView(frame: .zero)
    }

    func updateUIView(_ view: HanlinRootContentIdentityView, context: Context) {
        view.reconcile()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HanlinRootContentIdentityView,
                      context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height,
              width.isFinite, height.isFinite else { return nil }
        return CGSize(width: max(0, width), height: max(0, height))
    }

    static func dismantleUIView(_ view: HanlinRootContentIdentityView, coordinator: ()) {
        view.invalidate()
    }
}

@MainActor
private final class HanlinRootContentIdentityView: UIView {
    private final class IdentifierLease {
        let previousIdentifier: String?
        var owners: Set<UUID> = []

        init(previousIdentifier: String?) {
            self.previousIdentifier = previousIdentifier
        }
    }

    private static let identifier = "hanlin-root-content"
    private static let leases = NSMapTable<UIView, IdentifierLease>(
        keyOptions: .weakMemory, valueOptions: .strongMemory)
    private let ownerID = UUID()
    private weak var boundView: UIView?
    private var isActive = true
    #if DEBUG || HANLIN_TESTING
    private var diagnosticCount = 0
    private var lastDiagnostic: String?
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("HanlinRootContentIdentityView is created programmatically")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        reconcile()
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        reconcile()
    }

    override func willMove(toSuperview newSuperview: UIView?) {
        if newSuperview !== superview { releaseBinding() }
        super.willMove(toSuperview: newSuperview)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        reconcile()
    }

    func reconcile() {
        guard isActive, let window else {
            releaseBinding()
            return
        }
        var responder: UIResponder? = self
        while responder != nil, !(responder is UIViewController) {
            responder = responder?.next
        }
        guard let controller = responder as? UIViewController,
              let host = controller.viewIfLoaded,
              host !== self, host.window === window, isDescendant(of: host) else {
            releaseBinding()
            diagnose("awaiting-containing-view")
            return
        }
        let frame = convert(bounds, to: host)
        let target = host.bounds
        let values = [frame.minX, frame.minY, frame.maxX, frame.maxY,
                      target.minX, target.minY, target.maxX, target.maxY]
        let tolerance: CGFloat = 1
        guard values.allSatisfy(\.isFinite), frame.width > 0, frame.height > 0,
              target.width > 0, target.height > 0,
              abs(frame.minX - target.minX) <= tolerance,
              abs(frame.minY - target.minY) <= tolerance,
              abs(frame.maxX - target.maxX) <= tolerance,
              abs(frame.maxY - target.maxY) <= tolerance else {
            releaseBinding()
            diagnose("geometry-mismatch", frame: frame, target: target)
            return
        }
        if boundView === host {
            if host.accessibilityIdentifier != Self.identifier {
                releaseBinding()
                diagnose("identifier-replaced", frame: frame, target: target)
            }
            return
        }
        releaseBinding()
        let lease: IdentifierLease
        if let existing = Self.leases.object(forKey: host) {
            guard host.accessibilityIdentifier == Self.identifier else {
                diagnose("identifier-replaced", frame: frame, target: target)
                return
            }
            lease = existing
        } else {
            lease = IdentifierLease(previousIdentifier: host.accessibilityIdentifier)
            Self.leases.setObject(lease, forKey: host)
        }
        lease.owners.insert(ownerID)
        host.accessibilityIdentifier = Self.identifier
        boundView = host
        diagnose("bound-existing-container", frame: frame, target: target)
    }

    func invalidate() {
        isActive = false
        releaseBinding()
    }

    private func releaseBinding() {
        guard let host = boundView else { return }
        boundView = nil
        guard let lease = Self.leases.object(forKey: host) else { return }
        lease.owners.remove(ownerID)
        if lease.owners.isEmpty {
            if host.accessibilityIdentifier == Self.identifier {
                host.accessibilityIdentifier = lease.previousIdentifier
            }
            Self.leases.removeObject(forKey: host)
        }
    }

    private func diagnose(_ reason: String, frame: CGRect? = nil, target: CGRect? = nil) {
        #if DEBUG || HANLIN_TESTING
        guard diagnosticCount < 12 else { return }
        let message = "[HANLIN_ROOT_CONTENT_IDENTITY] \(reason) probe=\(String(describing: frame)) host=\(String(describing: target))"
        guard message != lastDiagnostic else { return }
        lastDiagnostic = message
        diagnosticCount += 1
        print(message)
        #endif
    }
}

extension Notification.Name {
    static let openVisionView = Notification.Name("openVisionView")
    static let hideTabBar = Notification.Name("hideTabBar")
}

// Shared native material used by existing screens.
typealias BlurView = HanlinChatUI.HanlinVisualEffectBlur

struct GlassView: View {
    let style: UIBlurEffect.Style
    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .glassEffect(in: .rect(cornerRadius: 26))
            .allowsHitTesting(false)
    }
}
