import SwiftUI
import Observation
import HanlinPresentationKit
import HanlinPlatformContracts

// Presentation-only fixtures. These IDs are deliberately local and have no
// relationship to runtime aliases, connected accounts or tool execution.
enum LabPluginKind: String, CaseIterable, Identifiable, Hashable {
    case tool, skill, app, agent, workflow, resource
    var id: String { rawValue }
    func title(_ he: Bool) -> String {
        switch self {
        case .tool: he ? "כלים" : "Tools"
        case .skill: "Skills"
        case .app: "MiniApps"
        case .agent: he ? "סוכנים" : "Agents"
        case .workflow: he ? "תהליכים" : "Workflows"
        case .resource: he ? "משאבים" : "Resources"
        }
    }
    var icon: String {
        switch self {
        case .tool: "wrench.and.screwdriver"
        case .skill: "book.closed"
        case .app: "square.grid.2x2"
        case .agent: "sparkles"
        case .workflow: "arrow.triangle.branch"
        case .resource: "doc.text"
        }
    }
    func mode(_ he: Bool) -> String {
        switch self {
        case .tool: he ? "ישיר" : "Direct"
        case .skill: he ? "הנחיות" : "Instructions"
        case .app: he ? "הקשר" : "Context"
        case .agent: he ? "סוכן" : "Agent"
        case .workflow: he ? "תהליך" : "Workflow"
        case .resource: he ? "משאב" : "Resource"
        }
    }
}

struct LabPluginComponent: Identifiable, Hashable {
    let id: String
    let kind: LabPluginKind
    let title: String
    let english: String
    let hebrew: String
    var dependencies: [String] = []
    func detail(_ he: Bool) -> String { he ? hebrew : english }
}

