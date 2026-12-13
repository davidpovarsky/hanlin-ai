import Foundation
import HanlinHostContracts

extension HanlinSQLiteConversationStore {
    public func migrate(_ migration: HanlinSharedConversationMigration) throws -> HanlinSharedConversationMigrationReceipt {
        guard Self.hostKey(migration.origin) == membershipKey else { throw HanlinHostError.denied }
        guard migration.version == HanlinSharedConversationMigration.currentVersion else { throw HanlinHostError.unsupportedVersion }
        guard !migration.migrationID.isEmpty, migration.migrationID.utf8.count <= 256,
              Self.isDigest(migration.sourceFingerprint), Self.scope(migration.origin) == scopeKey,
              migration.messages.count <= 50_000, migration.executionRecords.count + migration.historicalChildRecords.count <= 64,
              migration.updatedAt.timeIntervalSince1970.isFinite, migration.updatedAt >= migration.createdAt,
              (migration.legacyPayload?.count ?? 0) <= limits.maximumMigrationBytes else {
            throw HanlinHostError.invalidArguments
        }
        try validateTitle(migration.title, date: migration.createdAt)
        try validateHistoricalChildren(migration)
        // Preflight individual payloads before constructing the aggregate checkpoint buffer.
        var encodedBytes = ((migration.legacyPayload?.count ?? 0) + 2) / 3 * 4
        for message in migration.messages {
            try validateMessage(message)
            let bytes = try Self.encode(message).count
            guard bytes <= limits.maximumMessageBytes, bytes <= limits.maximumMigrationBytes - encodedBytes else {
                throw HanlinHostError.storageLimitExceeded
            }
            encodedBytes += bytes
        }
        for record in migration.executionRecords + migration.historicalChildRecords {
            let bytes = try Self.encode(record).count
            guard bytes <= limits.maximumExecutionRecordBytes, bytes <= limits.maximumMigrationBytes - encodedBytes else {
                throw HanlinHostError.storageLimitExceeded
            }
            encodedBytes += bytes
        }
        guard encodedBytes <= limits.maximumMigrationBytes else { throw HanlinHostError.storageLimitExceeded }
        let freshData = try Self.encode(migration)
        guard freshData.count <= limits.maximumMigrationBytes else { throw HanlinHostError.storageLimitExceeded }
        return try access.withAccess {
            try database.transaction(write: true) {
                try requireCutoverImport(migration)
                // Admit the producer before reading any receipt/checkpoint BLOB, even on replay.
                let owner = try ownedMigration(migration.migrationID)
                let previous = owner == nil ? nil : try database.rows("""
                    SELECT body,receipt,state FROM migrations WHERE scope_key=? AND migration_id=?
                    """, [.text(scopeKey), .text(migration.migrationID)]).first
                var checkpoint = freshData
                if let previous {
                    checkpoint = try previous[0].data
                    let original = try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint)
                    let receipt = try JSONDecoder().decode(HanlinSharedConversationMigrationReceipt.self, from: previous[1].data)
                    // Keep the first actual checkpoint bytes, but compare the complete retry through
                    // a byte-sensitive projection whose only reordering is known unordered UUID maps.
                    guard original.origin == owner,
                          try migrationReplayDigest(original) == migrationReplayDigest(migration),
                          receipt.contentSHA256 == Self.digest(checkpoint),
                          receipt.sourceFingerprint.utf8.elementsEqual(migration.sourceFingerprint.utf8) else {
                        throw HanlinHostError.idempotencyConflict
                    }
                    if try previous[2].int == 1 { return receipt }
                }
                // Create-only: a conflicting UUID, live or tombstoned, is never overwritten.
                guard try database.rows("SELECT id FROM conversations WHERE id=?",
                    [.text(Self.id(migration.conversationID))]).isEmpty else { throw HanlinHostError.storeConflict }
                try insertConversation(id: migration.conversationID, origin: migration.origin, title: migration.title,
                    createdAt: migration.createdAt, updatedAt: migration.updatedAt)
                var namespaces = Set<HanlinConversationNamespace>()
                for record in migration.executionRecords {
                    try record.validate()
                    guard record.conversationID == migration.conversationID, Self.scope(record.namespace) == scopeKey,
                          namespaces.insert(record.namespace).inserted else { throw HanlinHostError.invalidRecord }
                    let bytes = try Self.encode(record), namespace = try Self.encode(record.namespace)
                    guard bytes.count <= limits.maximumExecutionRecordBytes else { throw HanlinHostError.storageLimitExceeded }
                    try reserveBytes(Int64(bytes.count + namespace.count + 128))
                    try database.execute("""
                        INSERT INTO execution_records(conversation_id,namespace_key,namespace,revision,body)
                        VALUES(?,?,?,?,?)
                        """, [.text(Self.id(record.conversationID)), .text(Self.key(record.namespace)), .blob(namespace),
                              .integer(try Self.integer(record.revision)), .blob(bytes)])
                }
                try insertMessages(migration.messages, conversationID: migration.conversationID)
                let receipt = HanlinSharedConversationMigrationReceipt(migrationID: migration.migrationID,
                    sourceFingerprint: migration.sourceFingerprint, conversationID: migration.conversationID,
                    contentSHA256: Self.digest(checkpoint), messageCount: migration.messages.count,
                    executionRecordCount: migration.executionRecords.count + migration.historicalChildRecords.count, appliedRevision: 0, state: .applied)
                let receiptData = try Self.encode(receipt)
                if let previous {
                    try reserveBytes(Int64(receiptData.count - (try previous[1].data.count)))
                    try database.execute("UPDATE migrations SET receipt=?,state=1 WHERE scope_key=? AND migration_id=?",
                        [.blob(receiptData), .text(scopeKey), .text(migration.migrationID)])
                } else {
                    let originData = try Self.encode(migration.origin)
                    try reserveBytes(Int64(checkpoint.count + receiptData.count + originData.count + 256))
                    try database.execute("""
                        INSERT INTO migrations(scope_key,migration_id,conversation_id,origin,fingerprint,body,receipt,state)
                        VALUES(?,?,?,?,?,?,?,1)
                        """, [.text(scopeKey), .text(migration.migrationID), .text(Self.id(migration.conversationID)),
                              .blob(originData), .text(receipt.contentSHA256), .blob(checkpoint), .blob(receiptData)])
                    for digest in Set(migration.messages.flatMap(\.attachments).map(\.sha256)) {
                        try reserveBytes(64)
                        try database.execute("INSERT INTO migration_blobs(scope_key,migration_id,sha256) VALUES(?,?,?)",
                            [.text(scopeKey), .text(migration.migrationID), .text(digest)])
                    }
                }
                // Read back the actual canonical rows inside the same atomic commit boundary.
                let stored = try requireSummary(migration.conversationID)
                guard stored.origin == migration.origin, stored.createdAt == migration.createdAt,
                      stored.title.utf8.elementsEqual(migration.title.utf8),
                      stored.messageCount == migration.messages.count else { throw HanlinHostError.invalidRecord }
                let rows = try database.rows("SELECT body FROM messages WHERE conversation_id=? ORDER BY ordinal",
                    [.text(Self.id(migration.conversationID))])
                guard rows.count == migration.messages.count else { throw HanlinHostError.invalidRecord }
                for (row, message) in zip(rows, migration.messages) {
                    guard try row[0].data == Self.encode(message) else { throw HanlinHostError.invalidRecord }
                }
                for record in migration.executionRecords {
                    guard try executionRecord(migration.conversationID, namespace: record.namespace) == record else {
                        throw HanlinHostError.invalidRecord
                    }
                }
                return receipt
            }
        }
    }

    public func migrationReceipt(_ migrationID: String) throws -> HanlinSharedConversationMigrationReceipt? {
        try access.withAccess {
            try database.transaction(write: false) {
                guard try ownedMigration(migrationID) != nil else { return nil }
                guard let row = try database.rows("SELECT receipt,body FROM migrations WHERE scope_key=? AND migration_id=?",
                    [.text(scopeKey), .text(migrationID)]).first else { return nil }
                let receipt = try JSONDecoder().decode(HanlinSharedConversationMigrationReceipt.self, from: row[0].data)
                guard receipt.contentSHA256 == Self.digest(try row[1].data) else { throw HanlinHostError.invalidRecord }
                return receipt
            }
        }
    }

    public func migrationCheckpoint(_ migrationID: String) throws -> Data? {
        try access.withAccess {
            try database.transaction(write: false) {
                guard try ownedMigration(migrationID) != nil else { return nil }
                guard let row = try database.rows("SELECT body,fingerprint FROM migrations WHERE scope_key=? AND migration_id=?",
                    [.text(scopeKey), .text(migrationID)]).first else { return nil }
                let data = try row[0].data
                guard data.count <= limits.maximumMigrationBytes, Self.digest(data) == (try row[1].string) else {
                    throw HanlinHostError.invalidRecord
                }
                return data
            }
        }
    }

    public func rollbackMigration(_ migrationID: String, replacing revision: UInt64) throws -> HanlinSharedConversationMigrationReceipt {
        try rollbackMigration(migrationID, replacing: revision, cutover: nil)
    }

    func rollbackMigration(_ migrationID: String, replacing revision: UInt64,
                           cutover expected: HanlinLegacyCutover?) throws -> HanlinSharedConversationMigrationReceipt {
        try access.withAccess {
            try database.transaction(write: true) {
                guard try ownedMigration(migrationID) != nil else { throw HanlinHostError.invalidRecord }
                guard let row = try database.rows("SELECT receipt,body,state FROM migrations WHERE scope_key=? AND migration_id=?",
                    [.text(scopeKey), .text(migrationID)]).first else { throw HanlinHostError.invalidRecord }
                let oldData = try row[0].data
                let old = try JSONDecoder().decode(HanlinSharedConversationMigrationReceipt.self, from: oldData)
                guard old.contentSHA256 == Self.digest(try row[1].data), old.appliedRevision == revision else {
                    throw HanlinHostError.storeConflict
                }
                try requireCutoverRollback(old, expected: expected)
                if try row[2].int == 0 { return old }
                _ = try requireSummary(old.conversationID, revision: revision)
                // Any membership change, message append or canonical execution save advanced revision.
                // Rollback may remove only the exact still-untouched imported generation.
                let receipt = HanlinSharedConversationMigrationReceipt(migrationID: old.migrationID,
                    sourceFingerprint: old.sourceFingerprint, conversationID: old.conversationID,
                    contentSHA256: old.contentSHA256, messageCount: old.messageCount,
                    executionRecordCount: old.executionRecordCount, appliedRevision: old.appliedRevision, state: .rolledBack)
                let receiptData = try Self.encode(receipt)
                let id = Self.id(old.conversationID)
                var bytes: Int64 = 0
                for sql in [
                    "SELECT COALESCE(SUM(length(origin)+length(CAST(title AS BLOB))+256),0) FROM conversations WHERE id=?",
                    "SELECT COALESCE(SUM(length(namespace)+256),0) FROM memberships WHERE conversation_id=?",
                    "SELECT COALESCE(SUM(length(body)+length(CAST(search_text AS BLOB))+128),0) FROM messages WHERE conversation_id=?",
                    "SELECT COALESCE(SUM(length(body)+length(namespace)+128),0) FROM execution_records WHERE conversation_id=?",
                    "SELECT COALESCE(SUM(length(body)+128),0) FROM message_attachments WHERE conversation_id=?",
                    "SELECT COUNT(*)*128 FROM operations WHERE conversation_id=?"
                ] {
                    bytes += try database.rows(sql, [.text(id)])[0][0].int
                }
                try database.execute("DELETE FROM conversations WHERE id=?", [.text(id)])
                try reserveBytes(-bytes + Int64(receiptData.count - oldData.count))
                try database.execute("UPDATE migrations SET receipt=?,state=0 WHERE scope_key=? AND migration_id=?",
                    [.blob(receiptData), .text(scopeKey), .text(migrationID)])
                try database.execute("""
                    UPDATE legacy_cutovers SET phase=3
                    WHERE conversation_id=? AND host_key=? AND migration_id=? AND phase IN (1,2)
                    """, [.text(id), .text(membershipKey), .text(migrationID)])
                return receipt
            }
        }
    }
    /// Migration administration belongs to the original producer, independently of visibility
    /// or membership. This small origin metadata survives rollback and global tombstones.
    func ownedMigration(_ migrationID: String) throws -> HanlinConversationNamespace? {
        guard !migrationID.isEmpty, migrationID.utf8.count <= 256 else { throw HanlinHostError.invalidArguments }
        guard let sizes = try database.rows("""
            SELECT length(origin),length(body),length(receipt) FROM migrations WHERE scope_key=? AND migration_id=?
            """, [.text(scopeKey), .text(migrationID)]).first else { return nil }
        guard try (1...4096).contains(sizes[0].int) else { throw HanlinHostError.invalidRecord }
        guard let row = try database.rows("SELECT origin FROM migrations WHERE scope_key=? AND migration_id=?",
            [.text(scopeKey), .text(migrationID)]).first else { throw HanlinHostError.invalidRecord }
        let origin = try JSONDecoder().decode(HanlinConversationNamespace.self, from: row[0].data)
        guard Self.scope(origin) == scopeKey else { throw HanlinHostError.invalidRecord }
        guard Self.hostKey(origin) == membershipKey else { throw HanlinHostError.denied }
        guard try (1...Int64(limits.maximumMigrationBytes)).contains(sizes[1].int),
              try (1...65536).contains(sizes[2].int) else { throw HanlinHostError.storageLimitExceeded }
        return origin
    }
    func validateHistoricalChildren(_ migration: HanlinSharedConversationMigration) throws {
        var ids = Set<UUID>()
        for child in migration.historicalChildRecords {
            try child.validate()
            guard child.conversationID != migration.conversationID,
                  ids.insert(child.conversationID).inserted,
                  child.namespace.app.utf8.elementsEqual(migration.origin.app.utf8),
                  child.namespace.account.utf8.elementsEqual(migration.origin.account.utf8),
                  child.namespace.workspace.utf8.elementsEqual(migration.origin.workspace.utf8),
                  try Self.encode(child).count <= limits.maximumExecutionRecordBytes else {
                throw HanlinHostError.invalidRecord
            }
        }
    }

    func historicalChildren(_ conversationID: UUID) throws -> [HanlinConversationRecord] {
        // This read follows requireSummary, so it is transcript recovery, not administration.
        let rows = try database.rows("""
            SELECT migration_id,length(body),fingerprint FROM migrations
            WHERE scope_key=? AND conversation_id=? AND state=1 LIMIT 65
            """, [.text(scopeKey), .text(Self.id(conversationID))])
        guard rows.count <= 64 else { throw HanlinHostError.storageLimitExceeded }
        var total = 0
        for row in rows {
            let bytes = try row[1].int
            guard bytes >= 0, bytes <= Int64(limits.maximumMigrationBytes - total) else {
                throw HanlinHostError.storageLimitExceeded
            }
            total += Int(bytes)
        }
        var output: [HanlinConversationRecord] = []
        for row in rows {
            guard let body = try database.rows("SELECT body FROM migrations WHERE scope_key=? AND migration_id=?",
                [.text(scopeKey), .text(try row[0].string)]).first else { throw HanlinHostError.invalidRecord }
            let data = try body[0].data
            guard data.count <= limits.maximumMigrationBytes, Self.digest(data) == (try row[2].string) else {
                throw HanlinHostError.invalidRecord
            }
            let migration = try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: data)
            try validateHistoricalChildren(migration)
            guard migration.conversationID == conversationID else { throw HanlinHostError.invalidRecord }
            output += migration.historicalChildRecords
        }
        return output
    }

    /// Byte-sensitive replay identity. Only the known unordered UUID maps are sorted;
    /// original strings, Data, transcript/message order and persisted checkpoint bytes stay intact.
    func migrationReplayDigest(_ value: HanlinSharedConversationMigration) throws -> String {
        let data = try Self.encode(HanlinMigrationReplayPayload(value: value))
        guard data.count <= limits.maximumMigrationBytes else { throw HanlinHostError.storageLimitExceeded }
        return Self.digest(data)
    }

}

