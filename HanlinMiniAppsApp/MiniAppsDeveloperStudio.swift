import Foundation
import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI
import UIKit
import UniformTypeIdentifiers

nonisolated private func studioText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsStudio", bundle: HanlinLocalization.bundle)
}

struct MiniAppsDeveloperStudio: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(studioText("Projects")) {
                    NavigationLink {
                        MiniAppsStudioLibrary(isCloud: false)
                    } label: { Label(studioText("On this device"), systemImage: "iphone") }
                    .accessibilityIdentifier("miniapps-studio-local-projects")
                    NavigationLink {
                        MiniAppsStudioLibrary(isCloud: true)
                    } label: { Label(studioText("iCloud Drive"), systemImage: "icloud") }
                    .accessibilityIdentifier("miniapps-studio-icloud-projects")
                }
                Section(studioText("Tools")) {
                    NavigationLink {
                        HanlinComponentCatalogView()
                    } label: { Label(hanlin: "Interface catalogue", systemImage: "square.grid.2x2") }
                    .accessibilityIdentifier("miniapps-studio-component-catalogue")
                    NavigationLink {
                        HanlinAppleDeveloperPlaygroundView()
                    } label: { Label(ApplePlaygroundText.value("playground.title"), systemImage: "hammer.circle") }

                    NavigationLink {
                        MiniAppsStudioLogs()
                    } label: { Label(studioText("Live logs"), systemImage: "terminal") }
                    NavigationLink {
                        MiniAppsStudioRecoveredDrafts()
                    } label: { Label(studioText("Recovered drafts"), systemImage: "doc.badge.clock") }
                    Link(destination: URL(string: "https://docs.expo.dev/")!) {
                        Label(studioText("Expo reference"), systemImage: "book")
                    }
                    Link(destination: URL(string: "https://docs.nativescript.org/")!) {
                        Label(studioText("NativeScript reference"), systemImage: "book")
                    }
                }
            }
            .navigationTitle(studioText("Developer Studio"))
            .accessibilityIdentifier("miniapps-studio")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(studioText("Done")) { dismiss() }
                        .accessibilityIdentifier("miniapps-studio-done")
                }
            }
        }
    }
}

private struct MiniAppsStudioLibrary: View {
    let isCloud: Bool
    @State private var load = MiniAppsStudioLibraryLoadState()

    var body: some View {
        Group {
            if let workspace = load.workspace {
                MiniAppsStudioBrowser(workspace: workspace, directory: "", title: studioText(isCloud ? "iCloud Projects" : "My Projects"))
            } else if let error = load.error {
                ContentUnavailableView(studioText("Library unavailable"), systemImage: "folder.badge.questionmark",
                    description: Text(error))
            } else {
                ProgressView(studioText("Opening projects…"))
            }
        }
        .task(id: isCloud) {
            // Keep an already opened workspace and its editor/navigation state.
            guard let request = load.begin() else { return }
            let requestedCloud = isCloud
            do {
                let workspace = try await MiniAppsStudioLibraryLoadState.resolveWorkspace {
                    if requestedCloud {
                        guard let container = FileManager.default.url(forUbiquityContainerIdentifier: "iCloud.com.itorah.chavrusachat") else {
                            throw NSError(domain: "MiniApps.Studio", code: 1,
                                userInfo: [NSLocalizedDescriptionKey:
                                    studioText("iCloud document storage is unavailable for this app on this device. Check iCloud Drive, then reopen this library.")])
                        }
                        return container.appending(path: "Documents/MiniAppsStudio", directoryHint: .isDirectory)
                    }
                    return try RuntimeFileLayout.default.workspace(client: .tools, identifier: "miniapp-studio")
                }
                load.succeed(workspace, for: request)
            } catch is CancellationError {
                load.cancel(request)
            } catch {
                guard !Task.isCancelled else {
                    load.cancel(request)
                    return
                }
                load.fail(error.localizedDescription, for: request)
            }
        }
        .onDisappear { load.cancelCurrentRequest() }
    }
}

private struct MiniAppsStudioBrowser: View {
    let workspace: MiniAppsDeveloperWorkspace
    let directory: String
    let title: String
    @Environment(\.scenePhase) private var scenePhase
    @State private var entries: [MiniAppsDeveloperWorkspace.Entry] = []
    @State private var showsGallery = false
    @State private var showsImport = false
    @State private var showsPathPrompt = false
    @State private var pathText = ""
    @State private var moving: MiniAppsDeveloperWorkspace.Entry?
    @State private var styling: MiniAppsDeveloperWorkspace.Entry?
    @State private var error: String?

