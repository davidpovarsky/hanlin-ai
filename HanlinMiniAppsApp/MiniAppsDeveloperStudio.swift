import Foundation
import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinProductSplit
import HanlinScriptCompiler
import SwiftUI
import UIKit
import UniformTypeIdentifiers

nonisolated func studioText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsStudio", bundle: HanlinLocalization.bundle)
}


/// A single user's selected design reference, retained with that scene's draft.
/// It describes the original OpenUI component; it is never a MiniApp catalog,
/// renderer registration, source adapter or grant to execute an action.
struct MiniAppsStudioDesignReference: Codable, Identifiable, Sendable {
    let schemaVersion: Int
    let id: UUID
    let componentName: String
    let catalogID: String
    let catalogVersion: Int
    let sourcePackages: [String: String]
    let resourceSHA256: [String: String]
    let requiresParent: Bool
    let definitionJSON: String

    enum Failure: LocalizedError, Sendable {
        case unavailable
        nonisolated var errorDescription: String? {
            studioText("The design reference could not be restored. Remove it or choose it again.")
        }
    }

    private static let requestStart = "\n\n[HANLIN_STUDIO_DESIGN_REFERENCE_V1]\n"
    private static let requestEnd = "\n[/HANLIN_STUDIO_DESIGN_REFERENCE_V1]"
    private static let instructions = """
    Use this original OpenUI component description as a design reference only. \
    Author the MiniApp with the selected engine's installed original SDK. \
    This description does not provide an Expo, NativeScript or ScriptWidget source adapter, \
    runtime action authority or proof of compatible APIs. Respect any required parent context. \
    Use the existing validate, build and import tools and report the actual installation receipt.
    """

