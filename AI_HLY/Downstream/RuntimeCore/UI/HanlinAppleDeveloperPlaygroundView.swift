import HanlinPlatformContracts
import SwiftUI
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinScriptDeviceServices

@MainActor
struct HanlinAppleDeveloperPlaygroundView: View {
    @State private var catalog: HanlinApplePlaygroundCatalog
    @State private var exportDocument: ApplePlaygroundDocument?
    @State private var exportName = "apple-capabilities.json"
    @State private var exportType = UTType.json
    @State private var exporting = false

    init(profile: HanlinAgentProfile? = nil) {
        _catalog = State(initialValue: HanlinApplePlaygroundCatalog(profile: profile))
    }

    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        HanlinHostList {
            if let scope = catalog.scope, let name = scope.profileName {
                Section {
                    LabeledContent(text("playground.profile"), value: name)
                    if let revision = scope.profileRevision {
                        LabeledContent(text("playground.profileRevision"), value: revision.formatted())
                    }
                    if !scope.freeAPI {
                        Label(text("playground.profileAPIDisabled"), systemImage: "lock")
                            .hanlinSecondaryForeground()
                    }
                } footer: { Text(text("playground.profileScopeExplanation")).hanlinHostSecondaryText() }
            }
            if let scope = catalog.scope {
                Section {
                    NavigationLink {
                        ApplePlaygroundSavedSourcesView(scope: scope)
                    } label: { Label(text("playground.savedSources"), systemImage: "folder") }
                }
            }
            Section {
                Picker(text("playground.family"), selection: $catalog.family) {
                    Text(text("playground.allFamilies")).tag("")
                    ForEach(catalog.families, id: \.self) { Text($0).tag($0) }
                }
                Picker(text("playground.consumer"), selection: $catalog.consumer) {
                    Text(text("playground.allConsumers")).tag("")
                    ForEach(catalog.consumers, id: \.self) { Text($0).tag($0) }
                }
            }
            if let error = catalog.error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    Button(text("playground.refresh")) { Task { await catalog.load() } }
                }
            }
            Section {
                if catalog.isLoading { ProgressView(text("playground.loadingCatalog")) }
                if !catalog.isLoading && catalog.visibleOperations.isEmpty {
                    ContentUnavailableView(text("playground.noOperations"), systemImage: "magnifyingglass")
                }
                ForEach(catalog.visibleOperations, id: \.operationID) { operation in
                    if let scope = catalog.scope {
                        NavigationLink {
                            HanlinAppleCapabilityDetailView(descriptor: operation, scope: scope)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ApplePlaygroundText.localized(operation.title)).font(.headline)
                                Text(operation.operationID).font(.caption.monospaced()).hanlinSecondaryForeground()
                                Text(operation.frameworks.joined(separator: " · ")).font(.caption).hanlinSecondaryForeground()
                            }
                        }
                        .accessibilityIdentifier("hanlin-apple-catalog-" + operation.operationID)
                    }
                }
            } header: {
                HStack {
                    Text(text("playground.capabilities"))
                    Spacer()
                    Text(catalog.visibleOperations.count.formatted())
                }.hanlinHostSecondaryText()
            } footer: {
                if let observed = catalog.observedAt {
                    Text(text("playground.catalogObserved") + " " + observed.formatted()).hanlinHostSecondaryText()
                }
            }
        }
        .navigationTitle(text("playground.title"))
        .searchable(text: $catalog.search, prompt: text("playground.search"))
        .accessibilityIdentifier("hanlin-apple-developer-playground")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let scope = catalog.scope {
                    NavigationLink {
                        HanlinAppleCodePlaygroundView(descriptor: nil, scope: scope)
                    } label: { Image(systemName: "chevron.left.forwardslash.chevron.right") }
                    .accessibilityLabel(text("playground.freeCode"))
                }
                Menu {
                    Button(text("playground.refresh"), systemImage: "arrow.clockwise") {
                        Task { await catalog.load() }
                    }
                    Button(text("playground.exportCatalog"), systemImage: "square.and.arrow.up") {
                        export("apple-capabilities.json", type: .json) {
                            try ApplePlaygroundSource.json(catalog.operations)
                        }
                    }
                    Button(text("playground.exportTypes"), systemImage: "curlybraces") {
                        export("apple-capabilities.d.ts", type: UTType(filenameExtension: "ts") ?? .sourceCode) {
                            try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
                        }
                    }
                    Button(text("playground.exportDocs"), systemImage: "doc.text") {
                        export("apple-capabilities.md", type: .plainText) {
                            HanlinAppleCapabilityCatalog.markdown()
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(text("playground.catalogActions"))
            }
        }
        .task { await catalog.load() }
        .refreshable { await catalog.load() }
        .fileExporter(isPresented: $exporting, document: exportDocument,
                      contentType: exportType, defaultFilename: exportName) { result in
            if case .failure(let error) = result { catalog.error = error.localizedDescription }
        }
    }

    private func export(_ name: String, type: UTType, makeText: () throws -> String) {
        do {
            exportDocument = .init(text: try makeText()); exportName = name; exportType = type
            exporting = true
        } catch { catalog.error = error.localizedDescription }
    }
}