    var body: some View {
        List {
            if entries.isEmpty {
                ContentUnavailableView(studioText("No projects yet"), systemImage: "folder",
                    description: Text(studioText("Choose an example from the gallery or import a source project.")))
            }
            ForEach(entries) { entry in
                if entry.isDirectory {
                    NavigationLink {
                        if isProject(entry) {
                            MiniAppsStudioProjectLoader(url: workspace.root.appending(path: entry.path))
                        } else {
                            MiniAppsStudioBrowser(workspace: workspace, directory: entry.path, title: entry.name)
                        }
                    } label: {
                        let defaultSymbol = isProject(entry) ? "curlybraces.square" : "folder"
                        let style = (try? workspace.style(for: entry.path, defaultSymbol: defaultSymbol))
                            ?? .init(symbol: defaultSymbol)
                        Label(entry.name, systemImage: style.symbol)
                            .foregroundStyle(studioColor(style.color))
                    }
                    .contextMenu {
                        Button(studioText("Rename or move"), systemImage: "folder.badge.arrow.forward") {
                            moving = entry; pathText = entry.path; showsPathPrompt = true
                        }
                        Button(studioText("Icon and color"), systemImage: "paintpalette") { styling = entry }
                    }
                } else {
                    Label(entry.name, systemImage: "doc")
                        .contextMenu {
                            Button(studioText("Rename or move")) {
                                moving = entry; pathText = entry.path; showsPathPrompt = true
                            }
                        }
                }
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(studioText("Gallery"), systemImage: "square.grid.2x2") { showsGallery = true }
                        .accessibilityIdentifier("miniapps-studio-open-gallery")
                    Button(studioText("Import source folder"), systemImage: "square.and.arrow.down") { showsImport = true }
                        .accessibilityIdentifier("miniapps-studio-import-source-folder")
                    Button(studioText("New folder"), systemImage: "folder.badge.plus") {
                        moving = nil
                        let folderName = studioText("New Folder")
                        pathText = directory.isEmpty ? folderName : directory + "/" + folderName
                        showsPathPrompt = true
                    }
                    Button(studioText("Refresh"), systemImage: "arrow.clockwise") { refresh() }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel(studioText("Create or import project"))
                .accessibilityIdentifier("miniapps-studio-add")
            }
        }
        .task { refresh() }
        .onChange(of: scenePhase) { _, value in if value == .active { refresh() } }
        .refreshable { refresh() }
        .sheet(isPresented: $showsGallery, onDismiss: refresh) {
            NavigationStack { MiniAppsStudioGallery(workspace: workspace, directory: directory) }
        }
        .sheet(item: $styling, onDismiss: refresh) { entry in
            MiniAppsFolderStyleSheet(workspace: workspace, entry: entry,
                defaultSymbol: isProject(entry) ? "curlybraces.square" : "folder")
        }
        .fileImporter(isPresented: $showsImport, allowedContentTypes: [.folder]) { result in
            do {
                let source = try result.get()
                let accessed = source.startAccessingSecurityScopedResource()
                defer { if accessed { source.stopAccessingSecurityScopedResource() } }
                _ = try workspace.copyProject(from: source,
                    named: source.lastPathComponent + "-" + UUID().uuidString.prefix(8), into: directory)
                refresh()
            } catch {
                let failure = error as NSError
                guard failure.domain != NSCocoaErrorDomain
                    || failure.code != CocoaError.userCancelled.rawValue else { return }
                self.error = error.localizedDescription
            }
        }
        .alert(studioText(moving == nil ? "New folder" : "Rename or move"), isPresented: $showsPathPrompt) {
            TextField(studioText("Path in this library"), text: $pathText)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(studioText("Save")) {
                do {
                    if let moving { try workspace.move(moving.path, to: pathText) }
                    else { try workspace.createFolder(pathText) }
                    refresh()
                } catch { self.error = error.localizedDescription }
            }
            Button(studioText("Cancel"), role: .cancel) {}
        } message: { Text(studioText("Use / to place an item inside a folder. Existing files are kept.")) }
        .alert(studioText("Project unavailable"), isPresented: errorBinding) {
            Button(studioText("OK")) { error = nil }
        } message: { Text(error ?? "") }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }
    private func isProject(_ entry: MiniAppsDeveloperWorkspace.Entry) -> Bool {
        FileManager.default.fileExists(atPath: workspace.root.appending(path: entry.path)
            .appending(path: "hanlin.authoring.json").path)
    }
    private func refresh() {
        do { entries = try workspace.entries(in: directory) }
        catch { self.error = error.localizedDescription }
    }
}

