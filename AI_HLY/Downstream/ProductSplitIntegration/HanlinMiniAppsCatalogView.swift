import HanlinLocalization
import HanlinMiniAppsBridge
import HanlinMiniAppsPicker
import SwiftUI

/// Presents companion-owned launches separately from requests arriving from Hanlin AI.
@MainActor
public struct HanlinMiniAppsCatalogView: View {
    @State private var provider: HanlinMiniAppsProvider
    private let onOpenDeveloperStudio: (() -> Void)?
    private let onDismiss: (@MainActor () -> Void)?

    /// Use after preparing the original application runtime for this host.
    public init(onOpenDeveloperStudio: (() -> Void)? = nil) {
        self.init(provider: HanlinMiniAppsProvider(), onOpenDeveloperStudio: onOpenDeveloperStudio)
    }

    init(provider: HanlinMiniAppsProvider, onOpenDeveloperStudio: (() -> Void)? = nil,
         onDismiss: (@MainActor () -> Void)? = nil) {
        _provider = State(initialValue: provider)
        self.onOpenDeveloperStudio = onOpenDeveloperStudio
        self.onDismiss = onDismiss
    }
    @State private var presentation: PresentedApp?
    @State private var isLaunching = false
    @State private var showsTransfer = false
    @State private var preferencesStore: MiniAppBridgeStore?
    @State private var catalogReady = false
    @State private var catalogError: String?
    @State private var launchError: String?

    private struct PresentedApp: Identifiable {
        nonisolated let id = UUID()
        let view: AnyView
    }

    public var body: some View {
        Group {
            if catalogReady {
                catalog
            } else if onDismiss != nil {
                NavigationStack {
                    catalogPreparation
                        .toolbar { embeddedDismissToolbar }
                }
            } else {
                catalogPreparation
            }
        }
        .task {
            if !catalogReady { await refreshCatalog() }
        }
    }

    @ViewBuilder
    private var catalogPreparation: some View {
        if let catalogError {
            ContentUnavailableView {
                Label(MiniAppHostText.string("MiniApps unavailable", original: String(localized: "MiniApps unavailable", bundle: HanlinLocalization.bundle)),
                      systemImage: "exclamationmark.triangle")
            } description: {
                Text(catalogError)
            } actions: {
                Button(hanlin: "Retry") { Task { await refreshCatalog() } }
            }
        } else {
            ProgressView(hanlin: "Loading apps…")
        }
    }

    @ToolbarContentBuilder
    private var embeddedDismissToolbar: some ToolbarContent {
        if let onDismiss {
            ToolbarItem(placement: .confirmationAction) {
                Button(HanlinExternalMiniAppView.embeddedDoneTitle, action: onDismiss)
                    .accessibilityIdentifier("hanlin-miniapps-catalog-done")
            }
        }
    }

    private var catalog: some View {
        NativeAppsCatalogView(
            refreshCatalog: refreshCatalog,
            onLaunch: { item in open { try await provider.launch(item) } },
            onLaunchPackage: { packageID in open { try await provider.launch(packageID: packageID) } },
            presentsSourceReader: true
        ) {
            if let onOpenDeveloperStudio {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Developer Studio", systemImage: "curlybraces.square", action: onOpenDeveloperStudio)
                        .accessibilityIdentifier("miniapps-open-studio")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    do { preferencesStore = try MiniAppBridgeStore() }
                    catch { launchError = error.localizedDescription }
                } label: { Image(systemName: "slider.horizontal.3") }
                .accessibilityLabel(HanlinExternalMiniAppSession.localized(
                    "Edit MiniApps and windows", "עריכת המיני אפליקציות וחלונות"))
                .accessibilityIdentifier("miniapps-preferences")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(MiniAppHostText.string("Transfer from Hanlin", original: String(localized: "Transfer from Hanlin", bundle: HanlinLocalization.bundle)),
                       systemImage: "arrow.down.doc") { showsTransfer = true }
                    .accessibilityIdentifier("hanlin-miniapps-transfer")
            }
            embeddedDismissToolbar
        }
        .refreshable { await refreshCatalog() }
        .sheet(isPresented: Binding(get: { preferencesStore != nil },
                                    set: { if !$0 { preferencesStore = nil } })) {
            if let preferencesStore {
                NavigationStack {
                    MiniAppPreferencesView(store: preferencesStore)
                }
            }
        }
        .sheet(isPresented: $showsTransfer, onDismiss: {
            Task { await refreshCatalog() }
        }) {
            NavigationStack {
                HanlinMiniAppTransferView(mode: .receive)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(HanlinExternalMiniAppView.embeddedDoneTitle) { showsTransfer = false }
                                .disabled(provider.platform.isTransferringProductData)
                        }
                    }
            }
        }
        .fullScreenCover(item: $presentation, onDismiss: {
            Task { await refreshCatalog() }
        }) { app in
            app.view
        }
        .alert(MiniAppHostText.string("MiniApps unavailable", original: String(localized: "MiniApps unavailable", bundle: HanlinLocalization.bundle)), isPresented: Binding(
            get: { launchError != nil },
            set: { if !$0 { launchError = nil } }
        )) {
            Button(hanlin: "OK") { launchError = nil }
        } message: {
            Text(launchError ?? "")
        }
    }

    private func open(_ launch: @escaping @MainActor () async throws -> AnyView) {
        guard !isLaunching, presentation == nil else { return }
        isLaunching = true
        Task {
            defer { isLaunching = false }
            do {
                presentation = PresentedApp(view: try await launch())
            } catch {
                launchError = error.localizedDescription
            }
        }
    }

    private func refreshCatalog() async {
        do {
            try await provider.refreshCatalog()
            catalogError = nil
            // Display the library after the canonical catalog is available to Hanlin AI.
            catalogReady = true
        } catch {
            catalogError = error.localizedDescription
        }
    }
}