    func encoded() throws -> String {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    static func restored(from text: String) throws -> Self? {
        guard !text.isEmpty else { return nil }
        do {
            let reference = try JSONDecoder().decode(Self.self, from: Data(text.utf8))
            try reference.validate()
            return reference
        } catch {
            throw Failure.unavailable
        }
    }

    /// Only explicit Continue calls this. The user's description stays byte
    /// exact and the original definition/provenance travel in the same durable
    /// request as its chosen engine; selecting a gallery item queues nothing.
    func adding(to description: String) throws -> String {
        description + Self.requestStart + Self.instructions + "\n" + (try encoded()) + Self.requestEnd
    }

    static func requestContents(_ prompt: String) -> (description: String, reference: Self?) {
        guard prompt.hasSuffix(requestEnd),
              let start = prompt.range(of: requestStart, options: .backwards) else {
            return (prompt, nil)
        }
        let body = prompt[start.upperBound..<prompt.index(prompt.endIndex, offsetBy: -requestEnd.count)]
        let prefix = instructions + "\n"
        guard body.hasPrefix(prefix),
              let reference = try? restored(from: String(body.dropFirst(prefix.count))) else {
            // A user-authored or damaged suffix is still the user's complete
            // prompt. Never hide or truncate it by treating it as metadata.
            return (prompt, nil)
        }
        return (String(prompt[..<start.lowerBound]), reference)
    }

    private struct DefinitionIdentity: Decodable {
        struct Mapping: Decodable {
            struct Catalog: Decodable { let id: String; let version: Int }
            let typeName: String
            let catalog: Catalog
        }
        let mapping: Mapping
    }

    private func validate() throws {
        let mapping: DefinitionIdentity.Mapping
        do {
            mapping = try JSONDecoder().decode(DefinitionIdentity.self, from: Data(definitionJSON.utf8)).mapping
        } catch {
            throw Failure.unavailable
        }
        guard schemaVersion == 1, catalogVersion > 0,
              !componentName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !catalogID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !sourcePackages.isEmpty,
              sourcePackages.allSatisfy({ !$0.key.isEmpty && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              !resourceSHA256.isEmpty,
              resourceSHA256.allSatisfy({
                  !$0.key.isEmpty && $0.value.utf8.count == 64
                      && $0.value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
              }),
              mapping.catalog.version == catalogVersion,
              mapping.typeName.utf8.elementsEqual(componentName.utf8),
              mapping.catalog.id.utf8.elementsEqual(catalogID.utf8) else {
            throw Failure.unavailable
        }
    }
}

struct MiniAppsDeveloperStudio: View {
    @Environment(\.dismiss) private var dismiss
    @State private var creationReference: MiniAppsStudioDesignReference?
    @State private var referenceError: String?

    var body: some View {
        NavigationStack {
            List {
                Section(studioText("Projects")) {
                    NavigationLink {
                        MiniAppsStudioCreationView(onShowCatalog: { dismiss() })
                    } label: { Label(studioText("Create with AI"), systemImage: "sparkles") }
                    .accessibilityIdentifier("miniapps-studio-create-ai")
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
                        componentCatalog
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
        .sheet(item: $creationReference) { reference in
            NavigationStack {
                MiniAppsStudioCreationView(onShowCatalog: {
                    creationReference = nil
                    dismiss()
                }, initialReference: reference)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(studioText("Done")) { creationReference = nil }
                            .accessibilityIdentifier("miniapps-creation-reference-done")
                    }
                }
            }
        }
        .alert(studioText("Design reference unavailable"),
               isPresented: Binding(get: { referenceError != nil }, set: { if !$0 { referenceError = nil } })) {
            Button(studioText("OK")) { referenceError = nil }
        } message: { Text(referenceError ?? "") }
    }

    private var componentCatalog: some View {
        HanlinComponentCatalogView(onUseComponent: { metadata, definition in
            do {
                // The callback belongs to the original gallery and carries
                // only its bundled metadata, never edited preview source/state.
                guard metadata.schemaVersion == 1,
                      definition.mapping.format == .openUI,
                      definition.mapping.catalog == metadata.catalog,
                      metadata.definition(named: definition.mapping.typeName) == definition else {
                    throw MiniAppsStudioDesignReference.Failure.unavailable
                }
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                let reference = MiniAppsStudioDesignReference(
                    schemaVersion: 1, id: UUID(),
                    componentName: definition.mapping.typeName,
                    catalogID: metadata.catalog.id, catalogVersion: metadata.catalog.version,
                    sourcePackages: metadata.sourcePackages, resourceSHA256: metadata.resourceSHA256,
                    requiresParent: metadata.childOnlyComponentNames.contains(definition.mapping.typeName),
                    definitionJSON: String(decoding: try encoder.encode(definition), as: UTF8.self))
                _ = try reference.encoded()
                creationReference = reference
            } catch {
                referenceError = error.localizedDescription
            }
        })
    }
}


private struct MiniAppsStudioCreationView: View {
    let onShowCatalog: () -> Void
    let initialReference: MiniAppsStudioDesignReference?

    init(onShowCatalog: @escaping () -> Void, initialReference: MiniAppsStudioDesignReference? = nil) {
        self.onShowCatalog = onShowCatalog
        self.initialReference = initialReference
    }
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @SceneStorage("miniapps.studio.creation.prompt") private var draftPrompt = ""
    @SceneStorage("miniapps.studio.creation.engine") private var draftEngine = "expo"
    @SceneStorage("miniapps.studio.creation.selection") private var selectedRequestID = ""
    @SceneStorage("miniapps.studio.creation.reference") private var draftReference = ""
    @State private var appliedReferenceID: UUID?
    @State private var request: MiniAppCreationRequest?
    @State private var requests: [MiniAppCreationRequest] = []
    @State private var receipts: [UUID: MiniAppAuthoringTransferReceipt] = [:]
    @State private var receiptErrors: [UUID: String] = [:]
    @State private var historyError: String?
    @State private var hasLoadedHistory = false
    @State private var error: String?
    @State private var isOpening = false
    @State private var sourceOperationID: UUID?
    @State private var sourceURL: URL?

    private var receipt: MiniAppAuthoringTransferReceipt? {
        request.flatMap { receipts[$0.id] }
    }
    private var previousRequests: [MiniAppCreationRequest] { requests.filter { $0.id != request?.id } }
    private var pollRequestID: UUID? { scenePhase == .active ? request?.id : nil }
    private var isBusy: Bool { isOpening || sourceOperationID != nil }
    private var restoredDraftReference: MiniAppsStudioDesignReference? {
        try? MiniAppsStudioDesignReference.restored(from: draftReference)
    }
    private var hasInvalidDraftReference: Bool {
        !draftReference.isEmpty && restoredDraftReference == nil
    }
    private var isInstalled: Bool {
        receipt?.status == .installed && receipt?.installedPackageID?.isEmpty == false
    }

    var body: some View {
        Form {
            requestFields
            designReferenceSection
            if let request { requestStatus(request) }
            if let historyError {
                Section {
                    Label(studioText("Requests unavailable"), systemImage: "exclamationmark.triangle")
                    Text(historyError).font(.caption).textSelection(.enabled)
                    Button(studioText("Try again")) { reloadHistory() }
                }
            }
            if !previousRequests.isEmpty { requestHistory }
        }
        .navigationTitle(studioText("Create with AI"))
        .accessibilityIdentifier(hasLoadedHistory ? "miniapps-studio-creation" : "miniapps-studio-creation-loading")
        .disabled(!hasLoadedHistory)
        .overlay {
            if !hasLoadedHistory { ProgressView(studioText("Loading requests…")) }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if request != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(studioText("New request"), systemImage: "plus") {
                        request = nil
                        selectedRequestID = ""
                        error = nil
                    }
                    .disabled(isBusy)
                    .accessibilityIdentifier("miniapps-creation-new")
                }
            }
        }
        .task {
            adoptInitialReference()
            reloadHistory()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reloadHistory() }
        }
        .refreshable { reloadHistory() }
        .task(id: pollRequestID) {
            guard let id = pollRequestID else { return }
            while !Task.isCancelled {
                refreshReceipt(id)
                if receipts[id]?.status == .installed { return }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .task(id: sourceOperationID) {
            guard let operation = sourceOperationID else { return }
            defer { if sourceOperationID == operation { sourceOperationID = nil } }
            guard let request, let receipt = receipts[request.id] else { return }
            do {
                let url = try await MiniAppsStudioCreationSource.open(request: request, receipt: receipt)
                try Task.checkCancellation()
                // The real editor resolves its original descriptor and sourceRoot.
                // Do not invent a project when an archive did not retain source.
                _ = try MiniAppsStudioProject(project: url)
                sourceURL = url
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
        .navigationDestination(item: $sourceURL) { url in
            MiniAppsStudioProjectLoader(url: url)
        }
        .alert(studioText("Request unavailable"),
               isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(studioText("OK")) { error = nil }
        } message: { Text(error ?? "") }
    }

    private var requestFields: some View {
        Section {
            if let request {
                LabeledContent(studioText("Engine"), value: engineTitle(request.engine))
                let contents = MiniAppsStudioDesignReference.requestContents(request.prompt)
                Text(contents.description).textSelection(.enabled)
                    .accessibilityIdentifier("miniapps-creation-saved-prompt")
                if contents.reference != nil {
                    DisclosureGroup(studioText("Full request")) {
                        Text(request.prompt).font(.caption).textSelection(.enabled)
                    }
                }
            } else {
                Picker(studioText("Engine"), selection: $draftEngine) {
                    Text(verbatim: "Expo").tag("expo")
                    Text(verbatim: "NativeScript").tag("nativescript")
                    Text(verbatim: "ScriptWidget").tag("scriptwidget")
                }
                .accessibilityIdentifier("miniapps-creation-engine")
                TextField(studioText("Describe the MiniApp you want"), text: $draftPrompt, axis: .vertical)
                    .lineLimit(5...12)
                    .accessibilityIdentifier("miniapps-creation-prompt")
                Text(studioText("Hanlin AI will use your selected model and the original MiniApp tools."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !isInstalled {
                Button {
                    continueInHanlin()
                } label: {
                    if isOpening { ProgressView() }
                    else {
                        Label(studioText(request == nil ? "Continue in Hanlin AI" : "Open request in Hanlin AI"),
                              systemImage: "arrow.up.forward.app")
                    }
                }
                .disabled(isBusy || (request == nil && (draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !["expo", "nativescript", "scriptwidget"].contains(draftEngine)
                    || hasInvalidDraftReference)))
                .accessibilityIdentifier("miniapps-creation-continue")
            }
        } header: {
            Text(studioText(request == nil ? "New MiniApp" : "Saved request"))
        }
    }

    @ViewBuilder
    private var designReferenceSection: some View {
        if let request {
            if let reference = MiniAppsStudioDesignReference.requestContents(request.prompt).reference {
                designReferenceDetails(reference, canRemove: false)
            }
        } else if let reference = restoredDraftReference {
            designReferenceDetails(reference, canRemove: true)
        } else if hasInvalidDraftReference {
            Section(studioText("Design reference")) {
                Label(studioText("The design reference could not be restored. Remove it or choose it again."),
                      systemImage: "exclamationmark.triangle")
                    .accessibilityIdentifier("miniapps-creation-reference-error")
                Button(studioText("Remove reference"), role: .destructive) { draftReference = "" }
                    .accessibilityIdentifier("miniapps-creation-reference-remove")
            }
        }
    }

    private func designReferenceDetails(_ reference: MiniAppsStudioDesignReference, canRemove: Bool) -> some View {
        Section(studioText("Design reference")) {
            Text(verbatim: reference.componentName).font(.headline)
                .accessibilityIdentifier("miniapps-creation-reference-name")
            LabeledContent(studioText("Original catalog"),
                           value: reference.catalogID + "@" + String(reference.catalogVersion))
                .accessibilityIdentifier("miniapps-creation-reference-catalog")
            Text(studioText("The component guides the design. Hanlin AI will use the selected engine's SDK."))
                .font(.caption).foregroundStyle(.secondary)
            if reference.requiresParent {
                Text(studioText("This component belongs inside its original parent control."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            DisclosureGroup(studioText("Source information")) {
                ForEach(reference.sourcePackages.keys.sorted(), id: \.self) { package in
                    LabeledContent(package, value: reference.sourcePackages[package] ?? "")
                }
                Text(reference.definitionJSON).font(.caption.monospaced()).textSelection(.enabled)
                ForEach(reference.resourceSHA256.keys.sorted(), id: \.self) { resource in
                    VStack(alignment: .leading) {
                        Text(verbatim: resource)
                        Text(verbatim: reference.resourceSHA256[resource] ?? "")
                            .font(.caption.monospaced()).textSelection(.enabled)
                    }
                }
            }
            if canRemove {
                Button(studioText("Remove reference"), role: .destructive) { draftReference = "" }
                    .disabled(isBusy)
                    .accessibilityIdentifier("miniapps-creation-reference-remove")
            }
        }
    }

    private func adoptInitialReference() {
        guard let initialReference, appliedReferenceID != initialReference.id else { return }
        do {
            let encoded = try initialReference.encoded()
            // A deliberate new gallery selection starts a draft, not a replay
            // of the previously selected request. Keep the user's typed goal.
            draftReference = encoded
            request = nil
            selectedRequestID = ""
            appliedReferenceID = initialReference.id
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    @ViewBuilder
    private func requestStatus(_ request: MiniAppCreationRequest) -> some View {
        Section(studioText("Progress")) {
            LabeledContent(studioText("Request status"), value: statusText(receipts[request.id]))
                .accessibilityIdentifier("miniapps-creation-status")
            if let failure = receiptErrors[request.id] {
                Text(studioText("The latest status could not be read."))
                    .foregroundStyle(.secondary)
                DisclosureGroup(studioText("Details")) {
                    Text(failure).font(.caption).textSelection(.enabled)
                }
            } else if let receipt = receipts[request.id], let message = receipt.message, !message.isEmpty {
                DisclosureGroup(studioText("Details")) {
                    Text(message).font(.caption).textSelection(.enabled)
                }
            }
            if isInstalled {
                Button(studioText("Edit generated source"), systemImage: "curlybraces") {
                    sourceOperationID = UUID()
                }
                .disabled(isBusy)
                .accessibilityIdentifier("miniapps-creation-edit-source")
                if sourceOperationID != nil { ProgressView(studioText("Opening source…")) }
                Button(studioText("Open catalog"), systemImage: "square.grid.2x2", action: onShowCatalog)
                    .accessibilityIdentifier("miniapps-creation-open-catalog")
            }
            NavigationLink {
                MiniAppsStudioLibrary(isCloud: false)
            } label: {
                Label(studioText("My Projects"), systemImage: "folder")
            }
            DisclosureGroup(studioText("Request information")) {
                LabeledContent(studioText("Created"), value: request.createdAt.formatted())
                LabeledContent(studioText("Request ID"), value: request.id.uuidString.lowercased())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("miniapps-creation-request-id")
                if let packageID = receipt?.installedPackageID, !packageID.isEmpty {
                    LabeledContent(studioText("Installed package"), value: packageID)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var requestHistory: some View {
        Section(studioText("Previous requests")) {
            ForEach(previousRequests) { previous in
                Button {
                    request = previous
                    selectedRequestID = previous.id.uuidString.lowercased()
                    refreshReceipt(previous.id)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(MiniAppsStudioDesignReference.requestContents(previous.prompt).description).lineLimit(2)
                        Text(engineTitle(previous.engine) + " · " + statusText(receipts[previous.id]))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .disabled(isBusy)
                .accessibilityIdentifier("miniapps-creation-request-" + previous.id.uuidString.lowercased())
            }
        }
    }

    private func continueInHanlin() {
        guard !isBusy else { return }
        do {
            let original: MiniAppCreationRequest
            if let request {
                original = request
            } else {
                let reference = try MiniAppsStudioDesignReference.restored(from: draftReference)
                let prompt = try reference?.adding(to: draftPrompt) ?? draftPrompt
                original = try MiniAppAuthoringDelivery.prepareCreation(prompt: prompt, engine: draftEngine)
                request = original
                selectedRequestID = original.id.uuidString.lowercased()
                draftPrompt = ""
                draftReference = ""
                reloadHistory()
            }
            isOpening = true
            openURL(original.wakeURL) { opened in
                Task { @MainActor in
                    isOpening = false
                    refreshReceipt(original.id)
                    if !opened && request?.id == original.id {
                        error = studioText("Hanlin AI could not be opened. Your request is saved; try opening it again.")
                    }
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func reloadHistory() {
        defer { hasLoadedHistory = true }
        do {
            let store = try MiniAppAuthoringDelivery.store()
            requests = try store.creationRequests().sorted { $0.createdAt > $1.createdAt }
            if request == nil, !selectedRequestID.isEmpty {
                request = requests.first { $0.id.uuidString.lowercased() == selectedRequestID }
            }
            for previous in requests { refreshReceipt(previous.id) }
            historyError = nil
        } catch {
            historyError = error.localizedDescription
        }
    }

    private func refreshReceipt(_ id: UUID) {
        do {
            receipts[id] = try MiniAppAuthoringDelivery.store().receipt(for: id)
            receiptErrors[id] = nil
        } catch {
            receiptErrors[id] = error.localizedDescription
        }
    }

    private func statusText(_ receipt: MiniAppAuthoringTransferReceipt?) -> String {
        guard let receipt else { return studioText("Status unavailable") }
        switch receipt.status {
        case .queued: return studioText("Saved. Ready to open in Hanlin AI.")
        case .received: return studioText("Received by Hanlin AI")
        case .submitted: return studioText("Submitted to Hanlin AI")
        case .installed:
            return receipt.installedPackageID?.isEmpty == false
                ? studioText("Installed") : studioText("Waiting for installation confirmation")
        case .failed: return studioText("The request could not be completed")
        }
    }

    private func engineTitle(_ engine: String) -> String {
        switch engine {
        case "expo": "Expo"
        case "nativescript": "NativeScript"
        case "scriptwidget": "ScriptWidget"
        default: engine
        }
    }
}

private enum MiniAppsStudioCreationSource {
    private struct Provenance: Codable, Sendable {
        let schemaVersion: Int
        let requestID: UUID
        let installationTransferID: UUID
        let installedPackageID: String
        let archiveSHA256: String
    }

    private enum Failure: LocalizedError, Sendable {
        case notInstalled, sourceMissing, sourceChanged, conflictingCopies, metadataConflict
        nonisolated var errorDescription: String? {
            switch self {
            case .notInstalled:
                studioText("The MiniApp must finish installing before its generated source can be opened.")
            case .sourceMissing:
                studioText("This package did not retain an editable source project. Ask Hanlin AI to rebuild it with the original source.")
            case .sourceChanged:
                studioText("The generated source no longer matches this request. Your existing projects have been kept.")
            case .conflictingCopies:
                studioText("More than one source project matches this request. Open your chosen copy from My Projects.")
            case .metadataConflict:
                studioText("The source destination is already in use. Open or rename that project in My Projects before trying again.")
            }
        }
    }

    nonisolated static func open(request: MiniAppCreationRequest,
                                 receipt: MiniAppAuthoringTransferReceipt) async throws -> URL {
        let worker = Task.detached(priority: .userInitiated) {
            try materialize(request: request, receipt: receipt)
        }
        return try await withTaskCancellationHandler {
            let url = try await worker.value
            try Task.checkCancellation()
            return url
        } onCancel: { worker.cancel() }
    }

    nonisolated private static func materialize(request: MiniAppCreationRequest,
                                                receipt: MiniAppAuthoringTransferReceipt) throws -> URL {
        try Task.checkCancellation()
        guard receipt.transferID == request.id, receipt.status == .installed,
              let installedID = receipt.installedPackageID, !installedID.isEmpty,
              let installationID = receipt.installationTransferID else { throw Failure.notInstalled }
        let transfer = try MiniAppAuthoringDelivery.store().request(installationID)
        guard transfer.id == installationID, transfer.purpose == .install,
              transfer.creationRequestID == request.id else { throw Failure.sourceChanged }
        let root = try RuntimeFileLayout.default.workspace(client: .tools, identifier: "miniapp-studio")
        let workspace = try MiniAppsDeveloperWorkspace(root: root)
        let metadataName = ".miniapps-creation.json"
        func owns(_ value: Provenance) -> Bool {
            value.schemaVersion == 1 && value.requestID == request.id
                && value.installationTransferID == installationID
                && value.installedPackageID == installedID
                && value.archiveSHA256 == transfer.archiveSHA256
        }
        func existingCopy(_ relative: String) throws -> URL {
            let value = try JSONDecoder().decode(Provenance.self,
                from: workspace.read(relative + "/" + metadataName).original)
            guard owns(value) else { throw Failure.sourceChanged }
            return try workspace.url(for: relative)
        }
        var directories = [""]
        var matches: [URL] = []
        while let directory = directories.popLast() {
            try Task.checkCancellation()
            for entry in try workspace.entries(in: directory) where entry.isDirectory {
                let folder = try workspace.url(for: entry.path)
                let metadata = try workspace.url(for: entry.path + "/" + metadataName)
                if FileManager.default.fileExists(atPath: metadata.path) {
                    if let value = try? JSONDecoder().decode(Provenance.self,
                        from: workspace.read(entry.path + "/" + metadataName).original),
                       value.requestID == request.id {
                        guard owns(value) else { throw Failure.sourceChanged }
                        matches.append(folder)
                    }
                }
                if !FileManager.default.fileExists(atPath: folder.appending(path: "hanlin.authoring.json").path)
                    && !["node_modules", ".git", ".hanlin-build", ".hanlin-authoring"].contains(entry.name) {
                    directories.append(entry.path)
                }
            }
        }
        guard matches.count <= 1 else { throw Failure.conflictingCopies }
        if let existing = matches.first { return existing }

        let destination = "Created-" + request.id.uuidString.lowercased()
        if FileManager.default.fileExists(atPath: try workspace.url(for: destination).path) {
            return try existingCopy(destination)
        }
        let archive = try MiniAppAuthoringDelivery.creationArchiveURL(for: request.id)
        let staging = try workspace.url(for: ".creation-staging-" + UUID().uuidString.lowercased())
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        let center = HanlinPackageCenter()
        let package = try center.stageAndInspect(sourceURL: archive, stagingParent: staging)
        defer { try? center.discard(package) }
        guard package.source.contentSHA256 == transfer.archiveSHA256 else { throw Failure.sourceChanged }
        let descriptor = package.packageRoot.appending(path: "hanlin.authoring.json")
        guard FileManager.default.fileExists(atPath: descriptor.path),
              try descriptor.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw Failure.sourceMissing
        }
        let metadata = package.packageRoot.appending(path: metadataName)
        guard !FileManager.default.fileExists(atPath: metadata.path) else { throw Failure.metadataConflict }
        let provenance = Provenance(schemaVersion: 1, requestID: request.id,
            installationTransferID: installationID, installedPackageID: installedID,
            archiveSHA256: package.source.contentSHA256)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(provenance).write(to: metadata, options: .atomic)
        try Task.checkCancellation()
        do {
            let copied = try workspace.copyProject(from: package.packageRoot, named: destination)
            return try workspace.url(for: copied)
        } catch MiniAppsDeveloperWorkspace.Failure.alreadyExists {
            // Another window may have published the same original project after
            // our scan. Reuse only its matching provenance; never overwrite it.
            return try existingCopy(destination)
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
    @State private var copyTask: Task<Void, Never>?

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
                        .disabled(copyTask != nil)
                    Button(studioText("Import source folder"), systemImage: "square.and.arrow.down") { showsImport = true }
                        .accessibilityIdentifier("miniapps-studio-import-source-folder")
                        .disabled(copyTask != nil)
                    Button(studioText("New folder"), systemImage: "folder.badge.plus") {
                        moving = nil
                        let folderName = studioText("Default folder name")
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
        .onDisappear { copyTask?.cancel() }
        .sheet(isPresented: $showsGallery, onDismiss: refresh) {
            NavigationStack { MiniAppsStudioGallery(workspace: workspace, directory: directory) }
        }
        .sheet(item: $styling, onDismiss: refresh) { entry in
            MiniAppsFolderStyleSheet(workspace: workspace, entry: entry,
                defaultSymbol: isProject(entry) ? "curlybraces.square" : "folder")
        }
        .fileImporter(isPresented: $showsImport, allowedContentTypes: [.folder]) { result in
            do {
                importSource(try result.get())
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

    @MainActor
    private func importSource(_ source: URL) {
        guard copyTask == nil else { return }
        copyTask = Task { @MainActor in
            defer { copyTask = nil }
            do {
                try Task.checkCancellation()
                let accessed = source.startAccessingSecurityScopedResource()
                defer { if accessed { source.stopAccessingSecurityScopedResource() } }
                _ = try await workspace.copyProjectInBackground(from: { source },
                    named: source.lastPathComponent + "-" + UUID().uuidString.prefix(8), into: directory)
                guard !Task.isCancelled else { return }
                refresh()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                let failure = error as NSError
                guard failure.domain != NSCocoaErrorDomain
                    || failure.code != CocoaError.userCancelled.rawValue else { return }
                self.error = error.localizedDescription
            }
        }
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
    @State private var copyTask: Task<Void, Never>?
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
                        copyExample(sdkRoot: sdk.sdkRoot, path: example.path,
                            name: example.id + "-" + UUID().uuidString.prefix(8))
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(example.title).font(.headline)
                            Text(example.engine).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("miniapps-gallery-" + example.id)
                    .disabled(copyTask != nil)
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
        .onDisappear { copyTask?.cancel() }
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

    @MainActor
    private func copyExample(sdkRoot: String, path: String, name: String) {
        guard copyTask == nil else { return }
        copyTask = Task { @MainActor in
            defer { copyTask = nil }
            do {
                let copied = try await workspace.copyProjectInBackground(from: {
                    try MiniAppsDeveloperWorkspace(root: URL(fileURLWithPath: sdkRoot))
                        .url(for: path)
                }, named: name, into: directory)
                guard !Task.isCancelled else { return }
                imported = copied
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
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


private struct MiniAppsStudioArchiveExport: Identifiable, Sendable {
    let id: UUID
    let file: URL
    private let directory: URL

    nonisolated private init(id: UUID, file: URL, directory: URL) {
        self.id = id
        self.file = file
        self.directory = directory
    }

    nonisolated static func prepare(_ archive: URL) async throws -> Self {
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let values = try archive.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw CocoaError(.fileReadInvalidFileName)
            }
            let id = UUID()
            let directory = FileManager.default.temporaryDirectory
                .appending(path: "MiniApps-Studio-Export-" + id.uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            var retained = false
            defer { if !retained { try? FileManager.default.removeItem(at: directory) } }
            let file = directory.appending(path: archive.lastPathComponent)
            // A byte-for-byte independent copy retains the original producer's
            // exact name. No UTType preferred-extension conversion participates.
            try FileManager.default.copyItem(at: archive, to: file)
            try Task.checkCancellation()
            retained = true
            return Self(id: id, file: file, directory: directory)
        }
        return try await withTaskCancellationHandler {
            let value = try await worker.value
            guard !Task.isCancelled else {
                value.discard()
                throw CancellationError()
            }
            return value
        } onCancel: { worker.cancel() }
    }

    nonisolated func discard() {
        // This directory was created only for this export; the compiler's
        // original archive and the user's selected destination are never removed.
        try? FileManager.default.removeItem(at: directory)
    }
}


private struct MiniAppsStudioPropertiesView: View {
    @Bindable var project: MiniAppsStudioProject
    let onPreview: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var showsComponents = false
    @State private var showsBindings = false
    @State private var showsPropertyInsertion = false
    @State private var showsComposition = false
    @State private var showsStructure = false
    @State private var showsStructuredValues = false

    var body: some View {
        NavigationStack {
            Form {
                if project.engine == "expo" {
                    Section {
                        Button(studioPropertyInsertionText("Add property"), systemImage: "plus") {
                            showsPropertyInsertion = true
                        }
                        .disabled(project.isBusy || isLoading)
                        .accessibilityIdentifier("miniapps-visual-add-property")
                        Button(studioCompositionText("Add child component"), systemImage: "square.stack.3d.up.badge.a") {
                            showsComposition = true
                        }
                        .disabled(project.isBusy || isLoading)
                        .accessibilityIdentifier("miniapps-visual-add-component")
                        Button(studioStructureText("Manage children"), systemImage: "arrow.up.arrow.down") {
                            showsStructure = true
                        }
                        .disabled(project.isBusy || isLoading)
                        .accessibilityIdentifier("miniapps-visual-manage-children")
                        Button(studioStructuredText("Data and options"), systemImage: "list.bullet.rectangle") {
                            showsStructuredValues = true
                        }
                        .disabled(project.isBusy || isLoading)
                        .accessibilityIdentifier("miniapps-visual-structured-values")
                    }
                }
                if isLoading {
                    ProgressView(studioText("Reading source properties…"))
                } else if let inspection = project.visualInspection,
                          let visual = inspection.visual {
                    if let editable = inspection.editableVisual(in: project.text, engine: project.engine),
                       !editable.properties.isEmpty {
                        Section(editable.selection?.name ?? studioText("Properties")) {
                            ForEach(editable.properties) { property in
                                NavigationLink {
                                    MiniAppsStudioPropertyEditor(project: project, inspection: inspection,
                                        source: project.text, property: property)
                                } label: {
                                    LabeledContent(property.name, value: studioVisualValue(property.value))
                                }
                                .accessibilityIdentifier("miniapps-visual-property-" + property.name)
                            }
                        }
                    } else {
                        unavailable
                    }
                    if !visual.unsupportedProperties.isEmpty {
                        Section(studioText("Read-only properties")) {
                            ForEach(Array(visual.unsupportedProperties.enumerated()), id: \.offset) { item in
                                VStack(alignment: .leading, spacing: 6) {
                                    Label(item.element.name, systemImage: "lock")
                                    DisclosureGroup(studioText("Details")) {
                                        Text(item.element.reason).font(.caption).textSelection(.enabled)
                                    }
                                }
                            }
                        }
                    }
                    if let reason = visual.reason, !reason.isEmpty {
                        Section {
                            DisclosureGroup(studioText("Details")) {
                                Text(reason).font(.caption).textSelection(.enabled)
                            }
                        }
                    }
                } else {
                    unavailable
                    if let error = project.helpError {
                        Section {
                            DisclosureGroup(studioText("Details")) {
                                Text(error).font(.caption).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier("miniapps-studio-properties")
            .navigationTitle(studioText("Properties"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioText("Done")) { dismiss() }
                        .accessibilityIdentifier("miniapps-visual-done")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(studioOutlineText("Components"), systemImage: "list.bullet.indent") {
                        showsComponents = true
                    }
                    .accessibilityIdentifier("miniapps-visual-components")
                    .disabled(project.isBusy)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(studioBindingsText("Bindings & Events"), systemImage: "link") {
                        showsBindings = true
                    }
                    .accessibilityIdentifier("miniapps-visual-bindings")
                    .disabled(project.isBusy)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: onPreview) { Image(systemName: "play.fill") }
                        .accessibilityLabel(studioText("Build and install"))
                        .accessibilityIdentifier("miniapps-visual-build-install")
                        .disabled(project.isBusy)
                }
            }
            .sheet(isPresented: $showsComponents) {
                MiniAppsStudioComponentOutlineView(project: project)
            }
            .sheet(isPresented: $showsBindings) {
                MiniAppsStudioBindingsView(project: project)
            }
            .sheet(isPresented: $showsPropertyInsertion) {
                MiniAppsStudioPropertyInsertionView(project: project)
            }
            .sheet(isPresented: $showsComposition) {
                MiniAppsStudioCompositionView(project: project)
            }
            .sheet(isPresented: $showsStructure) {
                MiniAppsStudioStructureView(project: project)
            }
            .sheet(isPresented: $showsStructuredValues) {
                MiniAppsStudioStructuredValuesView(project: project)
            }
            .task(id: "\(project.version):\(project.selection.location)") {
                isLoading = true
                await project.inspect()
                guard !Task.isCancelled else { return }
                isLoading = false
            }
        }
    }

    private var unavailable: some View {
        ContentUnavailableView {
            Label(studioText("No editable properties at this position"), systemImage: "slider.horizontal.3")
        } description: {
            Text(studioText("Select a component or property in the source to edit its supported values."))
            Text(studioText("Only typed literal values in the selected source can be edited here."))
        }
    }
}

private struct MiniAppsStudioPropertyEditor: View {
    @Bindable var project: MiniAppsStudioProject
    private struct Context {
        let inspection: MiniAppsEditorInspection
        let source: String
        let property: MiniAppsEditorInspection.VisualProperty
    }
    @State private var context: Context
    private var inspection: MiniAppsEditorInspection { context.inspection }
    private var source: String { context.source }
    private var property: MiniAppsEditorInspection.VisualProperty { context.property }
    @Environment(\.dismiss) private var dismiss
    @State private var textValue: String
    @State private var booleanValue: Bool
    @State private var selectedChoice: Int
    @State private var editRequest: UUID?
    @State private var errorMessage: String?
    @State private var errorDetails: String?

    init(project: MiniAppsStudioProject, inspection: MiniAppsEditorInspection,
         source: String, property: MiniAppsEditorInspection.VisualProperty) {
        self.project = project
        // Keep the exact selection that opened this editor, even if SwiftUI
        // recomputes its parent while another window or request changes source.
        _context = State(initialValue: Context(inspection: inspection, source: source, property: property))
        let text: String
        switch property.value {
        case .string(let value): text = value
        case .number(let value): text = String(value)
        default: text = ""
        }
        _textValue = State(initialValue: text)
        if case .boolean(let value) = property.value {
            _booleanValue = State(initialValue: value)
        } else {
            _booleanValue = State(initialValue: false)
        }
        _selectedChoice = State(initialValue: property.choices?.firstIndex(where: property.isSameValue) ?? -1)
    }

    var body: some View {
        Form {
            Section(property.name) {
                valueEditor
                    .disabled(editRequest != nil || project.isBusy)
                if property.literalKind == "number", candidate == nil {
                    Text(studioText("Enter a finite number, using a decimal point if needed."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !property.documentation.isEmpty {
                    Text(property.documentation).font(.caption).textSelection(.enabled)
                }
            }
            Section {
                Button(studioText("Apply and save")) { editRequest = UUID() }
                    .accessibilityIdentifier("miniapps-visual-apply")
                    .disabled(editRequest != nil || project.isBusy || !hasChanges)
                if editRequest != nil { ProgressView() }
            }
            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.red)
                        .accessibilityIdentifier("miniapps-visual-error")
                    if let errorDetails {
                        DisclosureGroup(studioText("Details")) {
                            Text(errorDetails).font(.caption).textSelection(.enabled)
                        }
                    }
                }
            }
            Section {
                DisclosureGroup(studioText("Source information")) {
                    LabeledContent(studioText("Type"), value: property.type)
                    LabeledContent(studioText("Package"),
                                   value: property.provenance.packageName + "@" + property.provenance.packageVersion)
                    LabeledContent(studioText("Declaration"), value: property.provenance.declarationFile)
                }
                .textSelection(.enabled)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(property.name)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("miniapps-studio-property-editor")
        .task(id: editRequest) {
            guard let request = editRequest, let value = candidate else { return }
            defer { if editRequest == request { editRequest = nil } }
            errorMessage = nil
            errorDetails = nil
            do {
                try await project.applyVisual(property: property, value: value,
                                              inspection: inspection, source: source)
                guard !Task.isCancelled, editRequest == request else { return }
                dismiss()
            } catch is CancellationError {
            } catch let error as MiniAppsEditorInspection.VisualEditFailure {
                guard !Task.isCancelled, editRequest == request else { return }
                switch error {
                case .staleSource:
                    errorMessage = studioText("This source changed. Select the property again before applying an edit.")
                case .unsupported:
                    errorMessage = studioText("This property is not available for visual editing.")
                case .invalidValue:
                    errorMessage = studioText("Choose a value allowed by the original component type.")
                case .invalidProposal:
                    errorMessage = studioText("The proposed edit did not match the current source. No changes were applied.")
                case .rejected(let message):
                    errorMessage = studioText("The SDK did not accept this value.")
                    errorDetails = message
                }
            } catch {
                guard !Task.isCancelled, editRequest == request else { return }
                errorMessage = studioText("The property could not be saved.")
                errorDetails = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var valueEditor: some View {
        if let choices = property.choices {
            Picker(studioText("Value"), selection: $selectedChoice) {
                ForEach(Array(choices.enumerated()), id: \.offset) { entry in
                    Text(studioVisualValue(entry.element)).tag(entry.offset)
                }
            }
            .accessibilityIdentifier("miniapps-visual-value")
        } else if property.literalKind == "boolean" {
            Toggle(property.name, isOn: $booleanValue)
                .accessibilityIdentifier("miniapps-visual-value")
        } else if property.literalKind == "number" {
            TextField(studioText("Value"), text: $textValue)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("miniapps-visual-value")
        } else {
            TextField(studioText("Value"), text: $textValue, axis: .vertical)
                .lineLimit(1...6)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("miniapps-visual-value")
        }
    }

    private var hasChanges: Bool {
        guard let candidate else { return false }
        return !property.isSameValue(candidate)
    }

    private var candidate: RuntimeJSONValue? {
        let value: RuntimeJSONValue
        if let choices = property.choices {
            guard choices.indices.contains(selectedChoice) else { return nil }
            value = choices[selectedChoice]
        } else {
            switch property.literalKind {
            case "boolean": value = .boolean(booleanValue)
            case "string": value = .string(textValue)
            case "number":
                guard let number = Double(textValue.trimmingCharacters(in: .whitespacesAndNewlines)),
                      number.isFinite else { return nil }
                value = .number(number)
            default: return nil
            }
        }
        return property.accepts(value) ? value : nil
    }
}

private func studioVisualValue(_ value: RuntimeJSONValue) -> String {
    switch value {
    case .string(let string): string
    case .number(let number): String(number)
    case .boolean(let boolean): boolean ? "true" : "false"
    default: ""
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
    @State private var importAttemptID: UUID?
    @State private var showsPathPrompt = false
    @State private var newPath = ""
    @State private var movingPath: String?
    @State private var showsDiagnostics = false
    @State private var showsProperties = false
    @State private var exportRequest: UUID?
    @State private var archiveExport: MiniAppsStudioArchiveExport?
    @State private var showsExport = false

    private var isExporting: Bool { exportRequest != nil }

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
                .disabled(project.isBusy || isExporting)
                Spacer()
                if project.isDirty { Image(systemName: "circle.fill").font(.system(size: 6)).accessibilityLabel(studioText("Unsaved changes")) }
                if project.isBusy || isExporting { ProgressView() }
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
                .disabled(project.isBusy || isExporting)
            if let inspection = project.visualInspection {
                MiniAppsCodeInspectionView(inspection: inspection)
            }
            HStack {
                if let report = project.report {
                    Button(report.succeeded ? studioText("Validation succeeded") : studioText("Diagnostics: \(report.diagnostics.count)")) { showsDiagnostics = true }
                } else if let count = project.visualInspection?.diagnostics.count, count > 0 {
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
                    .accessibilityLabel(studioText("Validate source")).disabled(project.isBusy || isExporting)
                    .accessibilityIdentifier("miniapps-studio-validate")
                Button {
                    Task {
                        if let archive = await project.build() {
                            importAttemptID = await HanlinScriptingPlatform.shared.importPackage(from: archive)
                            showsImport = importAttemptID != nil
                        }
                    }
                } label: { Image(systemName: "play.fill") }
                    .accessibilityLabel(studioText("Build and install")).disabled(project.isBusy || isExporting)
                    .accessibilityIdentifier("miniapps-studio-build-install")
                Menu {
                    Button(studioText("Save"), systemImage: "square.and.arrow.down") { perform { try project.save() } }
                        .disabled(project.isBusy || isExporting)
                    Button(studioText("Properties"), systemImage: "slider.horizontal.3") { showsProperties = true }
                        .disabled(project.isBusy || isExporting)
                        .accessibilityIdentifier("miniapps-studio-show-properties")
                    Button(studioText("Export package"), systemImage: "square.and.arrow.up") {
                        exportRequest = UUID()
                    }
                    .disabled(project.isBusy || isExporting)
                    .accessibilityIdentifier("miniapps-studio-export-package")
                    Button(studioText("New source file"), systemImage: "doc.badge.plus") { movingPath = nil; newPath = "new.ts"; showsPathPrompt = true }
                        .disabled(project.isBusy || isExporting)
                    Button(studioText("Rename or move file"), systemImage: "folder.badge.arrow.forward") {
                        movingPath = project.selectedPath; newPath = project.selectedPath ?? ""; showsPathPrompt = true
                    }.disabled(project.isBusy || isExporting)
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
        .task(id: "\(project.version):\(project.selection.location):\(project.selectedCompletion ?? ""):\(showsProperties)") {
            guard !showsProperties else { return }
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
            NavigationStack {
                ScriptingPackageImportView(platform: .shared, existingImportAttemptID: importAttemptID)
            }
        }
        .sheet(isPresented: $showsDiagnostics) { diagnostics }
        .sheet(isPresented: $showsProperties) {
            MiniAppsStudioPropertiesView(project: project) {
                showsProperties = false
                Task {
                    if let archive = await project.build() {
                        importAttemptID = await HanlinScriptingPlatform.shared.importPackage(from: archive)
                        showsImport = importAttemptID != nil
                    }
                }
            }
        }
        .sheet(isPresented: $showsExport, onDismiss: discardExport) {
            if let archiveExport {
                HanlinDocumentExportController(urls: [archiveExport.file], initialDirectory: nil) { result in
                    if case .failure(let error) = result { project.error = error.localizedDescription }
                    showsExport = false
                }
            }
        }
        .task(id: exportRequest) {
            guard let request = exportRequest else { return }
            await prepareExport(request)
        }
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

    private func prepareExport(_ request: UUID) async {
        defer { if exportRequest == request { exportRequest = nil } }
        guard !project.isBusy, let archive = await project.build(), !Task.isCancelled else { return }
        do {
            let copy = try await MiniAppsStudioArchiveExport.prepare(archive)
            guard !Task.isCancelled, exportRequest == request else {
                copy.discard()
                return
            }
            archiveExport = copy
            showsExport = true
        } catch is CancellationError {
        } catch {
            if exportRequest == request { project.error = error.localizedDescription }
        }
    }

    private func discardExport() {
        archiveExport?.discard()
        archiveExport = nil
    }

    private var lineNumber: Int {
        let prefix = (project.text as NSString).substring(to: min(project.selection.location, project.text.utf16.count))
        return prefix.reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { project.error = error.localizedDescription }
    }

    private var diagnostics: some View {
        MiniAppsCodeDiagnosticsView(diagnostics: project.report?.diagnostics ?? project.visualInspection?.diagnostics ?? [])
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
