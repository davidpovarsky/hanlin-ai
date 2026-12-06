import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers
import PhotosUI
import HanlinChatPresentation
import HanlinPresentationKit
import HanlinChatUI
import HanlinPlatformContracts

private struct LabMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    var text: String
    var selections: [LabPluginSelection] = []
    var selectedConfigurations: [HanlinCapabilityAttachment] = []
    var attachmentNames: [String] = []
    var responseStartedAt: Date? = nil
}

/// Deliberately offline, deterministic fixture. All visible chat chrome is
/// the original Hanlin SDK; this host only owns transcript, draft and replies.
@MainActor @Observable
private final class LabSession {
    let draft = HanlinComposerDraft()
    let plugins = LabPluginStore()
    var images: [LabImageAttachment] = []
    var files: [LabFileAttachment] = []
    private(set) var draftGeneration = UUID()
    var activeCount: Int { images.count + files.count + plugins.selected.count + plugins.modeCount }

    func removeImage(_ id: UUID) { images.removeAll { $0.id == id } }
    func removeFile(_ id: UUID) {
        if let file = files.first(where: { $0.id == id }) { file.retire() }
        files.removeAll { $0.id == id }
    }
    func clearMedia() {
        draftGeneration = UUID()
        images.removeAll()
        files.forEach { $0.retire() }
        files.removeAll()
    }
    func addImage(_ image: UIImage) {
        guard images.count < 5 else { return }
        images.append(.init(image: image))
    }

    #if targetEnvironment(simulator)
    func loadDrawerFixture() {
        guard ProcessInfo.processInfo.arguments.contains("-LabDrawerFixture"),
              images.isEmpty, files.isEmpty, plugins.selected.isEmpty else { return }
        let colors = [UIColor.systemTeal, UIColor.systemIndigo]
        for (index, color) in colors.enumerated() {
            let rendered = UIGraphicsImageRenderer(size: CGSize(width: 280, height: 220)).image { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 280, height: 220))
                UIColor.white.withAlphaComponent(0.7).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 175, y: 20, width: 58, height: 58))
                UIColor.black.withAlphaComponent(0.17).setFill()
                context.fill(CGRect(x: 0, y: 128, width: 280, height: 92))
                let text = "Sample " + String(index + 1)
                text.draw(at: CGPoint(x: 22, y: 156), withAttributes: [.font: UIFont.systemFont(ofSize: 25, weight: .semibold), .foregroundColor: UIColor.white])
            }
            addImage(rendered)
        }
        let id = UUID()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("Report.pdf")
            let bounds = CGRect(x: 0, y: 0, width: 400, height: 540)
            let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
                context.beginPage()
                "Hanlin • local preview".draw(at: CGPoint(x: 32, y: 32), withAttributes: [.font: UIFont.systemFont(ofSize: 22, weight: .semibold)])
            }
            try data.write(to: url)
            files.append(.init(id: id, url: url, name: "Report.pdf", directory: folder))
        } catch { try? FileManager.default.removeItem(at: folder) }
        if let plugin = plugins.catalog.first(where: { $0.id == "sentinel" }),
           let skill = plugin.components.first(where: { $0.id == "cleanup" }) {
            _ = plugins.toggle(plugin, skill)
        }
        plugins.searchEnabled = true
        plugins.thinkingEnabled = true
        plugins.creationEnabled = true
        plugins.temperature = 0.9
    }
    #endif
    var messages: [LabMessage] = [
        .init(isUser: false, text: "שלום! איך אפשר לעזור?")
    ]
    var isStreaming = false
    var responseMotion = HanlinResponseMotion(
        thinking: HanlinThinkingAnimation(rawValue: UserDefaults.standard.string(forKey: "lab.responseMotion.thinking") ?? "") ?? .original,
        streaming: HanlinStreamingAnimation(rawValue: UserDefaults.standard.string(forKey: "lab.responseMotion.streaming") ?? "") ?? .original
    ) {
        didSet {
            UserDefaults.standard.set(responseMotion.thinking.rawValue, forKey: "lab.responseMotion.thinking")
            UserDefaults.standard.set(responseMotion.streaming.rawValue, forKey: "lab.responseMotion.streaming")
        }
    }
    private var streamTask: Task<Void, Never>?

    func sendDraft() { send(draft.text) }
    func send(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !isStreaming else { return }
        let chosen = plugins.selected
        let configurations = plugins.attachments
        let names = images.indices.map { "Photo " + String($0 + 1) } + files.map { $0.name }
        draft.text = ""
        plugins.clear()
        clearMedia()
        messages.append(.init(isUser: true, text: value, selections: chosen,
                              selectedConfigurations: configurations, attachmentNames: names))
        messages.append(.init(isUser: false, text: "", responseStartedAt: .now))
        let responseID = messages[messages.count - 1].id
        isStreaming = true
        streamTask = Task { @MainActor [weak self] in
            let names = chosen.map { $0.title + " — " + $0.mode(true) }.joined(separator: "\n- ")
            let answer = chosen.isEmpty
                ? "זוהי תשובת הדגמה מקומית של Hanlin SDK. אפשר לבחור Plugin, Skill או כלי באמצעות הכפתור בתחתית הצ׳אט או באמצעות @."
                : "### היכולות שצירפת\n\n- " + names + "\n\nהבחירה נשמרה בהודעה. זוהי הדגמת ממשק בלבד; לא הופעלו כלים או חיבורים חיצוניים."
            if self?.responseMotion.thinking == .dotOrb {
                try? await Task.sleep(for: .milliseconds(1800))
                guard !Task.isCancelled else { return }
            }
            for part in answer.split(separator: " ", omittingEmptySubsequences: false) {
                guard !Task.isCancelled, let self,
                      let index = self.messages.firstIndex(where: { $0.id == responseID }) else { return }
                self.messages[index].text += part + " "
                try? await Task.sleep(for: .milliseconds(45))
            }
            self?.isStreaming = false
            self?.streamTask = nil
        }
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
    }
}

