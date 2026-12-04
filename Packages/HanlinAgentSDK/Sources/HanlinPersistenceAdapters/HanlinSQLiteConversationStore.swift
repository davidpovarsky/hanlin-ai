import Foundation
import CryptoKit
import HanlinHostContracts

/// Identifies one committed incarnation and revision of a published conversation.
public struct HanlinPublishedTranscriptVersion: Equatable, Sendable {
    public let revision: UInt64
    fileprivate let conversationID: UUID
    fileprivate let publication: Data
    fileprivate let cutoverGeneration: Int64?
}

/// An execution lifetime follows the publication, independently of ordinary record revisions.
struct HanlinExecutionPublication: Equatable, Sendable {
    fileprivate let conversationID: UUID
    fileprivate let publication: Data
    fileprivate let cutoverGeneration: Int64?
}

/// One canonical SQLite database shared by authorized applications. Each store is a scoped,
/// revocable view. WAL and BEGIN IMMEDIATE coordinate separate processes, not just Swift actors.
public actor HanlinSQLiteConversationStore: HanlinSharedConversationMigrationStore {
    public nonisolated let context: HanlinHostContext
    let access: HanlinSharedConversationAccess
    let database: HanlinSharedSQLiteConnection
    let limits: HanlinSharedConversationLimits
    let scopeKey: String
    let namespaceKey: String
    let membershipKey: String
    typealias SQLValue = HanlinSharedSQLiteConnection.Value

    public init(directory: URL, access: HanlinSharedConversationAccess,
                limits: HanlinSharedConversationLimits = .init()) throws {
        try limits.validate()
        self.context = access.context; self.access = access; self.limits = limits
        self.scopeKey = Self.scope(access.context.namespace)
        self.namespaceKey = Self.key(access.context.namespace)
        self.membershipKey = Self.hostKey(access.context.namespace)
        self.database = try access.withAccess { try HanlinSharedSQLiteConnection(directory: directory) }
    }

    /// Checks the actual revocation lease identity, not merely an equal copied host context.
    /// The composing installation must retain and revoke this exact lease.
    public nonisolated func isBound(to access: HanlinSharedConversationAccess) -> Bool {
        self.access === access
    }

    public func createConversation(id: UUID, title: String, createdAt: Date) throws -> HanlinSharedConversationSummary {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                try validateTitle(title, date: createdAt)
                if let old = try summary(id) {
                    guard old.origin == context.namespace, old.title.utf8.elementsEqual(title.utf8),
                          old.createdAt == createdAt else { throw HanlinHostError.storeConflict }
                    return old
                }
                try insertConversation(id: id, origin: context.namespace, title: title,
                                       createdAt: createdAt, updatedAt: createdAt)
                return try requireSummary(id)
            }
        }
    }

    public func conversation(_ id: UUID) throws -> HanlinSharedConversationSummary? {
        try access.withAccess { try database.transaction(write: false) { try summary(id) } }
    }

    public func history(_ query: HanlinSharedConversationQuery) throws -> HanlinSharedConversationPage {
        try history(query, publishedOnly: false)
    }

    /// Product lists exclude provisional imports before search, ordering and pagination.
    public func publishedHistory(_ query: HanlinSharedConversationQuery) throws -> HanlinSharedConversationPage {
        try history(query, publishedOnly: true)
    }

    private func history(_ query: HanlinSharedConversationQuery, publishedOnly: Bool) throws -> HanlinSharedConversationPage {
        try access.withAccess {
            try database.transaction(write: false) {
                guard (1...200).contains(query.limit), query.search.utf8.count <= 4_096,
                      [query.originApp, query.memberApp].compactMap({ $0 }).allSatisfy({ !$0.isEmpty && $0.utf8.count <= 128 }) else {
                    throw HanlinHostError.invalidArguments
                }
                let binding = HistoryBinding(scope: scopeKey, namespace: membershipKey,
                    origin: query.originApp, member: query.memberApp, search: query.search, sort: query.sort,
                    publishedOnly: publishedOnly ? true : nil)
                let fingerprint = Self.digest(try Self.encode(binding))
                var sql = """
                    SELECT c.id,c.updated_at,c.title_sort FROM conversations c
                    WHERE c.scope_key=? AND c.tombstone=0 AND NOT EXISTS
                    (SELECT 1 FROM memberships denied WHERE denied.conversation_id=c.id
                      AND denied.namespace_key=? AND denied.state=-1)
                    """
                if publishedOnly {
                    sql += " AND NOT EXISTS (SELECT 1 FROM legacy_cutovers l WHERE l.conversation_id=c.id AND l.phase!=2)"
                }
                var values: [SQLValue] = [.text(scopeKey), .text(membershipKey)]
                if let app = query.originApp { sql += " AND c.origin_app=?"; values.append(.text(Self.component(app))) }
                if let app = query.memberApp {
                    sql += " AND EXISTS(SELECT 1 FROM memberships m WHERE m.conversation_id=c.id AND m.app_key=? AND m.state=1)"
                    values.append(.text(Self.component(app)))
                }
                if !query.search.isEmpty {
                    let search = Self.searchKey(query.search).replacingOccurrences(of: "\\", with: "\\\\")
                        .replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
                    sql += """
                         AND (c.title_sort LIKE ? ESCAPE char(92) OR EXISTS
                         (SELECT 1 FROM messages s WHERE s.conversation_id=c.id AND s.search_text LIKE ? ESCAPE char(92)))
                        """
                    values += [.text("%" + search + "%"), .text("%" + search + "%")]
                }
                if let cursor = query.cursor {
                    guard cursor.position.count <= 16_384 else { throw HanlinHostError.invalidArguments }
                    let point = try JSONDecoder().decode(HistoryPosition.self, from: cursor.position)
                    guard point.fingerprint == fingerprint, point.updatedAt.isFinite,
                          UUID(uuidString: point.id) != nil else { throw HanlinHostError.invalidArguments }
                    switch query.sort {
                    case .recent:
                        sql += " AND (c.updated_at<? OR (c.updated_at=? AND c.id<?))"
                        values += [.real(point.updatedAt), .real(point.updatedAt), .text(point.id)]
                    case .oldest:
                        sql += " AND (c.updated_at>? OR (c.updated_at=? AND c.id>?))"
                        values += [.real(point.updatedAt), .real(point.updatedAt), .text(point.id)]
                    case .title:
                        sql += " AND (c.title_sort>? OR (c.title_sort=? AND c.id>?))"
                        values += [.text(point.title), .text(point.title), .text(point.id)]
                    }
                }
                switch query.sort {
                case .recent: sql += " ORDER BY c.updated_at DESC,c.id DESC"
                case .oldest: sql += " ORDER BY c.updated_at ASC,c.id ASC"
                case .title: sql += " ORDER BY c.title_sort ASC,c.id ASC"
                }
                sql += " LIMIT ?"; values.append(.integer(Int64(query.limit + 1)))
                let rows = try database.rows(sql, values)
                let selected = Array(rows.prefix(query.limit))
                let summaries = try selected.map { row -> HanlinSharedConversationSummary in
                    guard let id = UUID(uuidString: try row[0].string) else { throw HanlinHostError.invalidRecord }
                    return try requireSummary(id)
                }
                let cursor: HanlinSharedConversationCursor?
                if rows.count > query.limit, let row = selected.last {
                    let position = HistoryPosition(fingerprint: fingerprint, id: try row[0].string,
                        updatedAt: try row[1].number, title: try row[2].string)
                    cursor = .init(position: try Self.encode(position))
                } else { cursor = nil }
                return .init(conversations: summaries, nextCursor: cursor)
            }
        }
    }

    public func messages(_ id: UUID, after cursor: Int64?, limit: Int) throws -> HanlinSharedMessagePage {
        try access.withAccess {
            try database.transaction(write: false) {
                try validateMessageQuery(cursor, limit)
                return try readMessages(requireSummary(id), after: cursor, limit: limit)
            }
        }
    }

    /// The exporter retains raw summary/message access for pre-publication readback.
    public func publishedConversation(_ id: UUID) throws -> HanlinSharedConversationSummary? {
        try access.withAccess {
            try database.transaction(write: false) {
                guard try publicationState(id) != nil else { return nil }
                return try summary(id)
            }
        }
    }

    /// Check publication, membership, origin and the caller's continuation in the same
    /// SQLite snapshot as the ordered rows. A rollback/reimport can reuse revision zero.
    public func publishedMessages(_ id: UUID, originApp: String, after cursor: Int64?, limit: Int,
                                  expecting version: HanlinPublishedTranscriptVersion? = nil,
                                  expectedRevision: UInt64? = nil) throws
        -> (page: HanlinSharedMessagePage, version: HanlinPublishedTranscriptVersion) {
        try access.withAccess {
            try database.transaction(write: false) {
                try validateMessageQuery(cursor, limit)
                guard cursor == nil || version != nil else { throw HanlinHostError.invalidArguments }
                let current = try publishedSnapshot(id, originApp: originApp)
                if let version, current.version != version { throw HanlinHostError.storeConflict }
                if let expectedRevision, current.version.revision != expectedRevision { throw HanlinHostError.storeConflict }
                return (try readMessages(current.summary, after: cursor, limit: limit), current.version)
            }
        }
    }

    /// Recheck visibility and authorization after suspending to project an already-read page.
    public func validatePublishedTranscript(_ version: HanlinPublishedTranscriptVersion, originApp: String) throws {
        try access.withAccess {
            try database.transaction(write: false) {
                let current = try publishedSnapshot(version.conversationID, originApp: originApp)
                guard current.version == version else { throw HanlinHostError.storeConflict }
            }
        }
    }

    private func publicationState(_ id: UUID) throws -> (stamp: Data, generation: Int64?)? {
        guard let row = try database.rows("""
            SELECT c.publication,l.generation FROM conversations c
            LEFT JOIN legacy_cutovers l ON l.conversation_id=c.id
            WHERE c.id=? AND c.scope_key=? AND c.tombstone=0 AND (l.phase IS NULL OR l.phase=2)
            """, [.text(Self.id(id)), .text(scopeKey)]).first else { return nil }
        let stamp = try row[0].data
        guard stamp.count == 16 else { throw HanlinHostError.invalidRecord }
        if case .null = row[1] { return (stamp, nil) }
        return (stamp, try row[1].int)
    }

    private func publishedSnapshot(_ id: UUID, originApp: String) throws
        -> (summary: HanlinSharedConversationSummary, version: HanlinPublishedTranscriptVersion) {
        guard let state = try publicationState(id), let summary = try summary(id),
              summary.origin.app.utf8.elementsEqual(originApp.utf8) else { throw HanlinHostError.staleContext }
        return (summary, .init(revision: summary.revision, conversationID: id,
            publication: state.stamp, cutoverGeneration: state.generation))
    }

    private func validateMessageQuery(_ cursor: Int64?, _ limit: Int) throws {
        guard (1...200).contains(limit), cursor.map({ $0 >= 0 }) ?? true else { throw HanlinHostError.invalidArguments }
    }

    private func readMessages(_ current: HanlinSharedConversationSummary, after cursor: Int64?,
                              limit: Int) throws -> HanlinSharedMessagePage {
        let id = current.conversationID
        // Size metadata first: a count-bounded page can still contain hundreds of MiB.
        // Advance only past the exact prefix actually returned, including byte truncation.
        let rows = try database.rows("""
            SELECT ordinal,length(body),message_id FROM messages WHERE conversation_id=? AND ordinal>?
            ORDER BY ordinal LIMIT ?
            """, [.text(Self.id(id)), .integer(cursor ?? -1), .integer(Int64(limit + 1))])
        var selected: [[SQLValue]] = [], total = 0
        for row in rows.prefix(limit) {
            let bytes = try row[1].int
            guard bytes >= 0, bytes <= Int64(limits.maximumMessageBytes) else {
                throw HanlinHostError.storageLimitExceeded
            }
            if bytes > Int64(limits.maximumPageBytes - total) { break }
            selected.append(row); total += Int(bytes)
        }
        guard rows.isEmpty || !selected.isEmpty else { throw HanlinHostError.storageLimitExceeded }
        let messages = try selected.map { row -> HanlinSharedConversationMessage in
            guard let body = try database.rows("""
                SELECT body FROM messages WHERE conversation_id=? AND message_id=? AND ordinal=?
                """, [.text(Self.id(id)), .text(try row[2].string), .integer(try row[0].int)]).first else {
                throw HanlinHostError.invalidRecord
            }
            return try decodeMessage(body[0].data)
        }
        return .init(messages: messages,
            nextCursor: rows.count > selected.count ? try selected.last?[0].int : nil,
            conversationRevision: current.revision)
    }

    public func continueConversation(_ id: UUID, replacing revision: UInt64,
                                     operationID: UUID) throws -> HanlinSharedConversationSummary {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                let fingerprint = try operationFingerprint("continue", revision: revision)
                if try replay(id, operationID: operationID, fingerprint: fingerprint) { return try requireSummary(id) }
                let old = try requireSummary(id, revision: revision)
                if !old.memberships.contains(where: { $0.matchesHost(context.namespace) && $0.isActive }) {
                    try setMembership(id, namespace: context.namespace, joinedAt: .now, state: .active)
                    try advance(old)
                }
                try recordOperation(id, operationID: operationID, fingerprint: fingerprint)
                return try requireSummary(id)
            }
        }
    }

    public func appendMessages(_ messages: [HanlinSharedConversationMessage], to id: UUID,
                               replacing revision: UInt64, operationID: UUID,
                               joinMembership: Bool) throws -> HanlinSharedConversationSummary {
        guard !messages.isEmpty, messages.count <= 200 else { throw HanlinHostError.invalidArguments }
        // Preflight each item and the batch before allocating the aggregate fingerprint buffer.
        var total = 0
        for message in messages {
            try validateMessage(message)
            let bytes = try Self.encode(message).count
            guard bytes <= limits.maximumMessageBytes, bytes <= limits.maximumMigrationBytes - total else {
                throw HanlinHostError.storageLimitExceeded
            }
            total += bytes
        }
        let data = try Self.encode(AppendFingerprint(namespace: context.namespace, revision: revision,
            joinMembership: joinMembership, messages: messages))
        guard data.count <= limits.maximumMigrationBytes else { throw HanlinHostError.storageLimitExceeded }
        let fingerprint = "append:" + Self.digest(data)
        return try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                if try replay(id, operationID: operationID, fingerprint: fingerprint) { return try requireSummary(id) }
                let old = try requireSummary(id, revision: revision)
                guard messages.allSatisfy({ $0.namespace == context.namespace }) else { throw HanlinHostError.invalidContext }
                let member = old.memberships.first { $0.matchesHost(context.namespace) }
                guard member?.state != .revoked else { throw HanlinHostError.denied }
                if member?.isActive != true {
                    guard joinMembership, messages.contains(where: { $0.role == .user }) else { throw HanlinHostError.denied }
                    try setMembership(id, namespace: context.namespace, joinedAt: .now, state: .active)
                }
                try insertMessages(messages, conversationID: id)
                let latest = messages.map(\.createdAt).max() ?? .now
                try advance(old, updatedAt: max(latest, .now))
                try recordOperation(id, operationID: operationID, fingerprint: fingerprint)
                return try requireSummary(id)
            }
        }
    }

    public func removeMembership(_ id: UUID, replacing revision: UInt64,
                                 operationID: UUID) throws -> HanlinSharedConversationSummary {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                let fingerprint = try operationFingerprint("removeMembership", revision: revision)
                if try replay(id, operationID: operationID, fingerprint: fingerprint) { return try requireSummary(id) }
                let old = try requireSummary(id, revision: revision)
                if let member = old.memberships.first(where: { $0.matchesHost(context.namespace) }), member.isActive {
                    try setMembership(id, namespace: context.namespace, joinedAt: member.joinedAt, state: .removed)
                    try advance(old)
                }
                try recordOperation(id, operationID: operationID, fingerprint: fingerprint)
                return try requireSummary(id)
            }
        }
    }

    /// Explicit origin-host revocation differs from removing a conversation from one history list.
    public func revokeMembership(_ id: UUID, namespace: HanlinConversationNamespace,
                                 replacing revision: UInt64) throws {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                let old = try requireSummary(id, revision: revision)
                guard Self.hostKey(old.origin) == membershipKey, Self.scope(namespace) == scopeKey,
                      Self.hostKey(namespace) != Self.hostKey(old.origin) else { throw HanlinHostError.denied }
                try setMembership(id, namespace: namespace, joinedAt: .now, state: .revoked)
                try advance(old)
            }
        }
    }

    public func deleteConversation(_ id: UUID, replacing revision: UInt64, operationID: UUID) throws {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                let fingerprint = try operationFingerprint("delete", revision: revision)
                if try replay(id, operationID: operationID, fingerprint: fingerprint, allowTombstone: true) { return }
                let old = try requireSummary(id, revision: revision)
                guard old.memberships.contains(where: { $0.matchesHost(context.namespace) && $0.isActive }) else {
                    throw HanlinHostError.denied
                }
                try advance(old)
                try database.execute("UPDATE conversations SET tombstone=1 WHERE id=?", [.text(Self.id(id))])
                try recordOperation(id, operationID: operationID, fingerprint: fingerprint)
            }
        }
    }

    /// Capture one publication for the original Session adapter. Recovery/export continues
    /// to use executionRecords, including while an imported conversation is still prepared.
    func executionPublication(_ id: UUID) throws -> HanlinExecutionPublication {
        try access.withAccess {
            try database.transaction(write: false) {
                try requireCanonicalWrite(id)
                _ = try requireSummary(id)
                return try currentExecutionPublication(id)
            }
        }
    }

    private func currentExecutionPublication(_ id: UUID) throws -> HanlinExecutionPublication {
        guard let state = try publicationState(id) else { throw HanlinHostError.staleContext }
        return .init(conversationID: id, publication: state.stamp, cutoverGeneration: state.generation)
    }

    private func validateExecutionPublication(_ id: UUID, expecting publication: HanlinExecutionPublication?) throws {
        if let publication, try currentExecutionPublication(id) != publication { throw HanlinHostError.storeConflict }
    }

    public func loadExecutionRecord(_ id: UUID) throws -> HanlinConversationRecord? {
        try loadExecutionRecord(id, expecting: nil)
    }

    func loadExecutionRecord(_ id: UUID, expecting publication: HanlinExecutionPublication?) throws -> HanlinConversationRecord? {
        try access.withAccess {
            try database.transaction(write: false) {
                try requireCanonicalWrite(id)
                _ = try requireSummary(id)
                try validateExecutionPublication(id, expecting: publication)
                return try executionRecord(id, namespace: context.namespace)
            }
        }
    }

    /// Read-only crash recovery across original contexts. No Session, grants or tool calls are restored.
    public func executionRecords(_ id: UUID) throws -> [HanlinConversationRecord] {
        try access.withAccess {
            try database.transaction(write: false) {
                _ = try requireSummary(id)
                let rows = try database.rows("""
                    SELECT namespace_key,namespace,length(body) FROM execution_records WHERE conversation_id=?
                    ORDER BY namespace_key LIMIT 65
                    """, [.text(Self.id(id))])
                guard rows.count <= 64 else { throw HanlinHostError.storageLimitExceeded }
                var total = 0
                for row in rows {
                    let bytes = try row[2].int
                    guard bytes >= 0, bytes <= Int64(limits.maximumExecutionRecordBytes),
                          bytes <= Int64(limits.maximumMigrationBytes - total) else {
                        throw HanlinHostError.storageLimitExceeded
                    }
                    total += Int(bytes)
                }
                // Release checkpoint decode buffers before materializing current execution BLOBs.
                let children = try historicalChildren(id)
                for child in children { total += try Self.encode(child).count }
                guard rows.count + children.count <= 64, total <= limits.maximumMigrationBytes else {
                    throw HanlinHostError.storageLimitExceeded
                }
                let current = try rows.map { row -> HanlinConversationRecord in
                    guard let body = try database.rows("""
                        SELECT body FROM execution_records WHERE conversation_id=? AND namespace_key=?
                        """, [.text(Self.id(id)), .text(try row[0].string)]).first else {
                        throw HanlinHostError.invalidRecord
                    }
                    let namespace = try JSONDecoder().decode(HanlinConversationNamespace.self, from: row[1].data)
                    return try decodeRecord(body[0].data, id: id, namespace: namespace)
                }
                return current + children
            }
        }
    }

    public func saveExecutionRecord(_ record: HanlinConversationRecord, replacing revision: UInt64?) throws {
        try saveExecutionRecord(record, replacing: revision, expecting: nil)
    }

    func saveExecutionRecord(_ record: HanlinConversationRecord, replacing revision: UInt64?,
                             expecting publication: HanlinExecutionPublication?) throws {
        try record.validate()
        guard record.namespace == context.namespace else { throw HanlinHostError.staleContext }
        let data = try Self.encode(record)
        guard data.count <= limits.maximumExecutionRecordBytes else { throw HanlinHostError.storageLimitExceeded }
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(record.conversationID)
                let old = try requireSummary(record.conversationID)
                // Validate after BEGIN IMMEDIATE, in the same transaction as the CAS mutation.
                try validateExecutionPublication(record.conversationID, expecting: publication)
                guard old.memberships.contains(where: { $0.matchesHost(context.namespace) && $0.isActive }) else {
                    throw HanlinHostError.denied
                }
                let rows = try database.rows("""
                    SELECT revision,length(body),tombstone FROM execution_records
                    WHERE conversation_id=? AND namespace_key=?
                    """, [.text(Self.id(record.conversationID)), .text(namespaceKey)])
                let existing = rows.first
                let existingRevision = try existing.map { UInt64(try $0[0].int) }
                guard existingRevision == revision,
                      revision.map({ $0 < UInt64(Int64.max) && record.revision == $0 + 1 }) ?? (record.revision == 0),
                      try existing.map({ try $0[2].int == 0 }) ?? true else { throw HanlinHostError.storeConflict }
                if let prior = try executionRecord(record.conversationID, namespace: record.namespace) {
                    guard record.entries.count >= prior.entries.count,
                          try Self.encode(Array(record.entries.prefix(prior.entries.count))) == Self.encode(prior.entries) else {
                        throw HanlinHostError.invalidRecord
                    }
                }
                let oldBytes = try existing.map { try $0[1].int } ?? 0
                try reserveBytes(Int64(data.count) - oldBytes + (existing == nil ? Int64(try Self.encode(record.namespace).count + 128) : 0))
                try database.execute("""
                    INSERT INTO execution_records(conversation_id,namespace_key,namespace,revision,body)
                    VALUES(?,?,?,?,?) ON CONFLICT(conversation_id,namespace_key) DO UPDATE SET
                    revision=excluded.revision,body=excluded.body
                    """, [.text(Self.id(record.conversationID)), .text(namespaceKey),
                           .blob(try Self.encode(record.namespace)), .integer(try Self.integer(record.revision)), .blob(data)])
                try advance(old)
            }
        }
    }

    /// Deletes only this execution subrecord, leaving a CAS tombstone. It cannot erase another
    /// host's transcript or silently reinterpret "remove membership" as global deletion.
    public func deleteExecutionRecord(_ id: UUID, replacing revision: UInt64) throws {
        try deleteExecutionRecord(id, replacing: revision, expecting: nil)
    }

    func deleteExecutionRecord(_ id: UUID, replacing revision: UInt64,
                               expecting publication: HanlinExecutionPublication?) throws {
        try access.withAccess {
            try database.transaction(write: true) {
                try requireCanonicalWrite(id)
                let old = try requireSummary(id)
                try validateExecutionPublication(id, expecting: publication)
                guard old.memberships.contains(where: { $0.matchesHost(context.namespace) && $0.isActive }),
                      let record = try executionRecord(id, namespace: context.namespace),
                      record.revision == revision else { throw HanlinHostError.storeConflict }
                // Retain immutable historical bytes for referenced message display/recovery.
                try database.execute("""
                    UPDATE execution_records SET tombstone=1,revision=? WHERE conversation_id=? AND namespace_key=?
                    """, [.integer(try Self.integer(revision + 1)), .text(Self.id(id)), .text(namespaceKey)])
                try advance(old)
            }
        }
    }

    public func importAttachment(_ data: Data, fileName: String, mediaType: String,
                                 id: UUID = UUID()) throws -> HanlinSharedAttachment {
        guard !data.isEmpty, data.count <= limits.maximumAttachmentBytes, fileName.utf8.count <= 1_024,
              !mediaType.isEmpty, mediaType.utf8.count <= 256 else { throw HanlinHostError.invalidArguments }
        let sha = Self.digest(data)
        return try access.withAccess {
            try database.transaction(write: true) {
                try requireCurrentImportScope()
                if let old = try database.rows("SELECT body FROM blobs WHERE scope_key=? AND sha256=?",
                    [.text(scopeKey), .text(sha)]).first {
                    guard try old[0].data == data else { throw HanlinHostError.invalidRecord }
                } else {
                    try reserveBytes(Int64(data.count))
                    try database.execute("INSERT INTO blobs(scope_key,sha256,body,created_at) VALUES(?,?,?,?)",
                        [.text(scopeKey), .text(sha), .blob(data), .real(Date.now.timeIntervalSince1970)])
                }
                return .init(id: id, sha256: sha, byteCount: data.count, fileName: fileName, mediaType: mediaType)
            }
        }
    }

    public func attachment(_ reference: HanlinSharedAttachment, in conversationID: UUID) throws -> Data {
        try access.withAccess {
            try database.transaction(write: false) {
                _ = try requireSummary(conversationID)
                let rows = try database.rows("""
                    SELECT a.body,b.body FROM message_attachments a JOIN blobs b
                    ON a.scope_key=b.scope_key AND a.sha256=b.sha256
                    WHERE a.conversation_id=? AND a.attachment_id=? AND a.scope_key=? AND a.sha256=? LIMIT 1
                    """, [.text(Self.id(conversationID)), .text(Self.id(reference.id)), .text(scopeKey), .text(reference.sha256)])
                guard let row = rows.first,
                      try JSONDecoder().decode(HanlinSharedAttachment.self, from: row[0].data) == reference else {
                    throw HanlinHostError.denied
                }
                let data = try row[1].data
                guard data.count == reference.byteCount, Self.digest(data) == reference.sha256 else {
                    throw HanlinHostError.invalidRecord
                }
                return data
            }
        }
    }

    /// Only unlinked staged blobs older than a full day are eligible. Active messages,
    /// tombstoned conversations and retained migration checkpoints keep their original blobs.
    @discardableResult
    public func removeUnreferencedAttachments(olderThan cutoff: Date) throws -> Int {
        guard cutoff <= Date.now.addingTimeInterval(-86_400) else { throw HanlinHostError.invalidArguments }
        return try access.withAccess {
            try database.transaction(write: true) {
                let rows = try database.rows("""
                    SELECT b.sha256,length(b.body) FROM blobs b WHERE b.scope_key=? AND b.created_at<?
                    AND NOT EXISTS(SELECT 1 FROM message_attachments a WHERE a.scope_key=b.scope_key AND a.sha256=b.sha256)
                    AND NOT EXISTS(SELECT 1 FROM migration_blobs m WHERE m.scope_key=b.scope_key AND m.sha256=b.sha256)
                    LIMIT 200
                    """, [.text(scopeKey), .real(cutoff.timeIntervalSince1970)])
                for row in rows {
                    try reserveBytes(-(try row[1].int))
                    try database.execute("DELETE FROM blobs WHERE scope_key=? AND sha256=?",
                        [.text(scopeKey), .text(try row[0].string)])
                }
                return rows.count
            }
        }
    }

    struct HistoryBinding: Encodable {
        let scope: String; let namespace: String; let origin: String?; let member: String?
        let search: String; let sort: HanlinSharedConversationSort
        let publishedOnly: Bool?
    }
    struct HistoryPosition: Codable {
        let fingerprint: String; let id: String; let updatedAt: Double; let title: String
    }
    struct AppendFingerprint: Encodable {
        let namespace: HanlinConversationNamespace; let revision: UInt64
        let joinMembership: Bool; let messages: [HanlinSharedConversationMessage]
    }
}