private struct MiniAppsStudioGallery: View {
    let workspace: MiniAppsDeveloperWorkspace
    let directory: String
    @Environment(\.dismiss) private var dismiss
    @State private var sdk: MiniAppsStudioSDK?
    @State private var error: String?
    @State private var imported: String?
    @State private var query = ""
    @State private var selectedEngine = ""
    @State private var isLoading = true

    private var engines: [String] {
        Array(Set(sdk?.examples.map(\.engine) ?? [])).sorted()
    }

    private var examples: [MiniAppsStudioSDK.Example] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (sdk?.examples ?? []).filter { example in
            (selectedEngine.isEmpty || example.engine == selectedEngine)
                && (search.isEmpty || [example.title, example.id, example.engine, example.path]
                    .joined(separator: " ").localizedStandardContains(search))
        }
    }

    var body: some View {
        List {
            if let sdk {
                ForEach(examples) { example in
                    Button {
                        do {
                            let source = try MiniAppsDeveloperWorkspace(root: URL(fileURLWithPath: sdk.sdkRoot))
                                .url(for: example.path)
                            imported = try workspace.copyProject(from: source,
                                named: example.id + "-" + UUID().uuidString.prefix(8), into: directory)
                        } catch { self.error = error.localizedDescription }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(example.title).font(.headline)
                            Text(example.engine).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("miniapps-gallery-" + example.id)
                }
            } else if isLoading {
                ProgressView(studioText("Loading examples…"))
            } else {
                ContentUnavailableView {
                    Label(studioText("Examples unavailable"), systemImage: "square.grid.2x2")
                } description: {
                    Text(studioText("Check the SDK and try again."))
                } actions: {
                    Button(studioText("Try again")) { Task { await loadSDK() } }
                }
            }
        }
        .overlay {
            if sdk != nil && examples.isEmpty {
                ContentUnavailableView(studioText("No matching examples"), systemImage: "magnifyingglass",
                    description: Text(studioText("Try another search or choose a different engine.")))
                    .accessibilityIdentifier("miniapps-gallery-empty")
            }
        }
        .navigationTitle(studioText("Example Gallery"))
        .accessibilityIdentifier("miniapps-example-gallery")
        .searchable(text: $query, prompt: Text(studioText("Search examples")))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Picker(studioText("Engine"), selection: $selectedEngine) {
                    Text(studioText("All engines")).tag("")
                    ForEach(engines, id: \.self) { engine in Text(engine).tag(engine) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("miniapps-gallery-engine")
                .disabled(sdk == nil)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(studioText("Done")) { dismiss() }
                    .accessibilityIdentifier("miniapps-gallery-done")
            }
        }
        .task { await loadSDK() }
        .alert(studioText("Project copied"),
               isPresented: Binding(get: { imported != nil }, set: { if !$0 { imported = nil } })) {
            Button(studioText("Open library")) { dismiss() }
        } message: {
            Text(studioText("Your independent copy is ready to edit, validate and install."))
        }
        .alert(studioText("Project unavailable"),
               isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(studioText("OK")) { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func loadSDK() async {
        guard sdk == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let value = try await MiniAppsStudioSDK.load()
            guard !Task.isCancelled else { return }
            sdk = value
            error = nil
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct MiniAppsFolderStyleSheet: View {
    let workspace: MiniAppsDeveloperWorkspace
    let entry: MiniAppsDeveloperWorkspace.Entry
    let defaultSymbol: String
    @Environment(\.dismiss) private var dismiss
    @State private var symbol = "folder"
    @State private var color = "blue"
    @State private var error: String?
    private let symbols = ["folder", "star.fill", "heart.fill", "book.fill", "briefcase.fill", "hammer.fill", "leaf.fill", "bolt.fill"]
    private let colors = ["blue", "green", "orange", "red", "purple", "pink", "yellow", "gray"]

    var body: some View {
        NavigationStack {
            Form {
                Section(studioText("SF Symbol")) {
                    TextField(studioText("Symbol name"), text: $symbol).textInputAutocapitalization(.never).autocorrectionDisabled()
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(symbols, id: \.self) { value in
                                Button { symbol = value } label: { Image(systemName: value).padding(10) }
                            }
                        }
                    }
                    Label(entry.name, systemImage: symbol).foregroundStyle(studioColor(color))
                }
                Picker(studioText("Color"), selection: $color) {
                    ForEach(colors, id: \.self) { value in
                        Text(studioText(String.LocalizationValue(stringLiteral: value.capitalized))).tag(value)
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(studioText("Folder appearance"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(studioText("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(studioText("Save")) {
                        do {
                            try workspace.setStyle(.init(symbol: symbol, color: color), for: entry.path)
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }.disabled(UIImage(systemName: symbol) == nil)
                }
            }
            .task {
                do {
                    let value = try workspace.style(for: entry.path, defaultSymbol: defaultSymbol)
                    symbol = value.symbol; color = value.color
                } catch { self.error = error.localizedDescription }
            }
        }
    }
}

private func studioColor(_ name: String) -> Color {
    switch name {
    case "green": .green
    case "orange": .orange
    case "red": .red
    case "purple": .purple
    case "pink": .pink
    case "yellow": .yellow
    case "gray": .gray
    default: .blue
    }
}

struct MiniAppsStudioProjectLoader: View {
    let url: URL
    var recoveredDraft: MiniAppsStudioDraft?
    @State private var project: MiniAppsStudioProject?
    @State private var error: String?

    var body: some View {
        Group {
            if let project { MiniAppsStudioProjectView(project: project) }
            else if let error {
                ContentUnavailableView(studioText("Project unavailable"), systemImage: "doc.badge.exclamationmark", description: Text(error))
            } else { ProgressView(studioText("Opening source…")) }
        }
        .task {
            do {
                let model = try MiniAppsStudioProject(project: url)
                if let recoveredDraft { try model.recover(recoveredDraft) }
                project = model
            } catch { self.error = error.localizedDescription }
        }
    }
}

private enum MiniAppsEditorTheme: String, CaseIterable {
    case system, light, dark
    var title: String {
        switch self {
        case .system: studioText("System")
        case .light: studioText("Light")
        case .dark: studioText("Dark")
        }
    }
    var colorScheme: ColorScheme? {
        switch self { case .system: nil; case .light: .light; case .dark: .dark }
    }
}

private struct MiniAppsStudioProjectView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("miniapps.studio.fontName") private var fontName = "Menlo-Regular"
    @AppStorage("miniapps.studio.fontSize") private var fontSize = 15.0
    @AppStorage("miniapps.studio.theme") private var theme = MiniAppsEditorTheme.system.rawValue
    @State private var showsFontPicker = false
    @State private var showsImport = false
    @State private var showsPathPrompt = false
    @State private var newPath = ""
    @State private var movingPath: String?
    @State private var showsDiagnostics = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Menu {
                    ForEach(project.files) { entry in
                        Button(entry.path) { perform { try project.select(entry.path) } }
                    }
                } label: {
                    Label(project.selectedPath ?? studioText("Source files"), systemImage: "doc.text")
                        .lineLimit(1).truncationMode(.middle)
                }
                .accessibilityIdentifier("miniapps-studio-files")
                .disabled(project.isBusy)
                Spacer()
                if project.isDirty { Image(systemName: "circle.fill").font(.system(size: 6)).accessibilityLabel(studioText("Unsaved changes")) }
                if project.isBusy { ProgressView() }
            }.padding(10)
            if project.conflict {
                VStack(alignment: .leading) {
                    Text(studioText("This file changed elsewhere. Your draft is preserved.")).font(.callout)
                    HStack {
                        Button(studioText("Reload file")) { perform { try project.reloadAfterConflict() } }
                        Button(studioText("Save a copy")) { perform { try project.saveConflictCopy() } }
                    }
                }.padding().frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.15))
            }
            MiniAppsCodeEditor(text: Binding(get: { project.text }, set: {
                project.text = $0; project.edited()
            }), selection: $project.selection,
                inspection: project.inspection?.version == project.version ? project.inspection : nil,
                showsSuggestions: project.showsSuggestions,
                fontName: fontName, fontSize: fontSize,
                onApply: { project.apply($0) },
                onDocumentation: { project.selectedCompletion = $0.name })
                .accessibilityIdentifier("miniapps-studio-editor")
                .disabled(project.isBusy)
            if let inspection = project.inspection {
                MiniAppsCodeInspectionView(inspection: inspection)
            }
            HStack {
                if let report = project.report {
                    Button(report.succeeded ? studioText("Validation succeeded") : studioText("Diagnostics: \(report.diagnostics.count)")) { showsDiagnostics = true }
                } else if let count = project.inspection?.diagnostics.count, count > 0 {
                    Button(studioText("Diagnostics: \(count)")) { showsDiagnostics = true }
                } else if let helpError = project.helpError {
                    Text(helpError).lineLimit(2)
                }
                Spacer()
                Text(studioText("Ln \(lineNumber), \(project.engine)")).foregroundStyle(.secondary)
            }.font(.caption).padding(8)
        }
        .navigationTitle(project.workspace.root.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(MiniAppsEditorTheme(rawValue: theme)?.colorScheme)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { Task { await project.validate() } } label: { Image(systemName: "checkmark.circle") }
                    .accessibilityLabel(studioText("Validate source")).disabled(project.isBusy)
                    .accessibilityIdentifier("miniapps-studio-validate")
                Button {
                    Task {
                        if let archive = await project.build() {
                            await HanlinScriptingPlatform.shared.importPackage(from: archive)
                            showsImport = true
                        }
                    }
                } label: { Image(systemName: "play.fill") }
                    .accessibilityLabel(studioText("Build and install")).disabled(project.isBusy)
                    .accessibilityIdentifier("miniapps-studio-build-install")
                Menu {
                    Button(studioText("Save"), systemImage: "square.and.arrow.down") { perform { try project.save() } }
                        .disabled(project.isBusy)
                    Button(studioText("New source file"), systemImage: "doc.badge.plus") { movingPath = nil; newPath = "new.ts"; showsPathPrompt = true }
                        .disabled(project.isBusy)
                    Button(studioText("Rename or move file"), systemImage: "folder.badge.arrow.forward") {
                        movingPath = project.selectedPath; newPath = project.selectedPath ?? ""; showsPathPrompt = true
                    }.disabled(project.isBusy)
                    Button(studioText("Choose font"), systemImage: "textformat") { showsFontPicker = true }
                    Menu(studioText("Font size")) {
                        ForEach([12.0, 15.0, 18.0, 22.0], id: \.self) { size in
                            Button(studioText("\(Int(size)) pt")) { fontSize = size }
                        }
                    }
                    Picker(studioText("Theme"), selection: $theme) {
                        ForEach(MiniAppsEditorTheme.allCases, id: \.rawValue) { value in
                            Text(value.title).tag(value.rawValue)
                        }
                    }
                    Button(studioText("Show suggestions"), systemImage: "text.cursor") { project.showsSuggestions = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(studioText("Editor options"))
                .accessibilityIdentifier("miniapps-studio-editor-options")
            }
        }
        .task(id: "\(project.version):\(project.selection.location):\(project.selectedCompletion ?? "")") {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            await project.inspect()
        }
        .task(id: project.version) {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if !project.conflict && !project.isBusy { perform { try project.save() } }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { perform { try project.save() } } }
        .onDisappear { perform { try project.save() } }
        .sheet(isPresented: $showsFontPicker) { MiniAppsStudioFontPicker(fontName: $fontName) }
        .sheet(isPresented: $showsImport) {
            NavigationStack { ScriptingPackageImportView(platform: .shared) }
        }
        .sheet(isPresented: $showsDiagnostics) { diagnostics }
        .alert(studioText(movingPath == nil ? "New source file" : "Rename or move"), isPresented: $showsPathPrompt) {
            TextField(studioText("Relative path"), text: $newPath).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(studioText("Save")) {
                perform {
                    if movingPath != nil {
                        try project.moveSelectedFile(to: newPath)
                    } else {
                        try project.save()
                        try project.workspace.createFile(newPath)
                        try project.refreshFiles()
                        try project.select(newPath)
                    }
                }
            }
            Button(studioText("Cancel"), role: .cancel) {}
        }
        .alert(studioText("Editor"), isPresented: Binding(get: { project.error != nil }, set: { if !$0 { project.error = nil } })) {
            Button(studioText("OK")) { project.error = nil }
        } message: { Text(project.error ?? "") }
    }

    private var lineNumber: Int {
        let prefix = (project.text as NSString).substring(to: min(project.selection.location, project.text.utf16.count))
        return prefix.reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { project.error = error.localizedDescription }
    }

    private var diagnostics: some View {
        MiniAppsCodeDiagnosticsView(diagnostics: project.report?.diagnostics ?? project.inspection?.diagnostics ?? [])
    }
}


private struct MiniAppsStudioFontPicker: UIViewControllerRepresentable {
    @Binding var fontName: String
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIFontPickerViewController {
        let configuration = UIFontPickerViewController.Configuration()
        configuration.includeFaces = true
        let picker = UIFontPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIFontPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIFontPickerViewControllerDelegate {
        let parent: MiniAppsStudioFontPicker
        init(_ parent: MiniAppsStudioFontPicker) { self.parent = parent }
        func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
            if let descriptor = viewController.selectedFontDescriptor { parent.fontName = UIFont(descriptor: descriptor, size: 15).fontName }
            parent.dismiss()
        }
        func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) { parent.dismiss() }
    }
}

private enum MiniAppsStudioLogReader {
    struct Snapshot: Sendable {
        let files: [URL]
        let selected: URL?
        let text: String
        let isTail: Bool
    }

    nonisolated static func read(root: URL, selectedName: String?) throws -> Snapshot {
        let files = try FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey])
            .filter {
                let values = try $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                return values.isRegularFile == true && values.isSymbolicLink != true
            }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard let selected = files.first(where: { $0.lastPathComponent == selectedName }) ?? files.last else {
            return Snapshot(files: [], selected: nil, text: "", isTail: false)
        }
        let handle = try FileHandle(forReadingFrom: selected)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        let limit: UInt64 = 512 * 1_024
        let start = size > limit ? size - limit : 0
        try handle.seek(toOffset: start)
        let bytes = try handle.read(upToCount: Int(limit)) ?? Data()
        var text = String(decoding: bytes, as: UTF8.self)
        if start > 0, let newline = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: newline)...])
        }
        return Snapshot(files: files, selected: selected, text: text, isTail: start > 0)
    }
}