private enum LabModes: String, CaseIterable, Identifiable {
    case both, sheet, inspector
    var id: String { rawValue }
    var title: String {
        switch self {
        case .both: "שני המצבים"
        case .sheet: "Sheet בלבד"
        case .inspector: "Inspector בלבד"
        }
    }
    var modes: Set<HanlinChatPresentationMode> {
        switch self {
        case .both: [.sheet, .inspector]
        case .sheet: [.sheet]
        case .inspector: [.inspector]
        }
    }
}

@main
struct HanlinLauncherLabApp: App {
    var body: some Scene {
        WindowGroup { LabExperimentRoot() }
    }
}

@MainActor
private struct LabReader: View {
    @State private var session = LabSession()
    @State private var presentation = HanlinChatPresentationController()
    @State private var style = HanlinLauncherStyle.toolbarCapsule
    @State private var modes = LabModes.both
    @State private var initialMode = HanlinChatPresentationMode.sheet
    @State private var zoom = false
    @State private var page = 1
    @State private var hebrew = true
    @Namespace private var launcherNamespace

    private var labels: HanlinLauncherLabels {
        hebrew ? .init(title: "Hanlin", ask: "שאל את Hanlin", placeholder: "מה תרצה לשאול?",
                       send: "שלח", close: "סגור", sheet: "חזור לחלונית", inspector: "פתח כחלונית צד") : .init()
    }
    private var transition: HanlinLauncherTransition? {
        zoom ? .init(namespace: launcherNamespace) : nil
    }
    private var draft: Binding<String> {
        Binding(get: { session.draft.text }, set: { session.draft.text = $0 })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("מעבדת Hanlin").font(.largeTitle.bold())
                        Text("שלוש כניסות Liquid Glass • חלונית מערכת ו־Inspector")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Picker("סגנון כניסה", selection: $style) {
                            Text("סרגל כלים").tag(HanlinLauncherStyle.toolbarCapsule)
                            Text("קפסולה צפה").tag(HanlinLauncherStyle.floatingCapsule)
                            Text("שאלה מהירה").tag(HanlinLauncherStyle.quickComposer)
                        }
                        .pickerStyle(.segmented)
                        .disabled(presentation.isPresented)
                        Picker("מצבי הצגה", selection: $modes) {
                            ForEach(LabModes.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .disabled(presentation.isPresented)
                        if modes == .both {
                            Picker("פתיחה ראשונית", selection: $initialMode) {
                                Text("Sheet").tag(HanlinChatPresentationMode.sheet)
                                Text("Inspector").tag(HanlinChatPresentationMode.inspector)
                            }
                            .pickerStyle(.segmented)
                            .disabled(presentation.isPresented)
                        }
                        Toggle("מעבר Zoom מערכתי (ניסוי)", isOn: $zoom)
                            .disabled(presentation.isPresented)
                        Toggle("עברית ו־RTL", isOn: $hebrew)
                        Text("הדגמה מקומית, ללא חיבור לספק מודלים.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))

                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ספר הלימוד").font(.title.bold())
                            Text("פרק \(page)").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { page += 1 } label: { Label("הבא", systemImage: "arrow.left") }
                            .buttonStyle(.glass)
                    }
                    ForEach(0..<10) { i in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(["לימוד ועיון", "מקור והסבר", "הרחבה ומחשבה"][i % 3])
                                .font(.headline)
                            Text("הטקסט נשאר פעיל גם כאשר עוזר הלימוד פתוח. אפשר לגלול, לעבור לפרק הבא, לשאול שאלה או להצמיד את Hanlin לצד הספר. החלפת צורת ההצגה אינה יוצרת שיחה חדשה.")
                                .font(.title3).lineSpacing(7)
                        }
                    }
                }
                .padding(24)
                .padding(.bottom, 100)
                .frame(maxWidth: 880)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Hanlin SDK")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if style == .toolbarCapsule {
                    ToolbarItem(placement: .topBarTrailing) {
                        launcher
                    }
                    .sharedBackgroundVisibility(
                        presentation.state.launcherIsVisible(usesZoom: zoom) ? .automatic : .hidden
                    )
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if style != .toolbarCapsule {
                    launcher
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                }
            }
        }
        .hanlinChatPresentation(controller: presentation, labels: labels, transition: transition) { _ in
            LabChat(session: session, labels: labels)
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
        .onChange(of: modes) { _, _ in reconfigure() }
        .onChange(of: initialMode) { _, _ in reconfigure() }
    }

    private var launcher: some View {
        HanlinLauncher(style: style, controller: presentation, draft: draft,
                       labels: labels, transition: transition, onQuickSubmit: session.send)
    }

    private func reconfigure() {
        presentation.configure(.init(modes: modes.modes, initialMode: initialMode,
                                     sheetAppearance: .clearGlass, placement: .leading))
    }
}