struct LabPlugin: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let tint: String
    let english: String
    let hebrew: String
    let components: [LabPluginComponent]
    var color: Color {
        switch tint {
        case "coral": .pink
        case "green": .teal
        case "purple": .purple
        case "orange": .orange
        case "gray": .secondary
        case "black": .primary
        case "red": .red
        case "yellow": .orange
        default: .blue
        }
    }
    var needsConnection: Bool { ["sentinel", "asana", "mail", "github", "drive", "calendar", "notion", "dropbox"].contains(id) }
    func detail(_ he: Bool) -> String { he ? hebrew : english }
    func matches(_ query: String) -> Bool {
        query.isEmpty || ([title, english, hebrew] + components.flatMap { [$0.title, $0.english, $0.hebrew] })
            .contains { $0.localizedCaseInsensitiveContains(query) }
    }

    static let catalog: [Self] = [
        .init(id: "sentinel", title: "SentinelX", icon: "shield.lefthalf.filled", tint: "blue",
              english: "Servers, infrastructure and diagnostics", hebrew: "שרתים, תשתיות ואבחון",
              components: [
                .init(id: "disk", kind: .tool, title: "Disk space", english: "Inspect available storage", hebrew: "בדיקת שטח אחסון פנוי"),
                .init(id: "status", kind: .tool, title: "Server status", english: "Read server health", hebrew: "בדיקת תקינות שרתים"),
                .init(id: "cleanup", kind: .skill, title: "Server cleanup", english: "Safe cleanup procedure", hebrew: "שיטת עבודה לניקוי בטוח", dependencies: ["SentinelX / Disk space", "Asana / Find tasks"]),
                .init(id: "dashboard", kind: .app, title: "Server Dashboard", english: "Interactive infrastructure view", hebrew: "תצוגת תשתיות אינטראקטיבית"),
              ]),
        .init(id: "asana", title: "Asana", icon: "circle.grid.2x2.fill", tint: "coral",
              english: "Projects, tasks and team work", hebrew: "פרויקטים, משימות ועבודת צוות",
              components: [
                .init(id: "find", kind: .tool, title: "Find tasks", english: "Search project tasks", hebrew: "חיפוש משימות בפרויקט"),
                .init(id: "update", kind: .tool, title: "Update task", english: "Edit a task with the host's permission", hebrew: "עדכון משימה בהתאם להרשאות"),
                .init(id: "review", kind: .skill, title: "Project review", english: "Review status and dependencies", hebrew: "סקירת מצב ותלויות"),
                .init(id: "board", kind: .app, title: "Project Board", english: "View project status", hebrew: "תצוגת סטטוס פרויקט"),
              ]),
        .init(id: "apple", title: "Apple Tools", icon: "apple.logo", tint: "gray",
              english: "Native system capabilities", hebrew: "יכולות מערכת מקוריות",
              components: [
                .init(id: "calendar", kind: .tool, title: "Calendar", english: "Read calendar events", hebrew: "אירועים בלוח השנה"),
                .init(id: "reminder", kind: .tool, title: "Reminders", english: "Read reminders", hebrew: "תזכורות"),
              ]),
        .init(id: "release", title: "Release Studio", icon: "shippingbox.fill", tint: "purple",
              english: "Release routines and reusable agents", hebrew: "תהליכי הפצה וסוכנים לשימוש חוזר",
              components: [
                .init(id: "release", kind: .skill, title: "TestFlight release", english: "Release checklist and working instructions", hebrew: "הוראות ותהליך הפצה", dependencies: ["SentinelX / Server status", "Asana / Update task", "GitHub"]),
                .init(id: "agent", kind: .agent, title: "Release Manager", english: "Specialized release agent", hebrew: "סוכן מתמחה להפצה"),
                .init(id: "review", kind: .workflow, title: "Release review", english: "A saved review workflow", hebrew: "תהליך בדיקה שמור"),
                .init(id: "guide", kind: .resource, title: "Release guide", english: "Reference checklist", hebrew: "מסמך עזר להפצה"),
              ]),
        .init(id: "research", title: "Research Kit", icon: "books.vertical.fill", tint: "green",
              english: "Research methods and source organization", hebrew: "שיטות מחקר וארגון מקורות",
              components: [
                .init(id: "compare", kind: .skill, title: "Compare sources", english: "Structured source comparison", hebrew: "השוואת מקורות שיטתית"),
                .init(id: "notes", kind: .app, title: "Research Board", english: "Organize source notes", hebrew: "ארגון הערות ומקורות"),
                .init(id: "template", kind: .resource, title: "Research template", english: "Reusable document structure", hebrew: "מבנה מסמך לשימוש חוזר"),
              ]),
        .init(id: "mail", title: "Gmail", icon: "envelope.fill", tint: "red",
              english: "Email and follow-ups", hebrew: "דואר אלקטרוני ומעקב",
              components: [
                .init(id: "search", kind: .tool, title: "Search mail", english: "Find matching messages", hebrew: "איתור הודעות"),
                .init(id: "draft", kind: .tool, title: "Draft email", english: "Prepare an email draft", hebrew: "הכנת טיוטת דואר"),
              ]),
        .init(id: "github", title: "GitHub", icon: "chevron.left.forwardslash.chevron.right", tint: "black",
              english: "Repositories, issues and pull requests", hebrew: "מאגרים, משימות ובקשות מיזוג",
              components: [
                .init(id: "repos", kind: .tool, title: "Find repositories", english: "Search repositories", hebrew: "חיפוש מאגרים"),
                .init(id: "prs", kind: .skill, title: "Review pull requests", english: "Structured code review", hebrew: "סקירת קוד"),
              ]),
        .init(id: "drive", title: "Google Drive", icon: "triangle.fill", tint: "green",
              english: "Documents, sheets and shared files", hebrew: "מסמכים, גיליונות וקבצים משותפים",
              components: [
                .init(id: "files", kind: .tool, title: "Find files", english: "Search shared files", hebrew: "חיפוש קבצים"),
                .init(id: "summary", kind: .skill, title: "Summarize documents", english: "Summarize selected documents", hebrew: "סיכום מסמכים"),
              ]),
        .init(id: "calendar", title: "Google Calendar", icon: "calendar", tint: "blue",
              english: "Manage events and availability", hebrew: "אירועים וזמינות",
              components: [
                .init(id: "events", kind: .tool, title: "Find events", english: "Inspect your calendar", hebrew: "עיון בלוח השנה"),
              ]),
        .init(id: "notion", title: "Notion", icon: "book.pages", tint: "black",
              english: "Notes and shared knowledge", hebrew: "הערות ומקורות ידע",
              components: [
                .init(id: "search", kind: .tool, title: "Search notes", english: "Find pages", hebrew: "איתור דפים"),
              ]),
        .init(id: "dropbox", title: "Dropbox", icon: "shippingbox", tint: "blue",
              english: "Find and organize files", hebrew: "איתור וארגון קבצים",
              components: [
                .init(id: "files", kind: .tool, title: "Browse files", english: "Browse shared files", hebrew: "עיון בקבצים"),
              ]),
    ]
}

