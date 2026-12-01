import Foundation
import HanlinHostContracts
import SwiftData

/// One optional payload on the original authoring conversation. A closed marker
/// prevents an old window or repeated save from recreating a discarded draft.
@MainActor
enum HanlinNewAgentDrafts {
    typealias Value = HanlinNewAgentDraftRecord.Value

    struct Handle: Equatable {
        let id: UUID
        let revision: UInt64
        fileprivate let containerID: ObjectIdentifier
    }

    private static func read(_ row: ChatRecords, id: UUID) throws -> HanlinNewAgentDraftRecord {
        guard let bytes = row.agentCreationDraftData, row.id == id else { throw HanlinHostError.staleContext }
        let value = try JSONDecoder().decode(HanlinNewAgentDraftRecord.self, from: bytes)
        try value.validate(for: id)
        return value
    }

    private static func row(_ id: UUID, in context: ModelContext) throws -> ChatRecords {
        let key: UUID? = id
        let rows = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == key }))
        guard rows.count == 1, let row = rows.first else { throw HanlinHostError.staleContext }
        return row
    }

    static func load(_ id: UUID, in container: ModelContainer) throws -> (Handle, Value)? {
        let context = ModelContext(container)
        let value = try read(row(id, in: context), id: id)
        guard case .editing(let draft) = value.state else { return nil }
        return (.init(id: id, revision: value.revision, containerID: ObjectIdentifier(container)), draft)
    }

    static func openDraftName(_ row: ChatRecords) -> String? {
        guard let id = row.id, let value = try? read(row, id: id), case .editing(let draft) = value.state else { return nil }
        return draft.profile.name.isEmpty ? HanlinAgentEditorText.string("New agent draft") : draft.profile.name
    }

    static func save(_ draft: Value, replacing handle: Handle?, in container: ModelContainer) throws -> Handle {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let id = handle?.id ?? UUID()
        var existing: (ChatRecords, HanlinNewAgentDraftRecord)?
        if let handle {
            guard handle.containerID == ObjectIdentifier(container) else { throw HanlinHostError.staleContext }
            let record = try row(id, in: context)
            let stored = try read(record, id: id)
            guard stored.revision == handle.revision, case .editing(let old) = stored.state,
                  old.profile.id == draft.profile.id else { throw HanlinAgentProfileError.revisionConflict }
            existing = (record, stored)
        }
        _ = try HanlinNewAgentDraftRecord(conversationID: id, draft: draft)
        var protected = draft
        protected.profile = try HanlinWorkflowProtectedInputs.protectProfile(draft.profile, in: context)
        // A provider's unsafe response stays on its original transcript. Do not
        // copy credential values into another durable field.
        // The workflow/trigger literals of the editable profile were already
        // protected by their original owner. Check the remaining form fields
        // and the full, untrusted provider proposal before writing the draft.
        var editable = protected.profile
        editable.workflows = []
        editable.triggers = []
        for profile in [editable, draft.review?.proposal.profile].compactMap({ $0 }) {
            if let finding = try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).first(where: \.blocksSave) {
                throw HanlinAgentProfileError.invalid(finding.explanation)
            }
        }
        let record: ChatRecords
        var value: HanlinNewAgentDraftRecord
        if let (previous, stored) = existing, let handle {
            record = previous
            value = stored
            guard try value.stage(protected, expectedRevision: handle.revision) else { return handle }
        } else {
            record = ChatRecords(id: id, name: HanlinAgentEditorText.string("New agent draft"), type: "chat")
            value = try .init(conversationID: id, draft: protected)
            context.insert(record)
        }
        record.agentCreationDraftData = try JSONEncoder().encode(value)
        record.lastEdited = Date()
        try context.save()
        return .init(id: id, revision: value.revision, containerID: ObjectIdentifier(container))
    }

    /// Commit the original model row and retire the form in one store save.
    /// A replay of that exact commit observes its existing row.
    static func commit(_ handle: Handle, profile: HanlinAgentProfile, in container: ModelContainer,
                       create: (ModelContext) throws -> AllModels) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        guard handle.containerID == ObjectIdentifier(container) else { throw HanlinHostError.staleContext }
        let row = try row(handle.id, in: context)
        var value = try read(row, id: handle.id)
        guard try value.finish(profileID: profile.id, expectedRevision: handle.revision) else { return }
        let profileID = profile.id
        let matches = try context.fetch(FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == profileID }))
        guard matches.isEmpty else { throw HanlinAgentProfileError.identityMismatch }
        let created = try create(context)
        guard created.id == profile.id else { throw HanlinAgentProfileError.identityMismatch }
        context.insert(created)
        row.agentCreationDraftData = try JSONEncoder().encode(value)
        try context.save()
    }

    static func discard(_ handle: Handle, in container: ModelContainer) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        guard handle.containerID == ObjectIdentifier(container) else { throw HanlinHostError.staleContext }
        let row = try row(handle.id, in: context)
        var value = try read(row, id: handle.id)
        guard try value.discard(expectedRevision: handle.revision) else { return }
        row.agentCreationDraftData = try JSONEncoder().encode(value)
        try context.save()
    }
}