@MainActor
private struct LabExperimentRoot: View {
    @State private var session = LabSession()
    @State private var hebrew = true
    @State private var showsLauncherLab = false
    @State private var showsPluginCenter = false
    @State private var showsMotionLab = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var compactColumn: NavigationSplitViewColumn = .detail

    private var labels: HanlinLauncherLabels {
        hebrew ? .init(title: "Hanlin", ask: "שאל את Hanlin", placeholder: "אפשר לשאול כל שאלה",
                       send: "שלח", close: "סגור", sheet: "חלונית", inspector: "חלונית צד") : .init()
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            List {
                Section {
                    Button {
                        compactColumn = .detail
                        session.stop()
                        session.draft.text = ""
                        session.plugins.clear()
                        session.clearMedia()
                        session.plugins.resetModes()
                        session.messages = [.init(isUser: false, text: hebrew ? "שלום! איך אפשר לעזור?" : "Hi! How can I help?")]
                    } label: { Label(hebrew ? "צ׳אט חדש" : "New chat", systemImage: "square.and.pencil") }
                    .accessibilityIdentifier("lab-new-chat")
                    Label(hebrew ? "השיחה הנוכחית" : "Current chat", systemImage: "bubble.left")
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button { showsPluginCenter = true } label: {
                        Label("Plugin Center", systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("lab-plugin-center")
                    Button { showsLauncherLab = true } label: {
                        Label(hebrew ? "מעבדת חלוניות" : "Launcher lab", systemImage: "rectangle.on.rectangle")
                    }
                    Button { showsMotionLab = true } label: {
                        Label(hebrew ? "מעבדת אנימציות ותשובות" : "Response animation lab", systemImage: "sparkles.rectangle.stack")
                    }
                    .accessibilityIdentifier("lab-response-motion")
                    Picker(hebrew ? "חשיבה" : "Thinking", selection: Binding(get: { session.responseMotion.thinking }, set: { session.responseMotion.thinking = $0 })) {
                        Text("Hanlin Original").tag(HanlinThinkingAnimation.original)
                        Text("Dot Orb").tag(HanlinThinkingAnimation.dotOrb)
                    }
                    Picker(hebrew ? "סטרימינג" : "Streaming", selection: Binding(get: { session.responseMotion.streaming }, set: { session.responseMotion.streaming = $0 })) {
                        Text("Hanlin Original").tag(HanlinStreamingAnimation.original)
                        Text("Word reveal").tag(HanlinStreamingAnimation.wordReveal)
                    }
                    Toggle(hebrew ? "עברית ו־RTL" : "Hebrew / RTL", isOn: $hebrew)
                }
                Section {
                    Text(hebrew ? "סביבת ניסוי של Hanlin SDK. נתוני דוגמה בלבד." : "Hanlin SDK experiment. Local sample data only.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Hanlin")
            .navigationSplitViewColumnWidth(min: 230, ideal: 275, max: 340)
        } detail: {
            LabChat(session: session, labels: labels)
                .navigationTitle(hebrew ? "צ׳אט חדש" : "New chat")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showsPluginCenter = true } label: {
                            Label("Plugins", systemImage: "square.grid.2x2")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel("Plugin Center")
                        .accessibilityIdentifier("lab-top-plugin-center")
                    }
                }
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
        .hanlinResponseMotion(session.responseMotion)
        .sheet(isPresented: $showsMotionLab) {
            LabResponseMotionView(selection: Binding(get: { session.responseMotion }, set: { session.responseMotion = $0 }), hebrew: hebrew)
        }
        .task {
            #if targetEnvironment(simulator)
            session.loadDrawerFixture()
            #endif
        }
        .fullScreenCover(isPresented: $showsPluginCenter) {
            LabPluginLibrary(store: session.plugins, hebrew: hebrew)
        }
        .sheet(isPresented: $showsLauncherLab) {
            NavigationStack {
                LabReader()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(hebrew ? "סיום" : "Done") { showsLauncherLab = false }
                        }
                    }
            }
        }
    }
}