struct LabPluginSelection: Identifiable, Hashable {
    let plugin: LabPlugin
    let component: LabPluginComponent?
    var id: String { plugin.id + "/" + (component?.id ?? "plugin") }
    var title: String { component?.title ?? plugin.title }
    var icon: String { component?.kind.icon ?? plugin.icon }
    func mode(_ he: Bool) -> String { component?.kind.mode(he) ?? (he ? "אוטומטי" : "Automatic") }

    // Local-only presentation descriptors; plugin grouping is not a new
    // production capability kind or a provider execution identity.
    var descriptor: HanlinComposerCapabilityDescriptor {
        let kind: HanlinCapabilityKind
        switch component?.kind {
        case .skill: kind = .skill
        case .app: kind = .miniApp
        case nil: kind = .mcp
        default: kind = .tool
        }
        let fields: [HanlinComposerField]
        switch component?.kind {
        case .tool:
            fields = [.init(key: "query", title: "Query / context", kind: .text, defaultValue: .string("")),
                      .init(key: "limit", title: "Maximum results", kind: .choice, defaultValue: .string("10"),
                            options: [.init(id: "5", title: "5"), .init(id: "10", title: "10"), .init(id: "25", title: "25")])]
        case .skill:
            fields = [.init(key: "instructions", title: "Additional instructions", kind: .text, defaultValue: .string(""))]
        case .app:
            fields = [.init(key: "presentation", title: "Presentation", kind: .choice, defaultValue: .string("inline"),
                            options: [.init(id: "inline", title: "In chat"), .init(id: "panel", title: "Panel")])]
        case nil:
            fields = [.init(key: "discovery", title: "Discovery", kind: .choice, defaultValue: .string("automatic"),
                            options: [.init(id: "automatic", title: "Automatic")])]
        default:
            fields = [.init(key: "context", title: "Additional context", kind: .text, defaultValue: .string(""))]
        }
        return .init(reference: .init(kind: kind, sourceID: "lab." + plugin.id, capabilityID: component?.id ?? "plugin"),
                     title: title, summary: component?.english ?? plugin.english,
                     systemImage: icon,
                     configuration: .init(panels: [.init(id: "settings", title: "Settings", fields: fields)]))
    }
}

