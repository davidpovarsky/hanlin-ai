import HanlinChatUI
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinScriptStore
import SwiftUI

/// Original Hanlin catalog with host-supplied preparation, launch and toolbar actions.
/// Prepare the canonical Hanlin application runtime before presenting this surface.
@MainActor
public struct NativeAppsCatalogView<AdditionalToolbar: ToolbarContent>: View {
    var prepareCatalog: (() async -> Void)?
    let refreshCatalog: () async -> Void
    let onLaunch: (HanlinMiniAppCatalogItem) -> Void
    let onLaunchPackage: (HanlinInstalledPackageID) -> Void
    var presentsSourceReader = false
    @ToolbarContentBuilder let additionalToolbar: () -> AdditionalToolbar

    public init(prepareCatalog: (() async -> Void)? = nil,
                refreshCatalog: @escaping () async -> Void,
                onLaunch: @escaping (HanlinMiniAppCatalogItem) -> Void,
                onLaunchPackage: @escaping (HanlinInstalledPackageID) -> Void,
                presentsSourceReader: Bool = false,
                @ToolbarContentBuilder additionalToolbar: @escaping () -> AdditionalToolbar) {
        self.prepareCatalog = prepareCatalog
        self.refreshCatalog = refreshCatalog
        self.onLaunch = onLaunch
        self.onLaunchPackage = onLaunchPackage
        self.presentsSourceReader = presentsSourceReader
        self.additionalToolbar = additionalToolbar
    }

    @State private var searchText = ""
    @State private var isEditingApps = false
    @State private var showsPackagePicker = false
    @State private var importSelection: MiniAppPackageImportSelection?
    @State private var showsHiddenApps = false
    @State private var showsSharedItems = false
    @State private var showsTorahCapture = false
    @State private var scriptingPlatform = HanlinScriptingPlatform.shared
    @State private var miniAppHost = HanlinMiniAppHost.shared
    @State private var informationItem: HanlinMiniAppCatalogItem?
    @State private var scriptingPackageID: HanlinInstalledPackageID?