@MainActor
private struct LabChat: View {
    let session: LabSession
    let labels: HanlinLauncherLabels
    @Environment(\.layoutDirection) private var direction
    @State private var isExpanded = false
    @State private var activePage: String?
    @State private var editorHeight: CGFloat = 38
    @State private var toolbarHeight: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pickerQuery = ""
    @State private var pluginFilter: LabPluginKind?
    @State private var focusedPlugin: LabPlugin?
    @State private var query: HanlinComposerCapabilityQuery?
    @State private var selectionRequest: NativeMultilineTextEditor.SelectionRequest?
    @State private var showsFiles = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showsPhotoPicker = false
    @State private var attachmentPreview: LabAttachmentPreview?
    @State private var attachmentError: String?
    @State private var drawerNaturalHeight: CGFloat = 0
    @State private var drawerManualHeight: CGFloat?
    @State private var measuredChromeHeight: CGFloat = 0
    @State private var editingAttachmentID: UUID?
    @State private var showsCamera = false
    @State private var cameraUnavailable = false

    private var hebrew: Bool { direction == .rightToLeft }
    private var draft: Binding<String> {
        Binding(get: { session.draft.text }, set: { session.draft.text = $0 })
    }

    private var accessoryHeight: CGFloat {
        query != nil && !isExpanded ? 46 : 0
    }

    private var naturalEstimate: CGFloat {
        LabDrawerGeometry.handle + 6 + (session.images.isEmpty ? 0 : 92)
        + (session.files.isEmpty ? 0 : 50)
        + (session.plugins.selected.isEmpty ? 0 : 46)
        + ([session.plugins.searchEnabled, session.plugins.thinkingEnabled, session.plugins.creationEnabled].contains(true) ? 42 : 0)
        + (session.plugins.parametersChanged ? 38 : 0)
    }