@MainActor @Observable
final class LabPluginStore {
    let catalog = LabPlugin.catalog
    private(set) var installed: Set<String> = ["sentinel", "asana", "apple", "release", "mail", "github", "drive"]
    private(set) var connected: Set<String> = ["sentinel", "asana", "mail", "github", "drive"]
    private(set) var recent: [String] = []
    private(set) var selected: [LabPluginSelection] = []
    private var configurations: [String: HanlinCapabilityAttachment] = [:]
    var selectedModel: LabModelChoice = LabModelChoice(rawValue: UserDefaults.standard.string(forKey: "lab.selectedModel") ?? "") ?? .reasoning {
        didSet { UserDefaults.standard.set(selectedModel.rawValue,forKey:"lab.selectedModel") }
    }
    func selectModel(_ model: LabModelChoice) {
        selectedModel = model
        if !model.supportsThinking { thinkingEnabled = false }
    }
    var searchEnabled = false
    var thinkingEnabled = false
    var thinkingLength: Int = min(3,max(0,UserDefaults.standard.integer(forKey: "lab.thinkingLength"))) {
        didSet { UserDefaults.standard.set(thinkingLength,forKey: "lab.thinkingLength") }
    }
    var creationEnabled = false
    var temperature: Double = LabInferenceContract.temperature.defaultValue
    var topP: Double = LabInferenceContract.topP.defaultValue
    var tokenBudget = Int(LabInferenceContract.maxTokens.defaultValue)
    var inferenceSnapshot: LabInferenceSnapshot {
        .init(modelID: selectedModel.rawValue,thinkingEnabled: selectedModel.supportsThinking && thinkingEnabled, thinkingLength: thinkingLength,
            temperature: LabInferenceContract.temperature.normalized(temperature),
            topP: LabInferenceContract.topP.normalized(topP),
            maxTokens: Int(LabInferenceContract.maxTokens.normalized(Double(tokenBudget))))
    }
    var parametersChanged: Bool { abs(temperature - LabInferenceContract.temperature.defaultValue) > 0.001
        || abs(topP - LabInferenceContract.topP.defaultValue) > 0.001
        || tokenBudget != Int(LabInferenceContract.maxTokens.defaultValue) }
    var modeCount: Int { [searchEnabled, thinkingEnabled, creationEnabled, parametersChanged].filter { $0 }.count }
    var attachments: [HanlinCapabilityAttachment] { selected.compactMap { configurations[$0.id] } }
    var descriptors: [HanlinComposerCapabilityDescriptor] { selected.map { $0.descriptor } }

    func resetParameters() { temperature = LabInferenceContract.temperature.defaultValue; topP = LabInferenceContract.topP.defaultValue; tokenBudget = Int(LabInferenceContract.maxTokens.defaultValue) }
    func resetModes() { searchEnabled = false; thinkingEnabled = false; creationEnabled = false; resetParameters() }
    func selection(for attachment: HanlinCapabilityAttachment) -> LabPluginSelection? {
        selected.first { configurations[$0.id]?.id == attachment.id }
    }
    func updateAttachment(_ attachment: HanlinCapabilityAttachment) {
        guard let item = selection(for: attachment), item.descriptor.reference == attachment.reference else { return }
        configurations[item.id] = attachment
    }
    func removeAttachment(_ id: UUID) {
        if let item = selected.first(where: { configurations[$0.id]?.id == id }) { remove(item.id) }
    }
    private func removePluginSelections(_ id: String) {
        for selection in selected.filter({ $0.plugin.id == id }) { remove(selection.id) }
    }

    func isInstalled(_ plugin: LabPlugin) -> Bool { installed.contains(plugin.id) }
    func isAvailable(_ plugin: LabPlugin) -> Bool {
        isInstalled(plugin) && (!plugin.needsConnection || connected.contains(plugin.id))
    }
    func toggleConnection(_ plugin: LabPlugin) {
        guard isInstalled(plugin), plugin.needsConnection else { return }
        if connected.contains(plugin.id) {
            connected.remove(plugin.id)
            removePluginSelections(plugin.id)
        } else {
            connected.insert(plugin.id)
        }
    }
    func status(_ plugin: LabPlugin, _ he: Bool) -> String {
        if !isInstalled(plugin) { return he ? "זמין להתקנה" : "Available" }
        if plugin.needsConnection {
            return connected.contains(plugin.id) ? (he ? "מחובר · הדגמה" : "Connected · demo") : (he ? "לא מחובר" : "Not connected")
        }
        return he ? "מותקן · מקומי" : "Installed · local"
    }
    func contains(_ plugin: LabPlugin, _ component: LabPluginComponent? = nil) -> Bool {
        selected.contains { $0.id == LabPluginSelection(plugin: plugin, component: component).id }
    }
    @discardableResult
    func toggle(_ plugin: LabPlugin, _ component: LabPluginComponent? = nil) -> Bool {
        guard isAvailable(plugin) else { return false }
        let selection = LabPluginSelection(plugin: plugin, component: component)
        if contains(plugin, component) {
            remove(selection.id)
            return false
        }
        selected.append(selection)
        configurations[selection.id] = selection.descriptor.makeAttachment()
        recent.removeAll { $0 == plugin.id }
        recent.insert(plugin.id, at: 0)
        return true
    }
    func remove(_ id: String) { selected.removeAll { $0.id == id }; configurations.removeValue(forKey: id) }
    func clear() { selected.removeAll(); configurations.removeAll() }
    func toggleInstallation(_ plugin: LabPlugin) {
        if isInstalled(plugin) {
            installed.remove(plugin.id)
            connected.remove(plugin.id)
            removePluginSelections(plugin.id)
        } else {
            installed.insert(plugin.id)
        }
    }
    func matches(_ query: String, kind: LabPluginKind? = nil, installedOnly: Bool) -> [LabPlugin] {
        catalog.filter { plugin in
            (!installedOnly || isInstalled(plugin)) && plugin.matches(query)
                && (kind == nil || plugin.components.contains { $0.kind == kind })
        }
    }
}

