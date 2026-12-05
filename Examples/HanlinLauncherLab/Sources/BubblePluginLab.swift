import SwiftUI

/// The picker is content of HanlinMorphComposer, not a presented sheet or a
/// second glass shell. Its vertical scrolling and animated size belong to
/// the canonical SDK measured page host.
struct LabBubblePluginPicker: View {
    let store: LabPluginStore
    let hebrew: Bool
    @Binding var search: String
    @Binding var filter: LabPluginKind?
    @Binding var focusedPlugin: LabPlugin?
    let onSelection: () -> Void
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var preview: LabPluginComponent?

    private var matching: [LabPlugin] {
        store.matches(search.trimmingCharacters(in: .whitespacesAndNewlines), kind: filter, installedOnly: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let plugin = focusedPlugin {
                detail(plugin)
            } else {
                searchBar
                if filter == nil && search.isEmpty { installedStrip }
                categoryBar
                if !store.selected.isEmpty {
                    selectionStrip
                }
                results
                Text(hebrew ? "הרחבות לדוגמה · ללא הפעלת כלים" : "Sample plugins · no tool execution")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plugins-inline-bubble")
        .onChange(of: focusedPlugin) { _, _ in preview = nil }
    }

    private var installedStrip: some View {
        let installed = store.catalog.filter { store.isInstalled($0) }
        let recent = store.recent.compactMap { id in installed.first { $0.id == id } }
        let items = recent.isEmpty ? Array(installed.prefix(5)) : recent
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(recent.isEmpty ? (hebrew ? "מותקנים · מומלצים" : "Installed · suggested") : (hebrew ? "בשימוש לאחרונה" : "Recently used"))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(items) { plugin in
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.26)) { focusedPlugin = plugin }
                        } label: {
                            VStack(spacing: 5) {
                                LabPluginIcon(plugin: plugin, size: 39)
                                Text(plugin.title).font(.caption2).lineLimit(1)
                                    .foregroundStyle(.primary)
                            }
                            .frame(width: 68)
                        }.buttonStyle(.plain)
                        .accessibilityIdentifier("inline-recent-" + plugin.id)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            TextField(hebrew ? "חיפוש פלוגין או יכולת" : "Find a plugin or capability", text: $search)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("inline-plugin-search")
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hebrew ? "נקה חיפוש" : "Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 42)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                category(nil, title: hebrew ? "הכל" : "All", icon: "square.grid.2x2")
                ForEach(LabPluginKind.allCases) { kind in
                    category(kind, title: kind.title(hebrew), icon: kind.icon)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func category(_ kind: LabPluginKind?, title: String, icon: String) -> some View {
        let selected = filter == kind
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { filter = kind }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption.weight(.medium))
                Text(title).font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 34)
            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            .background(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.035), in: Capsule())
            .overlay { Capsule().strokeBorder(selected ? Color.accentColor.opacity(0.18) : .clear, lineWidth: 0.8) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("inline-filter-" + (kind?.rawValue ?? "all"))
    }