@MainActor
private struct HanlinAppleCapabilityDetailView: View {
    let descriptor: HanlinAppleCapabilityDescriptor
    let scope: ApplePlaygroundScope
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        HanlinHostList {
            Section {
                Text(ApplePlaygroundText.localized(descriptor.summary)).textSelection(.enabled)
                Text(descriptor.operationID).font(.body.monospaced()).textSelection(.enabled)
                NavigationLink {
                    HanlinAppleCodePlaygroundView(descriptor: descriptor, scope: scope, consumer: .native)
                } label: { Label(text("playground.tryNativeAPI"), systemImage: "play.circle") }
                NavigationLink {
                    HanlinAppleCodePlaygroundView(descriptor: descriptor, scope: scope)
                } label: { Label(text("playground.tryCode"), systemImage: "chevron.left.forwardslash.chevron.right") }
            }
            Section(header: Text(text("playground.availability")).hanlinHostSecondaryText()) {
                LabeledContent(text("playground.implementation"), value: descriptor.implementationStatus)
                LabeledContent(text("playground.runtimeAvailability"), value: descriptor.runtimeAvailability)
                LabeledContent(text("playground.minimumOS"), value: descriptor.minimumIOSVersion)
                LabeledContent(text("playground.schemaRevision"), value: descriptor.schemaRevision.formatted())
                LabeledContent(text("playground.sideEffect"), value: descriptor.sideEffect)
                LabeledContent(text("playground.foreground"), value: text(descriptor.requiresForeground ? "playground.required" : "playground.notRequired"))
                LabeledContent(text("playground.systemPermission"), value: text(descriptor.mayRequestSystemPermission ? "playground.mayRequest" : "playground.notRequired"))
                if let observation = descriptor.runtimeObservation {
                    LabeledContent(text("playground.observedAt"), value: observation.observedAt.formatted())
                    ApplePlaygroundDictionaryRows(values: observation.authorization)
                    ApplePlaygroundDictionaryRows(values: observation.requirements)
                    ForEach(observation.notes, id: \.self) { Text($0).font(.footnote).textSelection(.enabled) }
                }
            }
            Section(header: Text(text("playground.nativeContract")).hanlinHostSecondaryText()) {
                Text(descriptor.swiftSymbol).font(.body.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                ApplePlaygroundCodeDisclosure(title: text("playground.requestSchema"), code: descriptor.requestSchemaJSON)
                ApplePlaygroundCodeDisclosure(title: text("playground.responseSchema"), code: descriptor.responseSchemaJSON)
            }
            Section(header: Text(text("playground.consumerSupport")).hanlinHostSecondaryText()) {
                ApplePlaygroundDictionaryRows(values: descriptor.exposure)
                if !descriptor.toolIDs.isEmpty {
                    LabeledContent(text("playground.builtInTools"), value: descriptor.toolIDs.joined(separator: ", "))
                }
            }
            Section(header: Text(text("playground.requirements")).hanlinHostSecondaryText()) {
                values(text("playground.frameworks"), descriptor.frameworks)
                values(text("playground.entitlements"), descriptor.requiredEntitlements)
                values(text("playground.usageDescriptions"), descriptor.usageDescriptions)
                values(text("playground.executionContexts"), descriptor.allowedContexts)
                ForEach(descriptor.limitations, id: \.self) { Text($0).font(.footnote).textSelection(.enabled) }
            }
            Section(header: Text(text("playground.verification")).hanlinHostSecondaryText()) {
                ApplePlaygroundDictionaryRows(values: descriptor.verification)
                ForEach(descriptor.errorSemantics, id: \.self) { Text($0).font(.footnote).textSelection(.enabled) }
            }
            Section(header: Text(text("playground.examples")).hanlinHostSecondaryText()) {
                if descriptor.examples.isEmpty { Text(text("playground.noNativeExample")).hanlinSecondaryForeground() }
                ForEach(Array(descriptor.examples.enumerated()), id: \.offset) { _, example in
                    ApplePlaygroundCodeDisclosure(title: example.consumer + " · " + example.language, code: example.code)
                    LabeledContent(text("playground.exampleVerification"), value: example.verification)
                }
            }
            Section(header: Text(text("playground.documentation")).hanlinHostSecondaryText()) {
                ForEach(descriptor.documentationURLs, id: \.self) { value in
                    if let url = URL(string: value) {
                        Link(destination: url) { Label(value, systemImage: "arrow.up.right.square") }
                    }
                }
                Text(descriptor.sourcePath).font(.caption.monospaced()).textSelection(.enabled)
                ShareLink(item: descriptor.sourcePath) {
                    Label(text("playground.shareSourcePath"), systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationTitle(ApplePlaygroundText.localized(descriptor.title))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-apple-capability-detail")
    }

    @ViewBuilder private func values(_ title: String, _ values: [String]) -> some View {
        if !values.isEmpty { LabeledContent(title, value: values.joined(separator: ", ")) }
    }
}

private struct ApplePlaygroundDictionaryRows: View {
    let values: [String: String]
    var body: some View {
        ForEach(values.keys.sorted(), id: \.self) { key in
            LabeledContent(key, value: values[key] ?? "")
                .textSelection(.enabled)
        }
    }
}

struct ApplePlaygroundCodeDisclosure: View {
    let title: String
    let code: String
    var body: some View {
        DisclosureGroup(title) {
            ScrollView(.horizontal) {
                Text(code).font(.caption.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .environment(\.layoutDirection, .leftToRight)
            ShareLink(item: code) {
                Label(ApplePlaygroundText.value("playground.share"), systemImage: "square.and.arrow.up")
            }
        }
    }
}