struct LabPluginIcon: View {
    let plugin: LabPlugin
    var size: CGFloat = 42
    var body: some View {
        Image(systemName: plugin.icon)
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundStyle(plugin.color)
            .frame(width: size, height: size)
            .background(plugin.color.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

struct LabSelectionChip: View {
    let item: LabPluginSelection
    let hebrew: Bool
    var remove: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: item.icon)
                .foregroundStyle(item.plugin.color)
            Text(item.title).fontWeight(.medium).lineLimit(1)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark").font(.caption2.weight(.semibold))
                        .frame(minWidth: 22, minHeight: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel((hebrew ? "הסר " : "Remove ") + item.title)
                .accessibilityIdentifier("plugin-chip-remove-" + item.id)
            }
        }
        .font(.caption)
        .padding(.horizontal, 9)
        .padding(.vertical, remove == nil ? 7 : 2)
        .foregroundStyle(.primary)
        .background(item.plugin.color.opacity(0.13), in: Capsule())
        .overlay { Capsule().strokeBorder(item.plugin.color.opacity(0.12), lineWidth: 0.7).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
    }
}

/// The reference-inspired library is deliberately separate from per-message
/// selection. Installed icons, editorial categories and the bottom search
/// all read the same local sample store used by the composer.
struct LabPluginLibrary: View {
    let store: LabPluginStore
    let hebrew: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var search = ""

