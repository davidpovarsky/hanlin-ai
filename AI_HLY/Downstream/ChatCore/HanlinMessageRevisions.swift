import Foundation
import HanlinHostContracts
import SwiftData

@MainActor
struct HanlinMessageRevisionEdit {
    let source: ChatMessages
    let text: String
    let stamp: HanlinMessageRevisionStamp
}

@MainActor
struct HanlinMessageRevisionTarget {
    let source: ChatMessages
    let node: UUID
    let stamp: HanlinMessageRevisionStamp
}

@MainActor
struct HanlinMessageRevisionStamp {
    let record: ChatRecords
    let id: UUID
    let graph: Data?
    let rows: [UUID]
    let original: String?

    init?(_ source: ChatMessages, _ record: ChatRecords) {
        guard let id = record.id, source.record === record, !source.isDeleted, source.role == "user",
              source.forkDisplayOnly != true else { return nil }
        self.record = record
        self.id = id
        graph = record.revisionGraphData
        rows = HanlinMessageRevisions.ordered(record).map(\.id)
        original = source.text
    }

    func requireCurrent(_ source: ChatMessages, record: ChatRecords) throws {
        guard record === self.record, id == record.id, !record.isDeleted, graph == record.revisionGraphData,
              original == source.text, source.record === record, !source.isDeleted, source.role == "user",
              source.forkDisplayOnly != true, rows == HanlinMessageRevisions.ordered(record).map(\.id),
              record.messages?.contains(where: { $0 === source }) == true else { throw HanlinHostError.staleContext }
    }
}

@MainActor
struct HanlinMessageRevisionPlan {
    let edit: HanlinMessageRevisionEdit
    let user: ChatMessages
    let requestHistory: [ChatMessages]
}

@MainActor
enum HanlinMessageRevisions {
    static func ordered(_ record: ChatRecords) -> [ChatMessages] {
        (record.messages ?? []).sorted { $0.timestamp < $1.timestamp }
    }

    static func retry(_ response: ChatMessages, record: ChatRecords) throws -> HanlinMessageRevisionEdit {
        let rows = ordered(record)
        guard response.forkDisplayOnly != true, response.role == "assistant" || response.role == "error",
              let index = rows.firstIndex(where: { $0 === response }),
              let source = rows[..<index].last(where: { $0.role == "user" }),
              let stamp = HanlinMessageRevisionStamp(source, record) else { throw HanlinHostError.staleContext }
        return HanlinMessageRevisionEdit(source: source, text: source.text ?? "", stamp: stamp)
    }

    static func prepare(_ edit: HanlinMessageRevisionEdit, record: ChatRecords,
                        modelName: String, modelDisplayName: String?) throws -> HanlinMessageRevisionPlan {
        let source = edit.source
        try edit.stamp.requireCurrent(source, record: record)
        let rows = ordered(record)
        guard let offset = rows.firstIndex(where: { $0 === source }),
              !edit.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
              source.images != nil || source.documents?.isEmpty == false || source.forkDocumentsData != nil ||
              source.quoteAttachmentsData != nil || source.capabilityAttachmentsData != nil
        else { throw HanlinHostError.invalidArguments }
        let user = ChatMessages(role: "user", text: edit.text, images_text: source.images_text,
            documents: source.documents, document_text: source.document_text, promptUse: source.promptUse,
            modelName: modelName, modelDisplayName: modelDisplayName)
        user.images = source.images
        user.forkDocumentsData = source.forkDocumentsData
        user.capabilityAttachmentsData = source.capabilityAttachmentsData
        user.quoteAttachmentsData = source.quoteAttachmentsData
        return HanlinMessageRevisionPlan(edit: edit, user: user, requestHistory: Array(rows.prefix(offset)) + [user])
    }

    static func commit(_ plan: HanlinMessageRevisionPlan, assistant: ChatMessages,
                       record: ChatRecords, context: ModelContext, temporary: Bool,
                       scope: HanlinApplicationLegacyWriteAuthority.MutationScope) throws {
        try plan.edit.stamp.requireCurrent(plan.edit.source, record: record)
        guard assistant.role == "assistant", assistant.record == nil, assistant.modelContext == nil,
              plan.user.record == nil, plan.user.modelContext == nil else { throw HanlinHostError.staleContext }
        _ = try transition(record, context, temporary, scope, additions: [plan.user, assistant]) { graph in
            try graph.edit(source: plan.edit.source.id, user: plan.user.id, assistant: assistant.id,
                           expected: graph.generation)
        }
    }