    private var selectionStrip: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.accentColor)
            Text(hebrew ? "נבחרו \(store.selected.count)" : "\(store.selected.count) selected")
                .font(.caption.weight(.semibold))
            Spacer(minLength: 4)
            Button(hebrew ? "סיום" : "Done", action: onClose)
                .font(.caption.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("inline-plugins-done")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Color.accentColor.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
    }

    private var results: some View {
        VStack(spacing: 0) {
            HStack {
                Text(hebrew ? "הפלוגינים שלך" : "Your plugins")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(matching.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 5)
            .padding(.bottom, 7)
            if matching.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(.secondary)
                    Text(hebrew ? "לא נמצאו יכולות" : "No matching capabilities").font(.subheadline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                VStack(spacing: 0) {
                    ForEach(matching) { plugin in
                        if filter == nil && search.isEmpty {
                            pluginRow(plugin)
                        } else {
                            let components = matchingComponents(plugin)
                            if filter == nil && (components.isEmpty || plugin.title.localizedCaseInsensitiveContains(search)) {
                                pluginRow(plugin)
                            }
                            ForEach(components) { item in
                                componentRow(plugin, item, showPlugin: true)
                            }
                        }
                        if plugin.id != matching.last?.id {
                            Divider().padding(.horizontal, 10).opacity(0.55)
                        }
                    }
                }
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 17))
            }
        }
    }

    private func matchingComponents(_ plugin: LabPlugin) -> [LabPluginComponent] {
        plugin.components.filter { component in
            (filter == nil || filter == component.kind) && (search.isEmpty
                || plugin.title.localizedCaseInsensitiveContains(search)
                || [component.title, component.english, component.hebrew].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    private func pluginRow(_ plugin: LabPlugin) -> some View {
        HStack(spacing: 9) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { focusedPlugin = plugin }
            } label: {
                HStack(spacing: 10) {
                    LabPluginIcon(plugin: plugin, size: 39)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(plugin.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        HStack(spacing: 4) {
                            ForEach(LabPluginKind.allCases.filter { kind in plugin.components.contains { $0.kind == kind } }) { kind in
                                Image(systemName: kind.icon).font(.caption2)
                            }
                            Text(hebrew ? "\(plugin.components.count) יכולות" : "\(plugin.components.count) capabilities")
                                .font(.caption2)
                        }
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("inline-plugin-detail-" + plugin.id)
            selectionButton(plugin, nil)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func componentRow(_ plugin: LabPlugin, _ component: LabPluginComponent, showPlugin: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: component.kind.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(plugin.color)
                .frame(width: 34, height: 34)
                .background(plugin.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(component.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Text(showPlugin ? plugin.title + " · " + component.kind.title(hebrew) : component.detail(hebrew))
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Text(component.kind.mode(hebrew))
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            selectionButton(plugin, component)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func selectionButton(_ plugin: LabPlugin, _ component: LabPluginComponent?) -> some View {
        let selected = store.contains(plugin, component)
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                if store.toggle(plugin, component) { onSelection() }
            }
        } label: {
            Image(systemName: selected ? "checkmark" : "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selected ? Color.white : Color.accentColor)
                .frame(width: 30, height: 30)
                .background(selected ? Color.accentColor : Color.accentColor.opacity(0.10), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!store.isAvailable(plugin))
        .opacity(store.isAvailable(plugin) ? 1 : 0.4)
        .accessibilityLabel((selected ? (hebrew ? "הסר " : "Remove ") : (hebrew ? "בחר " : "Select ")) + (component?.title ?? plugin.title))
        .accessibilityIdentifier("inline-select-" + plugin.id + "-" + (component?.id ?? "all"))
    }

    private func detail(_ plugin: LabPlugin) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.26)) { focusedPlugin = nil }
            } label: {
                Label(hebrew ? "כל הפלוגינים" : "All plugins", systemImage: "chevron.backward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("inline-plugin-back")
            HStack(spacing: 11) {
                LabPluginIcon(plugin: plugin, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plugin.title).font(.headline)
                    Text(plugin.detail(hebrew)).font(.caption).foregroundStyle(.secondary)
                    Text(store.status(plugin, hebrew)).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                selectionButton(plugin, nil)
            }
            .padding(10)
            .background(plugin.color.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "sparkles").foregroundStyle(plugin.color)
                Text(hebrew ? "בחירת החבילה מאפשרת גילוי אוטומטי. אפשר גם לבחור כלי או Skill מדויק."
                            : "Select the package for automatic discovery, or choose a specific tool or skill.")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(.horizontal, 5)
            ForEach(LabPluginKind.allCases) { kind in
                let items = plugin.components.filter { $0.kind == kind }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(kind.title(hebrew), systemImage: kind.icon)
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.leading, 5)
                        VStack(spacing: 0) {
                            ForEach(items) { item in
                                componentRow(plugin, item)
                                if !item.dependencies.isEmpty {
                                    HStack(alignment: .top, spacing: 5) {
                                        Image(systemName: "link")
                                        Text(item.dependencies.joined(separator: " · "))
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 9)
                                }
                                if item.kind == .app {
                                    Button {
                                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.26)) {
                                            preview = preview == item ? nil : item
                                        }
                                    } label: {
                                        Label(preview == item ? (hebrew ? "סגור תצוגה" : "Close preview") : (hebrew ? "תצוגה מקדימה" : "Preview"),
                                              systemImage: "rectangle.inset.filled")
                                            .font(.caption.weight(.medium))
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 10)
                                    .accessibilityIdentifier("inline-preview-" + item.id)
                                    if preview == item {
                                        inlinePreview(plugin, item)
                                    }
                                }
                                if item.id != items.last?.id { Divider().padding(.horizontal, 10).opacity(0.55) }
                            }
                        }
                        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            if !store.selected.isEmpty { selectionStrip }
        }
    }

    private func inlinePreview(_ plugin: LabPlugin, _ item: LabPluginComponent) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(item.title).font(.subheadline.bold())
                Spacer()
                Text(hebrew ? "הדגמה" : "Demo").font(.caption2).foregroundStyle(.secondary)
            }
            if plugin.id == "sentinel" {
                HStack(alignment: .top, spacing: 14) {
                    metric("128 GB", hebrew ? "אחסון פנוי" : "Free storage")
                    metric("3", hebrew ? "שרתים" : "Servers")
                }
                ProgressView(value: 0.58).tint(plugin.color)
            } else {
                Label(hebrew ? "תצוגת דוגמה מקומית" : "Local sample view", systemImage: "square.grid.2x2")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(11)
        .background(plugin.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 9)
        .padding(.bottom, 9)
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
