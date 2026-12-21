import CryptoKit
import Observation
import UserNotifications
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
        .modifier(HanlinCompletionOverlay(
            visibleID: sessionBridge.activeEndpoint?.sessionID == sessionBridge.expectedActiveSessionID
                ? sessionBridge.expectedActiveSessionID : nil,
            covered: modal != nil || showsVision || torahRouter.isPresentingReader,
            open: { requestedConversation = HanlinConversationSelection(conversationID: $0) }))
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
                SettingsView(
                    onDone: { modal = nil },
                    onOpenLibrary: { modal = .library },
                    onOpenMiniApps: openCompanion,
                    onOpenVision: {
                        modal = nil
                        showsVision = true
                    },
                    onOpenConversation: { request in
                        requestedConversation = request
                        modal = nil
                    }
                )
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

/// Persist identifiers only. Titles are resolved from the original account at
/// presentation time, never from a notification payload or a previous account.
struct HanlinCompletionInbox: Codable {
    struct Item: Identifiable, Codable, Equatable {
        let id: UUID
        let conversationID: UUID
    }

    private(set) var unread: [Item] = []
    private var recent: [UUID] = []

    mutating func commit(_ item: Item, visible: Bool) -> Bool {
        guard !recent.contains(item.id), !unread.contains(where: { $0.id == item.id }) else { return false }
        recent.append(item.id)
        if recent.count > 512 { recent.removeFirst(recent.count - 512) }
        guard !visible else { return false }
        unread.append(item)
        return true
    }

    mutating func viewed(_ conversationID: UUID) {
        unread.removeAll { $0.conversationID == conversationID }
    }
}

@MainActor @Observable
final class HanlinConversationCompletions {
    typealias Item = HanlinCompletionInbox.Item
    static let shared = HanlinConversationCompletions()
    nonisolated static let prefix = "hanlin.committed-turn."
    private struct Window {
        let container: ObjectIdentifier
        let visible: UUID?
        let active: Bool
        let covered: Bool
    }

    private var windows: [UUID: Window] = [:]
    private var inboxes: [String: HanlinCompletionInbox] = [:]
    private var queue: [String: [Item]] = [:]
    private var pendingTap: String?

    private init() {
        HanlinConversationRunStatus.shared.onCommittedCompletion = { [weak self] container, conversationID, runID in
            self?.committed(container: container, item: Item(id: runID, conversationID: conversationID))
        }
    }

    private func scope(_ container: ModelContainer) -> String? {
        guard let config = HanlinApplicationContextRegistry.context(for: container)?.configuration,
              let encoded = try? JSONEncoder().encode([config.appIdentifier, config.accountIdentifier,
                                                      config.workspaceIdentifier]) else { return nil }
        return Self.prefix + SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
    }

    private func load(_ key: String) {
        guard inboxes[key] == nil else { return }
        let saved = UserDefaults.standard.data(forKey: key)
        inboxes[key] = saved.flatMap { try? JSONDecoder().decode(HanlinCompletionInbox.self, from: $0) }
            ?? HanlinCompletionInbox()
    }

