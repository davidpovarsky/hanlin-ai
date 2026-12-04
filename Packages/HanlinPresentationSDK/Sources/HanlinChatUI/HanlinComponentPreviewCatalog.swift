#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import Foundation
import Observation
import SwiftUI
import HanlinLocalization
import HanlinPresentationKit
import HanlinRichUI

/// The catalogue enumerates the bundled protocol descriptors. A sample is a
/// local composition, never a component registration or an upstream import.
struct HanlinComponentPreviewExample: Identifiable, Sendable {
    let id: String
    let components: Set<String>
    let program: String

    static func example(for component: String) -> Self? {
        guard let example = all.first(where: { $0.components.contains(component) }) else {
            return nil
        }
        // A selected chart is the visible root. The Tabs example still owns
        // the multi-chart composition; selecting Radar must not open Bar.
        let chartRoots = ["BarChart": "bar", "LineChart": "line",
                          "RadarChart": "radar", "RadialChart": "radial"]
        guard let root = chartRoots[component] else { return example }
        return .init(id: example.id, components: [component], program: chartProgram(root: root))
    }

    // Signatures come from the bundled original-prompt and the original native
    // selection/Boolean fixtures. All data is explicitly local demonstration data.
    static let all: [Self] = [
        .init(id: "form", components: ["Form", "FormControl", "Input", "TextArea", "Select", "SelectItem", "Slider"], program: """
        $name = "Example · דוגמה"
        $notes = ""
        $choice = "first"
        $level = [40]
        name = Input("name", "Name · שם", "text", {required: true}, $name)
        notes = TextArea("notes", "Notes · הערות", 3, null, $notes)
        choice = Select("choice", [SelectItem("first", "First · ראשון"), SelectItem("second", "Second · שני")], "Choose · בחירה", null, $choice)
        level = Slider("level", "discrete", 0, 100, 10, [40], "Value · ערך", null, $level)
        submit = Button("Use local example · שימוש בדוגמה", @ToAssistant("Local form example", {example: "form", name: $name, notes: $notes, choice: $choice, level: $level}))
        root = Form("catalogForm", Buttons([submit]), [FormControl("Name · שם", name), FormControl("Notes · הערות", notes), FormControl("Selection · בחירה", choice), FormControl("Value · ערך", level)])
        """),
        .init(id: "selections", components: ["Chips", "ChipItem", "OptionCards", "OptionCard"], program: """
        red = ChipItem("red", "Red · אדום")
        blue = ChipItem("blue", "Blue · כחול")
        locked = ChipItem("locked", "Disabled · לא זמין", null, true)
        chips = Chips("choices", "multiple", [red, blue, locked], {required: true}, "red")
        first = OptionCard("first", "First · ראשון", "Local example · דוגמה מקומית")
        second = OptionCard("second", "Second · שני", "Local example · דוגמה מקומית")
        cards = OptionCards("cards", "single", [first, second], {required: true})
        submit = Button("Use local choices · שימוש בבחירות", @ToAssistant("Local selection example", {example: "selections"}))
        root = Form("catalogChoices", Buttons([submit]), [FormControl("Choices · בחירות", chips), FormControl("Cards · כרטיסים", cards)])
        """),
        .init(id: "booleans", components: ["CheckBoxGroup", "CheckBoxItem", "SwitchGroup", "SwitchItem"], program: """
        $checks = {first: true, second: false}
        $switches = {first: false, second: true}
        cfirst = CheckBoxItem("First · ראשון", "Local checkbox · תיבת סימון מקומית", "first", true)
        csecond = CheckBoxItem("Second · שני", "Local checkbox · תיבת סימון מקומית", "second", false)
        checks = CheckBoxGroup("checks", [cfirst, csecond], null, $checks)
        sfirst = SwitchItem("First · ראשון", "Local switch · מתג מקומי", "first", false)
        ssecond = SwitchItem("Second · שני", "Local switch · מתג מקומי", "second", true)
        switches = SwitchGroup("switches", [sfirst, ssecond], "clear", $switches)
        submit = Button("Use local values · שימוש בערכים", @ToAssistant("Local Boolean example", {example: "booleans", checks: $checks, switches: $switches}))
        root = Stack([checks, switches, Buttons([submit])])
        """),
        .init(id: "charts", components: ["BarChart", "LineChart", "RadarChart", "RadialChart", "Series", "Tabs", "TabItem"],
            program: chartProgram(root: "tabs")),
        .init(id: "collections", components: ["Card", "CardHeader", "Table", "Col", "Carousel", "TextContent", "Stack", "Button", "Buttons"], program: """
        table = Table([Col("Example · דוגמה", ["First · ראשון", "Second · שני"]), Col("Value · ערך", [10, 20], "number")])
        first = CardHeader("First · ראשון", "Local example · דוגמה מקומית")
        second = CardHeader("Second · שני", "Local example · דוגמה מקומית")
        firstText = TextContent("Editable local source · מקור מקומי ניתן לעריכה")
        secondText = TextContent("Original native components · רכיבים מקוריים")
        cards = Carousel([[first, firstText], [second, secondText]], "card")
        submit = Button("Use local collection · שימוש באוסף", @ToAssistant("Local collection example", {example: "collections"}))
        root = Stack([Card([table]), cards, Buttons([submit])])
        """)
    ]