    static func select(_ target: HanlinMessageRevisionTarget, record: ChatRecords,
                       context: ModelContext, temporary: Bool) throws -> [ChatMessages] {
        try target.stamp.requireCurrent(target.source, record: record)
        let lease = try HanlinConversationRunLease.acquire(container: context.container,
                                                          conversationID: target.stamp.id)
        defer { lease.release() }
        let scope = HanlinApplicationLegacyWriteAuthority.capture(for: record, in: context)
        return try transition(record, context, temporary, scope, additions: []) { graph in
            try graph.select(target.node, for: target.source.id, expected: graph.generation)
        }
    }

    private static func transition(_ record: ChatRecords, _ context: ModelContext, _ temporary: Bool,
                                   _ scope: HanlinApplicationLegacyWriteAuthority.MutationScope,
                                   additions: [ChatMessages],
                                   update: (inout HanlinMessageRevisionGraph) throws -> Void) throws -> [ChatMessages] {
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        let prior = ordered(record)
        let ephemeral = temporary && record.modelContext == nil
        guard let id = record.id, !temporary || ephemeral,
              prior.allSatisfy({ !$0.isDeleted && $0.record === record &&
                  (ephemeral ? $0.modelContext == nil : $0.modelContext === context) }),
              (record.revisionGraphData == nil) == (record.revisionArchiveData == nil)
        else { throw HanlinHostError.staleContext }
        let decoder = PropertyListDecoder()
        var archive = try record.revisionArchiveData.map {
            try decoder.decode([UUID: HanlinRevisionMessageSnapshot].self, from: $0)
        } ?? [:]
        let ids = prior.map(\.id)
        var graph = try record.revisionGraphData.map {
            try decoder.decode(HanlinMessageRevisionGraph.self, from: $0)
        } ?? HanlinMessageRevisionGraph(conversationID: id, path: ids)
        try graph.synchronize(conversation: id, visible: ids, archived: Set(archive.keys))
        try update(&graph)
        let selected = Set(graph.current)
        let removed = prior.filter { !selected.contains($0.id) }
        for row in removed { archive[row.id] = HanlinRevisionMessageSnapshot(row) }
        let present = Dictionary(uniqueKeysWithValues: (prior + additions).map { ($0.id, $0) })
        let next: [ChatMessages] = try graph.current.map { key in
            if let row = present[key] { return row }
            guard let saved = archive.removeValue(forKey: key), saved.id == key else {
                throw HanlinHostError.invalidRecord
            }
            return saved.materialize()
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let payload = try encoder.encode(archive)
        let metadata = try encoder.encode(graph)
        let inserted = next.filter { $0.record == nil }
        func apply() {
            for row in removed {
                if ephemeral { row.record = nil } else { context.delete(row) }
            }
            for row in inserted {
                row.record = record
                if !ephemeral { context.insert(row) }
            }
            record.messages = next
            record.revisionGraphData = metadata
            record.revisionArchiveData = payload
        }
        if ephemeral {
            apply()
        } else {
            try scope.perform(on: record, in: context) { save in
                if context.hasChanges { try save() }
                let reader = ModelContext(context.container)
                var query = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })
                query.fetchLimit = 2
                let matches = try reader.fetch(query)
                guard matches.count == 1, let original = matches.first,
                      original.persistentModelID == record.persistentModelID,
                      original.revisionGraphData == record.revisionGraphData,
                      ordered(original).map(\.id) == ids else { throw HanlinHostError.staleContext }
                for row in inserted {
                    let key = row.id
                    let existing = FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == key })
                    guard try reader.fetchCount(existing) == 0 else { throw HanlinHostError.staleContext }
                }
                apply()
                do { try save() }
                catch { context.rollback(); throw error }
            }
        }
        return next
    }
}
