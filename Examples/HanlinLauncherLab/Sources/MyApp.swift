import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers
import PhotosUI
import HanlinChatPresentation
import HanlinPresentationKit
import HanlinChatUI

private struct LabMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    var text: String
    var selections: [LabPluginSelection] = []
}

/// Deliberately offline, deterministic fixture. All visible chat chrome is
/// the original Hanlin SDK; this host only owns transcript, draft and replies.
@MainActor @Observable
private final class LabSession {
    let draft = HanlinComposerDraft()
    let plugins = LabPluginStore()
    var attachments: [String] = []
    var messages: [LabMessage] = [
        .init(isUser: false, text: "שלום! איך אפשר לעזור?")
    ]
    var isStreaming = false
    private var streamTask: Task<Void, Never>?

    func sendDraft() { send(draft.text) }
    func send(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !isStreaming else { return }
        let chosen = plugins.selected
        draft.text = ""
        plugins.clear()
        attachments.removeAll()
        messages.append(.init(isUser: true, text: value, selections: chosen))
        messages.append(.init(isUser: false, text: ""))
        let responseID = messages[messages.count - 1].id
        isStreaming = true
        streamTask = Task { @MainActor [weak self] in
            let names = chosen.map { $0.title + " — " + $0.mode(true) }.joined(separator: "\n- ")
            let answer = chosen.isEmpty
                ? "זוהי תשובת הדגמה מקומית של Hanlin SDK. אפשר לבחור Plugin, Skill או כלי באמצעות הכפתור בתחתית הצ׳אט או באמצעות @."
                : "### היכולות שצירפת\n\n- " + names + "\n\nהבחירה נשמרה בהודעה. זוהי הדגמת ממשק בלבד; לא הופעלו כלים או חיבורים חיצוניים."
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
                        session.attachments.removeAll()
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
    @State private var photo: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var cameraUnavailable = false

    private var hebrew: Bool { direction == .rightToLeft }
    private var draft: Binding<String> {
        Binding(get: { session.draft.text }, set: { session.draft.text = $0 })
    }

    private var hasChips: Bool {
        !session.plugins.selected.isEmpty || !session.attachments.isEmpty
    }

    private var accessoryHeight: CGFloat {
        (hasChips ? 34 : 0) + (query != nil && !isExpanded ? 46 : 0)
    }

    private func openPlugins(_ search: String = "", kind: LabPluginKind? = nil) {
        pickerQuery = search
        pluginFilter = kind
        focusedPlugin = nil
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
    }

    private var chips: some View {
        HStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.plugins.selected) { item in
                        LabSelectionChip(item: item, hebrew: hebrew) {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { session.plugins.remove(item.id) }
                        }
                    }
                    ForEach(session.attachments, id: \.self) { item in
                        Button {
                            session.attachments.removeAll { $0 == item }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "paperclip")
                                Text(item).lineLimit(1)
                                Image(systemName: "xmark").font(.caption2)
                            }
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
            if !session.plugins.selected.isEmpty {
                Button { openPlugins() } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(HanlinMorphStyle.azure)
                        .frame(width: 32, height: 32)
                        .background(HanlinMorphStyle.azure.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hebrew ? "עריכת הפלוגינים שנבחרו" : "Edit selected plugins")
                .accessibilityIdentifier("plugin-composer-picker")
            }
        }
        .frame(height: 32)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plugin-selected-chips")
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
        case "search": hebrew ? "חיפוש" : "Search"
        case "thinking": hebrew ? "חשיבה" : "Thinking"
        case "creation": hebrew ? "יצירה" : "Creation"
        case "parameters": hebrew ? "פרמטרים של המודל" : "Model parameters"
        default: hebrew ? "מרכז פעולות" : "Action center"
        }
    }

    private var capabilityTiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: HanlinMorphStyle.cardMinimumWidth,
                                                   maximum: HanlinMorphStyle.cardMaximumWidth),
                                     spacing: HanlinMorphStyle.cardSpacing)],
                  spacing: HanlinMorphStyle.cardSpacing) {
            LabActionTile(title: hebrew ? "חיפוש" : "Search", subtitle: hebrew ? "אינטרנט וידע" : "Web and knowledge", symbol: "magnifyingglass", enabled: session.plugins.searchEnabled) { openMode("search") }
                .accessibilityIdentifier("lab-tile-search")
            LabActionTile(title: hebrew ? "חשיבה" : "Thinking", subtitle: hebrew ? "חשיבה ותכנון" : "Reason and plan", symbol: "brain.head.profile", enabled: session.plugins.thinkingEnabled) { openMode("thinking") }
                .accessibilityIdentifier("lab-tile-thinking")
            LabActionTile(title: hebrew ? "יצירה" : "Creation", subtitle: hebrew ? "תמונה ושמע" : "Image and audio", symbol: "paintbrush.fill", enabled: session.plugins.creationEnabled) { openMode("creation") }
                .accessibilityIdentifier("lab-tile-creation")
            LabActionTile(title: "Plugins", subtitle: hebrew ? "כל ההרחבות" : "All extensions", symbol: "puzzlepiece.extension.fill", enabled: !session.plugins.selected.isEmpty) { openPlugins(query?.query ?? "") }
                .accessibilityIdentifier("inline-plugins-home")
            LabActionTile(title: hebrew ? "כלים" : "Tools", subtitle: hebrew ? "פעולות ישירות" : "Direct actions", symbol: "hammer.fill", enabled: hasKind(.tool)) { openPlugins(kind: .tool) }
                .accessibilityIdentifier("lab-tile-tools")
            LabActionTile(title: "Skills", subtitle: hebrew ? "הוראות ושיטות" : "Instructions", symbol: "puzzlepiece.fill", enabled: hasKind(.skill)) { openPlugins(kind: .skill) }
                .accessibilityIdentifier("lab-tile-skills")
            LabActionTile(title: hebrew ? "יישומים קטנים" : "MiniApps", subtitle: hebrew ? "ממשקים בשיחה" : "Interactive views", symbol: "square.grid.2x2", enabled: hasKind(.app)) { openPlugins(kind: .app) }
                .accessibilityIdentifier("lab-tile-miniapps")
            LabActionTile(title: hebrew ? "תהליכים" : "Workflows", subtitle: hebrew ? "תהליכי עבודה" : "Saved workflows", symbol: "arrow.triangle.branch", enabled: hasKind(.workflow)) { openPlugins(kind: .workflow) }
                .accessibilityIdentifier("lab-tile-workflows")
            LabActionTile(title: hebrew ? "סוכנים" : "Agents", subtitle: hebrew ? "מומחים לשיחה" : "Specialists", symbol: "person.crop.circle.badge.checkmark", enabled: hasKind(.agent)) { openPlugins(kind: .agent) }
                .accessibilityIdentifier("lab-tile-agents")
            LabActionTile(title: hebrew ? "פרמטרים" : "Parameters", subtitle: hebrew ? "הגדרות המודל" : "Model settings", symbol: "slider.horizontal.3") { openMode("parameters") }
                .accessibilityIdentifier("lab-tile-parameters")
        }
        .accessibilityIdentifier("hanlin-original-style-capability-grid")
    }

    private func hasKind(_ kind: LabPluginKind) -> Bool {
        session.plugins.selected.contains { $0.component?.kind == kind }
    }

    private var actionHome: some View {
        VStack(alignment: .leading, spacing: HanlinMorphStyle.panelContentSpacing) {
            Text(hebrew ? "הוספת תוכן" : "Add content")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 9) {
                Button {
                    closePanel()
                    if UIImagePickerController.isSourceTypeAvailable(.camera) { showsCamera = true }
                    else { cameraUnavailable = true }
                } label: {
                    LabAttachmentTileLabel(title: hebrew ? "מצלמה" : "Camera", icon: "camera.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .accessibilityIdentifier("lab-attach-camera")
                PhotosPicker(selection: $photo, matching: .images) { [hebrew] in
                    LabAttachmentTileLabel(title: hebrew ? "תמונות" : "Photos", icon: "photo.on.rectangle")
                }
                .buttonStyle(LabSolidPressStyle())
                .accessibilityIdentifier("lab-attach-photos")
                Button {
                    closePanel()
                    showsFiles = true
                } label: {
                    LabAttachmentTileLabel(title: hebrew ? "קבצים" : "Files", icon: "doc.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .accessibilityIdentifier("lab-attach-files")
            }
            Text(hebrew ? "יכולות הסוכן" : "Agent capabilities")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            capabilityTiles
        }
    }

    var body: some View {
        GeometryReader { geo in
            let inputHeight = max(44, editorHeight) + 16 + accessoryHeight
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
                    .padding(.bottom, inputHeight + (isExpanded ? 180 : 34))
                    .frame(maxWidth: 820)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
            } composer: {
                VStack(spacing: 5) {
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
                        }, onBackgroundTap: {}, onToolbarHeightChange: { toolbarHeight = $0 }
                    ) {
                        actionHome
                    } detail: { page in
                        if page == "plugins" {
                            LabBubblePluginPicker(store: session.plugins, hebrew: hebrew,
                                search: $pickerQuery, filter: $pluginFilter,
                                focusedPlugin: $focusedPlugin,
                                onSelection: consumeQuery, onClose: closePanel)
                        } else {
                            LabModePanel(store: session.plugins, page: page, hebrew: hebrew)
                        }
                    } input: {
                        VStack(alignment: .leading, spacing: 2) {
                            if hasChips { chips }
                            if let query, !isExpanded { suggestions(query) }
                            HStack(alignment: .bottom, spacing: 7) {
                                NativeMultilineTextEditor(
                                    text: draft, textHeight: $editorHeight,
                                    placeholderText: labels.placeholder, minHeight: 38,
                                    maxHeight: 110, onSendMessage: session.sendDraft,
                                    readCurrentTextState: { session.draft.snapshot },
                                    onCapabilityQueryChange: { query = $0 },
                                    selectionRequest: selectionRequest)
                                    .frame(height: max(38, editorHeight))
                                    .frame(maxWidth: .infinity)
                                Button {
                                    if session.isStreaming { session.stop() }
                                    else { session.sendDraft(); query = nil; closePanel() }
                                } label: {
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
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            LabCameraPicker { captured in
                showsCamera = false
                if captured {
                    let name = hebrew ? "תמונה מהמצלמה" : "Camera photo"
                    if !session.attachments.contains(name) { session.attachments.append(name) }
                }
            }.ignoresSafeArea()
        }
        .alert(hebrew ? "מצלמה לא זמינה" : "Camera unavailable", isPresented: $cameraUnavailable) {
            Button(hebrew ? "אישור" : "OK", role: .cancel) {}
        } message: {
            Text(hebrew ? "אין מצלמה זמינה בסביבת ההדגמה הזו." : "No camera is available in this environment.")
        }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                for url in urls where !session.attachments.contains(url.lastPathComponent) {
                    session.attachments.append(url.lastPathComponent)
                }
            }
        }
        .onChange(of: photo) { _, item in
            guard item != nil else { return }
            let title = hebrew ? "תמונה" : "Photo"
            if !session.attachments.contains(title) { session.attachments.append(title) }
            photo = nil
            isExpanded = false
        }
    }

    private func consumeQuery() {
        guard let query, let result = query.replacingToken(in: session.draft.text) else { return }
        session.draft.text = result
        selectionRequest = .init(text: result, range: query.selectionAfterReplacing(), ownerID: session.draft.snapshot.ownerID)
        self.query = nil
    }

    private func suggestions(_ query: HanlinComposerCapabilityQuery) -> some View {
        let plugins = session.plugins.matches(query.query, installedOnly: true)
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
                    if message.text.isEmpty {
                        ProgressView().controlSize(.small)
                    } else {
                        HanlinMessageMarkdownView(text: message.text)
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
