import SwiftData
import SwiftUI
import HanlinPlatformContracts

/// This small view is the only observer that persists draft keystrokes. Keeping
/// its dependency below ChatView prevents each edit rebuilding the transcript,
/// publishing a new compact endpoint and invalidating the history query.
@MainActor
struct HanlinDraftPersistence: View {
    let draft: HanlinComposerDraft
    let record: ChatRecords
    let temporary: Bool
    @Environment(\.modelContext) private var context

    private struct SaveKey: Equatable {
        let revision: UUID
        let conversationID: UUID?
        let temporary: Bool
        let attachments: [HanlinCapabilityAttachment]
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: SaveKey(revision: draft.snapshot.revision,
                              conversationID: record.id, temporary: temporary,
                              attachments: draft.capabilitySnapshot)) {
                guard !temporary else { return }
                let snapshot = draft.snapshot
                let attachments = draft.capabilitySnapshot
                let conversationID = record.id
                // Capture once before the existing debounce; replacement cannot revive this writer.
                let writeScope = HanlinApplicationLegacyWriteAuthority.capture(for: record, in: context)
                do { try await Task.sleep(for: .milliseconds(500)) }
                catch { return }
                guard !Task.isCancelled,
                      record.modelContext === context,
                      record.id == conversationID,
                      draft.snapshot.revision == snapshot.revision,
                      draft.capabilitySnapshot == attachments else { return }
                do {
                    _ = try Self.persistOriginalDraft(text: snapshot.text, attachments: attachments,
                        record: record, in: context, scope: writeScope)
                }
                catch { print("Failed to save chat draft: \(error)") }
            }
    }

    /// The original debounced observer and its synchronous save share one
    /// captured authority. Preserve exact UTF8 edits and encoded capabilities.
    @discardableResult
    static func persistOriginalDraft(
        text: String,
        attachments: [HanlinCapabilityAttachment],
        record: ChatRecords,
        in context: ModelContext,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope
    ) throws -> Bool {
        try HanlinConversationMutation.requireOriginal(record, in: context)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = attachments.isEmpty ? nil : try encoder.encode(attachments)
        let sameText = record.input.map { $0.utf8.elementsEqual(text.utf8) } == true
        guard !sameText || record.capabilityDraftData != data else { return false }
        try scope.perform(on: record, in: context) { save in
            record.input = text
            record.capabilityDraftData = data
            try save()
        }
        return true
    }
}