    private func openPlugins(_ search: String = "", kind: LabPluginKind? = nil) {
        pickerQuery = search
        pluginFilter = kind
        focusedPlugin = nil
        editingAttachmentID = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) {
            activePage = "plugins"
            isExpanded = true
        }
    }

    private func closePanel() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84)) {
            isExpanded = false
            activePage = nil
        }
        editingAttachmentID = nil
    }

    private func editAttachment(_ attachment: HanlinCapabilityAttachment) {
        guard session.plugins.selection(for: attachment) != nil else { return }
        editingAttachmentID = attachment.id
        openMode("selection")
    }

    private var editedAttachment: HanlinCapabilityAttachment? {
        session.plugins.attachments.first { $0.id == editingAttachmentID }
    }

    @ViewBuilder private var selectionConfiguration: some View {
        if let attachment = editedAttachment, let selection = session.plugins.selection(for: attachment) {
            HanlinCapabilityConfigurationView(capability: selection.descriptor,
                attachment: Binding(get: { session.plugins.attachments.first { $0.id == attachment.id } ?? attachment },
                                    set: { session.plugins.updateAttachment($0) }),
                onDone: closePanel)
                .id(attachment.id)
            if selection.component?.kind == .skill, let dependencies = selection.component?.dependencies, !dependencies.isEmpty {
                Text(hebrew ? "תלויות" : "Dependencies").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(dependencies, id: \.self) { Label($0, systemImage: "link").font(.caption) }
            }
            Text(hebrew ? "הגדרות מקומיות להדגמה בלבד" : "Local demonstration configuration").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func openPhotos() {
        closePanel()
        guard session.images.count < 5 else { return }
        showsPhotoPicker = true
    }

    private func openCamera() {
        closePanel()
        guard session.images.count < 5 else { return }
        if UIImagePickerController.isSourceTypeAvailable(.camera) { showsCamera = true }
        else { cameraUnavailable = true }
    }

    private func send() {
        if session.isStreaming { session.stop() }
        else {
            session.sendDraft()
            query = nil
            closePanel()
        }
    }

    private func openMode(_ page: String) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) {
            activePage = page
            isExpanded = true
        }
    }

    private func pageTitle(_ page: String?) -> String {
        switch page {
        case "plugins": focusedPlugin?.title ?? "Plugins"
        case "selection": editedAttachment?.title ?? "Plugins"
        case "search": hebrew ? "חיפוש" : "Search"
        case "thinking": hebrew ? "חשיבה" : "Thinking"
        case "creation": hebrew ? "יצירה" : "Creation"
        case "parameters": hebrew ? "פרמטרים של המודל" : "Model parameters"
        default: hebrew ? "מרכז פעולות" : "Action center"
        }
    }

    private var pluginHub: some View {
        Button { openPlugins(query?.query ?? "") } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(HanlinTypography.title2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Plugins").font(HanlinTypography.headline)
                        Text(hebrew ? "כלים, Skills, יישומים וסוכנים" : "Tools, skills, apps and agents")
                            .font(HanlinTypography.caption).foregroundStyle(.white.opacity(0.88))
                    }
                    Spacer(minLength: 4)
                    if !session.plugins.selected.isEmpty {
                        Label("\(session.plugins.selected.count)", systemImage: "checkmark.circle.fill")
                            .font(HanlinTypography.caption)
                    }
                    Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                }
                HStack(spacing: 8) {
                    ForEach(Array(session.plugins.catalog.filter { session.plugins.isInstalled($0) }.prefix(5))) { plugin in
                        LabPluginIcon(plugin: plugin, size: 30)
                            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 9))
                    }
                    Spacer()
                    Text(hebrew ? "בחר יכולת" : "Choose capability").font(HanlinTypography.caption2)
                }
            }
            .foregroundStyle(.white)
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HanlinMorphStyle.blue, in: RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius))
            .overlay { RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius).strokeBorder(HanlinMorphStyle.azure.opacity(0.58), lineWidth: 1).allowsHitTesting(false) }
            .contentShape(Rectangle())
        }
        .buttonStyle(LabSolidPressStyle())
        .accessibilityIdentifier("inline-plugins-home")
    }

    private var capabilityTiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: HanlinMorphStyle.cardSpacing), count: 3),
                  spacing: HanlinMorphStyle.cardSpacing) {
            LabActionTile(title: hebrew ? "חיפוש" : "Search", subtitle: hebrew ? "אינטרנט וידע" : "Web and knowledge", symbol: "magnifyingglass", enabled: session.plugins.searchEnabled) { openMode("search") }
                .accessibilityIdentifier("lab-tile-search")
            LabActionTile(title: hebrew ? "חשיבה" : "Thinking", subtitle: hebrew ? "חשיבה ותכנון" : "Reason and plan", symbol: "brain.head.profile", enabled: session.plugins.thinkingEnabled) { openMode("thinking") }
                .accessibilityIdentifier("lab-tile-thinking")
            LabActionTile(title: hebrew ? "יצירה" : "Creation", subtitle: hebrew ? "תמונה ושמע" : "Image and audio", symbol: "paintbrush.fill", enabled: session.plugins.creationEnabled) { openMode("creation") }
                .accessibilityIdentifier("lab-tile-creation")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-original-style-capability-grid")
    }

    private var actionHome: some View {
        VStack(alignment: .leading, spacing: HanlinMorphStyle.panelContentSpacing) {
            Text(hebrew ? "הוספת תוכן" : "Add content")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 9) {
                Button(action: openCamera) {
                    LabAttachmentTileLabel(title: hebrew ? "מצלמה" : "Camera", icon: "camera.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.images.count >= 5)
                .accessibilityIdentifier("lab-attach-camera")
                Button(action: openPhotos) {
                    LabAttachmentTileLabel(title: hebrew ? "תמונות" : "Photos", icon: "photo.on.rectangle")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.images.count >= 5)
                .accessibilityIdentifier("lab-attach-photos")
                Button {
                    closePanel()
                    showsFiles = true
                } label: {
                    LabAttachmentTileLabel(title: hebrew ? "קבצים" : "Files", icon: "doc.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.files.count >= 5)
                .accessibilityIdentifier("lab-attach-files")
            }
            Text(hebrew ? "הרחבות ויכולות" : "Extensions and capabilities")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            pluginHub
            Text(hebrew ? "יכולות המודל" : "Model capabilities")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            capabilityTiles
            Button { openMode("parameters") } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(HanlinMorphStyle.azure)
                    Text(hebrew ? "הגדרות המודל" : "Model parameters").font(HanlinTypography.subheadline.weight(.medium))
                    Spacer()
                    if session.plugins.parametersChanged { Image(systemName: "checkmark.circle.fill").foregroundStyle(HanlinMorphStyle.azure) }
                    Image(systemName: "chevron.forward").foregroundStyle(.secondary).font(.caption)
                }
                .foregroundStyle(.primary)
                .padding(12)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 13))
                .contentShape(Rectangle())
            }
            .buttonStyle(LabSolidPressStyle())
            .accessibilityIdentifier("lab-tile-parameters")
        }
    }

    var body: some View {
        GeometryReader { geo in
            let inputHeight = max(44, editorHeight) + 16 + accessoryHeight
            let showDrawer = session.activeCount > 0 && !isExpanded && LabDrawerGeometry.maximum(geo.size.height, input: inputHeight) >= LabDrawerGeometry.handle
            let drawerHeight = showDrawer ? LabDrawerGeometry.height(available: geo.size.height, input: inputHeight,
                natural: drawerNaturalHeight > 0 ? drawerNaturalHeight : naturalEstimate, manual: drawerManualHeight) : 0
            HanlinChatView(shell: .init(id: "hanlin.standard", title: "Hanlin"),
                           showsComposerBackdrop: false) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(session.messages) { message in
                            LabMessageRow(message: message, session: session,
                                          containerWidth: max(160, geo.size.width - 32))
                        }
                        if session.isStreaming {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.mini)
                                Text(hebrew ? "מנסח תשובה…" : "Writing…").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, max(inputHeight + drawerHeight + 34, measuredChromeHeight + 8))
                    .frame(maxWidth: 820)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
            } composer: {
                VStack(spacing: 0) {
                    HanlinMorphComposer(
                        isExpanded: $isExpanded, activePage: $activePage,
                        availableHeight: geo.size.height, accessoryHeight: 0,
                        inputHeight: inputHeight,
                        title: pageTitle,
                        subtitle: { page in
                            page == "plugins" ? (hebrew ? "בחר יכולת לשיחה" : "Choose a capability for this message") :
                            (page == nil ? (hebrew ? "בחר יכולת והמשך בשיחה" : "Choose a capability and continue") : "")
                        },
                        backIdentifier: { _ in "lab-composer-back" },
                        onOpen: {
                            pickerQuery = ""
                            pluginFilter = nil
                            focusedPlugin = nil
                            editingAttachmentID = nil
                        }, onBackgroundTap: {}, onToolbarHeightChange: { toolbarHeight = $0 },
                        activeDrawer: showDrawer ? HanlinOrganizerDrawer(height: drawerHeight) {
                            LabActiveDrawerViewport(hebrew: hebrew, available: geo.size.height, inputHeight: inputHeight,
                                count: session.activeCount, estimatedNatural: naturalEstimate,
                                naturalHeight: $drawerNaturalHeight, manualHeight: $drawerManualHeight) {
                                LabActiveDrawerContent(hebrew: hebrew, images: session.images, files: session.files,
                                    store: session.plugins, width: max(0, geo.size.width - 48),
                                    onPreview: { attachmentPreview = $0 },
                                    removeImage: session.removeImage, removeFile: session.removeFile,
                                    addPhoto: openPhotos, addCamera: openCamera,
                                    editCapability: editAttachment, editMode: openMode)
                            }
                        } : nil
                    ) {
                        actionHome
                    } detail: { page in
                        if page == "plugins" {
                            LabBubblePluginPicker(store: session.plugins, hebrew: hebrew,
                                search: $pickerQuery, filter: $pluginFilter,
                                focusedPlugin: $focusedPlugin,
                                onSelection: consumeQuery, onClose: closePanel)
                        } else if page == "selection" {
                            selectionConfiguration
                        } else {
                            LabModePanel(store: session.plugins, page: page, hebrew: hebrew)
                        }
                    } input: {
                        VStack(alignment: .leading, spacing: 2) {
                            if let query, !isExpanded { suggestions(query) }
                            HStack(alignment: .bottom, spacing: 7) {
                                NativeMultilineTextEditor(
                                    text: draft, textHeight: $editorHeight,
                                    placeholderText: labels.placeholder, minHeight: 38,
                                    maxHeight: 110, onSendMessage: send,
                                    readCurrentTextState: { session.draft.snapshot },
                                    onCapabilityQueryChange: { query = $0 },
                                    selectionRequest: selectionRequest)
                                    .frame(height: max(38, editorHeight))
                                    .frame(maxWidth: .infinity)
                                Button(action: send) {
                                    Image(systemName: session.isStreaming ? "stop.fill" : "arrow.up")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                        .background(HanlinMorphStyle.azure, in: Circle())
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(LabSolidPressStyle())
                                .opacity(!session.isStreaming && session.draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.38 : 1)
                                .disabled(!session.isStreaming && session.draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .accessibilityLabel(labels.send)
                                .accessibilityIdentifier("lab-send")
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                }
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { value in
                    if value.isFinite && abs(value - measuredChromeHeight) > 1 { measuredChromeHeight = value }
                }
            }
        }
        .onChange(of: session.activeCount) { old, new in
            if old == 0 || new == 0 {
                drawerNaturalHeight = 0
                drawerManualHeight = nil
            }
        }
        .onChange(of: session.draftGeneration) { _, _ in
            drawerNaturalHeight = 0
            drawerManualHeight = nil
            editingAttachmentID = nil
        }
        .fullScreenCover(isPresented: $showsCamera) {
            LabCameraPicker { captured in
                showsCamera = false
                if let captured { session.addImage(captured) }
            }.ignoresSafeArea()
        }
        .alert(hebrew ? "מצלמה לא זמינה" : "Camera unavailable", isPresented: $cameraUnavailable) {
            Button(hebrew ? "אישור" : "OK", role: .cancel) {}
        } message: {
            Text(hebrew ? "אין מצלמה זמינה בסביבת ההדגמה הזו." : "No camera is available in this environment.")
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photos,
                      maxSelectionCount: max(1, 5 - session.images.count), matching: .images)
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                for url in urls.prefix(max(0, 5 - session.files.count)) {
                    do { session.files.append(try LabFileAttachment.localCopy(url)) }
                    catch { attachmentError = error.localizedDescription }
                }
            case .failure(let error): attachmentError = error.localizedDescription
            }
        }
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            let generation = session.draftGeneration
            photos = []
            Task { @MainActor in
                for item in items {
                    guard session.draftGeneration == generation, session.images.count < 5 else { break }
                    do {
                        if let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                           session.draftGeneration == generation {
                            session.addImage(image)
                        }
                    } catch { attachmentError = error.localizedDescription }
                }
            }
        }
        .sheet(item: $attachmentPreview) { preview in
            switch preview {
            case .image(let item): LabImageViewer(image: item.image, hebrew: hebrew)
            case .file(let file): LabQuickLook(file: file.url)
            }
        }
        .alert(hebrew ? "לא ניתן לצרף קובץ" : "Could not attach item",
               isPresented: Binding(get: { attachmentError != nil }, set: { if !$0 { attachmentError = nil } })) {
            Button(hebrew ? "אישור" : "OK", role: .cancel) { attachmentError = nil }
        } message: { Text(attachmentError ?? "") }
    }

    private func consumeQuery() {
        guard let query, let result = query.replacingToken(in: session.draft.text) else { return }
        session.draft.text = result
        selectionRequest = .init(text: result, range: query.selectionAfterReplacing(), ownerID: session.draft.snapshot.ownerID)
        self.query = nil
    }

    private func suggestions(_ query: HanlinComposerCapabilityQuery) -> some View {
        let plugins = session.plugins.matches(query.query, installedOnly: true).filter { session.plugins.isAvailable($0) }
        let matches: [LabPluginSelection] = plugins.flatMap { plugin -> [LabPluginSelection] in
            if query.query.isEmpty { return [.init(plugin: plugin, component: nil)] }
            var results: [LabPluginSelection] = []
            if plugin.title.localizedCaseInsensitiveContains(query.query) {
                results.append(.init(plugin: plugin, component: nil))
            }
            results += plugin.components.filter {
                [$0.title, $0.english, $0.hebrew].contains { $0.localizedCaseInsensitiveContains(query.query) }
            }.map { .init(plugin: plugin, component: $0) }
            return results
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(matches.prefix(4))) { item in
                    Button {
                        if !session.plugins.contains(item.plugin, item.component) {
                            _ = session.plugins.toggle(item.plugin, item.component)
                        }
                        consumeQuery()
                    } label: {
                        HStack(spacing: 6) {
                            LabPluginIcon(plugin: item.plugin, size: 26)
                            Text(item.title).font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 9).frame(height: 34)
                        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(LabSolidPressStyle())
                }
                Button {
                    openPlugins(query.query)
                } label: {
                    Label(hebrew ? "כל היכולות" : "All capabilities", systemImage: "magnifyingglass").font(.caption)
                        .padding(.horizontal, 10).frame(height: 34)
                        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                }
                .buttonStyle(LabSolidPressStyle())
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
        }
        .frame(height: 44)
        .accessibilityIdentifier("plugin-mention-suggestions")
    }
}


