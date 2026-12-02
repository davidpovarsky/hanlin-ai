import Foundation
import HanlinHostContracts

extension HanlinSQLiteConversationStore {
    public func migrate(_ migration: HanlinSharedConversationMigration) throws -> HanlinSharedConversationMigrationReceipt {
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
        let freshData = try Self.encode(migration)
        guard freshData.count <= limits.maximumMigrationBytes else { throw HanlinHostError.storageLimitExceeded }
        return try access.withAccess {
            try database.transaction(write: true) {
                let previous = try database.rows("""
                    SELECT body,receipt,state FROM migrations WHERE scope_key=? AND migration_id=?
                    """, [.text(scopeKey), .text(migration.migrationID)]).first
                var checkpoint = freshData
                if let previous {
                    checkpoint = try previous[0].data
                    let original = try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint)
                    let receipt = try JSONDecoder().decode(HanlinSharedConversationMigrationReceipt.self, from: previous[1].data)
                    // UUID-keyed dictionaries can encode in a different order. The immutable checkpoint
                    // retains the first actual bytes; semantic replay must still match every source value.
                    guard original == migration, receipt.contentSHA256 == Self.digest(checkpoint),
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
                    try reserveBytes(Int64(checkpoint.count + receiptData.count + 256))
                    try database.execute("""
                        INSERT INTO migrations(scope_key,migration_id,conversation_id,fingerprint,body,receipt,state)
                        VALUES(?,?,?,?,?,?,1)
                        """, [.text(scopeKey), .text(migration.migrationID), .text(Self.id(migration.conversationID)),
                              .text(receipt.contentSHA256), .blob(checkpoint), .blob(receiptData)])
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
        try access.withAccess {
            try database.transaction(write: true) {
                guard let row = try database.rows("SELECT receipt,body,state FROM migrations WHERE scope_key=? AND migration_id=?",
                    [.text(scopeKey), .text(migrationID)]).first else { throw HanlinHostError.invalidRecord }
                let oldData = try row[0].data
                let old = try JSONDecoder().decode(HanlinSharedConversationMigrationReceipt.self, from: oldData)
                guard old.contentSHA256 == Self.digest(try row[1].data), old.appliedRevision == revision else {
                    throw HanlinHostError.storeConflict
                }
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
                return receipt
            }
        }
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
        let rows = try database.rows("SELECT body,fingerprint FROM migrations WHERE scope_key=? AND conversation_id=? AND state=1",
            [.text(scopeKey), .text(Self.id(conversationID))])
        var output: [HanlinConversationRecord] = []
        for row in rows {
            let data = try row[0].data
            guard data.count <= limits.maximumMigrationBytes, Self.digest(data) == (try row[1].string) else {
                throw HanlinHostError.invalidRecord
            }
            let migration = try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: data)
            try validateHistoricalChildren(migration)
            guard migration.conversationID == conversationID else { throw HanlinHostError.invalidRecord }
            output += migration.historicalChildRecords
        }
        return output
    }

}
