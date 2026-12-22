import Foundation
import HanlinLocalization
import Observation
import SwiftData
import HanlinPlatformContracts
import SwiftUI
import UniformTypeIdentifiers

/// Presentation lifetime only. The original adapter owns resource validation,
/// security-scoped access, copying, cancellation cleanup and catalog commits.
@MainActor
@Observable
final class HanlinCoreAIModelImportState {
    struct ImportedModel: Equatable {
        let id: UUID
        let displayName: String
    }

    enum Phase: Equatable {
        case idle
        case importing
        case cancelling
        case cancelled
        case imported(ImportedModel)
        case failed(String)
    }

    typealias ProgressHandler = @Sendable (Double) -> Void
    typealias Operation = @MainActor (
        URL, String?, ModelContext, @escaping ProgressHandler
    ) async throws -> AllModels

    private(set) var phase: Phase = .idle
    private(set) var progress: Double?
    private let operation: Operation
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var runID: UUID?
    @ObservationIgnored private var retired = false

    init(operation: @escaping Operation = { source, name, context, progress in
        try await HanlinCoreAIModelCatalogAdapter.importAndRegister(
            from: source, displayName: name, in: context, progressHandler: progress
        )
    }) {
        self.operation = operation
    }

    var isBusy: Bool {
        phase == .importing || phase == .cancelling
    }

    var hasImportedModel: Bool {
        if case .imported = phase { return true }
        return false
    }

    /// Returning the actual task lets focused tests join the same UI operation;
    /// no second task, store or importer is created for testing.
    @discardableResult
    func start(from source: URL, displayName: String?, in context: ModelContext) -> Task<Void, Never>? {
        guard task == nil else { return nil }
        let identity = UUID()
        let operation = operation
        runID = identity
        retired = false
        phase = .importing
        progress = nil

        let started = Task { @MainActor [weak self] in
            do {
                let row = try await operation(source, displayName, context) { [weak self] fraction in
                    Task { @MainActor [weak self] in
                        self?.receiveProgress(fraction, for: identity)
                    }
                }
                // A returned row is the adapter's committed result, even if a
                // cancellation request raced with its final synchronous save.
                self?.finish(.imported(.init(id: row.id, displayName: row.presentationName)), for: identity)
            } catch is CancellationError {
                self?.finish(.cancelled, for: identity)
            } catch {
                self?.finish(.failed(error.localizedDescription), for: identity)
            }
        }
        task = started
        return started
    }

    func cancel() {
        guard task != nil else { return }
        phase = .cancelling
        task?.cancel()
    }

    /// A dismissed view cannot receive progress or a result. Keep the original
    /// task until it exits so cancellation cannot overlap a replacement import.
    func retire() {
        guard task != nil else { return }
        retired = true
        cancel()
    }

    func resetPresentation() {
        guard task == nil else { return }
        phase = .idle
        progress = nil
    }

    private func receiveProgress(_ value: Double, for identity: UUID) {
        guard runID == identity, !retired, phase == .importing, value.isFinite else { return }
        progress = min(1, max(0, value))
    }

    private func finish(_ result: Phase, for identity: UUID) {
        guard runID == identity else { return }
        runID = nil
        task = nil
        progress = nil
        phase = retired ? .idle : result
        retired = false
    }
}