/// A real SDK consumer: menu/preview/action/selection UI all comes from shared
/// products. This fixture supplies only the operations its host actually owns.
@MainActor
private struct LabMessageRow: View {
    let message: LabMessage
    let session: LabSession
    let containerWidth: CGFloat
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isCopied = false
    @State private var isSelecting = false
    @State private var selectAll = false
    @State private var selectedText: String?

    private var actions: HanlinMessageActions {
        .init(copy: {
            UIPasteboard.general.string = message.text
            isCopied = true
        }, select: { isSelecting = true }, delete: {
            if session.isStreaming { session.stop() }
            session.messages.removeAll { $0.id == message.id }
        })
    }

    var body: some View {
        Group {
            if message.isUser {
                HStack {
                    Spacer(minLength: 10)
                    VStack(alignment: .trailing, spacing: 5) {
                        if !message.selections.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(message.selections) { item in
                                        LabSelectionChip(item: item, hebrew: direction == .rightToLeft)
                                    }
                                }
                            }
                            .accessibilityIdentifier("sent-plugin-snapshot")
                        }
                        if !message.attachmentNames.isEmpty {
                            Text(message.attachmentNames.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        HanlinUserMessageBubble(text: message.text, containerWidth: containerWidth) {
                            HanlinMessageActionMenu(actions: actions.userMenu)
                        }
                    }
                }
            } else {
                HanlinAssistantMessageBubble(
                    isResponding: session.isStreaming && message.id == session.messages.last?.id
                ) {
                    Label("Hanlin", systemImage: "sparkles")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .chatMessagePreviewSource(presentPreview)
                    if let started = message.responseStartedAt {
                        HanlinThinkingIndicator(
                            title: direction == .rightToLeft ? "חושב" : "Thinking",
                            startedAt: started,
                            isThinking: session.isStreaming && message.id == session.messages.last?.id && message.text.isEmpty,
                            isResponding: session.isStreaming && message.id == session.messages.last?.id
                        )
                    } else if message.text.isEmpty && session.isStreaming && message.id == session.messages.last?.id {
                        ProgressView().controlSize(.small)
                    }
                    if !message.text.isEmpty {
                        HanlinMessageMarkdownView(text: message.text,
                            isStreaming: session.isStreaming && message.id == session.messages.last?.id)
                            .environment(\.chatMessageLongPressPreview, presentPreview)
                        HanlinMessageActionBar(actions: actions,
                            state: .init(isCopied: isCopied, copyFeedback: isCopied))
                    }
                }
            }
        }
        .sheet(isPresented: $isSelecting) {
            HanlinMessageSelectionView(text: message.text, shouldSelectAll: $selectAll,
                isCopied: isCopied, copy: {
                    UIPasteboard.general.string = selectedText ?? message.text
                    isCopied = true
                }) {
                HanlinMessageMarkdownView(text: message.text,
                    onSelectionChanged: { selection in
                        selectedText = selection.text.isEmpty ? nil : selection.text
                    }, documentSelectionMode: true, selectAllRequest: $selectAll)
            }
        }
    }

    private func presentPreview(from source: UIView, at point: CGPoint) {
        HanlinMessagePreviewPresenter.present(from: source, at: point,
            preferredWidth: containerWidth - 32,
            style: .init(locale: locale, layoutDirection: direction,
                         colorScheme: colorScheme, dynamicTypeSize: dynamicTypeSize),
            actions: actions.assistantMenu()) {
            HanlinMessageMarkdownView(text: message.text)
        }
    }
}
