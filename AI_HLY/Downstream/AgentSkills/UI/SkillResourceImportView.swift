import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinLocalization

@MainActor
struct SkillResourceImportView: View {
    typealias Draft = SkillResourceImportDraft
    let isCurrent: @MainActor () -> Bool
    let inspect: @MainActor (Draft.Request, Draft.Selection, String) async throws -> Draft.Review
    let commit: @MainActor (Draft.Request, Draft.Selection, Draft.Review) throws -> Void
    let onSaved: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var request: Draft.Request
    @State private var presentation = SkillImportPresentationState()
    @State private var selection: Draft.Selection?
    @State private var destination = ""
    @State private var review: Draft.Review?
    @State private var pickerTicket: Draft.PickerTicket?
    @State private var operationID: UUID?
    @State private var operation: Task<Void, Never>?
    @State private var isActive = false
    @State private var startedPicker = false

    init(request: Draft.Request, isCurrent: @escaping @MainActor () -> Bool,
         inspect: @escaping @MainActor (Draft.Request, Draft.Selection, String) async throws -> Draft.Review,
         commit: @escaping @MainActor (Draft.Request, Draft.Selection, Draft.Review) throws -> Void,
         onSaved: @escaping @MainActor () -> Void) {
        _request = State(initialValue: request)
        self.isCurrent = isCurrent
        self.inspect = inspect
        self.commit = commit
        self.onSaved = onSaved
    }

    private var live: Bool { isActive && isCurrent() }
    private var canImport: Bool {
        guard live, !presentation.isProcessing, pickerTicket == nil,
              let selection, let review else { return false }
        return review.matches(request: request, selection: selection, enteredPath: destination)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let selection {
                        LabeledContent(SkillResourceImportText.string("Selected resource"),
                                       value: selection.name)
                        LabeledContent(SkillResourceImportText.string("Type"),
                            value: SkillResourceImportText.string(selection.fingerprint.kind == .directory ? "Folder" : "File"))
                        LabeledContent(SkillResourceImportText.string("Size"),
                            value: ByteCountFormatter.string(fromByteCount: selection.fingerprint.byteCount, countStyle: .file))
                    } else {
                        Text(SkillResourceImportText.string("Choose a file or folder to add to this Skill."))
                            .foregroundStyle(.secondary)
                    }
                    Button(SkillResourceImportText.string(selection == nil ? "Choose resource" : "Choose another resource"),
                           systemImage: "doc.badge.plus", action: chooseFile)
                        .disabled(!live || presentation.isProcessing || pickerTicket != nil)
                        .accessibilityIdentifier("hanlin-skill-resource-import-choose")
                } footer: {
                    Text(SkillResourceImportText.string("Choosing a resource does not import it. Review its destination before importing."))
                }
                if selection != nil {
                    Section {
                        TextField(SkillResourceImportText.string("Destination in this Skill"),
                                  text: Binding(get: { destination }, set: changeDestination), axis: .vertical)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(!live || presentation.isProcessing || pickerTicket != nil)
                            .accessibilityIdentifier("hanlin-skill-resource-import-destination")
                        Button(SkillResourceImportText.string("Review destination"), action: reviewDestination)
                            .disabled(!live || destination.isEmpty || presentation.isProcessing || pickerTicket != nil)
                            .accessibilityIdentifier("hanlin-skill-resource-import-review")
                    } footer: {
                        Text(SkillResourceImportText.string("Use a relative path, for example references/guide.pdf."))
                    }
                }
                if presentation.isProcessing {
                    Section { ProgressView(SkillResourceImportText.string("Preparing resource…")) }
                }
                if let review {
                    Section(SkillResourceImportText.string("Destination review")) {
                        Text(verbatim: review.normalizedPath).textSelection(.enabled)
                        if let existing = review.destination {
                            Label(SkillResourceImportText.string(existing.kind == .directory
                                ? "An existing folder will be replaced." : "An existing file will be replaced."),
                                  systemImage: "arrow.triangle.2.circlepath")
                            if existing.kind == .directory {
                                Text(SkillResourceImportText.string("All contents at this destination will be replaced."))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Label(SkillResourceImportText.string("A new resource will be added."),
                                  systemImage: "doc.badge.plus")
                        }
                    }
                    .accessibilityIdentifier("hanlin-skill-resource-import-reviewed")
                }
                if let message = presentation.errorMessage {
                    Section(SkillResourceImportText.string("Could not import")) {
                        Text(message).textSelection(.enabled)
                    }
                    .accessibilityIdentifier("hanlin-skill-resource-import-error")
                }
            }
            .navigationTitle(SkillResourceImportText.string("Import resource"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("hanlin-skill-resource-import")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(SkillResourceImportText.string("Cancel")) { retire(); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: review?.replacesExisting == true ? .destructive : nil, action: apply) {
                        Text(SkillResourceImportText.string(review?.replacesExisting == true
                            ? "Replace existing resource" : "Import"))
                    }
                    .disabled(!canImport)
                    .accessibilityIdentifier("hanlin-skill-resource-import-apply")
                }
            }
            .background {
                if let ticket = pickerTicket {
                    // The callback captures THIS immutable ticket. A late picker
                    // can never acquire a newer request by reading shared State.
                    SkillResourceImportPicker(ticket: ticket, completion: receivedSelection)
                        .id(ticket.id)
                }
            }
            .onAppear {
                isActive = true
                if !startedPicker { startedPicker = true; chooseFile() }
            }
            .onChange(of: isCurrent()) { _, current in if !current { retire() } }
            .onDisappear { retire() }
        }
    }

    private func chooseFile() {
        guard live, !presentation.isProcessing, pickerTicket == nil else { return }
        // Keep the previous selection and review until a new URL is accepted.
        // Cancelling "choose another" does not discard the current draft.
        pickerTicket = .init(request: request)
    }

    private func receivedSelection(_ ticket: Draft.PickerTicket, result: Result<[URL], any Error>) {
        guard live, ticket.isCurrent(for: request, active: pickerTicket) else { return }
        pickerTicket = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            beginInspection(selectedURL: url)
        case .failure(let error):
            guard !Draft.isPickerCancellation(error) else { return }
            review = nil
            let attempt = presentation.beginInspection()
            presentation.inspectionFailed(attempt: attempt, message: SkillResourceImportText.message(error))
        }
    }

    private func changeDestination(_ value: String) {
        guard !destination.utf8.elementsEqual(value.utf8) else { return }
        invalidateInspection()
        destination = value
    }

    private func reviewDestination() {
        guard live, selection != nil, !presentation.isProcessing, pickerTicket == nil else { return }
        beginInspection(selectedURL: nil)
    }

    private func beginInspection(selectedURL: URL?) {
        guard live else { return }
        invalidateInspection()
        let attempt = presentation.beginInspection()
        operationID = attempt
        operation = Task { @MainActor in
            defer {
                if operationID == attempt { operationID = nil; operation = nil }
            }
            do {
                let captured: Draft.Selection
                if let selectedURL {
                    captured = try await Draft.capture(selectedURL)
                    try Task.checkCancellation()
                    guard live, operationID == attempt else { return }
                    selection = captured
                    if destination.isEmpty { destination = "references/" + captured.name }
                } else {
                    guard let selection else { throw Draft.Failure.invalidReview }
                    captured = selection
                }
                let path = destination
                let checked = try await inspect(request, captured, path)
                try Task.checkCancellation()
                guard live, operationID == attempt, selection?.id == captured.id,
                      destination.utf8.elementsEqual(path.utf8),
                      checked.matches(request: request, selection: captured, enteredPath: path),
                      presentation.preparePreview(attempt: attempt) else { return }
                review = checked
            } catch is CancellationError {
                if operationID == attempt { presentation.inspectionCancelled(attempt: attempt) }
            } catch {
                guard live, operationID == attempt, !Task.isCancelled else { return }
                review = nil
                presentation.inspectionFailed(attempt: attempt, message: SkillResourceImportText.message(error))
            }
        }
    }

    private func apply() {
        guard canImport, let selection, let review,
              let attempt = presentation.beginInstallation() else { return }
        do {
            // No await: the parent rechecks original source/path/current bytes,
            // then calls the original synchronous SkillStore transaction.
            try commit(request, selection, review)
            guard presentation.finishInstallation(attempt: attempt,
                    message: SkillResourceImportText.string("Resource imported.")) else { return }
            onSaved()
            dismiss()
        } catch {
            self.review = nil
            presentation.installationFailed(attempt: attempt, message: SkillResourceImportText.message(error))
        }
    }

    private func invalidateInspection() {
        operation?.cancel()
        operation = nil
        operationID = nil
        review = nil
        presentation.invalidate()
    }

    private func retire() {
        isActive = false
        pickerTicket = nil
        invalidateInspection()
        // Pending readers retain their own strong Selection reference.
        selection = nil
    }
}

