import Foundation
import HanlinLocalization
import SwiftUI
import HanlinPresentationKit
import HanlinRichUI
import UniformTypeIdentifiers

/// A native, live catalogue of the exact tokens used by the app and chat SDK.
/// Sample controls own local state and never call tools or modify preferences.
public struct HanlinComponentCatalogView: View {
    @State private var query = ""
    @State private var isEnabled = true
    @State private var selected = 0
    @State private var amount = 0.5
    @State private var actionCount = 0
    @State private var previewPreset = ChatMotionPreset.relaxed
    @State private var previewExpanded = true
    #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
    @State private var catalogs: [ComponentCatalogDescriptor] = []
    @State private var catalogLoadError: String?
    #endif
    @Environment(\.locale) private var locale

    private let onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?

    /// Preserves the original read-only gallery initializer.
    public init() { onUseComponent = nil }

    /// Sends the selected original OpenUI definition and its authenticated
    /// provenance only after an explicit user action. The host decides how to
    /// use that design reference; the gallery never starts authoring.
    public init(onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?) {
        self.onUseComponent = onUseComponent
    }

    public var body: some View {
        List {
            Section(hanlin: "Inline search") {
                #if canImport(UIKit)
                HanlinSearchField(text: $query, prompt: String(localized: "Search", bundle: HanlinLocalization.bundle),
                    accessibilityIdentifier: "hanlin-catalog-search")
                #else
                TextField(hanlin: "Search", text: $query)
                #endif
            }
            if matches(["Typography", "Large title", "Title", "Section heading", "Subsection heading", "Headline", "Body · עברית · English · 中文", "Secondary text", "Callout", "Supporting text", "Caption", "Metadata"]) {
                Section(hanlin: "Typography") {
                    Text("Large title", bundle: HanlinLocalization.bundle).font(HanlinTypography.largeTitle)
                    Text("Title", bundle: HanlinLocalization.bundle).font(HanlinTypography.title)
                    Text("Section heading", bundle: HanlinLocalization.bundle).font(HanlinTypography.title2)
                    Text("Subsection heading", bundle: HanlinLocalization.bundle).font(HanlinTypography.title3)
                    Text("Headline", bundle: HanlinLocalization.bundle).font(HanlinTypography.headline)
                    Text("Body · עברית · English · 中文", bundle: HanlinLocalization.bundle).font(HanlinTypography.body)
                    Text("Secondary text", bundle: HanlinLocalization.bundle).font(HanlinTypography.subheadline)
                    Text("Callout", bundle: HanlinLocalization.bundle).font(HanlinTypography.callout)
                    Text("Supporting text", bundle: HanlinLocalization.bundle).font(HanlinTypography.footnote)
                    Text("Caption", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption)
                    Text("Metadata", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption2)
                }
            }
            if matches(["System controls", "Enabled", "Selection", "First", "Second", "Value", "Action", "Menu"]) {
                Section(hanlin: "System controls") {
                    Toggle(hanlin: "Enabled", isOn: $isEnabled)
                    Picker(hanlin: "Selection", selection: $selected) {
                        Text("First", bundle: HanlinLocalization.bundle).tag(0)
                        Text("Second", bundle: HanlinLocalization.bundle).tag(1)
                    }
                    Slider(value: $amount) { Text("Value", bundle: HanlinLocalization.bundle) }
                    Button(hanlin: "Action", systemImage: "checkmark") { actionCount += 1 }
                        .disabled(!isEnabled)
                        .accessibilityIdentifier("hanlin-catalog-action")
                    Menu(hanlin: "Menu", systemImage: "ellipsis") {
                        Button(hanlin: "First action", systemImage: "star") { select(0) }
                        Button(hanlin: "Second action", systemImage: "square.and.arrow.up") { select(1) }
                    }
                    .disabled(!isEnabled)
                    LabeledContent(hanlin: "Action", value: actionCount.formatted())
                        .accessibilityIdentifier("hanlin-catalog-action-count")
                }
            }
            if matches(["Chat animations", "Smooth and relaxed", "Height reveal", "Gentle squeeze", "Quiet fade", "No animations"]) {
                Section(hanlin: "Chat animations") {
                    Picker(hanlin: "Selection", selection: $previewPreset) {
                        Text("Smooth and relaxed", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.relaxed)
                        Text("Height reveal", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.heightReveal)
                        Text("Gentle squeeze", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.gentleSqueeze)
                        Text("Quiet fade", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.quietFade)
                        Text("No animations", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.none)
                    }
                    .accessibilityIdentifier("hanlin-catalog-motion-preset")
                    DisclosureGroup(isExpanded: $previewExpanded) {
                        Text("Body · עברית · English · 中文", bundle: HanlinLocalization.bundle)
                    } label: {
                        HanlinActivityTitle(String(localized: "Chat animations", bundle: HanlinLocalization.bundle),
                            font: HanlinTypography.body, isActive: isEnabled)
                    }
                    .disclosureGroupStyle(HanlinMotionDisclosureStyle())
                    .hanlinChatMotion(previewPreset)
                    .accessibilityIdentifier("hanlin-catalog-motion-preview")
                }
            }
            if matches(["Appearance", "Accent", "Primary text", "Secondary text", "Minimum touch target", "Page inset"]) {
                Section(hanlin: "Appearance") {
                    Label(hanlin: "Accent", systemImage: "circle.fill").foregroundStyle(.tint)
                    Label(hanlin: "Primary text", systemImage: "textformat").foregroundStyle(.primary)
                    Label(hanlin: "Secondary text", systemImage: "textformat").foregroundStyle(.secondary)
                    LabeledContent(hanlin: "Minimum touch target", value: "\(Int(HanlinControlMetrics.minimumHitTarget)) pt")
                    LabeledContent(hanlin: "Page inset", value: "\(Int(HanlinControlMetrics.pageInset)) pt")
                }
            }
            #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
            HanlinComponentPreviewCatalogSection(query: query, onUseComponent: onUseComponent,
                                                 catalogs: catalogs, loadError: catalogLoadError)
            #endif
        }
        .font(HanlinTypography.body)
        .navigationTitle(Text("Interface catalogue", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-component-catalogue")
        #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
        .task {
            // The List is mounted even before its lazy preview section has rows.
            // Loading on an empty section cannot start that section's lifecycle.
            guard catalogs.isEmpty, catalogLoadError == nil else { return }
            do { catalogs = [try OpenUICatalogs.original(), try OpenUICatalogs.torah()] }
            catch { catalogLoadError = error.localizedDescription }
        }
        #endif
    }

    private func matches(_ keys: [String]) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || keys.contains { key in
            key.localizedStandardContains(term) || String(localized: String.LocalizationValue(key),
                bundle: HanlinLocalization.bundle, locale: locale).localizedStandardContains(term)
        }
    }

    private func select(_ value: Int) {
        selected = value
        actionCount += 1
    }
}


/// Versioned documentation only; it cannot register renderers, grant
/// capabilities, or contain the user's conversation or runtime records.
public struct HanlinComponentCatalogExportButton: View {
    @Environment(\.locale) private var locale
    @State private var document: CatalogDocument?
    @State private var exports = false
    @State private var isPreparing = false
    @State private var failure: String?