    private var installed: [LabPlugin] { store.catalog.filter { store.isInstalled($0) } }
    private var popular: [LabPlugin] { group(["mail", "drive", "calendar", "github"]) }
    private var newItems: [LabPlugin] { group(["release", "research", "notion", "apple"]) }
    private var work: [LabPlugin] { group(["asana", "sentinel", "dropbox", "notion"]) }
    private func group(_ ids: [String]) -> [LabPlugin] {
        ids.compactMap { id in store.catalog.first { $0.id == id } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        installedStrip
                        librarySection(hebrew ? "פופולריים" : "Popular", popular)
                        librarySection(hebrew ? "חדשים ומומלצים" : "New & noteworthy", newItems)
                        librarySection(hebrew ? "עבודה ופרודוקטיביות" : "Work & productivity", work)
                    } else {
                        let matches = store.matches(search, installedOnly: false)
                        if matches.isEmpty {
                            ContentUnavailableView.search(text: search)
                        } else {
                            librarySection(hebrew ? "תוצאות חיפוש" : "Search results", matches, showsLink: false)
                        }
                    }
                    Text(hebrew ? "ספריית הדגמה מקומית. התקנה וחיבור כאן אינם מחברים לחשבון אמיתי." : "Local sample library. Installation and connection here do not connect a real account.")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(.top, 3)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: 1060)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(Color(uiColor: .systemBackground))
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(hebrew ? "חיפוש פלוגינים" : "Search plugins", text: $search)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("plugin-library-search")
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                .overlay { Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.8) }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color(uiColor: .systemBackground))
            }
            .navigationTitle("Plugins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.backward") }
                        .accessibilityLabel(hebrew ? "חזור" : "Back")
                        .accessibilityIdentifier("plugin-library-close")
                }
            }
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
    }

    private var installedStrip: some View {
        VStack(alignment: .leading, spacing: 16) {
            NavigationLink {
                collection(hebrew ? "מותקנים" : "Installed", items: installed)
            } label: {
                sectionHeading(hebrew ? "מותקנים" : "Installed", arrow: true)
            }.buttonStyle(.plain)
            if installed.isEmpty {
                Text(hebrew ? "עדיין לא הותקנו פלוגינים" : "No plugins installed yet").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 13) {
                        ForEach(installed) { plugin in
                            NavigationLink {
                                LabPluginDetail(store: store, plugin: plugin, hebrew: hebrew, management: true, onSelection: {})
                            } label: {
                                LabPluginIcon(plugin: plugin, size: 51)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(plugin.title)
                            .accessibilityIdentifier("library-installed-" + plugin.id)
                        }
                    }.padding(.vertical, 2)
                }
            }
        }
    }

    private func sectionHeading(_ title: String, arrow: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.headline.weight(.medium))
            if arrow { Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)) }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .contentShape(Rectangle())
    }

    private func librarySection(_ title: String, _ plugins: [LabPlugin], showsLink: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            if showsLink {
                NavigationLink { collection(title, items: plugins) } label: {
                    sectionHeading(title, arrow: true)
                }.buttonStyle(.plain)
            } else { sectionHeading(title, arrow: false) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 22),
                                               count: horizontalSizeClass == .regular ? 2 : 1),
                      alignment: .leading, spacing: 21) {
                ForEach(plugins) { plugin in libraryRow(plugin) }
            }
        }
    }

    private func collection(_ title: String, items: [LabPlugin]) -> some View {
        ScrollView {
            LazyVStack(spacing: 15) {
                ForEach(items) { plugin in libraryRow(plugin) }
            }
            .padding(24)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func libraryRow(_ plugin: LabPlugin) -> some View {
        HStack(spacing: 9) {
            NavigationLink {
                LabPluginDetail(store: store, plugin: plugin, hebrew: hebrew, management: true, onSelection: {})
            } label: {
                HStack(spacing: 12) {
                    LabPluginIcon(plugin: plugin, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plugin.title).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                        Text(plugin.detail(hebrew)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        if store.isInstalled(plugin) {
                            Text(store.status(plugin, hebrew)).font(.caption2)
                                .foregroundStyle(store.isAvailable(plugin) ? HanlinMorphStyle.azure : Color.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library-detail-" + plugin.id)
            if store.isInstalled(plugin) {
                Menu {
                    if plugin.needsConnection {
                        Button(store.connected.contains(plugin.id) ? (hebrew ? "נתק חיבור הדגמה" : "Disconnect demo") : (hebrew ? "חבר הדגמה" : "Connect demo")) {
                            store.toggleConnection(plugin)
                        }
                    }
                    Button(hebrew ? "הסר" : "Remove", role: .destructive) { store.toggleInstallation(plugin) }
                } label: {
                    Image(systemName: "ellipsis").font(.headline)
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel((hebrew ? "ניהול " : "Manage ") + plugin.title)
                .accessibilityIdentifier("library-manage-" + plugin.id)
            } else {
                Button { store.toggleInstallation(plugin) } label: {
                    Image(systemName: "plus").font(.headline)
                        .foregroundStyle(.secondary).frame(width: 40, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel((hebrew ? "התקן " : "Install ") + plugin.title)
                .accessibilityIdentifier("library-install-" + plugin.id)
            }
        }
        .padding(.vertical, 3)
    }
}

private struct LabPluginDetail: View {
    let store: LabPluginStore
    let plugin: LabPlugin
    let hebrew: Bool
    let management: Bool
    let onSelection: () -> Void
    @State private var preview: LabPluginComponent?

    var body: some View {
        List {
            Section {
                HStack(alignment: .center, spacing: 14) {
                    LabPluginIcon(plugin: plugin, size: 60)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(plugin.title).font(.title2.bold())
                        Text(plugin.detail(hebrew)).font(.subheadline).foregroundStyle(.secondary)
                        Text(store.status(plugin, hebrew))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)
                if management {
                    Button(store.isInstalled(plugin) ? (hebrew ? "הסר מהמעבדה" : "Remove from lab") : (hebrew ? "הוסף למעבדה" : "Add to lab")) {
                        store.toggleInstallation(plugin)
                    }
                    .accessibilityIdentifier("plugin-detail-install")
                    if store.isInstalled(plugin) && plugin.needsConnection {
                        Button(store.connected.contains(plugin.id) ? (hebrew ? "נתק חיבור הדגמה" : "Disconnect demo") : (hebrew ? "חבר הדגמה" : "Connect demo")) {
                            store.toggleConnection(plugin)
                        }
                        .accessibilityIdentifier("plugin-detail-connect")
                    }
                }
                if !management && store.isAvailable(plugin) {
                    Button {
                        if store.toggle(plugin) { onSelection() }
                    } label: {
                        Label(store.contains(plugin) ? (hebrew ? "נבחר • הסר" : "Selected • remove") : (hebrew ? "בחר את הפלוגין כולו" : "Select whole plugin"),
                              systemImage: store.contains(plugin) ? "checkmark.circle.fill" : "plus.circle")
                    }
                    .accessibilityIdentifier("plugin-select-whole")
                    Text(hebrew ? "בחירה אוטומטית: הסוכן מגלה יכולות לפי הצורך, בלי לטעון כל Skill וכל כלי."
                                : "Automatic discovery: the agent finds relevant capabilities without loading every skill or tool.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            ForEach(LabPluginKind.allCases) { kind in
                let items = plugin.components.filter { $0.kind == kind }
                if !items.isEmpty {
                    Section(kind.title(hebrew)) {
                        ForEach(items) { component in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    Image(systemName: kind.icon).foregroundStyle(plugin.color)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(component.title).fontWeight(.medium)
                                        Text(component.detail(hebrew)).font(.caption).foregroundStyle(.secondary)
                                        Text(kind.mode(hebrew)).font(.caption2.weight(.medium)).foregroundStyle(plugin.color)
                                    }
                                    Spacer()
                                    if !management && store.isAvailable(plugin) {
                                        Button {
                                            if store.toggle(plugin, component) { onSelection() }
                                        } label: {
                                            Image(systemName: store.contains(plugin, component) ? "checkmark.circle.fill" : "plus.circle")
                                                .font(.title2)
                                                .frame(minWidth: 38, minHeight: 40)
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel((hebrew ? "בחר או הסר " : "Select or remove ") + component.title)
                                        .accessibilityIdentifier("plugin-select-" + plugin.id + "-" + component.id)
                                    }
                                }
                                if !component.dependencies.isEmpty {
                                    Text(hebrew ? "תלויות" : "Dependencies")
                                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                    ForEach(component.dependencies, id: \.self) { name in
                                        Label(name, systemImage: "link").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if kind == .app {
                                    Button {
                                        preview = component
                                    } label: {
                                        Label(hebrew ? "פתח תצוגת דוגמה" : "Open sample view", systemImage: "arrow.up.right.square")
                                            .font(.subheadline)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityIdentifier("plugin-preview-" + component.id)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(plugin.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $preview) { component in
            NavigationStack {
                VStack(spacing: 14) {
                    LabPluginIcon(plugin: plugin, size: 64)
                    Text(component.title).font(.title2.bold())
                    Text(hebrew ? "תצוגה מקומית בלבד — אין חיבור או הפעלת כלי." : "Local preview only — no connection or tool execution.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if plugin.id == "sentinel" {
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 16) {
                            GridRow {
                                previewMetric("128 GB", hebrew ? "אחסון פנוי" : "Free storage", "internaldrive")
                                previewMetric("3", hebrew ? "שרתים" : "Servers", "server.rack")
                            }
                        }
                        Text(hebrew ? "נתוני המחשה" : "Illustrative data").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(24)
                .navigationTitle(hebrew ? "תצוגה מקדימה" : "Preview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(hebrew ? "סגור" : "Close") { preview = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func previewMetric(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(plugin.color)
            Text(value).font(.title.bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