@MainActor
private struct SkillResourceImportPicker: View {
    let ticket: SkillResourceImportDraft.PickerTicket
    let completion: @MainActor (SkillResourceImportDraft.PickerTicket, Result<[URL], any Error>) -> Void
    @State private var isPresented = false

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .fileImporter(
                isPresented: $isPresented, allowedContentTypes: [.item],
                allowsMultipleSelection: false,
                onCompletion: { result in completion(ticket, result) },
                onCancellation: {
                    completion(ticket, .failure(CocoaError(.userCancelled)))
                }
            )
            .onAppear { isPresented = true }
        // Do not invalidate the ticket when isPresented becomes false: SwiftUI
        // may dismiss its picker before delivering the successful completion.
    }
}

enum SkillResourceImportText {
    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "SkillResourceImport", bundle: HanlinLocalization.bundle)
    }

    static func message(_ error: any Error) -> String {
        if let failure = error as? SkillResourceDraft.Failure {
            switch failure {
            case .invalidPath: return string("Enter a valid relative destination in this Skill.")
            case .packageMetadata: return string("Edit Skill metadata in the Skill editor.")
            case .changedSource, .unavailableSource:
                return string("This Skill changed or is unavailable. Close this import and open it again.")
            case .existingResource: return string("The destination changed. Review it again before importing.")
            case .invalidUTF8: break
            }
        }
        if let failure = error as? SkillResourceImportDraft.Failure {
            switch failure {
            case .unsupportedNode:
                return string("Choose a regular file or folder without symbolic links or special files.")
            case .changedSelection:
                return string("The captured resource changed or could not be read. Choose it again.")
            case .changedDestination, .invalidReview:
                return string("The destination changed. Review it again before importing.")
            case .unreadableResource, .sizeOverflow:
                return string("The resource could not be read completely. Choose it again.")
            }
        }
        return error.localizedDescription
    }
}