    public init() {}

    private func local(_ english: String, _ hebrew: String) -> String {
        locale.language.languageCode?.identifier == "he" ? hebrew : english
    }

    public var body: some View {
        Button {
            guard !isPreparing else { return }
            isPreparing = true
            Task {
                defer { isPreparing = false }
                do {
                    let original = try OpenUICatalogs.original()
                    let torah = try OpenUICatalogs.torah()
                    var entries: [CatalogDocumentation.Entry] = []
                    for catalog in [original, torah] {
                        let metadata = try await OpenUICatalogs.componentMetadata(for: catalog.reference)
                        entries.append(.init(catalog: catalog, metadata: metadata,
                            metadataStatus: metadata == nil ? "unavailable" : "verified-bundled"))
                    }
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                    document = CatalogDocument(data: try encoder.encode(CatalogDocumentation(catalogs: entries)))
                    exports = true
                } catch { failure = local("The interface documentation could not be prepared.", "לא ניתן להכין את תיעוד הממשק.") }
            }
        } label: {
            if isPreparing { ProgressView() }
            else { Label(local("Export interface documentation", "ייצוא תיעוד הממשק"), systemImage: "doc.badge.arrow.up") }
        }
        .disabled(isPreparing)
        .accessibilityIdentifier("hanlin-interface-documentation-export")
        .fileExporter(isPresented: $exports, document: document, contentType: .json,
                      defaultFilename: "Hanlin-Interface-Catalog-v1.json") { result in
            if case .failure = result {
                failure = local("The documentation could not be exported.", "לא ניתן לייצא את התיעוד.")
            }
        }
        .alert(local("Interface documentation", "תיעוד ממשק"), isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button(hanlin: "OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }

    private struct CatalogDocumentation: Encodable {
        struct Entry: Encodable {
            let catalog: ComponentCatalogDescriptor
            let metadata: OpenUIComponentMetadata?
            let metadataStatus: String
        }
        let schemaVersion = 1
        let purpose = "Model-facing documentation. Use only the actual supported catalog and host capabilities."
        let catalogs: [Entry]
    }

    private struct CatalogDocument: FileDocument {
        static var readableContentTypes: [UTType] { [.json] }
        let data: Data
        init(data: Data) { self.data = data }
        init(configuration: ReadConfiguration) throws {
            guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
            self.data = data
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: data)
        }
    }
}