/// Explicit current-format projection: preserve every migration field and record field, with
/// the same Codable wire shape. Update this list with any future supported typed format.
private struct HanlinMigrationReplayPayload: Encodable {
    let value: HanlinSharedConversationMigration
    private enum CodingKeys: String, CodingKey {
        case version, migrationID, sourceFingerprint, conversationID, origin, title, createdAt, updatedAt
        case messages, executionRecords, historicalChildRecords, legacyPayload
    }
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(value.version, forKey: .version)
        try c.encode(value.migrationID, forKey: .migrationID)
        try c.encode(value.sourceFingerprint, forKey: .sourceFingerprint)
        try c.encode(value.conversationID, forKey: .conversationID)
        try c.encode(value.origin, forKey: .origin)
        try c.encode(value.title, forKey: .title)
        try c.encode(value.createdAt, forKey: .createdAt)
        try c.encode(value.updatedAt, forKey: .updatedAt)
        try c.encode(value.messages, forKey: .messages)
        try c.encode(value.executionRecords.map { HanlinMigrationReplayRecord(value: $0) }, forKey: .executionRecords)
        try c.encode(value.historicalChildRecords.map { HanlinMigrationReplayRecord(value: $0) }, forKey: .historicalChildRecords)
        try c.encodeIfPresent(value.legacyPayload, forKey: .legacyPayload)
    }
}