    private func save(_ key: String) {
        guard let inbox = inboxes[key], let data = try? JSONEncoder().encode(inbox) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    func unreadConversationIDs(container: ModelContainer) -> Set<UUID> {
        guard let key = scope(container), let inbox = inboxes[key] else { return [] }
        return Set(inbox.unread.map(\.conversationID))
    }

    func isUnread(container: ModelContainer, conversationID: UUID) -> Bool {
        guard let key = scope(container) else { return false }
        return inboxes[key]?.unread.contains { $0.conversationID == conversationID } == true
    }

    func update(window: UUID, container: ModelContainer, conversationID: UUID?, active: Bool, covered: Bool) {
        windows[window] = Window(container: ObjectIdentifier(container), visible: conversationID,
                                 active: active, covered: covered)
        guard let key = scope(container) else { return }
        load(key)
        guard active, !covered, let conversationID,
              let unread = inboxes[key]?.unread.filter({ $0.conversationID == conversationID }),
              !unread.isEmpty else { return }
        inboxes[key]?.viewed(conversationID)
        queue[key]?.removeAll { $0.conversationID == conversationID }
        save(key)
        let identifiers = unread.map { key + "." + $0.id.uuidString }
        if let pendingTap, identifiers.contains(pendingTap) { self.pendingTap = nil }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func remove(window: UUID) { windows[window] = nil }

    private func committed(container: ModelContainer, item: Item) {
        guard let key = scope(container) else { return }
        load(key)
        let foreground = windows.values.filter { $0.container == ObjectIdentifier(container) && $0.active }
        let visible = foreground.contains { !$0.covered && $0.visible == item.conversationID }
        let accepted = inboxes[key]?.commit(item, visible: visible) == true
        save(key)
        guard accepted else { return }
        if !foreground.isEmpty {
            queue[key, default: []].append(item)
            return
        }
        Task { @MainActor [weak self] in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard let self, scope(container) == key, inboxes[key]?.unread.contains(item) == true else { return }
            if windows.values.contains(where: { $0.container == ObjectIdentifier(container) && $0.active }) {
                queue[key, default: []].append(item)
                return
            }
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Response ready", table: "NavonHost")
            let request = UNNotificationRequest(identifier: key + "." + item.id.uuidString,
                content: content, trigger: nil)
            try? await center.add(request)
        }
    }

    private func presenter(_ window: UUID, container: ModelContainer) -> Bool {
        windows.filter { $0.value.container == ObjectIdentifier(container) && $0.value.active && !$0.value.covered }
            .keys.min(by: { $0.uuidString < $1.uuidString }) == window
    }

    func banner(window: UUID, container: ModelContainer) -> Item? {
        guard presenter(window, container: container), let key = scope(container) else { return nil }
        return queue[key]?.first
    }

    func dismiss(_ item: Item, container: ModelContainer) {
        guard let key = scope(container) else { return }
        queue[key]?.removeAll { $0.id == item.id }
    }

    func tapped(_ identifier: String) { pendingTap = identifier }

    func tappedItem(window: UUID, container: ModelContainer) -> Item? {
        guard let pendingTap, presenter(window, container: container), let key = scope(container) else { return nil }
        return inboxes[key]?.unread.first { key + "." + $0.id.uuidString == pendingTap }
    }

    func consumeTap(_ item: Item, container: ModelContainer) {
        if let key = scope(container), pendingTap == key + "." + item.id.uuidString { pendingTap = nil }
    }
}

private struct HanlinCompletionOverlay: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @State private var window = UUID()
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private let completions = HanlinConversationCompletions.shared
    let visibleID: UUID?
    let covered: Bool
    let open: (UUID) -> Void

    private struct Visibility: Equatable {
        let active: Bool
        let covered: Bool
        let visibleID: UUID?
        let container: ObjectIdentifier
    }

    func body(content: Content) -> some View {
        let container = context.container
        let visibility = Visibility(active: phase == .active, covered: covered, visibleID: visibleID,
                                    container: ObjectIdentifier(container))
        let tap = completions.tappedItem(window: window, container: container)
        content
            .onChange(of: visibility, initial: true) { _, state in
                completions.update(window: window, container: container, conversationID: state.visibleID,
                                   active: state.active, covered: state.covered)
            }
            .onDisappear { completions.remove(window: window) }
            .onChange(of: tap, initial: true) { _, item in
                guard let item, completions.tappedItem(window: window, container: container) == item else { return }
                completions.consumeTap(item, container: container)
                open(item.conversationID)
            }
            .overlay(alignment: .top) {
                if phase == .active, !covered, let item = completions.banner(window: window, container: container) {
                    banner(item, container: container)
                        .id(item.id)
                        .task(id: item.id) {
                            guard !voiceOver else { return }
                            do { try await Task.sleep(for: .seconds(6)) } catch { return }
                            completions.dismiss(item, container: container)
                        }
                }
            }
    }

    @ViewBuilder private func banner(_ item: HanlinCompletionInbox.Item, container: ModelContainer) -> some View {
        if let app = HanlinApplicationContextRegistry.context(for: container),
           let record = try? app.record(item.conversationID), !record.isDeleted {
            HStack {
                VStack(alignment: .leading) {
                    Text(record.name ?? String(localized: "Conversation", bundle: HanlinLocalization.bundle))
                        .font(.headline).lineLimit(1)
                    Text("Response ready", tableName: "NavonHost").font(.subheadline)
                }
                Spacer()
                Button {
                    completions.dismiss(item, container: container)
                    open(item.conversationID)
                } label: { Text("Open", tableName: "NavonHost") }
                .buttonStyle(.borderedProminent)
                Button {
                    completions.dismiss(item, container: container)
                } label: {
                    Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text("Dismiss", tableName: "NavonHost"))
            }
            .padding(.leading)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal)
            .accessibilityIdentifier("hanlin-conversation-completion")
        } else {
            Color.clear.frame(height: 0).onAppear { completions.dismiss(item, container: container) }
        }
    }
}