    private let columns = [
        GridItem(.adaptive(minimum: 205, maximum: 320), spacing: 20)
    ]

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    engineSection(.swift, title: "Swift")
                    engineSection(.scriptingJSC, title: "ScriptUI")
                    engineSection(.nativeScript, title: "NativeScript")
                    engineSection(.expo, title: "Expo")
                    supplementalPackageSection
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
            .accessibilityIdentifier("hanlin-apps-catalog")
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(String(localized: "hanlin.morph.miniAppsTitle", bundle: HanlinLocalization.bundle))
            .searchable(text: $searchText, prompt: Text("hanlin.apps.search", bundle: HanlinLocalization.bundle))
            .toolbar {
                // Keep direct import at the semantic trailing edge even when
                // host-supplied tools need the system overflow menu.
                ToolbarItem(placement: .topBarPinnedTrailing) {
                    Button { showsPackagePicker = true } label: {
                        Label(hanlin: "Add App", systemImage: "plus")
                    }
                    .accessibilityIdentifier("hanlin-apps-add")
                    .accessibilityLabel(Text("Import Package", bundle: HanlinLocalization.bundle))
                    .disabled(scriptingPlatform.activity == .importing || scriptingPlatform.activity == .installing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showsSharedItems = true } label: {
                            Label(hanlin: "Shared Items", systemImage: "tray.and.arrow.down")
                        }
                        .accessibilityIdentifier("hanlin-share-inbox-link")
                        Button { showsHiddenApps = true } label: {
                            Label(hanlin: "Hidden Apps", systemImage: "eye.slash")
                        }
                        .accessibilityIdentifier("hanlin-hidden-apps")
                    } label: {
                        Label(hanlin: "More", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("hanlin-apps-more")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(hanlin: isEditingApps ? "完成" : "编辑") { isEditingApps.toggle() }
                        .accessibilityIdentifier("hanlin-apps-edit")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showsTorahCapture = true } label: {
                        Label(hanlin: "לימוד מצילום", systemImage: "camera.viewfinder")
                    }
                    .accessibilityIdentifier("hanlin-apps-torah-capture")
                }
                additionalToolbar()
            }
            .sheet(isPresented: $showsTorahCapture) {
                TorahPhotoStudyCaptureView(presentsSourceReader: presentsSourceReader)
            }
            .overlay {
                if !searchText.isEmpty && filteredItems.isEmpty && supplementalPackages.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .hanlinPackageFileImporter(isPresented: $showsPackagePicker, platform: scriptingPlatform) { url in
                importSelection = MiniAppPackageImportSelection(url: url)
            } onFailure: { attemptID in
                importSelection = MiniAppPackageImportSelection(url: nil, attemptID: attemptID)
            }
            .sheet(item: $importSelection, onDismiss: {
                Task { await refreshCatalog() }
            }) { selection in
                NavigationStack {
                    ScriptingPackageImportView(
                        platform: scriptingPlatform,
                        initialImportURL: selection.url,
                        existingImportAttemptID: selection.attemptID,
                        onInstalled: {
                            if importSelection?.id == selection.id { importSelection = nil }
                        }
                    )
                }
            }
            .sheet(isPresented: $showsHiddenApps) {
                NativeAppsHiddenAppsView(
                    items: miniAppHost.items,
                    packages: scriptingPlatform.installedPackages,
                    host: miniAppHost
                )
            }
            .sheet(isPresented: $showsSharedItems) {
                NavigationStack { ChavrusaShareInboxView(platform: scriptingPlatform) }
            }
            .sheet(item: $informationItem) { item in
                MiniAppDescriptorDetailView(item: item, package: installedPackage(for: item))
            }
            .sheet(isPresented: Binding(
                get: { scriptingPackageID != nil },
                set: { if !$0 { scriptingPackageID = nil } }
            )) {
                if let packageID = scriptingPackageID {
                    NavigationStack {
                        ScriptingInstalledPackageDetailView(
                            packageID: packageID,
                            platform: scriptingPlatform
                        )
                    }
                }
            }
            .task { await prepareCatalog?() }
            .onChange(of: scriptingPlatform.installedPackages) { _, _ in
                Task { await refreshCatalog() }
            }
        }
    }

    private var filteredItems: [HanlinMiniAppCatalogItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return miniAppHost.visibleItems.filter { item in
            guard !query.isEmpty else { return true }
            let descriptor = item.descriptor
            return [
                descriptor.id.rawValue,
                descriptor.name.preferredValue(forLocale: Locale.current.identifier),
                descriptor.summary.preferredValue(forLocale: Locale.current.identifier),
                descriptor.description.preferredValue(forLocale: Locale.current.identifier),
                descriptor.category.rawValue
            ].joined(separator: " ").localizedStandardContains(query)
        }
    }

    @ViewBuilder
    private func engineSection(_ engine: HanlinMiniAppEngine, title: String) -> some View {
        let values = filteredItems.filter { $0.engine == engine }
        if !values.isEmpty {
            Section {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(values) { item in miniAppCard(item) }
                }
            } header: {
                Text(title)
                    .font(HanlinTypography.title2.bold())
                    .accessibilityIdentifier("hanlin-miniapps-section-\(engine.rawValue)")
            }
        }
    }

    private func miniAppCard(_ item: HanlinMiniAppCatalogItem) -> some View {
        let appName = item.descriptor.name.preferredValue(forLocale: Locale.current.identifier)
        let identity = item.artwork(package: installedPackage(for: item))
        return ZStack(alignment: .topLeading) {
            Button { open(item) } label: {
                MiniAppCardView(descriptor: item.descriptor,
                                icon: HanlinToolIdentityIcon(key: identity.key, symbol: identity.symbol,
                                                             icons: identity.icons, size: 32),
                                isEditing: isEditingApps)
            }
            .buttonStyle(.plain)
            .disabled(isEditingApps)
            .contextMenu { commonActions(for: item) }
            .accessibilityIdentifier("hanlin-package-card-\(appName)")
            .accessibilityLabel(appName)

            if isEditingApps {
                Button { miniAppHost.setHidden(true, appID: item.id) } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(HanlinTypography.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .red)
                }
                .padding(10)
                .accessibilityLabel(Text("Hide \(item.descriptor.name.preferredValue(forLocale: Locale.current.identifier))", bundle: HanlinLocalization.bundle))
            } else {
                Menu { commonActions(for: item) } label: {
                    Image(systemName: "ellipsis")
                        .font(HanlinTypography.headline)
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.18), in: Circle())
                }
                .padding(12)
                .accessibilityLabel(Text("App Actions", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-app-actions-\(item.id.rawValue)")
            }
        }
    }

    private func open(_ item: HanlinMiniAppCatalogItem) {
        if let package = installedPackage(for: item), !package.hasLaunchableApp {
            scriptingPackageID = package.record.installedPackageID
        } else {
            onLaunch(item)
        }
    }

    // The canonical launch catalog intentionally excludes widget-only and
    // disabled packages. Keep their original management entrypoint visible
    // without duplicating any launchable or hidden catalog item.
    private var supplementalPackages: [HanlinStoredPackageSnapshot] {
        let catalogIDs = Set(miniAppHost.items.map(\.id))
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return scriptingPlatform.installedPackages.filter { package in
            guard !catalogIDs.contains(package.appID),
                  !miniAppHost.isHidden(package.appID) else { return false }
            guard !query.isEmpty else { return true }
            return [package.manifest?.name ?? "", package.record.packageID.rawValue]
                .joined(separator: " ").localizedStandardContains(query)
        }
    }

    @ViewBuilder
    private var supplementalPackageSection: some View {
        if !supplementalPackages.isEmpty {
            Section {
                ForEach(supplementalPackages, id: \.record.installedPackageID) { package in
                    let name = package.manifest?.name ?? package.record.packageID.rawValue
                    HStack {
                        Button {
                            scriptingPackageID = package.record.installedPackageID
                        } label: {
                            LabeledContent {
                                if !package.enabled {
                                    Text("Disabled", bundle: HanlinLocalization.bundle)
                                } else if package.entrypoints.contains(where: { $0.kind == .widget }) {
                                    Text("Widget", bundle: HanlinLocalization.bundle)
                                }
                            } label: {
                                Label(name, systemImage: package.hasLaunchableApp ? "shippingbox" : "square.grid.2x2")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isEditingApps)
                        .accessibilityIdentifier("hanlin-package-card-\(name)")
                        .contextMenu { supplementalPackageActions(for: package) }
                        if isEditingApps {
                            Button { miniAppHost.setHidden(true, appID: package.appID) } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .accessibilityLabel(Text("Hide \(name)", bundle: HanlinLocalization.bundle))
                        } else {
                            Menu { supplementalPackageActions(for: package) } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(HanlinTypography.title2)
                            }
                            .accessibilityLabel(Text("App Actions", bundle: HanlinLocalization.bundle))
                            .accessibilityIdentifier("hanlin-app-actions-\(package.appID.rawValue)")
                        }
                    }
                    .padding()
                    .background(.background, in: RoundedRectangle(cornerRadius: 16))
                }
            } header: {
                Text("Packages", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.title2.bold())
            }
        }
    }

    @ViewBuilder
    private func supplementalPackageActions(for package: HanlinStoredPackageSnapshot) -> some View {
        Button {
            scriptingPackageID = package.record.installedPackageID
        } label: {
            Label(hanlin: "Package Information", systemImage: "info.circle")
        }
        .accessibilityIdentifier("hanlin-package-information-menu-item")
        if package.entrypoints.contains(where: { $0.kind == .widget }) {
            Button {
                scriptingPackageID = package.record.installedPackageID
            } label: {
                Label(hanlin: "Configure Widget", systemImage: "square.grid.2x2")
            }
            .accessibilityIdentifier("hanlin-configure-widget-menu-item")
        }
        Button { miniAppHost.setHidden(true, appID: package.appID) } label: {
            Label(hanlin: "Hide App", systemImage: "eye.slash")
        }
    }

    private func installedPackage(for item: HanlinMiniAppCatalogItem) -> HanlinStoredPackageSnapshot? {
        scriptingPlatform.installedPackages.first {
            $0.appID == item.id || $0.record.packageID.rawValue == item.id.rawValue
        }
    }

    @ViewBuilder
    private func commonActions(for item: HanlinMiniAppCatalogItem) -> some View {
        if installedPackage(for: item)?.hasLaunchableApp != false {
            Button { open(item) } label: { Label(hanlin: "Open", systemImage: "play.fill") }
        }
        if let pkg = installedPackage(for: item) {
            Button { scriptingPackageID = pkg.record.installedPackageID } label: {
                Label(hanlin: "Package Information", systemImage: "info.circle")
            }
            .accessibilityIdentifier("hanlin-package-information-menu-item")
        }
        Button { informationItem = item } label: { Label(hanlin: "App Information", systemImage: "info.circle") }
        Divider()
        Button { miniAppHost.setHidden(true, appID: item.id) } label: {
            Label(hanlin: "Hide App", systemImage: "eye.slash")
        }
    }
}

