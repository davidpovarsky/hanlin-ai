import HanlinLocalization
#if canImport(SwiftUI) && canImport(Charts) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import Charts
import HanlinPresentationKit

/// Rendering only: all expressions, $bindings and action plans come from the
/// original lang-core evaluator. The catalog prompt lists these actual mappings.
struct NativeOpenUINode: View {
    let value: PresentationValue
    let runtime: OpenUIBridgeModel
    let configuration: OpenUIRendererConfiguration
    @State private var tabsSelection = TabsSelection()
    @State private var accordionSelection = AccordionSelection()
    @State private var galleryMount: GalleryMount?
    @State private var selectedGalleryImage: GalleryPreview?
    @State private var photoInspection: HanlinPhotoInspectionRequest?
    @State private var chartInspection: String?
    @Environment(\.hanlinInspectionScope) private var inspectionScope
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Local state of the original Tabs view, scoped like React's keyed renderer.
    /// The content sizes come from the existing JS evaluator, before projection.
    private struct TabsInput: Equatable {
        let runtime: ObjectIdentifier
        let renderer: PresentationRendererGeneration?
        let nodeID: String
        let items: [PresentationValue]
        let contentSizes: [PresentationValue]

        func hasSameMount(as other: Self) -> Bool {
            runtime == other.runtime && renderer == other.renderer && nodeID == other.nodeID
        }
        var firstValue: String { items.first?.object?["props"]?.object?["value"]?.string ?? "" }
    }

    private struct TabsSelection {
        var input: TabsInput?
        var active = ""
        var userHasInteracted = false
        var previousContentSizes: [String: Double] = [:]

        mutating func update(_ next: TabsInput) {
            if input.map({ !$0.hasSameMount(as: next) }) ?? true { self = .init() }
            input = next
            if active.isEmpty { active = next.firstValue }
            guard !userHasInteracted else { return }
            var candidate: String?
            var nextSizes: [String: Double] = [:]
            for metric in next.contentSizes {
                guard let value = metric.object?["value"]?.string,
                      let size = metric.object?["size"]?.number, size.isFinite, size >= 0 else { continue }
                nextSizes[value] = size
                if size > previousContentSizes[value, default: 0] { candidate = value }
            }
            previousContentSizes = nextSizes
            if let candidate, !candidate.isEmpty { active = candidate }
        }
    }

    /// The original Accordion follows only item-count growth until the user
    /// chooses or collapses a section. Values, not positions, identify selection.
    private struct AccordionInput: Equatable {
        let runtime: ObjectIdentifier
        let renderer: PresentationRendererGeneration?
        let nodeID: String
        let items: [PresentationValue]

        func hasSameMount(as other: Self) -> Bool {
            runtime == other.runtime && renderer == other.renderer && nodeID.utf8.elementsEqual(other.nodeID.utf8)
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            guard lhs.hasSameMount(as: rhs), lhs.items == rhs.items else { return false }
            // Keep the original typed source comparison, with exact JS value
            // identity for input refresh and captured-binding admission.
            return zip(lhs.items, rhs.items).allSatisfy { left, right in
                let leftValue = left.object?["props"]?.object?["value"]?.string ?? ""
                let rightValue = right.object?["props"]?.object?["value"]?.string ?? ""
                return leftValue.utf8.elementsEqual(rightValue.utf8)
            }
        }
    }

    private struct AccordionSelection {
        var input: AccordionInput?
        var active = ""
        var userHasInteracted = false
        var previousItemCount = 0

        mutating func update(_ next: AccordionInput) {
            if input.map({ !$0.hasSameMount(as: next) }) ?? true { self = .init() }
            input = next
            if !userHasInteracted, next.items.count > previousItemCount,
               let newest = next.items.last {
                active = newest.object?["props"]?.object?["value"]?.string ?? ""
            }
            // Shrink and reordering do not select a substitute. The original
            // value can become visible again if that same item returns.
            previousItemCount = next.items.count
        }
    }

    private struct GallerySource: Equatable {
        let value: PresentationValue
        let runtime: ObjectIdentifier
        let policy: OpenUIRendererPolicy
        let renderer: PresentationRendererGeneration?
        let isReady: Bool
    }

    private struct GalleryMount: Equatable {
        let id = UUID()
        let source: GallerySource
    }

