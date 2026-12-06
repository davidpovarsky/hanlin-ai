import HanlinLocalization
import HanlinMiniAppsBridge
import HanlinMiniAppsPicker
import HanlinScriptStore
import SwiftUI

/// Presents companion-owned launches separately from requests arriving from Hanlin AI.
@MainActor
public struct HanlinMiniAppsCatalogView: View {
    @State private var provider: HanlinMiniAppsProvider
    private let onOpenDeveloperStudio: (() -> Void)?

    /// Use after preparing the original application runtime for this host.
    public init(onOpenDeveloperStudio: (() -> Void)? = nil) {
        _provider = State(initialValue: HanlinMiniAppsProvider())
        self.onOpenDeveloperStudio = onOpenDeveloperStudio
    }

    init(provider: HanlinMiniAppsProvider, onOpenDeveloperStudio: (() -> Void)? = nil) {
        _provider = State(initialValue: provider)
        self.onOpenDeveloperStudio = onOpenDeveloperStudio
    }
    @State private var presentation: PresentedApp?
    @State private var isLaunching = false
    @State private var showsTransfer = false
    @State private var transferAvailable = false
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
            } else if let catalogError {
                ContentUnavailableView {
                    Label(hanlin: "MiniApps unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(catalogError)
                } actions: {
                    Button(hanlin: "Retry") { Task { await refreshCatalog() } }
                }
            } else {
                ProgressView(hanlin: "Loading apps…")
            }
        }
        .task {
            if !catalogReady { await refreshCatalog() }
        }
    }

    private var catalog: some View {
        NativeAppsCatalogView(
            refreshCatalog: refreshCatalog,
            onLaunch: { item in open { try await provider.launch(item) } },
            onLaunchPackage: { packageID in open { try await provider.launch(packageID: packageID) } },
            presentsSourceReader: true,
            onSetFavorites: { ids, favorite in
                try MiniAppBridgeStore().updatePreferences { preferences in
                    for id in ids { preferences.setFavorite(id, favorite) }
                }
            }
        ) {
            if let onOpenDeveloperStudio {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Create with AI", table: "MiniAppsStudio", bundle: HanlinLocalization.bundle),
                           systemImage: "sparkles", action: onOpenDeveloperStudio)
                        .accessibilityIdentifier("miniapps-open-studio")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    do { preferencesStore = try MiniAppBridgeStore() }
                    catch { launchError = error.localizedDescription }
                } label: { Image(systemName: "slider.horizontal.3") }
                .accessibilityLabel(Locale.current.language.languageCode?.identifier == "he"
                    ? "עריכת המיני אפליקציות וחלונות" : "Edit MiniApps and windows")
                .accessibilityIdentifier("miniapps-preferences")
            }
        }
        .refreshable { await refreshCatalog() }
        .sheet(isPresented: Binding(get: { preferencesStore != nil },
                                    set: { if !$0 { preferencesStore = nil } })) {
            if let preferencesStore {
                NavigationStack {
                    MiniAppPreferencesView(store: preferencesStore)
                        .toolbar {
                            if transferAvailable {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Menu {
                                        Button(hanlin: "Transfer from Hanlin", systemImage: "arrow.down.doc") { showsTransfer = true }
                                            .accessibilityIdentifier("hanlin-miniapps-transfer")
                                    } label: {
                                        Image(systemName: "ellipsis.circle")
                                    }
                                    .accessibilityIdentifier("hanlin-miniapps-transfer-options")
                                }
                            }
                        }
                        .task { refreshTransferAvailability() }
                        .sheet(isPresented: $showsTransfer, onDismiss: {
                            Task { await refreshCatalog() }
                        }) {
                            NavigationStack {
                                HanlinMiniAppTransferView(mode: .receive)
                                    .toolbar {
                                        ToolbarItem(placement: .confirmationAction) {
                                            Button(hanlin: "Done") { showsTransfer = false }
                                                .disabled(provider.platform.isTransferringProductData)
                                        }
                                    }
                            }
                        }
                }
            }
        }
        .fullScreenCover(item: $presentation, onDismiss: {
            Task { await refreshCatalog() }
        }) { app in
            app.view
        }
        .alert(Text("MiniApps unavailable", bundle: HanlinLocalization.bundle), isPresented: Binding(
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

    private func refreshTransferAvailability() {
        let pending = (try? HanlinScriptingPlatform.productTransferOutbox())
            .map { FileManager.default.fileExists(atPath: $0.appending(path: "latest.json").path) } ?? false
        let committed = (try? HanlinScriptingPlatform.productTransferTransactionRoot())
            .flatMap { try? HanlinProductTransferRecovery.committedReceipt(at: $0) } != nil
        transferAvailable = pending || committed
    }

    private func refreshCatalog() async {
        refreshTransferAvailability()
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
