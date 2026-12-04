#if canImport(CloudKit)
import Foundation
@preconcurrency import CloudKit

/// CloudKit invokes per-record callbacks independently. Only callback receipt
/// accumulation is synchronized here; this is not a store, queue, or sync engine.
final class HanlinAppleCloudLocked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withValue<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock(); defer { lock.unlock() }
        return body(&value)
    }
}

struct HanlinAppleCloudNativeQueryPage: Sendable {
    let records: [(CKRecord.ID, Result<CKRecord, any Error>)]
    let cursor: CKQueryOperation.Cursor?
    let failure: (any Error)?
}

struct HanlinAppleCloudNativeModifyResult: Sendable {
    let saved: [CKRecord.ID: Result<CKRecord, any Error>]
    let deleted: [CKRecord.ID: Result<Void, any Error>]
    let failure: (any Error)?
    let cancellationRequested: Bool
}

enum HanlinAppleCloudNativeOperations {
    static func fetch(_ ids: [CKRecord.ID], desiredKeys: [String]?, database: CKDatabase) async throws
        -> [CKRecord.ID: Result<CKRecord, any Error>] {
        let operation = CKFetchRecordsOperation(recordIDs: ids)
        operation.desiredKeys = desiredKeys
        let receipts = HanlinAppleCloudLocked<[CKRecord.ID: Result<CKRecord, any Error>]>([:])
        return try await run(operation, database: database) { continuation in
            operation.perRecordResultBlock = { id, result in receipts.withValue { $0[id] = result } }
            operation.fetchRecordsResultBlock = { result in
                if operation.isCancelled { continuation.resume(throwing: CancellationError()); return }
                var values = receipts.withValue { $0 }
                let missing: any Error
                switch result {
                case .success: missing = HanlinAppleCloudError.invalidRequest("cloud_missing_native_fetch_receipt")
                case .failure(let error): missing = error
                }
                for id in ids where values[id] == nil { values[id] = .failure(missing) }
                continuation.resume(returning: values)
            }
        }
    }

    static func query(_ query: CKQuery?, cursor: CKQueryOperation.Cursor?, zoneID: CKRecordZone.ID,
                      desiredKeys: [String], limit: Int, database: CKDatabase) async throws -> HanlinAppleCloudNativeQueryPage {
        let operation: CKQueryOperation
        if let cursor { operation = CKQueryOperation(cursor: cursor) }
        else if let query { operation = CKQueryOperation(query: query) }
        else { throw HanlinAppleCloudError.invalidRequest("cloud_query_or_cursor_required") }
        operation.zoneID = zoneID; operation.desiredKeys = desiredKeys; operation.resultsLimit = limit
        let receipts = HanlinAppleCloudLocked<[(CKRecord.ID, Result<CKRecord, any Error>)]>([])
        return try await run(operation, database: database) { continuation in
            operation.recordMatchedBlock = { id, result in receipts.withValue { $0.append((id, result)) } }
            operation.queryResultBlock = { result in
                if operation.isCancelled { continuation.resume(throwing: CancellationError()); return }
                switch result {
                case .success(let cursor):
                    continuation.resume(returning: .init(records: receipts.withValue { $0 }, cursor: cursor, failure: nil))
                case .failure(let error):
                    continuation.resume(returning: .init(records: receipts.withValue { $0 }, cursor: nil, failure: error))
                }
            }
        }
    }

    static func modify(saving: [CKRecord], deleting: [CKRecord.ID], database: CKDatabase,
                       atomically: Bool = false) async throws -> HanlinAppleCloudNativeModifyResult {
        let operation = CKModifyRecordsOperation(recordsToSave: saving, recordIDsToDelete: deleting)
        operation.savePolicy = .ifServerRecordUnchanged
        operation.isAtomic = atomically
        let saved = HanlinAppleCloudLocked<[CKRecord.ID: Result<CKRecord, any Error>]>([:])
        let deleted = HanlinAppleCloudLocked<[CKRecord.ID: Result<Void, any Error>]>([:])
        return try await run(operation, database: database) { continuation in
            operation.perRecordSaveBlock = { id, result in saved.withValue { $0[id] = result } }
            operation.perRecordDeleteBlock = { id, result in deleted.withValue { $0[id] = result } }
            operation.modifyRecordsResultBlock = { result in
                let failure: (any Error)?
                switch result { case .success: failure = nil; case .failure(let error): failure = error }
                // Do not replace acknowledged writes with CancellationError.
                // Wait for native terminal receipts and preserve successes; any
                // item without a definitive receipt remains explicitly unknown.
                continuation.resume(returning: .init(saved: saved.withValue { $0 }, deleted: deleted.withValue { $0 },
                                                     failure: failure, cancellationRequested: operation.isCancelled))
            }
        }
    }

    static func run<Output: Sendable>(
        _ operation: CKDatabaseOperation, database: CKDatabase,
        configure: @escaping @Sendable (CheckedContinuation<Output, any Error>) -> Void
    ) async throws -> Output {
        try Task.checkCancellation()
        operation.configuration.qualityOfService = .userInitiated
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                configure(continuation)
                database.add(operation)
            }
        } onCancel: {
            // Cancellation reaches the original native operation, not a parallel
            // task. Terminal callbacks remain the authority for write outcomes.
            operation.cancel()
        }
    }
}

/// Invalidates capabilities on Apple's actual account-change notification.
final class HanlinAppleCloudAccountRevision: @unchecked Sendable {
    private let revision = HanlinAppleCloudLocked<UInt64>(0)
    private var observation: NSObjectProtocol?
    init(center: NotificationCenter = .default) {
        self.center = center
        observation = center.addObserver(forName: .CKAccountChanged, object: nil, queue: nil) { [revision] _ in
            revision.withValue { $0 &+= 1 }
        }
    }
    private let center: NotificationCenter
    var current: UInt64 { revision.withValue { $0 } }
    deinit { if let observation { center.removeObserver(observation) } }
}
#endif