    private static func chartProgram(root: String) -> String {
        """
        series = [Series("Example A · דוגמה א", [10, 0, 5]), Series("Example B · דוגמה ב", [2, 4, 6])]
        labels = ["First · ראשון", "Second · שני", "Third · שלישי"]
        bar = BarChart(labels, series, "grouped")
        line = LineChart(labels, series, "linear")
        radar = RadarChart(labels, series)
        radial = RadialChart(labels, [25, 50, 0])
        tabs = Tabs([TabItem("bar", "Bar · עמודות", [bar]), TabItem("line", "Line · קו", [line]), TabItem("radar", "Radar · מכ״ם", [radar]), TabItem("radial", "Radial · מעגלי", [radial])])
        submit = Button("Use local chart · שימוש בגרף", @ToAssistant("Local chart example", {example: "charts", values: [10, 0, 5]}))
        root = Stack([\(root), Buttons([submit])])
        """
    }
}

enum HanlinComponentPreviewError: LocalizedError {
    case unavailable
    var errorDescription: String? {
        String(localized: "Preview unavailable", table: "ComponentCatalog", bundle: HanlinLocalization.bundle)
    }
}

/// Owns one ephemeral original message state. There is no conversation, engine,
/// persistence hook or production action dispatcher in this catalogue session.
@MainActor @Observable
final class HanlinComponentPreviewSession {
    let state: MessageOpenUIStateStore
    let part: MessageRichPart
    let program: String
    private(set) var lastAction: PresentationAction?

    init(catalog: ComponentCatalogDescriptor, program: String) throws {
        guard program.utf8.count <= 64_000 else { throw HanlinComponentPreviewError.unavailable }
        let torah = try OpenUICatalogs.torah()
        let host = try OpenUICatalogs.host(appID: "hanlin.component-catalogue.preview",
            research: catalog.reference == torah.reference, capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID)
        guard profile.catalogs.contains(catalog), profile.renderTargets.contains(.swiftui) else {
            throw HanlinComponentPreviewError.unavailable
        }
        self.program = program
        state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        part = .init(id: "component-preview", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .swiftui), isComplete: true)
    }

    /// OpenUI source uses exact UTF-8 bytes, not canonical String equality.
    func hasSameSourceBytes(as candidate: String) -> Bool {
        program.utf8.elementsEqual(candidate.utf8)
    }

    func receive(_ action: PresentationAction) throws {
        guard action.identity == state.identity, action.partID == part.id,
              action.name == "action",
              action.parameters["event"]?.object?["type"] == .string("continue_conversation") else {
            throw HanlinComponentPreviewError.unavailable
        }
        lastAction = action
    }

    var configuration: OpenUIRendererConfiguration {
        .init(policy: .localPreview, onPreviewAction: { [weak self] action in
            guard let self else { throw HanlinComponentPreviewError.unavailable }
            try self.receive(action)
        })
    }

    static func json<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do { return String(decoding: try encoder.encode(value), as: UTF8.self) }
        catch { return error.localizedDescription }
    }
}

