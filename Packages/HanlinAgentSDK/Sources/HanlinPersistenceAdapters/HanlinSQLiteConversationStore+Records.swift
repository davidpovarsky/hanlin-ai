import Foundation
import CryptoKit
import HanlinHostContracts

extension HanlinSQLiteConversationStore {
    static func id(_ id: UUID) -> String { id.uuidString.lowercased() }
    static func component(_ value: String) -> String { Data(value.utf8).base64EncodedString() }
    static func key(_ namespace: HanlinConversationNamespace) -> String {
        [namespace.app, namespace.account, namespace.workspace, namespace.space].map(component).joined(separator: ".")
    }
    static func scope(_ namespace: HanlinConversationNamespace) -> String {
        [namespace.account, namespace.workspace].map(component).joined(separator: ".")
    }
    static func hostKey(_ namespace: HanlinConversationNamespace) -> String {
        [namespace.app, namespace.account, namespace.workspace].map(component).joined(separator: ".")
    }
    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func encode<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }
    static func integer(_ value: UInt64) throws -> Int64 {
        guard value <= UInt64(Int64.max) else { throw HanlinHostError.storageLimitExceeded }
        return Int64(value)
    }
    static func searchKey(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    func validateTitle(_ title: String, date: Date) throws {
        guard title.utf8.count <= 8_192, date.timeIntervalSince1970.isFinite else { throw HanlinHostError.invalidArguments }
    }
    func requireSummary(_ id: UUID, revision: UInt64? = nil) throws -> HanlinSharedConversationSummary {
        guard let summary = try summary(id) else { throw HanlinHostError.invalidRecord }
        guard revision.map({ $0 == summary.revision }) ?? true else { throw HanlinHostError.storeConflict }
        return summary
    }
    func summary(_ id: UUID) throws -> HanlinSharedConversationSummary? {
        guard let row = try database.rows("""
            SELECT origin,title,created_at,updated_at,revision,message_count FROM conversations
            WHERE id=? AND scope_key=? AND tombstone=0
            """, [.text(Self.id(id)), .text(scopeKey)]).first else { return nil }
        let memberships = try database.rows("""
            SELECT namespace,joined_at,state FROM memberships WHERE conversation_id=? ORDER BY namespace_key
            """, [.text(Self.id(id))]).map { row -> HanlinSharedConversationMembership in
            let namespace = try JSONDecoder().decode(HanlinConversationNamespace.self, from: row[0].data)
            guard Self.scope(namespace) == scopeKey else { throw HanlinHostError.invalidRecord }
            let state: HanlinSharedConversationMembership.State
            switch try row[2].int { case 1: state = .active; case 0: state = .removed
            case -1: state = .revoked; default: throw HanlinHostError.invalidRecord }
            return .init(namespace: namespace, joinedAt: Date(timeIntervalSince1970: try row[1].number), state: state)
        }
        guard !memberships.contains(where: { $0.matchesHost(context.namespace) && $0.state == .revoked }) else {
            throw HanlinHostError.denied
        }
        let origin = try JSONDecoder().decode(HanlinConversationNamespace.self, from: row[0].data)
        guard Self.scope(origin) == scopeKey else { throw HanlinHostError.invalidRecord }
        return .init(conversationID: id, origin: origin, title: try row[1].string,
            createdAt: Date(timeIntervalSince1970: try row[2].number),
            updatedAt: Date(timeIntervalSince1970: try row[3].number), revision: UInt64(try row[4].int),
            messageCount: Int(try row[5].int), memberships: memberships)
    }
    func insertConversation(id: UUID, origin: HanlinConversationNamespace, title: String,
                            createdAt: Date, updatedAt: Date) throws {
        try validateTitle(title, date: createdAt)
        guard Self.scope(origin) == scopeKey, updatedAt.timeIntervalSince1970.isFinite else { throw HanlinHostError.invalidContext }
        let originData = try Self.encode(origin)
        try reserveBytes(Int64(originData.count + title.utf8.count + 256))
        try database.execute("""
            INSERT INTO conversations(id,scope_key,origin_app,origin,title,title_sort,created_at,updated_at,revision)
            VALUES(?,?,?,?,?,?,?,?,0)
            """, [.text(Self.id(id)), .text(scopeKey), .text(Self.component(origin.app)), .blob(originData),
                .text(title), .text(Self.searchKey(title)), .real(createdAt.timeIntervalSince1970), .real(updatedAt.timeIntervalSince1970)])
        try setMembership(id, namespace: origin, joinedAt: createdAt, state: .active)
    }
    func setMembership(_ id: UUID, namespace: HanlinConversationNamespace, joinedAt: Date,
                       state: HanlinSharedConversationMembership.State) throws {
        guard Self.scope(namespace) == scopeKey else { throw HanlinHostError.invalidContext }
        let key = Self.hostKey(namespace), data = try Self.encode(namespace)
        let old = try database.rows("SELECT state FROM memberships WHERE conversation_id=? AND namespace_key=?",
            [.text(Self.id(id)), .text(key)]).first
        if old == nil { try reserveBytes(Int64(data.count + 256)) }
        let number: Int64 = state == .active ? 1 : state == .removed ? 0 : -1
        try database.execute("""
            INSERT INTO memberships(conversation_id,namespace_key,namespace,app_key,joined_at,state)
            VALUES(?,?,?,?,?,?) ON CONFLICT(conversation_id,namespace_key) DO UPDATE SET state=excluded.state
            """, [.text(Self.id(id)), .text(key), .blob(data), .text(Self.component(namespace.app)),
                  .real(joinedAt.timeIntervalSince1970), .integer(number)])
    }
    func advance(_ summary: HanlinSharedConversationSummary, updatedAt: Date = .now) throws {
        guard summary.revision < UInt64(Int64.max) else { throw HanlinHostError.storageLimitExceeded }
        try database.execute("UPDATE conversations SET revision=?,updated_at=? WHERE id=?",
            [.integer(Int64(summary.revision + 1)), .real(max(summary.updatedAt, updatedAt).timeIntervalSince1970),
             .text(Self.id(summary.conversationID))])
    }
    func reserveBytes(_ delta: Int64) throws {
        try database.execute("INSERT OR IGNORE INTO scope_usage(scope_key,used_bytes) VALUES(?,0)", [.text(scopeKey)])
        let current = try database.rows("SELECT used_bytes FROM scope_usage WHERE scope_key=?", [.text(scopeKey)])[0][0].int
        let (next, overflow) = current.addingReportingOverflow(delta)
        guard !overflow, next >= 0, next <= limits.maximumScopeBytes else { throw HanlinHostError.storageLimitExceeded }
        try database.execute("UPDATE scope_usage SET used_bytes=? WHERE scope_key=?", [.integer(next), .text(scopeKey)])
    }
    func operationFingerprint(_ kind: String, revision: UInt64) throws -> String {
        kind + ":" + Self.digest(try Self.encode([membershipKey, String(revision)]))
    }
    func replay(_ id: UUID, operationID: UUID, fingerprint: String, allowTombstone: Bool = false) throws -> Bool {
        guard let conversation = try database.rows("SELECT scope_key,tombstone FROM conversations WHERE id=?",
            [.text(Self.id(id))]).first else { return false }
        guard try conversation[0].string == scopeKey else { throw HanlinHostError.denied }
        if let member = try database.rows("SELECT state FROM memberships WHERE conversation_id=? AND namespace_key=?",
            [.text(Self.id(id)), .text(membershipKey)]).first, try member[0].int == -1 { throw HanlinHostError.denied }
        guard try allowTombstone || conversation[1].int == 0 else { throw HanlinHostError.invalidRecord }
        guard let row = try database.rows("SELECT fingerprint FROM operations WHERE conversation_id=? AND operation_id=?",
            [.text(Self.id(id)), .text(Self.id(operationID))]).first else { return false }
        guard try row[0].string == fingerprint else { throw HanlinHostError.idempotencyConflict }
        return true
    }
    func recordOperation(_ id: UUID, operationID: UUID, fingerprint: String) throws {
        try reserveBytes(128)
        try database.execute("INSERT INTO operations(conversation_id,operation_id,fingerprint) VALUES(?,?,?)",
            [.text(Self.id(id)), .text(Self.id(operationID)), .text(fingerprint)])
    }
    func decodeMessage(_ data: Data) throws -> HanlinSharedConversationMessage {
        guard data.count <= limits.maximumMessageBytes else { throw HanlinHostError.storageLimitExceeded }
        let message = try JSONDecoder().decode(HanlinSharedConversationMessage.self, from: data)
        try validateMessage(message)
        return message
    }
    func validateMessage(_ message: HanlinSharedConversationMessage) throws {
        guard Self.scope(message.namespace) == scopeKey, message.createdAt.timeIntervalSince1970.isFinite,
              message.text.utf8.count <= limits.maximumMessageBytes,
              message.reasoning.utf8.count <= limits.maximumMessageBytes,
              (message.legacyPayload?.count ?? 0) <= limits.maximumMessageBytes,
              (message.legacyMediaType?.utf8.count ?? 0) <= 256,
              message.attachments.count <= 100, message.citations.count <= 1_000,
              message.executionReferences.count <= 10_000,
              Set(message.attachments.map(\.id)).count == message.attachments.count,
              Set(message.executionReferences).count == message.executionReferences.count else { throw HanlinHostError.invalidRecord }
        for attachment in message.attachments {
            guard Self.isDigest(attachment.sha256), attachment.byteCount > 0,
                  attachment.byteCount <= limits.maximumAttachmentBytes, attachment.fileName.utf8.count <= 1_024,
                  !attachment.mediaType.isEmpty, attachment.mediaType.utf8.count <= 256 else { throw HanlinHostError.invalidRecord }
        }
        for citation in message.citations {
            guard citation.title.utf8.count <= 8_192, citation.reference.utf8.count <= 16_384,
                  (citation.sourceApp?.utf8.count ?? 0) <= 128 else { throw HanlinHostError.invalidRecord }
        }
    }
    func insertMessages(_ messages: [HanlinSharedConversationMessage], conversationID: UUID) throws {
        guard Set(messages.map(\.id)).count == messages.count else { throw HanlinHostError.invalidRecord }
        var ordinal = try database.rows("SELECT next_ordinal FROM conversations WHERE id=?",
            [.text(Self.id(conversationID))])[0][0].int
        var inserted = 0
        for message in messages {
            try validateMessage(message)
            let data = try Self.encode(message)
            guard data.count <= limits.maximumMessageBytes else { throw HanlinHostError.storageLimitExceeded }
            if let old = try database.rows("SELECT body FROM messages WHERE conversation_id=? AND message_id=?",
                [.text(Self.id(conversationID)), .text(Self.id(message.id))]).first {
                guard try old[0].data == data else { throw HanlinHostError.idempotencyConflict }
                continue
            }
            guard ordinal < Int64.max else { throw HanlinHostError.storageLimitExceeded }
            if !message.executionReferences.isEmpty {
                guard let record = try executionRecord(conversationID, namespace: message.namespace) else {
                    throw HanlinHostError.invalidRecord
                }
                let savedReferences = Set(record.entries.map {
                    HanlinSharedExecutionReference(runID: $0.runID, sequence: $0.sequence)
                })
                guard message.executionReferences.allSatisfy(savedReferences.contains) else {
                    throw HanlinHostError.invalidRecord
                }
            }
            let search = Self.searchKey(message.text)
            try reserveBytes(Int64(data.count + search.utf8.count + 128))
            try database.execute("""
                INSERT INTO messages(conversation_id,message_id,ordinal,namespace_key,body,search_text)
                VALUES(?,?,?,?,?,?)
                """, [.text(Self.id(conversationID)), .text(Self.id(message.id)), .integer(ordinal),
                      .text(Self.key(message.namespace)), .blob(data), .text(search)])
            for attachment in message.attachments {
                let attachmentData = try Self.encode(attachment)
                guard let blob = try database.rows("SELECT length(body) FROM blobs WHERE scope_key=? AND sha256=?",
                    [.text(scopeKey), .text(attachment.sha256)]).first,
                      try blob[0].int == Int64(attachment.byteCount) else { throw HanlinHostError.invalidRecord }
                if let prior = try database.rows("""
                    SELECT body FROM message_attachments WHERE conversation_id=? AND attachment_id=? LIMIT 1
                    """, [.text(Self.id(conversationID)), .text(Self.id(attachment.id))]).first {
                    guard try prior[0].data == attachmentData else { throw HanlinHostError.idempotencyConflict }
                }
                try reserveBytes(Int64(attachmentData.count + 128))
                try database.execute("""
                    INSERT INTO message_attachments(conversation_id,message_id,attachment_id,scope_key,sha256,body)
                    VALUES(?,?,?,?,?,?)
                    """, [.text(Self.id(conversationID)), .text(Self.id(message.id)), .text(Self.id(attachment.id)),
                          .text(scopeKey), .text(attachment.sha256), .blob(attachmentData)])
            }
            ordinal += 1; inserted += 1
        }
        try database.execute("UPDATE conversations SET next_ordinal=?,message_count=message_count+? WHERE id=?",
            [.integer(ordinal), .integer(Int64(inserted)), .text(Self.id(conversationID))])
    }
    func executionRecord(_ id: UUID, namespace: HanlinConversationNamespace) throws -> HanlinConversationRecord? {
        guard Self.scope(namespace) == scopeKey else { throw HanlinHostError.denied }
        guard let row = try database.rows("""
            SELECT body FROM execution_records WHERE conversation_id=? AND namespace_key=? AND tombstone=0
            """, [.text(Self.id(id)), .text(Self.key(namespace))]).first else { return nil }
        return try decodeRecord(row[0].data, id: id, namespace: namespace)
    }
    func decodeRecord(_ data: Data, id: UUID, namespace: HanlinConversationNamespace) throws -> HanlinConversationRecord {
        guard data.count <= limits.maximumExecutionRecordBytes else { throw HanlinHostError.storageLimitExceeded }
        let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: data)
        try record.validate()
        guard record.conversationID == id, record.namespace == namespace, Self.scope(namespace) == scopeKey else {
            throw HanlinHostError.invalidRecord
        }
        return record
    }
}