private struct HanlinMigrationReplayRecord: Encodable {
    let value: HanlinConversationRecord
    private enum CodingKeys: String, CodingKey {
        case formatVersion, namespace, conversationID, revision, model, draft, entries
        case agentProfileSnapshots, agentRunLineage, workflowRun
        case modelAttempts, agentHomeStates
    }
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(value.formatVersion, forKey: .formatVersion)
        try c.encode(value.namespace, forKey: .namespace)
        try c.encode(value.conversationID, forKey: .conversationID)
        try c.encode(value.revision, forKey: .revision)
        try c.encodeIfPresent(value.model, forKey: .model)
        try c.encode(value.draft, forKey: .draft)
        try c.encode(value.entries, forKey: .entries)
        try c.encodeIfPresent(value.agentProfileSnapshots.map { HanlinMigrationSortedUUIDMap(values: $0) },
            forKey: .agentProfileSnapshots)
        try c.encodeIfPresent(value.agentRunLineage.map { HanlinMigrationSortedUUIDMap(values: $0) },
            forKey: .agentRunLineage)
        try c.encodeIfPresent(value.workflowRun, forKey: .workflowRun)
        try c.encodeIfPresent(value.modelAttempts.map { HanlinMigrationSortedUUIDMap(values: $0) },
            forKey: .modelAttempts)
        try c.encodeIfPresent(value.agentHomeStates, forKey: .agentHomeStates)
    }
}

private struct HanlinMigrationSortedUUIDMap<Value: Encodable>: Encodable {
    let values: [UUID: Value]
    func encode(to encoder: any Encoder) throws {
        // Dictionary<UUID, Value> uses an alternating key/value array in the original encoding.
        var pairs = encoder.unkeyedContainer()
        for (key, value) in values.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            try pairs.encode(key); try pairs.encode(value)
        }
    }
}