    /// The original AsyncImage already owns acquisition. Retain only its loaded
    /// image while this local presentation is open; do not resolve another URL.
    private struct GalleryPreview: Identifiable {
        let id = UUID()
        let image: Image
        let alt: String
    }
    private var node: [String: PresentationValue] { value.object ?? [:] }
    private var props: [String: PresentationValue] {
        var result = node["props"]?.object ?? [:]
        if let pending = runtime.value(for: id, fallback: nil) { result["currentValue"] = pending }
        return result
    }
    private var type: String { node["typeName"]?.string ?? "" }
    private var id: String { node["id"]?.string ?? "" }
    private var enabled: Bool { node["enabled"] == .bool(true) }
    private var chartStateKey: MessageInspectionKey? {
        guard let inspectionScope, inspectionScope.part.isComplete else { return nil }
        return .init(part: inspectionScope.part, policy: inspectionScope.policy.bridgeValue, nodeID: id + ":" + type)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
        Group {
            if type == "MotionLoopGallery" {
                loopGallery
            } else if type == "MotionParallaxPhotos" {
                parallaxPhotos
            } else if HanlinMotionOriginalNode.names.contains(type) {
                HanlinMotionOriginalNode(element: .init(id: id, typeName: type, properties: props, isEnabled: enabled),
                    actions: .init(read: { runtime.value(for: id, fallback: $0) },
                        write: { runtime.field(id, value: $0) }, trigger: { runtime.action(id) }))
            } else if configuration.policy == .live, let custom = configuration.nativeComponent?(
                .init(id: id, typeName: type, properties: props, isEnabled: enabled),
                .init(read: { runtime.value(for: id, fallback: $0) },
                      write: { runtime.field(id, value: $0) }, trigger: { runtime.action(id) })) {
                custom
            } else {
            switch type {
            case "Stack", "Card", "Form", "FormControl", "Buttons", "FollowUps", "Tabs", "Accordion", "Carousel":
                layout.accessibilityElement(children: .contain)
            case "Input", "TextArea", "Select", "DatePicker", "Slider", "CheckBoxGroup", "RadioGroup", "SwitchGroup", "Chips", "OptionCards", "Button":
                control
            case "BarChart", "LineChart", "AreaChart", "HorizontalBarChart", "PieChart", "ScatterChart", "RadarChart", "RadialChart":
                chart
            case "Table", "EntityList", "ListBlock", "Steps", "ImageGallery", "Comparison", "Sources":
                collection.accessibilityElement(children: .contain)
            default:
                textOrMedia
            }
            }
        }
        .modifier(InspectionNodeAccessibility(type:type,id:id,name:text("name",fallback:id)))
        if !text("validationError").isEmpty {
            Text(text("validationError")).font(HanlinTypography.caption).foregroundStyle(.red)
                .accessibilityLabel(text("validationError"))
        }
        }
    }

    @ViewBuilder private var layout: some View {
        switch type {
        case "Stack", "Card":
            Group {
                if text("direction") == "row" && configuration.editorialStyle {
                    let nodes = array("children")
                    let imageTextPair = nodes.count == 2 &&
                        nodes[0].object?["typeName"]?.string == "Image" &&
                        nodes[1].object?["typeName"]?.string == "Stack"
                    HanlinEditorialRowLayout(spacing: max(12, gap),
                        minimumCellWidth: dynamicTypeSize.isAccessibilitySize ? 340 : 174,
                        imageTextPair: imageTextPair) {
                        children(props["children"])
                    }
                } else if text("direction") == "row" {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: gap) { children(props["children"]) }
                        VStack(alignment: .leading, spacing: gap) { children(props["children"]) }
                    }
                } else { VStack(alignment: .leading, spacing: gap) { children(props["children"]) } }
            }
            .frame(maxWidth: configuration.editorialStyle ? .infinity : nil, alignment: .leading)
            .padding(type == "Card" && text("variant") != "clear" ? (configuration.editorialStyle ? 16 : 12) : 0)
            .background(type == "Card" && text("variant") != "clear" && !configuration.editorialStyle ? Color.secondary.opacity(0.08) : .clear,
                        in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if configuration.editorialStyle && type == "Card" && text("variant") != "clear" {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.10), lineWidth: 1)
                }
            }
        case "Form":
            VStack(alignment: .leading, spacing: 14) { children(props["fields"]); children(props["buttons"]) }
        case "FormControl":
            VStack(alignment: .leading, spacing: 6) {
                Text(text("label")).font(HanlinTypography.subheadline.weight(.medium))
                children(props["input"])
                if !text("hint").isEmpty { Text(text("hint")).font(HanlinTypography.caption).foregroundStyle(.secondary) }
            }
        case "Buttons":
            if text("direction") == "column" { VStack(alignment: .leading) { children(props["buttons"]) } }
            else { ViewThatFits { HStack { children(props["buttons"]) }; VStack(alignment: .leading) { children(props["buttons"]) } } }
        case "FollowUps": VStack(alignment: .leading, spacing: 8) { children(props["items"]) }
        case "Tabs":
            let items = array("items").filter { $0.object?["props"]?.object?["value"]?.string != nil }
            let input = TabsInput(runtime: ObjectIdentifier(runtime), renderer: runtime.rendererGeneration,
                nodeID: id, items: items, contentSizes: node["tabContentSizes"]?.array ?? [])
            let active = tabsSelection.input?.hasSameMount(as: input) == true ? tabsSelection.active : ""
            let chosen = active.isEmpty ? input.firstValue : active
            VStack(alignment: .leading) {
                if !items.isEmpty {
                    Picker(hanlin: "Section", selection: Binding(get: { chosen }, set: { value in
                        guard let renderer = input.renderer, runtime.rendererGeneration == renderer,
                              tabsSelection.input == input,
                              items.contains(where: { $0.object?["props"]?.object?["value"]?.string == value }) else { return }
                        tabsSelection.userHasInteracted = true
                        tabsSelection.active = value
                    })) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            let p = item.object?["props"]?.object ?? [:]
                            Text(p["trigger"]?.string ?? "").tag(p["value"]?.string ?? "")
                        }
                    }.pickerStyle(.segmented)
                    if let item = items.first(where: { $0.object?["props"]?.object?["value"]?.string == chosen }) {
                        children(item.object?["props"]?.object?["content"])
                    }
                }
            }
            .onChange(of: input, initial: true) { _, next in tabsSelection.update(next) }
        case "Accordion":
            let items = array("items")
            let input = AccordionInput(runtime: ObjectIdentifier(runtime), renderer: runtime.rendererGeneration,
                nodeID: id, items: items)
            let active = accordionSelection.input?.hasSameMount(as: input) == true ? accordionSelection.active : ""
            VStack(alignment: .leading) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    let p = item.object?["props"]?.object ?? [:]
                    let itemValue = p["value"]?.string ?? ""
                    DisclosureGroup(p["trigger"]?.string ?? "Details", isExpanded: Binding(
                        get: { !active.isEmpty && active.utf8.elementsEqual(itemValue.utf8) },
                        set: { expanded in
                            guard let renderer = input.renderer, runtime.rendererGeneration == renderer,
                                  accordionSelection.input == input else { return }
                            let next = expanded ? itemValue : ""
                            // Original JS values use exact string identity; Swift
                            // canonical equivalence must not merge distinct IDs.
                            // Controlled Radix emits only for a changed value.
                            guard !next.utf8.elementsEqual(accordionSelection.active.utf8) else { return }
                            accordionSelection.userHasInteracted = true
                            accordionSelection.active = next
                        })) { children(p["content"]) }
                }
            }
            .onChange(of: input, initial: true) { _, next in accordionSelection.update(next) }
        case "Carousel":
            ScrollView(.horizontal) { HStack(alignment: .top, spacing: 12) {
                ForEach(Array(array("children").enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading) { children(item) }.containerRelativeFrame(.horizontal)
                }
            }.scrollTargetLayout() }.scrollTargetBehavior(.viewAligned)
        default: EmptyView()
        }
    }

    @ViewBuilder private var control: some View {
        switch type {
        case "Input":
            if text("type") == "password" { SecureField(text("placeholder"), text: stringBinding).textFieldStyle(.roundedBorder).disabled(!enabled) }
            else {
                TextField(text("placeholder"), text: stringBinding).textFieldStyle(.roundedBorder)
                    #if canImport(UIKit)
                    .keyboardType(text("type") == "number" ? .decimalPad : text("type") == "email" ? .emailAddress : .default)
                    #endif
                    .disabled(!enabled)
            }
        case "TextArea": TextField(text("placeholder"), text: stringBinding, axis: .vertical).lineLimit(3...8).textFieldStyle(.roundedBorder).disabled(!enabled)
        case "Select", "RadioGroup":
            Picker(text("name"), selection: stringBinding) {
                ForEach(Array(array("items").enumerated()), id: \.offset) { _, item in
                    let p = item.object?["props"]?.object ?? [:]
                    Text(p["label"]?.string ?? "").tag(p["value"]?.string ?? "")
                }
            }.pickerStyle(.menu).disabled(!enabled)
        case "DatePicker":
            if text("mode") == "range" {
                VStack(alignment: .leading) {
                    DatePicker(hanlin: "Start date", selection: dateBinding(key: "from"), displayedComponents: [.date])
                    DatePicker(hanlin: "End date", selection: dateBinding(key: "to"),
                        in: (date(props["currentValue"]?.object?["from"]) ?? .distantPast)..., displayedComponents: [.date])
                }.disabled(!enabled)
            } else {
                DatePicker(text("name"), selection: dateBinding(), displayedComponents: [.date]).disabled(!enabled)
            }
        case "Slider":
            let minimum = number("min", fallback: 0)
            let maximum = max(minimum + 0.0001, number("max", fallback: 100))
            VStack(alignment: .leading) {
                if !text("label").isEmpty { Text(text("label")) }
                Slider(value: sliderBinding(index: 0, minimum: minimum, maximum: maximum),
                    in: minimum...maximum, step: max(0.0001, number("step", fallback: 1)))
                    .accessibilityLabel(text("label", fallback: text("name"))).disabled(!enabled)
                if (props["currentValue"]?.array?.count ?? 0) > 1 {
                    Slider(value: sliderBinding(index: 1, minimum: minimum, maximum: maximum),
                        in: minimum...maximum, step: max(0.0001, number("step", fallback: 1)))
                        .accessibilityLabel(Text("\(text("label", fallback: text("name"))) upper value", bundle: HanlinLocalization.bundle)).disabled(!enabled)
                }
            }
        case "CheckBoxGroup", "SwitchGroup": booleanGroupControl
        case "Chips", "OptionCards": selectionControl
        case "Button":
            Button(text("label"), role: text("type") == "destructive" ? .destructive : nil) { runtime.action(id) }
                .buttonStyle(.bordered).disabled(!enabled)
        default: EmptyView()
        }
    }


    @ViewBuilder private var booleanGroupControl: some View {
        let items = array("items")
        // Build the declared defaults once per render. Repeated names have the
        // same last-declaration default as the original React aggregate.
        let defaults = Self.booleanGroupValues(items: items, current: nil)
        VStack(alignment: .leading) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let itemProps = item.object?["props"]?.object ?? [:]
                let name = itemProps["name"]?.string ?? ""
                Toggle(isOn: Binding(get: {
                    // Keep the existing synchronous pending-value read: two
                    // native edits may arrive before the next tree is rendered.
                    Self.booleanGroupValue(props["currentValue"]?.object?[name],
                                           fallback: defaults[name] ?? .bool(false)) == .bool(true)
                }, set: { next in
                    guard enabled else { return }
                    var values = Self.booleanGroupValues(items: array("items"),
                                                         current: props["currentValue"])
                    values[name] = .bool(next)
                    runtime.field(id, value: .object(values))
                })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(itemProps["label"]?.string ?? name)
                        if let description = itemProps["description"]?.string, !description.isEmpty {
                            Text(description).font(HanlinTypography.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(!enabled)
                .accessibilityIdentifier("openui-native-\(type)-\(id)-item-\(index)")
            }
        }
    }

    /// Original CheckBoxGroup/SwitchGroup getAggregate semantics. Only declared
    /// names survive an edit; untouched defaults are display values, not writes.
    static func booleanGroupValues(items: [PresentationValue],
                                   current: PresentationValue?) -> [String: PresentationValue] {
        let stored = current?.object ?? [:]
        var result: [String: PresentationValue] = [:]
        for item in items {
            let properties = item.object?["props"]?.object ?? [:]
            let name = properties["name"]?.string ?? ""
            let fallback = booleanGroupValue(properties["defaultChecked"], fallback: .bool(false))
            result[name] = booleanGroupValue(stored[name], fallback: fallback)
        }
        return result
    }

    private static func booleanGroupValue(_ value: PresentationValue?,
                                          fallback: PresentationValue) -> PresentationValue {
        guard let value, value != .null else { return fallback }
        return value
    }

    @ViewBuilder private var selectionControl: some View {
        let selected = Self.selectionValues(current: props["currentValue"],
                                            defaultValue: props["defaultValue"],
                                            multiple: selectionIsMultiple)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: type == "Chips" ? 110 : 180),
                                    spacing: HanlinControlMetrics.rowSpacing)],
                  alignment: .leading, spacing: HanlinControlMetrics.rowSpacing) {
            ForEach(Array(array("items").enumerated()), id: \.offset) { index, item in
                let itemProps = item.object?["props"]?.object ?? [:]
                let itemValue = itemProps["value"]?.string ?? ""
                if !itemValue.isEmpty {
                    Button {
                        guard enabled, itemProps["disabled"] != .bool(true) else { return }
                        // A second event can arrive before SwiftUI recomputes
                        // this body. Read the original synchronous pending-value
                        // overlay now instead of toggling a captured selection.
                        let latest = Self.selectionValues(
                            current: runtime.value(for: id, fallback: props["currentValue"]),
                            defaultValue: props["defaultValue"], multiple: selectionIsMultiple)
                        runtime.field(id, value: Self.toggledSelection(latest, value: itemValue,
                                                                     multiple: selectionIsMultiple))
                    } label: {
                        selectionLabel(itemProps, selected: selected.contains(itemValue))
                            .frame(maxWidth: .infinity,
                                   minHeight: HanlinControlMetrics.minimumHitTarget, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .tint(selected.contains(itemValue) ? Color.accentColor : Color.secondary)
                    .disabled(!enabled || itemProps["disabled"] == .bool(true))
                    .accessibilityAddTraits(selected.contains(itemValue) ? .isSelected : [])
                    .accessibilityValue(selected.contains(itemValue)
                        ? String(localized: "Selected", table: "OpenUINativeComponents",
                                 bundle: HanlinLocalization.bundle)
                        : String(localized: "Not selected", table: "OpenUINativeComponents",
                                 bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("openui-native-\(type)-\(text("name", fallback: id))-option-\(index)")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func selectionLabel(_ item: [String: PresentationValue], selected: Bool) -> some View {
        if type == "Chips" {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                children(item["icon"])
                Text(item["label"]?.string ?? "").multilineTextAlignment(.leading)
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                // Use the original child renderer: its Image acquisition and
                // Markdown rules still enforce strict localPreview. Icon is
                // intentionally still an honest unsupported native component.
                children(item["topContent"])
                HStack(alignment: .firstTextBaseline) {
                    markdown(item["title"]?.string ?? "").font(HanlinTypography.headline)
                    if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                }
                if let subtitle = item["subtitle"]?.string, !subtitle.isEmpty {
                    markdown(subtitle).font(HanlinTypography.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var selectionIsMultiple: Bool {
        text("type", fallback: type == "Chips" ? "multiple" : "single") == "multiple"
    }

    /// Same scalar/array display normalization as the pinned original
    /// selectionFieldUtils. This is view projection, not another form store.
    static func selectionValues(current: PresentationValue?, defaultValue: PresentationValue?,
                                multiple: Bool) -> [String] {
        if multiple {
            if let values = current?.array { return values.compactMap(\.string) }
            if let value = current?.string { return value.isEmpty ? [] : [value] }
            if let values = defaultValue?.array { return values.compactMap(\.string) }
            if let value = defaultValue?.string { return value.isEmpty ? [] : [value] }
        } else {
            if let value = current?.string { return value.isEmpty ? [] : [value] }
            if let value = current?.array?.first?.string { return value.isEmpty ? [] : [value] }
            if let value = defaultValue?.string { return value.isEmpty ? [] : [value] }
            if let value = defaultValue?.array?.first?.string { return value.isEmpty ? [] : [value] }
        }
        return []
    }

    static func toggledSelection(_ selected: [String], value: String, multiple: Bool) -> PresentationValue {
        if !multiple { return selected.first == value ? .null : .string(value) }
        let next = selected.contains(value) ? selected.filter { $0 != value } : selected + [value]
        return .array(next.map(PresentationValue.string))
    }

    @ViewBuilder private var textOrMedia: some View {
        switch type {
        case "CardHeader", "InlineHeader":
            VStack(alignment: .leading, spacing: 4) {
                Text(text("title", fallback: text("heading"))).font(HanlinTypography.headline)
                let detail = text("subtitle", fallback: text("description"))
                if !detail.isEmpty { Text(detail).font(HanlinTypography.subheadline).foregroundStyle(.secondary) }
            }
        case "Title": Text(text("text")).font(HanlinTypography.title2.weight(.semibold)).textSelection(.enabled)
        case "Conclusion": markdown(text("text")).font(HanlinTypography.body.weight(.medium)).textSelection(.enabled)
        case "TextContent", "MarkDownRenderer", "Paragraph":
            if configuration.editorialStyle {
                markdown(text("text", fallback: text("textMarkdown")))
                    .font(editorialTextFont)
                    .foregroundStyle(text("size") == "small" ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else {
                markdown(text("text", fallback: text("textMarkdown"))).textSelection(.enabled)
            }
        case "Text", "BoldText":
            VStack(alignment: .leading, spacing: 5) {
                if configuration.editorialStyle {
                    Text(text("value"))
                        .font(text("variant") == "number" ? HanlinTypography.title2 : HanlinTypography.body)
                        .fontWeight(type == "BoldText" ? .semibold : .regular)
                        .monospacedDigit().fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(text("value")).fontWeight(type == "BoldText" ? .semibold : .regular)
                }
                if !text("subtext").isEmpty { Text(text("subtext")).font(HanlinTypography.caption).foregroundStyle(.secondary) }
            }.textSelection(.enabled)
        case "Label": Text(text("text")).font(HanlinTypography.subheadline)
        case "CodeBlock": ScrollView(.horizontal) { Text(text("codeString")).font(HanlinTypography.callout.monospaced()).textSelection(.enabled) }
        case "Separator": Divider()
        case "Image", "ImageBlock":
            inspectablePhoto(url: text("src"), alt: text("alt"))
        case "Tag": Text(text("text")).font(HanlinTypography.caption).padding(.horizontal, 8).padding(.vertical, 4).background(.quaternary, in: Capsule())
        case "TagBlock":
            ScrollView(.horizontal) { HStack { ForEach(Array(array("tags").enumerated()), id: \.offset) { _, tag in
                Text(tag.string ?? "").font(HanlinTypography.caption).padding(6).background(.quaternary, in: Capsule())
            } } }
        case "TextCallout", "Callout":
            VStack(alignment: .leading) { Text(text("title")).font(HanlinTypography.headline); Text(text("description")) }
                .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        case "SourceQuote":
            VStack(alignment: .leading, spacing: 6) {
                markdown(text("text")).textSelection(.enabled)
                if props["hasAction"] == .bool(true) {
                    Button(text("reference")) { runtime.action(id) }.font(HanlinTypography.caption).disabled(!enabled)
                } else { Text(text("reference")).font(HanlinTypography.caption) }
            }.padding(.leading, 10).overlay(alignment: .leading) { Rectangle().fill(.secondary.opacity(0.4)).frame(width: 2) }
        default:
            Text("This component is unavailable in the native renderer.", bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.callout).foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-openui-unsupported-component")
        }
    }

    @ViewBuilder private var collection: some View {
        switch type {
        case "Table":
            let sourceColumns = array("columns")
            let input = Self.dataTableInput(columns: sourceColumns, tableID: id)
            HanlinDataTable(columns: input.columns, rows: input.rows, editorialStyle: configuration.editorialStyle) { row, column in
                children(Self.dataTableValue(columns: sourceColumns, row: row.sourceIndex, column: column.sourceIndex))
            }
        case "ImageGallery":
            imageGallery
        case "EntityList":
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(array("rows").enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top) { Text(item.object?["left"]?.displayText ?? ""); Spacer(); Text(item.object?["right"]?.displayText ?? "") }
                }
            }
        case "ListBlock", "Steps":
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(array("items").enumerated()), id: \.offset) { index, item in
                    let p = item.object?["props"]?.object ?? [:]
                    if p["hasAction"] == .bool(true), let itemID = item.object?["id"]?.string {
                        Button { runtime.action(itemID) } label: { listRow(p, index: index) }
                            .buttonStyle(.plain).disabled(!enabled || item.object?["enabled"] != .bool(true))
                    } else { listRow(p, index: index) }
                }
            }
        case "Comparison":
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top) { comparisonPositions }
                VStack(alignment: .leading) { comparisonPositions }
            }
        case "Sources":
            VStack(alignment: .leading) { ForEach(Array(array("references").enumerated()), id: \.offset) { _, ref in Text(ref.displayText).font(HanlinTypography.caption) } }
        default: EmptyView()
        }
    }

    private var imageGallery: some View {
        let source = GallerySource(value: value, runtime: ObjectIdentifier(runtime), policy: configuration.policy,
                                   renderer: runtime.rendererGeneration, isReady: runtime.isReady)
        let mount = galleryMount
        let currentMount = $galleryMount
        let selection = $selectedGalleryImage
        return ScrollView(.horizontal) { HStack(alignment: .top) {
            ForEach(Array(array("images").enumerated()), id: \.offset) { index, item in
                let alt = item.object?["alt"]?.string ?? ""
                image(url: item.object?["src"]?.string ?? "", alt: alt,
                      previewIdentifier: "openui-native-gallery-image-\(id)-\(index)") { [weak runtime] loadedImage in
                    // Retained native controls must belong to this source and
                    // this actual appearance, including an equal-source remount.
                    guard let mount, mount.source == source,
                          currentMount.wrappedValue == mount, let runtime else { return }
                    if source.policy == .live {
                        guard source.isReady, let renderer = source.renderer, runtime.isReady,
                              runtime.rendererGeneration == renderer else { return }
                    } else {
                        guard configuration.bundledPreviewImage?(item.object?["src"]?.string ?? "") != nil else { return }
                    }
                    let entries = array("images").enumerated().map { offset, row in
                        HanlinPhotoInspectionEntry(id: String(offset),
                            url: row.object?["src"]?.string ?? "", alt: row.object?["alt"]?.string ?? "",
                            loaded: offset == index ? loadedImage : nil)
                    }
                    photoInspection = .init(entries: entries, initialID: String(index))
                }
                .frame(width: 220)
                .disabled(mount?.source != source ||
                    (source.policy == .live && (!source.isReady || source.renderer == nil)))
            }
        } }
        .onAppear {
            selection.wrappedValue = nil
            photoInspection = nil
            currentMount.wrappedValue = GalleryMount(source: source)
        }
        .onChange(of: source) { _, next in
            selection.wrappedValue = nil
            photoInspection = nil
            if currentMount.wrappedValue != nil {
                currentMount.wrappedValue = GalleryMount(source: next)
            }
        }
        .onDisappear {
            currentMount.wrappedValue = nil
            selection.wrappedValue = nil
            photoInspection = nil
        }
        .sheet(item: $photoInspection) { request in
            HanlinPhotoInspection(request: request, configuration: configuration) { photoInspection = nil }
        }
    }

    @ViewBuilder private var comparisonPositions: some View {
        ForEach(Array(array("positions").enumerated()), id: \.offset) { _, position in
            VStack(alignment: .leading) { Text(position.object?["title"]?.string ?? "").font(HanlinTypography.headline); Text(position.object?["text"]?.string ?? "") }.padding(8)
        }
    }

    @ViewBuilder private var chart: some View {
        if type == "RadarChart" || type == "RadialChart" {
            NativeOpenUIPolarChart(kind: type == "RadarChart" ? .radar : .radial, properties: props, editorialStyle: configuration.editorialStyle)
        } else if let projection = HanlinDataChartProjection(openUITypeName: type, properties: props) {
            HanlinDataChart(kind: projection.kind, points: projection.sourcePoints,
                            title: text("title"), height: number("height", fallback: 220),
                            isDonut: text("variant") == "donut",
                            selection: Binding(get: { chartInspection }, set: { next in
                                chartInspection = next
                                if let inspectionScope, let key = chartStateKey {
                                    inspectionScope.state.setInspectionValue(next, for: key)
                                }
                            }), editorialStyle: configuration.editorialStyle, xLabel: text("xLabel"), yLabel: text("yLabel"))
            .onChange(of: chartStateKey, initial: true) { _, key in
                chartInspection = key.flatMap { inspectionScope?.state.inspectionValue(for: $0) }
            }
        }
    }

    private func text(_ key: String, fallback: String = "") -> String { props[key]?.string ?? fallback }
    private func number(_ key: String, fallback: Double) -> Double { props[key]?.number ?? fallback }
    private func array(_ key: String) -> [PresentationValue] { props[key]?.array ?? [] }
    private var editorialTextFont: Font {
        switch text("size") {
        case "small": HanlinTypography.caption
        case "small-heavy": HanlinTypography.caption.weight(.semibold)
        case "large": HanlinTypography.title3
        case "large-heavy": HanlinTypography.headline
        default: HanlinTypography.body
        }
    }
    private var gap: CGFloat { ["none": 0, "xs": 4, "s": 8, "m": 12, "l": 16, "xl": 24, "2xl": 32][text("gap")] ?? 12 }
    private var stringBinding: Binding<String> {
        Binding(get: { text("currentValue", fallback: text("defaultValue")) }, set: { runtime.field(id, value: .string($0)) })
    }
    private func date(_ value: PresentationValue?) -> Date? {
        guard let raw = value?.object?["__hanlinOpenUIDate"]?.string ?? value?.string else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let value = formatter.date(from: raw) { return value }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }
    private func dateValue(_ value: Date) -> PresentationValue {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return .object(["__hanlinOpenUIDate": .string(formatter.string(from: value))])
    }
    private func dateBinding(key: String? = nil) -> Binding<Date> {
        Binding(get: {
            date(key.map { props["currentValue"]?.object?[$0] } ?? props["currentValue"]) ?? .now
        }, set: { next in
            if let key {
                var range = props["currentValue"]?.object ?? [:]
                range[key] = dateValue(next)
                if key == "from", let end = date(range["to"]), end < next { range["to"] = dateValue(next) }
                runtime.field(id, value: .object(range))
            } else { runtime.field(id, value: dateValue(next)) }
        })
    }
    private func sliderBinding(index: Int, minimum: Double, maximum: Double) -> Binding<Double> {
        Binding(get: {
            let values = props["currentValue"]?.array ?? []
            return min(maximum, max(minimum, values.indices.contains(index) ? values[index].number ?? minimum : minimum))
        }, set: { next in
            var values = props["currentValue"]?.array ?? [.number(minimum)]
            guard values.indices.contains(index) else { return }
            let lower = index > 0 ? values[index - 1].number ?? minimum : minimum
            let upper = index + 1 < values.count ? values[index + 1].number ?? maximum : maximum
            values[index] = .number(min(upper, max(lower, next)))
            runtime.field(id, value: .array(values))
        })
    }
    private func listRow(_ props: [String: PresentationValue], index: Int) -> some View {
        HStack(alignment: .top) {
            if text("variant") == "image", let item = props["image"]?.object {
                image(url: item["src"]?.string ?? "", alt: item["alt"]?.string ?? "").frame(width: 44)
            } else { Text("\(index + 1).", bundle: HanlinLocalization.bundle).foregroundStyle(.secondary) }
            VStack(alignment: .leading) {
                Text(props["title"]?.string ?? "").fontWeight(.medium)
                children(props["subtitle"] ?? props["details"])
                if let label = props["actionLabel"]?.string { Text(label).font(HanlinTypography.caption).foregroundStyle(.tint) }
            }
        }
    }
    /// Preserve the evaluator's original column positions, including gaps left by
    /// non-column values. Rows are positional in the original column-array schema.
    static func dataTableInput(columns source: [PresentationValue], tableID: String)
        -> (columns: [HanlinDataTableColumn], rows: [HanlinDataTableRow]) {
        let columns: [HanlinDataTableColumn] = source.enumerated().compactMap { index, value in
            guard let properties = value.object?["props"]?.object else { return nil }
            // The original Grid identifies column occurrences by position. A
            // repeated column reference must remain two columns, even when the
            // supplied node IDs match. Cell payload IDs remain untouched below.
            return .init(id: "\(tableID)/column/\(index)",
                         title: properties["label"]?.string ?? "", sourceIndex: index)
        }
        let count = columns.map { column in
            source[column.sourceIndex].object?["props"]?.object?["data"]?.array?.count ?? 0
        }.max() ?? 0
        let rows = (0..<count).map { index in
            HanlinDataTableRow(id: "\(tableID)/row/\(index)", sourceIndex: index, cells: columns.map { column in
                dataTableCell(dataTableValue(columns: source, row: index, column: column.sourceIndex) ?? .null)
            })
        }
        return (columns, rows)
    }

    /// This exact original value reaches children(_:) after any local projection.
    static func dataTableValue(columns: [PresentationValue], row: Int, column: Int) -> PresentationValue? {
        guard columns.indices.contains(column),
              let data = columns[column].object?["props"]?.object?["data"]?.array,
              data.indices.contains(row) else { return nil }
        return data[row]
    }

    /// Export completed read-only native trees through the same typed display
    /// projections, without inspecting arbitrary props, forms, bindings or actions.
    static func renderedClipboardText(_ value: PresentationValue) -> String {
        if let values = value.array {
            return values.map(renderedClipboardText).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        guard let node = value.object else { return dataTableCell(value).searchText }
        guard let type = node["typeName"]?.string, let p = node["props"]?.object else { return "" }
        switch type {
        case "Stack", "Card":
            return renderedClipboardText(p["children"] ?? .null)
        case "Table":
            let input = dataTableInput(columns: p["columns"]?.array ?? [],
                                       tableID: node["id"]?.string ?? "clipboard")
            let header = input.columns.map(\.title).joined(separator: "\t")
            return ([header] + input.rows.map { $0.cells.map(\.searchText).joined(separator: "\t") })
                .filter { !$0.isEmpty }.joined(separator: "\n")
        case "LineChart", "BarChart", "HorizontalBarChart", "PieChart":
            guard let chart = HanlinDataChartProjection(openUITypeName: type, properties: p) else { return "" }
            let rows = chart.points.compactMap { point -> String? in
                guard let number = point.value else { return nil }
                return [point.seriesLabel, point.label, PresentationValue.number(number).displayText]
                    .filter { !$0.isEmpty }.joined(separator: "\t")
            }
            return ([p["title"]?.string ?? ""] + rows).filter { !$0.isEmpty }.joined(separator: "\n")
        case "Steps":
            return (p["items"]?.array ?? []).enumerated().map { index, item in
                let props = item.object?["props"]?.object ?? [:]
                return "\(index + 1). " + (props["title"]?.string ?? "") + "\n"
                    + renderedClipboardText(props["subtitle"] ?? props["details"] ?? .null)
            }.joined(separator: "\n")
        default:
            return dataTableCell(value).searchText
        }
    }

    /// Index only the original renderer's known, visible text properties. Never
    /// search a serialized node, hidden field value, URL, binding or action payload.
    static func dataTableCell(_ value: PresentationValue) -> HanlinDataTableCell {
        switch value {
        case .null, .string, .number, .bool:
            return .init(scalar: value)
        case let .array(values):
            let text = values.map { dataTableCell($0).searchText }.filter { !$0.isEmpty }.joined(separator: " ")
            return text.isEmpty ? .empty : .init(.string(text))
        case let .object(node):
            guard let type = node["typeName"]?.string, let properties = node["props"]?.object else { return .empty }
            func text(_ key: String, fallback: String = "") -> String { properties[key]?.string ?? fallback }
            let labels: [String]
            switch type {
            case "Title", "Label", "Tag": labels = [text("text")]
            case "Conclusion": labels = [String(previewMarkdown(text("text")).characters)]
            case "TextContent", "MarkDownRenderer", "Paragraph":
                labels = [String(previewMarkdown(text("text", fallback: text("textMarkdown"))).characters)]
            case "Text", "BoldText": labels = [text("value"), text("subtext")]
            case "Button": labels = [text("label")]
            case "CodeBlock": labels = [text("codeString")]
            case "CardHeader", "InlineHeader":
                labels = [text("title", fallback: text("heading")), text("subtitle", fallback: text("description"))]
            case "TextCallout", "Callout": labels = [text("title"), text("description")]
            case "SourceQuote": labels = [String(previewMarkdown(text("text")).characters), text("reference")]
            case "Image", "ImageBlock": labels = [text("alt")]
            case "TagBlock": labels = properties["tags"]?.array?.compactMap(\.string) ?? []
            default: return .empty
            }
            let visibleText = labels.filter { !$0.isEmpty }.joined(separator: " ")
            return visibleText.isEmpty ? .empty : .init(.string(visibleText))
        }
    }


    private struct StableChild: Identifiable {
        let id: String
        let value: PresentationValue
    }
    private func stableChildren(_ values: [PresentationValue]) -> [StableChild] {
        var occurrences: [String:Int] = [:]
        return values.enumerated().map { index, value in
            let node = value.object
            let base = node?["id"]?.string.map { "node:" + (node?["typeName"]?.string ?? "") + ":" + $0 } ?? "scalar:" + String(index)
            let occurrence = occurrences[base, default: 0]
            occurrences[base] = occurrence + 1
            return .init(id: base + "#" + String(occurrence), value: value)
        }
    }

    @ViewBuilder private func children(_ value: PresentationValue?) -> some View {
        if let values = value?.array {
            ForEach(stableChildren(values)) { entry in
                let child = entry.value
                if child.object?["typeName"] != nil {
                    AnyView(NativeOpenUINode(value: child, runtime: runtime, configuration: configuration))
                } else if child != .null { scalarText(child).textSelection(.enabled) }
            }
        } else if let value, value.object?["typeName"] != nil { AnyView(NativeOpenUINode(value: value, runtime: runtime, configuration: configuration)) }
        else if let value, value != .null { scalarText(value).textSelection(.enabled) }
    }
    private func scalarText(_ value: PresentationValue) -> Text {
        if configuration.editorialStyle, let number = value.number {
            return Text(number, format: .number.precision(.fractionLength(0...3)))
        }
        return Text(value.displayText)
    }
    private func markdown(_ source: String) -> Text {
        guard configuration.policy == .localPreview else { return Text(.init(source)) }
        return Text(Self.previewMarkdown(source))
    }

    static func previewMarkdown(_ source: String) -> AttributedString {
        var result = (try? AttributedString(markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(source)
        result.link = nil
        result.imageURL = nil
        return result
    }

    @ViewBuilder private var loopGallery: some View {
        let entries = parallaxEntries
        let suppliedHeight = props["height"]
        let height = suppliedHeight?.number ?? 220
        let validHeight = suppliedHeight == nil || suppliedHeight == .null
            || suppliedHeight?.number != nil
        if !entries.isEmpty, entries.count == array("items").count,
           entries.allSatisfy({ !$0.alt.isEmpty }), validHeight,
           height.isFinite, (140...360).contains(height) {
            // Preserve the original local paging owner. Only ordered image
            // membership changes remount it; hydration, caption and URL changes
            // with the same IDs do not manufacture a new selection.
            LoopingCarousel(entries, autoplay: nil) { entry in
                depthImage(entry, entries: entries)
                    .frame(height: CGFloat(height))
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .id(entries.map(\.id))
            .frame(height: CGFloat(height))
            .allowsHitTesting(enabled)
            .disabled(!enabled)
            .accessibilityElement(children: .contain)
            .sheet(item: $photoInspection) { request in
                HanlinPhotoInspection(request: request, configuration: configuration) {
                    photoInspection = nil
                }
            }
            .onChange(of: entries.map { [$0.id, $0.url, $0.alt] }) { _, _ in
                photoInspection = nil
            }
            .onChange(of: configuration.policy) { _, _ in photoInspection = nil }
            .onChange(of: enabled) { _, current in
                if !current { photoInspection = nil }
            }
        } else {
            Text("Preview unavailable", bundle: HanlinLocalization.bundle)
                .foregroundStyle(.secondary)
        }
    }

    @State private var centeredPhotoID: String?
    @State private var depthPresentation = HanlinDepthPhotoPresentation()
    private var parallaxEntries: [HanlinPhotoInspectionEntry] {
        let items = array("items")
        guard (1...10).contains(items.count) else { return [] }
        var seen=Set<String>()
        return items.compactMap { item in
            guard let obj=item.object,let id=obj["id"]?.string,!id.isEmpty,id.count<=80,
                  seen.insert(id).inserted,let src=obj["src"]?.string,src.count<=2048,
                  let alt=obj["alt"]?.string,alt.count<=160 else { return nil }
            return .init(id:id,url:src,alt:alt,loaded:configuration.bundledPreviewImage?(src))
        }
    }
    @ViewBuilder private var parallaxPhotos: some View {
        let entries = parallaxEntries
        let source = GallerySource(value: value, runtime: ObjectIdentifier(runtime), policy: configuration.policy,
                                   renderer: runtime.rendererGeneration, isReady: runtime.isReady)
        let mount = galleryMount
        let currentMount = $galleryMount
        let interactionAllowed = admitsParallaxInteraction(mount: mount, source: source, currentMount: currentMount)
        if !entries.isEmpty && entries.count == array("items").count {
            VStack(spacing: 6) {
                if text("style") == "layered" {
                    HanlinDepthPhotoCarousel(photos: entries.map { .init(id: $0.id, title: $0.alt) }, cardWidth: 220,
                        cardHeight: min(360, max(140, number("height", fallback: 220))), presentation: depthPresentation,
                        animateEntrance: false) { item in
                        if let entry = entries.first(where: { $0.id == item.id }) {
                            depthImage(entry, entries: entries, canOpen: {
                                admitsParallaxInteraction(mount: mount, source: source, currentMount: currentMount)
                            })
                        }
                    }
                    .onChange(of: depthPresentation.selectedID) { _, id in centeredPhotoID = id }
                    .onChange(of: centeredPhotoID) { _, id in
                        if depthPresentation.selectedID != id { depthPresentation.selectedID = id }
                    }
                } else {
                    ParallaxCarousel(entries, selection: $centeredPhotoID, cardWidth: 0.78,
                                     spacing: 14, cornerRadius: 14, parallax: 0.35) { entry in
                        depthImage(entry, entries: entries, canOpen: {
                            admitsParallaxInteraction(mount: mount, source: source, currentMount: currentMount)
                        })
                    }.frame(height: min(360, max(140, number("height", fallback: 220))))
                }
                if let current = entries.first(where: { $0.id == centeredPhotoID }) ?? entries.first {
                    Text(current.alt).font(HanlinTypography.caption).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(entries) { entry in
                            Button {
                                guard admitsParallaxInteraction(mount: mount, source: source,
                                                                currentMount: currentMount) else { return }
                                withAnimation(reduceMotion ? nil : .snappy) { centeredPhotoID = entry.id }
                            } label: {
                                Circle().fill(current.id == entry.id ? Color.accentColor : .secondary.opacity(0.4))
                                    .frame(width: 7, height: 7)
                                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(Text(verbatim: entry.alt))
                                .accessibilityAddTraits(current.id == entry.id ? .isSelected : [])
                                .accessibilityIdentifier("hanlin-depth-select-" + entry.id)
                        }
                    }
                }
            }
            .allowsHitTesting(interactionAllowed)
            .disabled(!interactionAllowed)
            .scrollDisabled(!interactionAllowed)
            .accessibilityElement(children: .contain)
            .sheet(item: $photoInspection) { request in
                HanlinPhotoInspection(request: request, configuration: configuration) { photoInspection = nil }
            }
            .onAppear {
                photoInspection = nil
                currentMount.wrappedValue = GalleryMount(source: source)
            }
            .onChange(of: source) { _, next in
                // A request contains immutable IDs, captions and loaded images.
                // Any source/renderer/policy change retires that prior request.
                photoInspection = nil
                if currentMount.wrappedValue != nil {
                    currentMount.wrappedValue = GalleryMount(source: next)
                }
            }
            .onDisappear {
                currentMount.wrappedValue = nil
                photoInspection = nil
            }
        } else {
            Text("Preview unavailable", bundle: HanlinLocalization.bundle).foregroundStyle(.secondary)
        }
    }

    private func admitsParallaxInteraction(mount: GalleryMount?, source: GallerySource,
                                           currentMount: Binding<GalleryMount?>) -> Bool {
        // Retained buttons belong to this data and this actual appearance.
        // Equal-source remounts receive a new original gallery-mount identity.
        guard enabled, let mount, mount.source == source,
              currentMount.wrappedValue == mount else { return false }
        if source.policy == .live {
            guard source.isReady, let renderer = source.renderer, runtime.isReady,
                  runtime.rendererGeneration == renderer else { return false }
        }
        return true
    }

    @ViewBuilder private func depthImage(_ entry:HanlinPhotoInspectionEntry,entries:[HanlinPhotoInspectionEntry],
                                       canOpen: @escaping () -> Bool = { true }) -> some View {
        if let loaded=entry.loaded {
            depthButton(loaded,entry:entry,entries:entries,canOpen:canOpen)
        } else if configuration.policy == .live,let url=URL(string:entry.url),
                  url.scheme?.lowercased()=="https",url.host != nil,url.user == nil,url.password == nil {
            AsyncImage(url:url) { phase in
                if let loaded=phase.image { depthButton(loaded,entry:entry,entries:entries,canOpen:canOpen) }
                else if phase.error != nil {Text(entry.alt).foregroundStyle(.secondary)}
                else {ProgressView()}
            }
        } else { Text(entry.alt).foregroundStyle(.secondary) }
    }
    private func depthButton(_ loaded:Image,entry:HanlinPhotoInspectionEntry,entries:[HanlinPhotoInspectionEntry],
                             canOpen: @escaping () -> Bool = { true })->some View {
        Button {
            guard (type != "MotionLoopGallery" || enabled), canOpen() else { return }
            let pages=entries.map{current in
                HanlinPhotoInspectionEntry(id:current.id,url:current.url,alt:current.alt,loaded:current.id==entry.id ? loaded:current.loaded)
            }
            photoInspection = .init(entries:pages,initialID:entry.id)
        } label: {
            loaded.resizable().scaledToFill().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(Text(verbatim:entry.alt))
          .accessibilityIdentifier("hanlin-depth-photo-"+entry.id)
    }

    private struct InspectionNodeAccessibility: ViewModifier {
        let type: String
        let id: String
        let name: String
        func body(content: Content) -> some View {
            if type == "Image" || type == "ImageBlock" {
                content.accessibilityIdentifier("hanlin-editorial-photo")
            } else if type == "MotionStudyCard" {
                content.accessibilityIdentifier("hanlin-study-card")
            } else if type == "MotionParallaxPhotos" || type == "MotionLoopGallery" {
                content.accessibilityElement(children: .contain)
            } else {
                content.accessibilityIdentifier("openui-native-\(type)-\(name)")
            }
        }
    }

    @ViewBuilder private func inspectablePhoto(url: String, alt: String) -> some View {
        image(url: url, alt: alt, previewIdentifier: "hanlin-editorial-photo") { loaded in
            photoInspection = .init(entries: [.init(id: id, url: url, alt: alt, loaded: loaded)], initialID: id)
        }
        .sheet(item: $photoInspection) { request in
            HanlinPhotoInspection(request: request, configuration: configuration) { photoInspection = nil }
        }
        .onChange(of: url) { _, _ in photoInspection = nil }
        .onChange(of: alt) { _, _ in photoInspection = nil }
        .onChange(of: configuration.policy) { _, _ in photoInspection = nil }
    }

    @ViewBuilder private func image(url: String, alt: String,
                                   previewIdentifier: String? = nil,
                                   openPreview: (@MainActor (Image) -> Void)? = nil) -> some View {
        if configuration.policy == .localPreview {
            if let local = configuration.bundledPreviewImage?(url) {
                photoThumbnail(local, alt: alt, previewIdentifier: previewIdentifier, openPreview: openPreview)
            } else {
                Text(alt).foregroundStyle(.secondary).accessibilityLabel(alt)
            }
        } else if let admitted = URL(string: url), admitted.scheme?.lowercased() == "https",
                  admitted.host != nil, admitted.user == nil, admitted.password == nil {
            if configuration.editorialStyle {
                RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.08))
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay {
                        AsyncImage(url: admitted) { phase in
                            if let image = phase.image {
                                photoThumbnail(image, alt: alt, previewIdentifier: previewIdentifier,
                                    openPreview: openPreview, fixedSlot: false)
                            } else if phase.error != nil {
                                Text(alt).font(HanlinTypography.caption).foregroundStyle(.secondary).padding(8)
                            } else { ProgressView().accessibilityHidden(true) }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                AsyncImage(url: admitted) { phase in
                    if let image = phase.image {
                        photoThumbnail(image, alt: alt, previewIdentifier: previewIdentifier,
                                       openPreview: openPreview, fixedSlot: false)
                    } else { Text(alt).foregroundStyle(.secondary) }
                }
            }
        } else { Text(alt).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func photoThumbnail(_ image: Image, alt: String,
        previewIdentifier: String?, openPreview: (@MainActor (Image) -> Void)?,
        fixedSlot: Bool = true) -> some View {
        let photo = image.resizable().scaledToFit()
        let content = Group {
            if fixedSlot && configuration.editorialStyle {
                RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.08))
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay { photo }.clipShape(RoundedRectangle(cornerRadius: 12))
            } else { photo }
        }
        if let openPreview, let previewIdentifier {
            Button { openPreview(image) } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(alt.isEmpty ? Text("Image", bundle: HanlinLocalization.bundle) : Text(verbatim: alt))
                .accessibilityHint(Text("Open full-size image", tableName: "RichMediaUI", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier(previewIdentifier)
        } else {
            content.accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: alt)).accessibilityAddTraits(.isImage)
        }
    }
}
#endif
