import HanlinLocalization
import HanlinProductSplit
import UIKit
import SwiftData
import SwiftUI
import TorahLibraryKit

/// The original Hanlin application scenes, including window-scoped returns,
/// study deep links, and the original Mini App window. Hosts may instead embed
/// HanlinConversationView or HanlinWorkspaceView in their existing scenes.
@MainActor
public struct HanlinApplicationScene: Scene {
    private let context: HanlinApplicationContext
    private let sharedConversations: HanlinSharedHistoryInstallationFactory?
    private let externalBridge: HanlinApplicationBridgeConfiguration?
    private let thinkingLevelControl: HanlinApplicationThinkingLevelControl?

    public init(context: HanlinApplicationContext) {
        self.context = context
        self.sharedConversations = nil
        self.externalBridge = nil
        self.thinkingLevelControl = nil
    }

    /// Mount authenticated shared history in each actual receiving window.
    /// Nil/default preserves the original private Hanlin installation.
    public init(context: HanlinApplicationContext,
                sharedConversations: @escaping HanlinSharedHistoryInstallationFactory) {
        self.context = context
        self.sharedConversations = sharedConversations
        self.externalBridge = nil
        self.thinkingLevelControl = nil
    }

    /// Supplies verified external bridge setup independently of private storage.
    /// Each actual receiving window gets its own original P3 installation.
    public init(context: HanlinApplicationContext,
                externalBridge: HanlinApplicationBridgeConfiguration) {
        self.context = context
        self.sharedConversations = nil
        self.externalBridge = externalBridge
        self.thinkingLevelControl = nil
    }

    public init(context: HanlinApplicationContext,
                sharedConversations: @escaping HanlinSharedHistoryInstallationFactory,
                externalBridge: HanlinApplicationBridgeConfiguration) {
        self.context = context
        self.sharedConversations = sharedConversations
        self.externalBridge = externalBridge
        self.thinkingLevelControl = nil
    }

    /// Installs the licensed original control only in the enclosing application.
    public init(context: HanlinApplicationContext,
                thinkingLevelControl: HanlinApplicationThinkingLevelControl,
                sharedConversations: HanlinSharedHistoryInstallationFactory? = nil,
                externalBridge: HanlinApplicationBridgeConfiguration? = nil) {
        self.context = context
        self.sharedConversations = sharedConversations
        self.externalBridge = externalBridge
        self.thinkingLevelControl = thinkingLevelControl
    }

    @State private var deepLinkTarget: String? = nil
    @State private var packageIngressError: String?
    @Environment(\.scenePhase) private var scenePhase

    public var body: some Scene {
        WindowGroup {
            HanlinAIReceivingWindowRoot(onDisappear: { windowID in
                HanlinAppSplitOriginCoordinator.shared.revokeReceivingWindow(windowID)
                MiniAppRepairCoordinator.shared.release(window: windowID)
            }) { receivingWindowID in
            MainTabView(deepLinkTarget: $deepLinkTarget)
                .environment(\.hanlinApplicationThinkingLevelControl, thinkingLevelControl)
                .modifier(HanlinSharedHistoryInstallationModifier(application: context,
                    sceneID: receivingWindowID, factory: sharedConversations))
                .hanlinApplicationBridge(application: context, receivingWindowID: receivingWindowID,
                                         configuration: externalBridge)
                .modelContainer(context.modelContainer)
                .task {
                    await context.prepareApplication()
                    await context.handleScenePhase(scenePhase)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    Task { await context.handleScenePhase(newPhase) }
                }
                .onOpenURL { url in
                    if url.isFileURL, Bundle.main.bundleIdentifier == "com.itorah.chavrusachat",
                       HanlinSharedPackageAdmission.extensions.contains(url.pathExtension.lowercased()) {
                        HanlinPackageIngressCoordinator.shared.stage(url, configuration: .miniapps) { error in
                            if let error { packageIngressError = error.localizedDescription }
                            else {
                                UIApplication.shared.open(SplitCompanionCatalogRoute.url, options: [:]) { opened in
                                    if !opened { packageIngressError = String(localized: "The package is saved. Open Hanlin MiniApps to review it.", bundle: HanlinLocalization.bundle) }
                                }
                            }
                        }
                    } else if url.scheme == "chavrusachat", url.host == "miniapp-authoring" {
                        let repairs = MiniAppRepairCoordinator.shared
                        if let claim = repairs.claim(url, window: receivingWindowID) {
                            Task { @MainActor in
                                await repairs.receive(claim, window: receivingWindowID, context: context)
                            }
                        }
                    } else if url.scheme?.lowercased() == "chavrusachat", url.host?.lowercased() == "split" {
                        let receiver = HanlinAppSplitOriginCoordinator.shared
                        if let claimID = receiver.claimReturn(url, receivingWindowID: receivingWindowID) {
                            Task { @MainActor in
                                await receiver.receiveReturn(url, modelContext: context.modelContainer.mainContext,
                                    receivingWindowID: receivingWindowID, claimID: claimID)
                            }
                        }
                    } else if context.configuration.systemIntegrations.isVisionURL(url) {
                        deepLinkTarget = "vision"
                    } else if url.host == "study", let link = TorahStudyDeepLink.parse(url: url) {
                        TorahStudyNavigationRouter.shared.navigate(to: link)
                        NotificationCenter.default.post(
                            name: Notification.Name("TorahStudyDeepLinkNotification"),
                            object: link
                        )
                    }
                }
                .alert(Text("Package import unavailable", bundle: HanlinLocalization.bundle), isPresented: Binding(
                    get: { packageIngressError != nil },
                    set: { if !$0 { packageIngressError = nil } }
                )) {
                    Button(hanlin: "OK") { packageIngressError = nil }
                } message: { Text(packageIngressError ?? "") }
            }
        }

        WindowGroup("Mini App", for: NativeAppLaunchRequest.self) { $request in
            if let request {
                NativeAppSessionContainerView(request: request)
                    .modelContainer(context.modelContainer)
            } else {
                ContentUnavailableView(
                    hanlin: "No App Selected",
                    systemImage: "square.grid.2x2",
                    description: Text("Choose a mini app from Hanlin.", bundle: HanlinLocalization.bundle)
                )
                .modelContainer(context.modelContainer)
            }
        }
    }
}
