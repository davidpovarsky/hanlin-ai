#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import HanlinMiniAppsBridge

/// A source app supplies its existing window header and search field.
@MainActor
public struct MiniAppPickerChrome {
    public let header: (String, Bool, @escaping () -> Void) -> AnyView
    public let searchField: (Binding<String>) -> AnyView

    public init(header: @escaping (String, Bool, @escaping () -> Void) -> AnyView,
                searchField: @escaping (Binding<String>) -> AnyView) {
        self.header = header
        self.searchField = searchField
    }
}

/// The same native chooser is embedded by every source app. It only writes the
/// transport request and opens MiniApps; no runtime enters the source process.
@MainActor
public struct MiniAppPicker: View {
    private enum Route: Hashable { case apps }
    @State private var path: [Route] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var catalog: [MiniAppCatalogItem] = []
    @State private var preferences = MiniAppPreferences()
    @State private var errorMessage: String?
    @State private var isLoading = true
    @State private var isLaunching = false
    @State private var query = ""
    @State private var showsPreferences = false

    private let storage: MiniAppPickerStorage
    private let source: MiniAppSourceContext
    private let inputs: [MiniAppContent]
    private let operation: MiniAppOperation
    private let callbacks: MiniAppCallbacks
    private let onOpen: (URL) -> Void
    private let onError: (Error) -> Void
    private let chrome: MiniAppPickerChrome?
    private let includesDeveloperTools: Bool
    private let closeHost: (@escaping () -> Void) -> Void
    private let authorize: () throws -> Void
    private let embeddedCatalog: (() async throws -> [MiniAppCatalogItem])?
    private let onManagePackages: (() -> Void)?
    private let onInvoke: ((UUID) -> Bool)?

    public init(store: MiniAppBridgeStore, source: MiniAppSourceContext, inputs: [MiniAppContent],
                operation: MiniAppOperation = .display, callbacks: MiniAppCallbacks = .init(),
                chrome: MiniAppPickerChrome? = nil, includesDeveloperTools: Bool = false,
                closeHost: @escaping (@escaping () -> Void) -> Void = { $0() },
                authorize: @escaping () throws -> Void = {},
                embeddedCatalog: (() async throws -> [MiniAppCatalogItem])? = nil,
                onManagePackages: (() -> Void)? = nil,
                onInvoke: ((UUID) -> Bool)? = nil,
                onOpen: @escaping (URL) -> Void = { _ in }, onError: @escaping (Error) -> Void = { _ in }) {
        storage = MiniAppPickerStorage(store: store)
        self.source = source; self.inputs = inputs; self.operation = operation
        self.callbacks = callbacks; self.onOpen = onOpen; self.onError = onError
        self.chrome = chrome; self.includesDeveloperTools = includesDeveloperTools
        self.closeHost = closeHost; self.authorize = authorize
        self.embeddedCatalog = embeddedCatalog; self.onManagePackages = onManagePackages
        self.onInvoke = onInvoke
    }

    public var body: some View {
        Group {
            if let chrome { hostedPicker(chrome) }
            else { standalonePicker }
        }
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
    }

