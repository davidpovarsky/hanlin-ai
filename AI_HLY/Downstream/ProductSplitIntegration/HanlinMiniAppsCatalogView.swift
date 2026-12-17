import HanlinLocalization
import HanlinMiniAppsBridge
import HanlinMiniAppsPicker
import HanlinMiniAppsUI
import SwiftUI

/// Presents companion-owned launches separately from requests arriving from Hanlin AI.
@MainActor
public struct HanlinMiniAppsCatalogView: View {
    @State private var provider: HanlinMiniAppsProvider
    private let onOpenDeveloperStudio: (() -> Void)?
    private let navigationControl: HanlinMiniAppsNavigationControl?

    /// Use after preparing the original application runtime for this host.
    public init(onOpenDeveloperStudio: (() -> Void)? = nil) {
        self.init(provider: HanlinMiniAppsProvider(), onOpenDeveloperStudio: onOpenDeveloperStudio)
    }

    /// Use after preparing the original runtime. The host owns the close or back action.
    public init(navigationControl: HanlinMiniAppsNavigationControl,
                onOpenDeveloperStudio: (() -> Void)? = nil) {
        self.init(provider: HanlinMiniAppsProvider(), navigationControl: navigationControl,
                  onOpenDeveloperStudio: onOpenDeveloperStudio)
    }

    init(provider: HanlinMiniAppsProvider, onOpenDeveloperStudio: (() -> Void)? = nil) {
        self.init(provider: provider, navigationControl: nil, onOpenDeveloperStudio: onOpenDeveloperStudio)
    }

    private init(provider: HanlinMiniAppsProvider,
                 navigationControl: HanlinMiniAppsNavigationControl?,
                 onOpenDeveloperStudio: (() -> Void)?) {
        _provider = State(initialValue: provider)
        self.onOpenDeveloperStudio = onOpenDeveloperStudio
        self.navigationControl = navigationControl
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
            } else if let navigationControl {
                NavigationStack {
                    catalogPlaceholder.toolbar { navigationControl.toolbarItem }
                }
            } else {
                catalogPlaceholder
            }
        }
        .task {
            if !catalogReady { await refreshCatalog() }
        }
    }

    @ViewBuilder
    private var catalogPlaceholder: some View {
        if let catalogError {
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

    private var catalog: some View {
        NativeAppsCatalogView(
            refreshCatalog: refreshCatalog,
            onLaunch: { item in open { try await provider.launch(item) } },
            onLaunchPackage: { packageID in open { try await provider.launch(packageID: packageID) } },
            presentsSourceReader: true
        ) {
            if let navigationControl {
                navigationControl.toolbarItem
            }
            if let onOpenDeveloperStudio {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Developer Studio", table: "MiniAppsStudio", bundle: HanlinLocalization.bundle),
                           systemImage: "curlybraces.square", action: onOpenDeveloperStudio)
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
            ToolbarItem(placement: .topBarTrailing) {
                Button(hanlin: "Transfer from Hanlin", systemImage: "arrow.down.doc") { showsTransfer = true }
                    .accessibilityIdentifier("hanlin-miniapps-transfer")
            }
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
                            Button(hanlin: "Done") { showsTransfer = false }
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