private struct MiniAppsStudioLogs: View {
    @State private var output = ""
    @State private var search = ""
    @State private var files: [URL] = []
    @State private var selectedName: String?
    @State private var selectedFile: URL?
    @State private var isTail = false
    private var visible: String {
        search.isEmpty ? output : output.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.localizedStandardContains(search) }.joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            if isTail {
                Text(studioText("Showing and searching the most recent 512 KB. Export the file to read the complete log."))
                    .font(.caption).foregroundStyle(.secondary).padding(8)
            }
            ScrollView {
                Text(visible.isEmpty ? studioText("No matching log messages") : visible)
                    .font(.caption.monospaced()).frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled).padding()
            }
        }
        .navigationTitle(studioText("Live logs"))
        .searchable(text: $search, prompt: Text(studioText("Find messages")))
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    ForEach(files, id: \.path) { file in
                        Button(file.lastPathComponent) { selectedName = file.lastPathComponent }
                    }
                } label: { Label(selectedName ?? studioText("Choose log"), systemImage: "doc.text") }
                if let selectedFile {
                    ShareLink(item: selectedFile) { Label(studioText("Export complete log"), systemImage: "square.and.arrow.up") }
                }
            }
        }
        .task(id: selectedName) {
            let root = RuntimeFileLayout.default.logs
            while !Task.isCancelled {
                let requested = selectedName
                do {
                    let snapshot = try await Task.detached(priority: .utility) {
                        try MiniAppsStudioLogReader.read(root: root, selectedName: requested)
                    }.value
                    guard !Task.isCancelled else { return }
                    files = snapshot.files
                    selectedFile = snapshot.selected
                    output = snapshot.text
                    isTail = snapshot.isTail
                } catch {
                    guard !Task.isCancelled else { return }
                    output = error.localizedDescription
                }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }
}