/// Presented by the original Models screen with its existing ModelContext.
@MainActor
struct HanlinCoreAIModelImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var state = HanlinCoreAIModelImportState()
    @State private var selectedFolder: URL?
    @State private var displayName = ""
    @State private var showsFolderPicker = false
    @State private var pickerError: String?
    @FocusState private var nameIsFocused: Bool

    private var runtimeAvailable: Bool { HanlinCoreAIModelCatalogAdapter.runtimeAvailable }
    private var canImport: Bool {
        runtimeAvailable && selectedFolder != nil && !state.isBusy && !state.hasImportedModel
    }

    var body: some View {
        NavigationStack {
            HanlinHostForm {
                Section {
                    Text(HanlinCoreAIModelImportText.string(
                        "Choose a complete exported Core AI model folder, including its model, metadata and tokenizer."
                    ))
                    .font(HanlinTypography.footnote)
                    .hanlinSecondaryForeground()
                    if !runtimeAvailable {
                        Label(HanlinCoreAIModelImportText.string("Core AI import is unavailable on this device."),
                              systemImage: "exclamationmark.triangle")
                            .accessibilityIdentifier("hanlin-coreai-import-unavailable")
                    }
                }

                Section {
                    TextField(HanlinCoreAIModelImportText.string("Model name"), text: $displayName)
                        .textInputAutocapitalization(.words)
                        .focused($nameIsFocused)
                        .disabled(state.isBusy)
                        .accessibilityIdentifier("hanlin-coreai-import-name")

                    if let selectedFolder {
                        LabeledContent(HanlinCoreAIModelImportText.string("Selected folder"),
                                       value: selectedFolder.lastPathComponent)
                            .accessibilityIdentifier("hanlin-coreai-import-selected-folder")
                    }

                    Button {
                        nameIsFocused = false
                        pickerError = nil
                        showsFolderPicker = true
                    } label: {
                        Label(HanlinCoreAIModelImportText.string("Choose model folder"), systemImage: "folder")
                    }
                    .disabled(!runtimeAvailable || state.isBusy)
                    .accessibilityIdentifier("hanlin-coreai-import-choose-folder")

                    Button {
                        guard let selectedFolder, canImport else { return }
                        nameIsFocused = false
                        pickerError = nil
                        state.start(from: selectedFolder, displayName: displayName, in: context)
                    } label: {
                        Label(HanlinCoreAIModelImportText.string("Import model"), systemImage: "square.and.arrow.down")
                    }
                    .disabled(!canImport)
                    .accessibilityIdentifier("hanlin-coreai-import-start")
                } header: {
                    Text(HanlinCoreAIModelImportText.string("Local model")).hanlinHostSecondaryText()
                } footer: {
                    Text(HanlinCoreAIModelImportText.string(
                        "The model is added to your library after the import completes. Your selected folder is kept."
                    )).hanlinHostSecondaryText()
                }

                statusSection

                if let pickerError {
                    Section(header: Text(HanlinCoreAIModelImportText.string("Could not select folder")).hanlinHostSecondaryText()) {
                        Text(pickerError)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("hanlin-coreai-import-picker-error")
                    }
                }
            }
            .accessibilityIdentifier("hanlin-coreai-import-form")
            .navigationTitle(HanlinCoreAIModelImportText.string("Import Core AI model"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if state.isBusy { state.cancel() }
                        else { dismiss() }
                    } label: {
                        Text(HanlinCoreAIModelImportText.string(
                            state.isBusy ? "Cancel import" : "Done"
                        ))
                    }
                    .disabled(state.phase == .cancelling)
                    .accessibilityIdentifier(state.isBusy ? "hanlin-coreai-import-cancel" : "hanlin-coreai-import-done")
                }
            }
            .fileImporter(isPresented: $showsFolderPicker, allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let folder = urls.first, !state.isBusy else { return }
                    // Keep the picker's original security-scoped URL. The adapter
                    // starts access when Import is explicitly requested and holds
                    // it until all asynchronous resource work has ended.
                    selectedFolder = folder
                    if displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        displayName = folder.lastPathComponent
                    }
                    pickerError = nil
                    state.resetPresentation()
                case .failure(let error):
                    if (error as NSError).domain == NSCocoaErrorDomain,
                       (error as NSError).code == CocoaError.userCancelled.rawValue { return }
                    pickerError = error.localizedDescription
                }
            }
            .interactiveDismissDisabled(state.isBusy)
            .onDisappear { state.retire() }
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch state.phase {
        case .idle:
            EmptyView()
        case .importing:
            Section {
                ProgressView(value: state.progress) {
                    Text(HanlinCoreAIModelImportText.string("Importing model"))
                }
                .accessibilityIdentifier("hanlin-coreai-import-progress")
                Text(HanlinCoreAIModelImportText.string("Preparing the model. This may take a while."))
                    .font(HanlinTypography.footnote)
                    .hanlinSecondaryForeground()
            }
        case .cancelling:
            Section {
                ProgressView(HanlinCoreAIModelImportText.string("Cancelling import"))
                    .accessibilityIdentifier("hanlin-coreai-import-cancelling")
                Text(HanlinCoreAIModelImportText.string("Waiting for the import to stop."))
                    .font(HanlinTypography.footnote)
                    .hanlinSecondaryForeground()
            }
        case .cancelled:
            Section {
                Label(HanlinCoreAIModelImportText.string("Import cancelled"), systemImage: "xmark.circle")
                    .accessibilityIdentifier("hanlin-coreai-import-cancelled")
            }
        case .imported(let model):
            Section {
                Label(HanlinCoreAIModelImportText.string("Model imported"), systemImage: "checkmark.circle")
                    .accessibilityIdentifier("hanlin-coreai-import-success")
                Text(model.displayName)
                    .accessibilityIdentifier("hanlin-coreai-imported-model-" + model.id.uuidString.lowercased())
                Text(HanlinCoreAIModelImportText.string("Added to your model library."))
                    .font(HanlinTypography.footnote)
                    .hanlinSecondaryForeground()
            }
        case .failed(let message):
            Section(header: Text(HanlinCoreAIModelImportText.string("Import failed")).hanlinHostSecondaryText()) {
                Text(message)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-coreai-import-error")
            }
        }
    }
}

enum HanlinCoreAIModelImportText {
    static func string(_ value: String.LocalizationValue) -> String {
        String(localized: value, table: "CoreAIModelImport", bundle: HanlinLocalization.bundle)
    }
}