@MainActor
struct HanlinComponentPreviewCatalogSection: View {
    let query: String
    let onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?
    @State private var catalogs: [ComponentCatalogDescriptor] = []
    @State private var loadError: String?

    var body: some View {
        Group {
            if let loadError {
                Section { Text(loadError).foregroundStyle(.secondary) }
            }
            ForEach(catalogs, id: \.reference) { catalog in
                let names = catalog.componentNames.sorted().filter { name in
                    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    return text.isEmpty || name.localizedStandardContains(text)
                        || catalog.reference.id.localizedStandardContains(text)
                }
                if !names.isEmpty {
                    Section {
                        ForEach(names, id: \.self) { name in
                            NavigationLink {
                                HanlinComponentPreviewDetail(catalog: catalog, component: name,
                                    onUseComponent: onUseComponent)
                            } label: {
                                HStack {
                                    Text(verbatim: name)
                                    Spacer()
                                    if HanlinComponentPreviewExample.example(for: name) == nil {
                                        catalogText("Preview unavailable")
                                            .font(HanlinTypography.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
                            }
                            .accessibilityIdentifier("hanlin-catalog-component-\(catalog.reference.id)-\(name)")
                        }
                    } header: {
                        Text(verbatim: "\(catalog.reference.id) @ \(catalog.reference.version)")
                    }
                }
            }
        }
        .task {
            guard catalogs.isEmpty, loadError == nil else { return }
            do { catalogs = [try OpenUICatalogs.original(), try OpenUICatalogs.torah()] }
            catch { loadError = error.localizedDescription }
        }
    }
}

@MainActor
private struct HanlinComponentPreviewDetail: View {
    let catalog: ComponentCatalogDescriptor
    let component: String
    let onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?
    @State private var source = ""
    @State private var session: HanlinComponentPreviewSession?
    @State private var loadError: String?
    @State private var metadata: OpenUIComponentMetadata?
    @State private var metadataLoaded = false

    private var example: HanlinComponentPreviewExample? {
        HanlinComponentPreviewExample.example(for: component)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                catalogText("Local preview. Changes stay in this screen.")
                    .font(HanlinTypography.footnote).foregroundStyle(.secondary)
                Text(verbatim: "\(catalog.reference.id) @ \(catalog.reference.version)")
                    .font(HanlinTypography.caption).foregroundStyle(.secondary)
                componentDetails
                if let session {
                    OpenUIBlock(part: session.part, state: session.state,
                        configuration: session.configuration) { _ in
                            // The original local-preview policy must never enter a
                            // production callback, even for edited source.
                            throw HanlinComponentPreviewError.unavailable
                        }
                        .id(session.state.identity)
                        .accessibilityIdentifier("hanlin-catalog-native-preview")
                    DisclosureGroup {
                        sourceEditor
                        if source.utf8.count > 64_000 {
                            catalogText("Source exceeds the 64 KB preview limit.")
                                .font(HanlinTypography.caption).foregroundStyle(.secondary)
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack { sourceActions(for: session) }
                                .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading) { sourceActions(for: session) }
                        }
                    } label: { catalogText("Preview source").frame(minHeight: HanlinControlMetrics.minimumHitTarget) }
                    DisclosureGroup {
                        code(HanlinComponentPreviewSession.json(session.state.values))
                            .accessibilityIdentifier("hanlin-catalog-preview-state")
                    } label: { catalogText("Original state").frame(minHeight: HanlinControlMetrics.minimumHitTarget) }
                    DisclosureGroup {
                        if let action = session.lastAction {
                            code(HanlinComponentPreviewSession.json(action))
                                .accessibilityIdentifier("hanlin-catalog-preview-action")
                        } else {
                            catalogText("No local action received")
                                .foregroundStyle(.secondary)
                        }
                    } label: { catalogText("Last local action").frame(minHeight: HanlinControlMetrics.minimumHitTarget) }
                } else if example == nil {
                    catalogText("Preview unavailable")
                        .font(HanlinTypography.headline)
                    catalogText("This bundled component does not yet have a local example.")
                        .foregroundStyle(.secondary)
                }
                if let loadError {
                    Text(loadError).foregroundStyle(.red).textSelection(.enabled)
                }
            }
            .padding(HanlinControlMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(Text(verbatim: component))
        .accessibilityIdentifier("hanlin-catalog-preview-detail")
        .task {
            if session == nil, source.isEmpty, let example {
                source = example.program
                apply(source)
            }
            guard !metadataLoaded else { return }
            // Preview rendering starts immediately. Optional inspection uses
            // the immutable bundle cache and never replaces its profile/state.
            let loaded = try? await OpenUICatalogs.componentMetadata(for: catalog.reference)
            guard !Task.isCancelled else { return }
            metadata = loaded
            metadataLoaded = true
        }
    }

    private var componentDetails: some View {
        DisclosureGroup {
            if let metadata, let definition = metadata.definition(named: component) {
                if metadata.childOnlyComponentNames.contains(component) {
                    catalogText("This option is rendered inside its original parent control.")
                        .font(HanlinTypography.caption).foregroundStyle(.secondary)
                }
                code(HanlinComponentPreviewSession.json(definition))
                    .accessibilityIdentifier("hanlin-catalog-component-metadata")
                catalogText("Descriptive properties. The original renderer validates inputs and actions.")
                    .font(HanlinTypography.caption).foregroundStyle(.secondary)
                if let onUseComponent, metadata.catalog == catalog.reference {
                    Button {
                        // Re-read the current loaded metadata at activation.
                        // A previous detail's selection is never a fallback.
                        guard let currentMetadata = self.metadata,
                              currentMetadata.catalog == catalog.reference,
                              let selectedDefinition = currentMetadata.definition(named: component) else { return }
                        onUseComponent(currentMetadata, selectedDefinition)
                    } label: {
                        Label {
                            catalogText("Use as design reference")
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "doc.badge.plus")
                        }
                        .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("hanlin-catalog-use-component")
                }
                DisclosureGroup {
                    code(HanlinComponentPreviewSession.json(metadata.sourcePackages))
                    code(HanlinComponentPreviewSession.json(metadata.resourceSHA256))
                } label: {
                    catalogText("Bundled source")
                        .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
                }
            } else {
                catalogText("Metadata unavailable for this component.")
                    .foregroundStyle(.secondary)
            }
        } label: {
            catalogText("Component details")
                .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
        }
    }

    @ViewBuilder
    private func sourceActions(for session: HanlinComponentPreviewSession) -> some View {
        Button { apply(source) } label: {
            catalogText("Apply")
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget, minHeight: HanlinControlMetrics.minimumHitTarget)
        }
        .buttonStyle(.borderedProminent)
        .disabled(session.hasSameSourceBytes(as: source) || source.utf8.count > 64_000)
        Button {
            guard let example else { return }
            source = example.program
            apply(source)
        } label: {
            catalogText("Reset")
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget, minHeight: HanlinControlMetrics.minimumHitTarget)
        }
        .buttonStyle(.bordered)
        ShareLink(item: source) {
            catalogText("Share source")
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget, minHeight: HanlinControlMetrics.minimumHitTarget)
        }
        .buttonStyle(.bordered)
    }

    private var sourceEditor: some View {
        TextEditor(text: $source)
            .font(.system(.caption, design: .monospaced))
            .frame(minHeight: 180, maxHeight: 240)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityLabel(catalogText("Preview source"))
            .accessibilityIdentifier("hanlin-catalog-preview-source")
    }

    private func code(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func apply(_ program: String) {
        do {
            let replacement = try HanlinComponentPreviewSession(catalog: catalog, program: program)
            session = replacement
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}

private func catalogText(_ key: String) -> Text {
    Text(LocalizedStringKey(key), tableName: "ComponentCatalog", bundle: HanlinLocalization.bundle)
}
#endif