private extension HanlinMiniAppCatalogItem {
    @MainActor
    func artwork(package: HanlinStoredPackageSnapshot?) -> (key: String, symbol: String, icons: HanlinToolIconSet?) {
        let key = HanlinToolIdentityKey.miniApp(package?.record.installedPackageID.rawValue ?? id.rawValue)
        var symbol = "square.grid.2x2"
        var icons = package.flatMap { HanlinMiniAppSystemCatalog.presentationIcons(for: $0) }
        switch descriptor.icon {
        case .systemSymbol(let name):
            symbol = name
        case .asset(let name):
            icons = icons ?? .declared(url: nil, asset: name, bundleID: HanlinLocalization.bundle.bundleIdentifier)
        case .packageResource(let path):
            if icons == nil, let package {
                let root = HanlinScriptingPlatform.shared.activeArtifactURL(for: package)
                let file = HanlinScriptingPlatform.shared.resolveResourceURL(
                    packageID: package.record.packageID, relativePath: path)
                icons = .declared(url: nil, packageFile: file, packageRoot: root)
            }
        }
        return (key, symbol, icons)
    }
}

private struct MiniAppDescriptorDetailView: View {
    let item: HanlinMiniAppCatalogItem
    let package: HanlinStoredPackageSnapshot?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(hanlin: "Mini App") {
                    let identity = item.artwork(package: package)
                    HanlinToolIdentityEditor(key: identity.key, symbol: identity.symbol, icons: identity.icons)
                    LabeledContent(hanlin: "Name", value: item.descriptor.name.preferredValue(forLocale: Locale.current.identifier))
                    LabeledContent(hanlin: "ID", value: item.id.rawValue)
                    LabeledContent(hanlin: "Engine", value: item.engine.displayName)
                    LabeledContent(hanlin: "Version", value: item.descriptor.version.rawValue)
                }
                Section(hanlin: "Canonical entrypoints") {
                    ForEach(Array(item.descriptor.entryPoints.enumerated()), id: \.offset) { _, entrypoint in
                        LabeledContent(entrypoint.kind.rawValue, value: entrypoint.runtimeProfile?.rawValue ?? "compiled-swift")
                    }
                }
                Section(hanlin: "Capabilities") {
                    ForEach(item.descriptor.capabilities, id: \.id) { capability in
                        Text(capability.id.rawValue)
                    }
                }
            }
            .navigationTitle(Text("App Information", bundle: HanlinLocalization.bundle))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(hanlin: "Done") { dismiss() } } }
        }
    }
}

private struct MiniAppPackageImportSelection: Identifiable {
    let id = UUID()
    let url: URL?
    var attemptID: UUID? = nil
}