    private func hostedPicker(_ chrome: MiniAppPickerChrome) -> some View {
        VStack(spacing: 0) {
            chrome.header(showsPreferences ? MiniAppPickerText.string("Apps", as: "Edit list")
                : MiniAppPickerText.string("MiniApps"), showsPreferences) {
                if showsPreferences { showsPreferences = false }
                else { closeHost({}) }
            }
            if showsPreferences {
                MiniAppPickerEditor(catalog: availableCatalog, preferences: $preferences,
                    onLaunch: nil, hosted: true, onChange: change)
            } else {
                chrome.searchField($query)
                if let selection = source.selection, !selection.text.isEmpty {
                    Text(selection.text).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                }
                List {
                    if let onManagePackages {
                        Button(MiniAppPickerText.string("Apps", as: "Manage MiniApps"), systemImage: "square.and.arrow.down") {
                            closeHost(onManagePackages)
                        }
                    }
                    if isLoading {
                        ProgressView().accessibilityLabel(MiniAppPickerText.string("Loading MiniApps"))
                    } else if availableCatalog.isEmpty && embeddedCatalog == nil {
                        Button(MiniAppPickerText.string("Open MiniApps"), systemImage: "arrow.up.forward.app") {
                            if let url = URL(string: "hanlinminiapps://") { open(url) }
                        }
                    } else {
                        ForEach(visibleItems) { item in
                            Button { launch(item) } label: {
                                Label {
                                    Text(item.title(locale: locale))
                                } icon: {
                                    MiniAppPickerIcon(item: item, size: 32)
                                }
                            }
                            .accessibilityIdentifier("miniapps-launch-\(item.id)")
                            .disabled(isLaunching)
                        }
                        Button(MiniAppPickerText.string("More"), systemImage: "ellipsis.circle") {
                            showsPreferences = true
                        }
                        .accessibilityIdentifier("miniapps-more")
                    }
                }
                .listStyle(.plain)
            }
        }
        .alert(MiniAppPickerText.string("MiniApps"), isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button(MiniAppPickerText.string("OK"), role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var standalonePicker: some View {
        NavigationStack(path: $path) {
            List {
                if let title = source.documentTitle {
                    Section {
                        Label(title, systemImage: "doc.text")
                        if let selection = source.selection, !selection.text.isEmpty {
                            Text(selection.text).lineLimit(3).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    if isLoading {
                        ProgressView().accessibilityLabel(MiniAppPickerText.string("Loading MiniApps"))
                    } else if catalog.isEmpty {
                        ContentUnavailableView(MiniAppPickerText.string("No MiniApps yet"),
                            systemImage: "square.grid.2x2",
                            description: Text(MiniAppPickerText.string("Open MiniApps to refresh your apps.")))
                        Button(MiniAppPickerText.string("Open MiniApps"), systemImage: "arrow.up.forward.app") {
                            if let url = URL(string: "hanlinminiapps://") { onOpen(url) }
                        }
                    } else {
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 20) {
                                ForEach(quickItems) { item in
                                    Button { launch(item) } label: {
                                        VStack(spacing: 8) {
                                            MiniAppPickerIcon(item: item, size: 52)
                                            Text(item.title(locale: locale)).font(.caption).lineLimit(2)
                                                .multilineTextAlignment(.center).frame(maxWidth: 76)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("miniapps-launch-\(item.id)")
                                    .disabled(isLaunching)
                                }
                            }.padding(.vertical, 8)
                        }
                        NavigationLink(value: Route.apps) {
                            Label(MiniAppPickerText.string("More"), systemImage: "ellipsis.circle")
                        }
                        .accessibilityIdentifier("miniapps-more")
                    }
                } header: { Text(MiniAppPickerText.string("MiniApps")) }
            }
            .navigationTitle(MiniAppPickerText.string("MiniApps"))
            .navigationDestination(for: Route.self) { _ in
                MiniAppPickerEditor(catalog: availableCatalog, preferences: $preferences,
                    onLaunch: launch, onChange: change)
            }
            .toolbar {
                if path.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(MiniAppPickerText.string("Done")) { dismiss() }
                            .accessibilityIdentifier("miniapps-picker-dismiss")
                    }
                }
            }
            .alert(MiniAppPickerText.string("MiniApps"), isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) {
                Button(MiniAppPickerText.string("OK"), role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    private var availableCatalog: [MiniAppCatalogItem] {
        catalog.filter { item in
            item.accepts(inputs) && (includesDeveloperTools || !item.isDeveloperOnly)
        }
    }

    private var visibleItems: [MiniAppCatalogItem] {
        preferences.orderedItems(availableCatalog).filter {
            query.isEmpty || $0.title(locale: locale).localizedStandardContains(query)
        }
    }

    private var quickItems: [MiniAppCatalogItem] {
        let visible = visibleItems
        let favorites = visible.filter { preferences.favorites.contains($0.id) }
        return favorites.isEmpty ? Array(visible.prefix(6)) : favorites
    }

    private func refresh() async {
        do {
            let snapshot = try await storage.snapshot()
            if let embeddedCatalog { catalog = try await embeddedCatalog() }
            else { catalog = snapshot.items }
            preferences = snapshot.preferences; isLoading = false
        } catch { isLoading = false; report(error) }
    }

    private func launch(_ item: MiniAppCatalogItem) {
        guard !isLaunching else { return }
        isLaunching = true
        Task {
            do {
                let current = try await storage.currentPreferences()
                try authorize()
                // Search displays results. Other tools retain the source's
                // original operation contract, including custom file returns.
                let acceptedOperation: MiniAppOperation = item.actionID == "search" &&
                    item.supportedOperations.contains(.display) ? .display : operation
                let request = MiniAppInvocation(appID: item.id, actionID: item.actionID,
                    source: source, inputs: inputs, operation: acceptedOperation, callbacks: callbacks,
                    opensInNewWindow: current.opensInNewWindow)
                let url = try await storage.enqueue(request)
                isLaunching = false
                do { try authorize() }
                catch {
                    try await storage.cancelUnopened(request)
                    throw error
                }
                if let onInvoke {
                    closeHost {
                        guard !onInvoke(request.id) else { return }
                        Task {
                            do { try await storage.cancelUnopened(request) }
                            catch { onError(error) }
                        }
                    }
                } else {
                    dismiss()
                    onOpen(url)
                }
            } catch { isLaunching = false; report(error) }
        }
    }

    private func open(_ url: URL) {
        do { try authorize() }
        catch { report(error); return }
        if chrome != nil {
            closeHost { onOpen(url) }
        } else {
            dismiss()
            onOpen(url)
        }
    }

    private func change(_ change: MiniAppPickerChange) async throws -> MiniAppPreferences {
        let updated = try await storage.change(change)
        preferences = updated
        return updated
    }

    private func report(_ error: Error) {
        errorMessage = MiniAppPickerText.error(error)
        onError(error)
    }
}


/// Embeds in the caller's NavigationStack. Shares the same catalog editor and
/// preferences with every source app, including the new-window option.
@MainActor
public struct MiniAppPreferencesView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var catalog: [MiniAppCatalogItem] = []
    @State private var preferences = MiniAppPreferences()
    @State private var loading = true
    @State private var errorMessage: String?
    private let storage: MiniAppPickerStorage

    public init(store: MiniAppBridgeStore) { storage = MiniAppPickerStorage(store: store) }

    public var body: some View {
        Group {
            if loading { ProgressView() }
            else {
                MiniAppPickerEditor(catalog: catalog.filter { !$0.isDeveloperOnly }, preferences: $preferences,
                    onLaunch: nil, onChange: change)
            }
        }
        .navigationTitle(MiniAppPickerText.string("MiniApps"))
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
        .alert(MiniAppPickerText.string("MiniApps"), isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button(MiniAppPickerText.string("OK"), role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func refresh() async {
        do {
            let snapshot = try await storage.snapshot()
            catalog = snapshot.items; preferences = snapshot.preferences; loading = false
        } catch { loading = false; errorMessage = MiniAppPickerText.error(error) }
    }

    private func change(_ change: MiniAppPickerChange) async throws -> MiniAppPreferences {
        let updated = try await storage.change(change)
        preferences = updated
        return updated
    }
}

@MainActor
private struct MiniAppPickerEditor: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @State private var nativeEditMode: EditMode = .inactive
    #else
    @State private var editing = false
    #endif
    @Binding var preferences: MiniAppPreferences
    @State private var isSaving = false
    @State private var errorMessage: String?
    let catalog: [MiniAppCatalogItem]
    let hosted: Bool
    let onLaunch: ((MiniAppCatalogItem) -> Void)?
    let onChange: (MiniAppPickerChange) async throws -> MiniAppPreferences

    init(catalog: [MiniAppCatalogItem], preferences: Binding<MiniAppPreferences>,
         onLaunch: ((MiniAppCatalogItem) -> Void)?, hosted: Bool = false,
         onChange: @escaping (MiniAppPickerChange) async throws -> MiniAppPreferences) {
        self.catalog = catalog; _preferences = preferences
        self.onLaunch = onLaunch; self.onChange = onChange
        self.hosted = hosted
    }

    var body: some View {
        #if os(iOS)
        editorList.environment(\.editMode, $nativeEditMode)
            .navigationBarBackButtonHidden(true)
        #else
        editorList
        #endif
    }

    private var editorList: some View {
        List {
            if hosted {
                #if os(iOS)
                EditButton().accessibilityIdentifier("miniapps-editor-edit").disabled(isSaving)
                #endif
            }
            Section(MiniAppPickerText.string("Favorites")) {
                ForEach(favorites) { item in
                    if let onLaunch, !isEditing {
                        Button { onLaunch(item) } label: { row(item) }.buttonStyle(.plain)
                            .accessibilityIdentifier("miniapps-launch-\(item.id)")
                    } else { row(item) }
                }
                .onDelete { offsets in
                    let ids = offsets.map { favorites[$0].id }
                    update(.removeFavorites(ids))
                }
                .onMove { offsets, destination in
                    var draft = preferences
                    // Move the visible favorites while preserving absent installed-app IDs.
                    draft.favorites = favorites.map(\.id)
                    draft.moveFavorites(fromOffsets: offsets, toOffset: destination)
                    update(.order(draft.favorites))
                }
            }
            Section(MiniAppPickerText.string("Suggestions")) {
                ForEach(others) { item in
                    HStack {
                        if isEditing {
                            Button {
                                update(.favorite(item.id, true))
                            } label: {
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(MiniAppPickerText.string("Add to Favorites") + ": " + item.title(locale: locale))
                        }
                        if let onLaunch, !isEditing {
                            Button { onLaunch(item) } label: { row(item) }.buttonStyle(.plain)
                            .accessibilityIdentifier("miniapps-launch-\(item.id)")
                        } else { row(item) }
                        if isEditing {
                            Toggle(MiniAppPickerText.string("Show") + " " + item.title(locale: locale),
                                isOn: Binding(get: { !preferences.hidden.contains(item.id) },
                                              set: { update(.visible(item.id, $0)) }))
                                .labelsHidden()
                                .accessibilityIdentifier("miniapps-visible-\(item.id)")
                        }
                    }
                }
            }
            Section {
                Toggle(MiniAppPickerText.string("Open shared MiniApps in a new window"),
                    isOn: Binding(get: { preferences.opensInNewWindow },
                                  set: { update(.newWindow($0)) }))
                    .accessibilityIdentifier("miniapps-new-window")
            } footer: {
                Text(MiniAppPickerText.string("On devices with multiple windows. Other devices use the current window."))
            }
        }
        .disabled(isSaving)
        .navigationTitle(MiniAppPickerText.string("Apps", as: "Edit list"))
        .toolbar {
            // Match Share > More > Apps: leading dismissal and trailing Edit
            // normally; one trailing Done while editing the native list.
            if !isEditing {
                ToolbarItem(placement: .cancellationAction) {
                    Button(MiniAppPickerText.string("Done")) { dismiss() }
                        .accessibilityIdentifier("miniapps-editor-dismiss")
                        .disabled(isSaving)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                #if os(iOS)
                EditButton().accessibilityIdentifier("miniapps-editor-edit").disabled(isSaving)
                #else
                Button(MiniAppPickerText.string(editing ? "Done" : "Edit")) { editing.toggle() }
                    .accessibilityIdentifier("miniapps-editor-edit")
                #endif
            }
        }
        .alert(MiniAppPickerText.string("MiniApps"), isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button(MiniAppPickerText.string("OK"), role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var isEditing: Bool {
        #if os(iOS)
        nativeEditMode.isEditing
        #else
        editing
        #endif
    }
    private var favorites: [MiniAppCatalogItem] {
        preferences.orderedItems(catalog).filter { preferences.favorites.contains($0.id) }
    }
    private var others: [MiniAppCatalogItem] {
        catalog.filter { !preferences.favorites.contains($0.id) && (isEditing || !preferences.hidden.contains($0.id)) }
    }
    private func row(_ item: MiniAppCatalogItem) -> some View {
        Label {
            VStack(alignment: .leading) {
                Text(item.title(locale: locale))
                if let subtitle = item.subtitle(locale: locale) { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
        } icon: { MiniAppPickerIcon(item: item, size: 30) }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
    private func update(_ change: MiniAppPickerChange) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do { preferences = try await onChange(change) }
            catch { errorMessage = MiniAppPickerText.error(error) }
        }
    }
}

private extension MiniAppCatalogItem {
    var isDeveloperOnly: Bool {
        if developerOnly == true || id.hasPrefix("hanlin.demo.") { return true }
        let identifiers = [id, title] + Array(localizedTitles.values)
        return identifiers.contains {
            let tokenized = $0.lowercased().replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: ".", with: " ")
            return tokenized.contains("python benchmark") || tokenized.contains("runtime benchmark")
        }
    }
}

/// Icons travel as data; consumers need no producer assets or package paths.
@MainActor
private struct MiniAppPickerIcon: View {
    let item: MiniAppCatalogItem
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: item.systemImage).font(.system(size: size * 0.48))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23))
        .accessibilityHidden(true)
    }

    private var image: Image? {
        guard let data = item.iconData else { return nil }
        #if canImport(UIKit)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #elseif canImport(AppKit)
        return NSImage(data: data).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}

private enum MiniAppPickerChange: Sendable {
    case favorite(String, Bool), visible(String, Bool), removeFavorites([String]), order([String]), newWindow(Bool)
    func apply(to preferences: inout MiniAppPreferences) {
        switch self {
        case let .favorite(id, value): preferences.setFavorite(id, value)
        case let .visible(id, value): preferences.setVisible(id, value)
        case let .removeFavorites(ids): preferences.favorites.removeAll { ids.contains($0) }
        case let .order(ids):
            preferences.reorderFavorites(ids)
        case let .newWindow(value): preferences.opensInNewWindow = value
        }
    }
}

private actor MiniAppPickerStorage {
    struct Snapshot: Sendable { let items: [MiniAppCatalogItem]; let preferences: MiniAppPreferences }
    let store: MiniAppBridgeStore
    init(store: MiniAppBridgeStore) { self.store = store }
    func snapshot() throws -> Snapshot { .init(items: try store.loadCatalog(), preferences: try store.preferences()) }
    func currentPreferences() throws -> MiniAppPreferences { try store.preferences() }
    func enqueue(_ request: MiniAppInvocation) throws -> URL { try store.enqueue(request) }
    func cancelUnopened(_ request: MiniAppInvocation) throws {
        try store.complete(.init(requestID: request.id, status: .cancelled))
        try store.acknowledgeResult(id: request.id, sourceAppID: request.source.appID)
    }
    func change(_ change: MiniAppPickerChange) throws -> MiniAppPreferences {
        try store.updatePreferences { change.apply(to: &$0) }
        return try store.preferences()
    }
}

@MainActor
private enum MiniAppPickerText {
    static func error(_ error: Error) -> String {
        guard let bridgeError = error as? MiniAppBridgeError,
              let description = bridgeError.errorDescription else { return error.localizedDescription }
        return string(description)
    }

    /// `hostKey` tells a host apart two places that share one original wording.
    static func string(_ key: String, as hostKey: String? = nil) -> String {
        MiniAppHostText.string(hostKey ?? key, original: NSLocalizedString(key, bundle: .module, comment: ""))
    }
}
#endif
