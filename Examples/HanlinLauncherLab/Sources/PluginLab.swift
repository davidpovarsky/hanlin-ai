import SwiftUI
import Observation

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
        default: .blue
        }
    }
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
        .init(id: "mail", title: "Gmail", icon: "envelope.fill", tint: "orange",
              english: "Email and follow-ups", hebrew: "דואר אלקטרוני ומעקב",
              components: [
                .init(id: "search", kind: .tool, title: "Search mail", english: "Find matching messages", hebrew: "איתור הודעות"),
                .init(id: "draft", kind: .tool, title: "Draft email", english: "Prepare an email draft", hebrew: "הכנת טיוטת דואר"),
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
}

@MainActor @Observable
final class LabPluginStore {
    let catalog = LabPlugin.catalog
    private(set) var installed: Set<String> = ["sentinel", "asana", "apple", "release"]
    private(set) var selected: [LabPluginSelection] = []
    var searchEnabled = true
    var thinkingEnabled = false
    var creationEnabled = false

    func isInstalled(_ plugin: LabPlugin) -> Bool { installed.contains(plugin.id) }
    func contains(_ plugin: LabPlugin, _ component: LabPluginComponent? = nil) -> Bool {
        selected.contains { $0.id == LabPluginSelection(plugin: plugin, component: component).id }
    }
    @discardableResult
    func toggle(_ plugin: LabPlugin, _ component: LabPluginComponent? = nil) -> Bool {
        guard isInstalled(plugin) else { return false }
        let selection = LabPluginSelection(plugin: plugin, component: component)
        if contains(plugin, component) {
            remove(selection.id)
            return false
        }
        selected.append(selection)
        return true
    }
    func remove(_ id: String) { selected.removeAll { $0.id == id } }
    func clear() { selected.removeAll() }
    func toggleInstallation(_ plugin: LabPlugin) {
        if isInstalled(plugin) {
            installed.remove(plugin.id)
            selected.removeAll { $0.plugin.id == plugin.id }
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
        .background(.thinMaterial, in: Capsule())
        .accessibilityElement(children: .contain)
    }
}

struct LabPluginBrowser: View {
    let store: LabPluginStore
    let hebrew: Bool
    var managementInitially = false
    var initialQuery = ""
    var onSelection: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var management = false
    @State private var filter: LabPluginKind?
    @State private var showCatalog = false

    private var plugins: [LabPlugin] {
        store.matches(search, kind: filter, installedOnly: !management || !showCatalog)
    }

    var body: some View {
        NavigationStack {
            List {
                if management {
                    Section {
                        Picker(hebrew ? "קטלוג" : "Catalog", selection: $showCatalog) {
                            Text(hebrew ? "מותקנים" : "Installed").tag(false)
                            Text(hebrew ? "כל הפלוגינים" : "All plugins").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    .listRowBackground(Color.clear)
                } else if !store.selected.isEmpty {
                    Section(hebrew ? "נבחרו להודעה" : "Selected for this message") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(store.selected) { item in
                                    LabSelectionChip(item: item, hebrew: hebrew) { store.remove(item.id) }
                                }
                            }
                        }
                    }
                }
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            filterButton(nil, label: hebrew ? "הכל" : "All", icon: "square.grid.2x2")
                            ForEach(LabPluginKind.allCases) { kind in
                                filterButton(kind, label: kind.title(hebrew), icon: kind.icon)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listRowBackground(Color.clear)
                Section {
                    if plugins.isEmpty {
                        ContentUnavailableView.search(text: search)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(plugins) { plugin in
                        if let filter {
                            ForEach(plugin.components.filter { component in
                                component.kind == filter && (search.isEmpty || plugin.title.localizedCaseInsensitiveContains(search)
                                    || [component.title, component.english, component.hebrew].contains { $0.localizedCaseInsensitiveContains(search) })
                            }) { component in
                                componentResult(plugin, component)
                            }
                        } else {
                            pluginRow(plugin)
                            if !search.isEmpty && !management {
                                ForEach(plugin.components.filter { component in
                                    [component.title, component.english, component.hebrew].contains { $0.localizedCaseInsensitiveContains(search) }
                                }) { component in
                                    componentResult(plugin, component)
                                }
                            }
                        }
                    }
                } header: {
                    Text(management ? (hebrew ? "ספריית Plugins" : "Plugin library") : (hebrew ? "הוסף יכולת" : "Add a capability"))
                } footer: {
                    Text(hebrew ? "מעבדת ממשק • נתוני דוגמה מקומיים בלבד. בחירה אינה מפעילה כלי."
                                : "Interface lab • local sample data only. Selection never runs a tool.")
                        .font(.caption)
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: hebrew ? "חיפוש פלוגינים ויכולות" : "Search plugins and capabilities")
            .navigationTitle(management ? "Plugin Center" : "Plugins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        management.toggle()
                        filter = nil
                        showCatalog = false
                    } label: {
                        Label(management ? (hebrew ? "בחירה" : "Select") : (hebrew ? "ניהול" : "Manage"),
                              systemImage: management ? "checkmark.circle" : "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("plugin-browser-manage")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(hebrew ? "סיום" : "Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("plugin-browser-done")
                }
            }
        }
        .onAppear {
            search = initialQuery
            management = managementInitially
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
    }

    private func filterButton(_ kind: LabPluginKind?, label: String, icon: String) -> some View {
        Button {
            filter = kind
        } label: {
            Label(label, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .foregroundStyle(filter == kind ? Color.white : Color.primary)
                .background(filter == kind ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == kind ? .isSelected : [])
        .accessibilityIdentifier("plugin-filter-" + (kind?.rawValue ?? "all"))
    }

    private func pluginRow(_ plugin: LabPlugin) -> some View {
        HStack(spacing: 11) {
            NavigationLink {
                LabPluginDetail(store: store, plugin: plugin, hebrew: hebrew, management: management, onSelection: onSelection)
            } label: {
                HStack(spacing: 12) {
                    LabPluginIcon(plugin: plugin)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plugin.title).font(.body.weight(.semibold))
                        Text(plugin.detail(hebrew)).font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(LabPluginKind.allCases.filter { kind in plugin.components.contains { $0.kind == kind } }) { kind in
                                Image(systemName: kind.icon).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text("\(plugin.components.count)").font(.caption2).foregroundStyle(.secondary)
                        }
                        .accessibilityHidden(true)
                    }
                }
            }
            .accessibilityIdentifier("plugin-detail-" + plugin.id)
            if management {
                Button {
                    store.toggleInstallation(plugin)
                } label: {
                    Text(store.isInstalled(plugin) ? (hebrew ? "הסר" : "Remove") : (hebrew ? "הוסף" : "Add"))
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderless)
                .tint(store.isInstalled(plugin) ? .secondary : .accentColor)
                .accessibilityIdentifier("plugin-install-" + plugin.id)
            } else {
                selectButton(plugin)
            }
        }
        .padding(.vertical, 4)
    }

    private func componentResult(_ plugin: LabPlugin, _ component: LabPluginComponent) -> some View {
        HStack(spacing: 12) {
            LabPluginIcon(plugin: plugin, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(component.title).font(.subheadline.weight(.semibold))
                Text(plugin.title + " · " + component.kind.title(hebrew)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if management {
                NavigationLink(hebrew ? "פרטים" : "Details") {
                    LabPluginDetail(store: store, plugin: plugin, hebrew: hebrew, management: true, onSelection: onSelection)
                }
                .font(.caption)
            } else {
                selectButton(plugin, component)
            }
        }
        .padding(.vertical, 4)
    }

    private func selectButton(_ plugin: LabPlugin, _ component: LabPluginComponent? = nil) -> some View {
        Button {
            if store.toggle(plugin, component) { onSelection() }
        } label: {
            Image(systemName: store.contains(plugin, component) ? "checkmark.circle.fill" : "plus.circle")
                .font(.title2)
                .foregroundStyle(store.contains(plugin, component) ? Color.accentColor : Color.secondary)
                .frame(minWidth: 38, minHeight: 40)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel((store.contains(plugin, component) ? (hebrew ? "הסר " : "Remove ") : (hebrew ? "בחר " : "Select ")) + (component?.title ?? plugin.title))
        .accessibilityIdentifier("plugin-select-" + plugin.id + "-" + (component?.id ?? "all"))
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
                        Text(hebrew ? "חבילת הדגמה מקומית" : "Local sample package")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)
                if management {
                    Button(store.isInstalled(plugin) ? (hebrew ? "הסר מהמעבדה" : "Remove from lab") : (hebrew ? "הוסף למעבדה" : "Add to lab")) {
                        store.toggleInstallation(plugin)
                    }
                    .accessibilityIdentifier("plugin-detail-install")
                }
                if store.isInstalled(plugin) {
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
                                    if store.isInstalled(plugin) {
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
