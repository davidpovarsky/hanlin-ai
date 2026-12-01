import Foundation
import HanlinPlatformContracts
import HanlinHostContracts
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif
#if canImport(CoreGraphics)
import CoreGraphics
import ImageIO
#endif

/// The original attachment authority. Opaque handles belong to the exact admitted
/// conversation/turn and, after adoption, its actual HostSession. Native documents
/// use the original FileService; this registry stores only their ownership metadata.
public actor AuthorizedAttachmentRegistry: HanlinAttachmentStore {
    public static let shared = AuthorizedAttachmentRegistry()

    /// Optional host/user choices. Nil means no product-imposed count, byte or time
    /// quota. Admission fails explicitly instead of evicting another live request.
    public struct Budget: Sendable {
        public var maxRecords: Int?
        public var maxTotalBytes: Int?
        public var maxAttachmentBytes: Int?
        public var defaultTTL: TimeInterval?
        public init(maxRecords: Int? = nil, maxTotalBytes: Int? = nil,
                    maxAttachmentBytes: Int? = nil, defaultTTL: TimeInterval? = nil) {
            self.maxRecords = maxRecords; self.maxTotalBytes = maxTotalBytes
            self.maxAttachmentBytes = maxAttachmentBytes; self.defaultTTL = defaultTTL
        }
    }

    public struct Metadata: Sendable, Equatable {
        public let handle: String
        public let mediaType: String
        public let byteCount: Int
        public let fileName: String?
    }

    /// A completed native callback may already contain an irreversible receipt.
    /// Revocation is reported separately so that receipt never becomes a retry.
    /// Byte-delivery callers must require authorityValidAfterAccess before delivery.
    public struct FileAccessResult<Value: Sendable>: Sendable {
        public let value: Value
        public let authorityValidAfterAccess: Bool
    }

    /// A resource lease issued by this original registry and its actual Session owner.
    /// There is no public initializer or Codable/wire authority for this value.
    public struct FileAccess: Sendable {
        public let metadata: Metadata
        fileprivate let registry: AuthorizedAttachmentRegistry
        fileprivate let reference: HanlinAttachmentReference
        fileprivate let session: HanlinHostSession
        fileprivate let validateAuthority: @Sendable () async throws -> Void

        /// Revalidate this same original lease before progress delivery or atomic
        /// publication. This does not issue another handle or extend its lifetime.
        public func requireCurrentAuthority() async throws {
            try Task.checkCancellation()
            try await validateAuthority()
            _ = try await registry.validatedRecord(reference: reference, session: session)
            try await validateAuthority()
        }

        public func read() async throws -> Data {
            try await validateAuthority()
            let data = try await registry.read(reference, session: session)
            try await validateAuthority()
            return data
        }
        public func readStream(chunkSize: Int = 65_536) async throws -> AsyncThrowingStream<Data, Error> {
            try await registry.readStream(reference, session: session, chunkSize: chunkSize,
                validateAuthority: validateAuthority)
        }
        public func withAuthorizedFile<Value: Sendable>(
            body: @escaping @Sendable (URL, String, Int) async throws -> Value
        ) async throws -> FileAccessResult<Value> {
            try await registry.withAuthorizedFile(reference: reference, session: session,
                validateAuthority: validateAuthority, body: body)
        }
    }

    fileprivate struct StoredFile: Sendable {
        let virtualPath: String
        let context: HanlinHostCallContext
        let sha256: String
    }

    public struct Record: Sendable {
        public let handle: String
        public let chatID: String
        public let requestID: String
        /// Legacy in-memory imports only; streamed files have no duplicate Data copy.
        public var data: Data?
        public let mimeType: String
        public let byteCount: Int
        public let fileName: String?
        public let createdAt: Date
        public let expiresAt: Date?
        public var isRevoked: Bool
        fileprivate var hostSession: HanlinHostSession?
        fileprivate let admissionNamespace: HanlinConversationNamespace?
        fileprivate let validateAuthority: @Sendable () async throws -> Void
        fileprivate var activeFileLeases: Int = 0
        fileprivate var storedFile: StoredFile?

        fileprivate init(handle: String, chatID: String, requestID: String, data: Data?,
                         mimeType: String, byteCount: Int, fileName: String?, expiresAt: Date?,
                         namespace: HanlinConversationNamespace?, file: StoredFile?,
                         validateAuthority: @escaping @Sendable () async throws -> Void) {
            self.handle = handle; self.chatID = chatID; self.requestID = requestID; self.data = data
            self.mimeType = mimeType; self.byteCount = byteCount; self.fileName = fileName
            self.createdAt = Date(); self.expiresAt = expiresAt; self.isRevoked = false
            self.admissionNamespace = namespace; self.storedFile = file
            self.validateAuthority = validateAuthority
        }
    }

    private struct Pending: Sendable {
        let chatID: String
        let requestID: String
        let namespace: HanlinConversationNamespace
        var byteCount: Int = 0
    }
    private var records: [String: Record] = [:]
    private var pending: [String: Pending] = [:]
    private let budget: Budget

    public init(budget: Budget = .init()) { self.budget = budget }

    /// Compatibility import for callers already holding bytes. Images are decoded
    /// as images; other MIME types are passed to their actual native parsers later.
    @discardableResult
    public func register(data: Data, mimeType: String = "image/jpeg", chatID: String,
                         requestID: String, ttl: TimeInterval? = nil,
                         namespace: HanlinConversationNamespace? = nil,
                         validateAuthority: @escaping @Sendable () async throws -> Void = {}) async throws -> String {
        try Self.requireScope(chatID: chatID, requestID: requestID)
        let mediaType = try Self.normalizedMediaType(mimeType)
        if mediaType.hasPrefix("image/"), !Self.isValidImageData(data) {
            throw HanlinHostServiceError.invalidRequest("Attachment data cannot be decoded as an image.")
        }
        await cleanExpired()
        try await validateAuthority()
        try Task.checkCancellation()
        try requireBudget(additionalRecords: 1, additionalBytes: data.count)
        let expiresAt = try expiry(ttl)
        let handle = Self.handle(for: UUID())
        records[handle] = Record(handle: handle, chatID: chatID, requestID: requestID, data: data,
            mimeType: mediaType, byteCount: data.count, fileName: nil, expiresAt: expiresAt,
            namespace: namespace, file: nil, validateAuthority: validateAuthority)
        return handle
    }

    /// The caller supplies a real original request lease, never a model-supplied URL.
    /// FileService coordinates and snapshots the selected file while its security
    /// scope is held. Its source-length callback reserves physical budget before IO.
    @discardableResult
    public func registerFile(_ source: URL, mediaType: String? = nil, chatID: String,
                             requestID: String, context: HanlinHostCallContext,
                             ttl: TimeInterval? = nil,
                             validateAuthority: @escaping @Sendable () async throws -> Void) async throws -> Metadata {
        try Self.requireScope(chatID: chatID, requestID: requestID)
        guard source.isFileURL, case .agent = context.storageScope,
              let workspace = context.agentWorkspace,
              workspace.conversationID.uuidString == chatID else { throw HanlinHostError.invalidContext }
        let namespace = try HanlinConversationNamespace(app: workspace.app, account: workspace.account,
            workspace: workspace.workspace, space: workspace.space)
        let type = try Self.normalizedMediaType(mediaType ?? Self.mediaType(for: source))
        let expiresAt = try expiry(ttl)
        try await validateAuthority()
        try Task.checkCancellation()
        await cleanExpired()
        try requireBudget(additionalRecords: 1, additionalBytes: 0)
        let handle = Self.handle(for: UUID())
        let path = "Attachments/\(UUID().uuidString.lowercased())/" + Self.storageLeaf(for: type, source: source)
        pending[handle] = .init(chatID: chatID, requestID: requestID, namespace: namespace)
        defer { pending.removeValue(forKey: handle) }
        let validate: @Sendable () async throws -> Void = { [weak self] in
            try await validateAuthority()
            guard let self else { throw HanlinHostError.staleContext }
            try await self.requirePending(handle)
        }
        let receipt = try await HanlinFileService.importFile(source, virtualPath: path, area: .cache,
            context: context, admitSourceByteCount: { [weak self] count in
                guard let self else { throw HanlinHostError.staleContext }
                try await self.reserveSourceBytes(count, handle: handle)
            }, validateAuthority: validate)
        // Internal unpublished-to-the-model cache material is disposable if its
        // admission ended. It is not a user-visible artifact or a native mutation.
        do {
            try await validate()
            try Task.checkCancellation()
            let file = StoredFile(virtualPath: path, context: context, sha256: receipt.sha256)
            records[handle] = Record(handle: handle, chatID: chatID, requestID: requestID, data: nil,
                mimeType: type, byteCount: receipt.byteCount, fileName: source.lastPathComponent,
                expiresAt: expiresAt, namespace: namespace, file: file, validateAuthority: validateAuthority)
            return .init(handle: handle, mediaType: type, byteCount: receipt.byteCount, fileName: source.lastPathComponent)
        } catch {
            try? await HanlinFileService.removeOwnedFile(virtualPath: path, area: .cache, context: context)
            throw error
        }
    }

    public func resolve(handle: String, chatID: String, requestID: String? = nil) async throws -> Data {
        let record = try await validatedRecord(handle: handle, chatID: chatID,
            requestID: requestID, session: nil)
        return try await data(record: record, session: nil)
    }

    /// Adoption checks metadata only. It never loads an entire file merely to issue
    /// the typed reference, and a namespace-bound file cannot become a legacy grant.
    public func reference(forLegacyHandle handle: String, session: HanlinHostSession,
                          requestID: String) async throws -> HanlinAttachmentReference {
        guard let uuid = Self.uuid(for: handle) else { throw HanlinHostError.invalidArguments }
        _ = try await validatedRecord(handle: handle, chatID: session.conversationID.uuidString,
            requestID: requestID, session: session)
        guard var record = records[handle] else { throw HanlinHostError.staleContext }
        record.hostSession = session
        records[handle] = record
        return .init(handle: uuid, namespace: session.context.namespace,
            mediaType: record.mimeType, byteCount: record.byteCount)
    }

    public func importData(_ data: Data, mediaType: String,
                           session: HanlinHostSession) async throws -> HanlinAttachmentReference {
        let handle = try await register(data: data, mimeType: mediaType,
            chatID: session.conversationID.uuidString, requestID: session.id.uuidString,
            namespace: session.context.namespace)
        return try await reference(forLegacyHandle: handle, session: session, requestID: session.id.uuidString)
    }

    public func read(_ reference: HanlinAttachmentReference, session: HanlinHostSession) async throws -> Data {
        let record = try await validatedRecord(reference: reference, session: session)
        return try await data(record: record, session: session)
    }

    public func fileAccess(reference: HanlinAttachmentReference, session: HanlinHostSession,
                           validateAuthority: @escaping @Sendable () async throws -> Void) async throws -> FileAccess {
        try await validateAuthority()
        let record = try await validatedRecord(reference: reference, session: session)
        try await validateAuthority()
        return FileAccess(metadata: .init(handle: record.handle, mediaType: record.mimeType,
            byteCount: record.byteCount, fileName: record.fileName), registry: self,
            reference: reference, session: session, validateAuthority: validateAuthority)
    }

    public func readStream(_ reference: HanlinAttachmentReference, session: HanlinHostSession,
                           chunkSize: Int = 65_536,
                           validateAuthority: @escaping @Sendable () async throws -> Void = {}) async throws -> AsyncThrowingStream<Data, Error> {
        let record = try await validatedRecord(reference: reference, session: session)
        guard chunkSize > 0 else { throw HanlinHostError.invalidArguments }
        let validation = validator(for: record, session: session, additional: validateAuthority)
        let file = try await materialize(record: record, session: session, validateAuthority: validation)
        let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath, area: .cache,
            context: file.context, expectedByteCount: record.byteCount, expectedSHA256: file.sha256,
            validateAuthority: validation)
        do {
            return try HanlinFileService.readStream(handle: snapshot.handle, byteCount: record.byteCount,
                chunkSize: chunkSize, requireUnchangedSource: true, validateAuthority: validation)
        } catch { try? snapshot.handle.close(); throw error }
    }

    /// Keeps the owned file alive only for this actual native operation. Revocation
    /// forbids new reads/callbacks immediately, but cleanup cannot delete a file while
    /// a native operation still holds its already-issued resource lease.
    public func withAuthorizedFile<Value: Sendable>(reference: HanlinAttachmentReference,
        session: HanlinHostSession,
        validateAuthority: @escaping @Sendable () async throws -> Void = {},
        body: @escaping @Sendable (URL, String, Int) async throws -> Value) async throws -> FileAccessResult<Value> {
        let record = try await validatedRecord(reference: reference, session: session)
        let validation = validator(for: record, session: session, additional: validateAuthority)
        let file = try await materialize(record: record, session: session, validateAuthority: validation)
        let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath, area: .cache,
            context: file.context, expectedByteCount: record.byteCount, expectedSHA256: file.sha256,
            validateAuthority: validation)
        defer { try? snapshot.handle.close() }
        try await validation()
        guard let current = records[record.handle], !current.isRevoked,
              current.hostSession == session else { throw HanlinHostError.staleContext }
        records[record.handle]?.activeFileLeases += 1
        let result: Value
        do { result = try await body(snapshot.url, record.mimeType, record.byteCount) }
        catch { await endFileLease(record.handle); throw error }
        let valid: Bool
        do {
            try await validation()
            try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
            valid = true
        } catch { valid = false }
        await endFileLease(record.handle)
        return .init(value: result, authorityValidAfterAccess: valid)
    }

    public func remove(_ reference: HanlinAttachmentReference, session: HanlinHostSession) async throws {
        let record = try await validatedRecord(reference: reference, session: session)
        await revoke(handle: record.handle)
    }

    public func revoke(handle: String) async {
        pending.removeValue(forKey: handle)
        records[handle]?.isRevoked = true
        await cleanupIfUnused(handle)
    }

    public func clearRequest(chatID: String, requestID: String, namespace: HanlinConversationNamespace? = nil) async {
        let matches: (String, String, HanlinConversationNamespace?) -> Bool = { chat, request, storedNamespace in
            chat == chatID && request == requestID && (namespace == nil || storedNamespace == nil || storedNamespace == namespace)
        }
        pending = pending.filter { !matches($0.value.chatID, $0.value.requestID, $0.value.namespace) }
        let handles = records.values.filter { matches($0.chatID, $0.requestID, $0.admissionNamespace) }.map(\.handle)
        for handle in handles { records[handle]?.isRevoked = true }
        for handle in handles { await cleanupIfUnused(handle) }
    }

    public func clearChat(chatID: String) async {
        pending = pending.filter { $0.value.chatID != chatID }
        let handles = records.values.filter { $0.chatID == chatID }.map(\.handle)
        for handle in handles { records[handle]?.isRevoked = true }
        for handle in handles { await cleanupIfUnused(handle) }
    }

    public func clearAll() async {
        pending.removeAll()
        let handles = Array(records.keys)
        for handle in handles { records[handle]?.isRevoked = true }
        for handle in handles { await cleanupIfUnused(handle) }
    }

    private func validatedRecord(reference: HanlinAttachmentReference, session: HanlinHostSession) async throws -> Record {
        guard reference.namespace == session.context.namespace else { throw HanlinHostError.staleContext }
        let handle = Self.handle(for: reference.handle)
        guard let record = records[handle], record.hostSession == session,
              record.mimeType == reference.mediaType, record.byteCount == reference.byteCount else {
            throw HanlinHostError.staleContext
        }
        return try await validatedRecord(handle: handle, chatID: session.conversationID.uuidString,
            requestID: record.requestID, session: session)
    }

    private func validatedRecord(handle: String, chatID: String, requestID: String?,
                                 session: HanlinHostSession?) async throws -> Record {
        try Task.checkCancellation()
        guard Self.uuid(for: handle) != nil else { throw HanlinHostServiceError.invalidRequest("Invalid opaque attachment handle.") }
        guard !chatID.isEmpty, chatID != "default_chat" else { throw HanlinHostServiceError.capabilityNotGranted("Missing original chat scope.") }
        guard let record = records[handle], !record.isRevoked,
              record.expiresAt.map({ $0 > Date() }) ?? true else { throw HanlinHostError.staleContext }
        guard record.chatID == chatID else { throw HanlinHostServiceError.capabilityNotGranted("Attachment belongs to another chat.") }
        if let requestID {
            guard !requestID.isEmpty, requestID != "default_request", record.requestID == requestID else {
                throw HanlinHostServiceError.capabilityNotGranted("Attachment belongs to another request turn.")
            }
        }
        if let bound = record.hostSession, bound != session { throw HanlinHostError.staleContext }
        if let namespace = record.admissionNamespace, session?.context.namespace != namespace { throw HanlinHostError.staleContext }
        try await record.validateAuthority()
        try Task.checkCancellation()
        guard let current = records[handle], !current.isRevoked,
              (current.hostSession == record.hostSession || current.hostSession == session),
              current.expiresAt.map({ $0 > Date() }) ?? true else { throw HanlinHostError.staleContext }
        return current
    }

    private func validator(for record: Record, session: HanlinHostSession?,
                           additional: @escaping @Sendable () async throws -> Void = {}) -> @Sendable () async throws -> Void {
        { [weak self] in
            try await additional()
            guard let self else { throw HanlinHostError.staleContext }
            _ = try await self.validatedRecord(handle: record.handle, chatID: record.chatID,
                requestID: record.requestID, session: session)
        }
    }

    private func data(record: Record, session: HanlinHostSession?) async throws -> Data {
        if let data = record.data { return data }
        guard let session, let uuid = Self.uuid(for: record.handle) else { throw HanlinHostError.staleContext }
        let reference = HanlinAttachmentReference(handle: uuid, namespace: session.context.namespace,
            mediaType: record.mimeType, byteCount: record.byteCount)
        let stream = try await readStream(reference, session: session)
        let bytes = try await Self.collect(stream, expectedCount: record.byteCount)
        _ = try await validatedRecord(reference: reference, session: session)
        return bytes
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated private static func collect(_ stream: AsyncThrowingStream<Data, Error>, expectedCount: Int) async throws -> Data {
        var bytes = Data()
        for try await chunk in stream {
            let count = bytes.count.addingReportingOverflow(chunk.count)
            guard !count.overflow, count.partialValue <= expectedCount else { throw HanlinHostError.invalidRecord }
            bytes.append(chunk)
        }
        guard bytes.count == expectedCount else { throw HanlinHostError.invalidRecord }
        return bytes
    }

    private func materialize(record: Record, session: HanlinHostSession,
                             validateAuthority: @escaping @Sendable () async throws -> Void) async throws -> StoredFile {
        if let file = record.storedFile { return file }
        guard let data = record.data else { throw HanlinHostError.invalidRecord }
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let path = "Attachments/\(UUID().uuidString.lowercased())/" + Self.storageLeaf(for: record.mimeType)
        let chunks = AsyncThrowingStream<Data, Error> { continuation in continuation.yield(data); continuation.finish() }
        let receipt = try await HanlinFileService.writeStream(chunks, virtualPath: path, area: .cache,
            context: context, expectedByteCount: data.count, validateAuthority: validateAuthority)
        do {
            try await validateAuthority()
            // Concurrent readers may have materialized this same original import.
            if let existing = records[record.handle]?.storedFile {
                try? await HanlinFileService.removeOwnedFile(virtualPath: path, area: .cache, context: context)
                return existing
            }
            guard let current = records[record.handle], !current.isRevoked,
                  current.hostSession == session else { throw HanlinHostError.staleContext }
            let file = StoredFile(virtualPath: path, context: context, sha256: receipt.sha256)
            records[record.handle]?.storedFile = file
            records[record.handle]?.data = nil
            return file
        } catch {
            try? await HanlinFileService.removeOwnedFile(virtualPath: path, area: .cache, context: context)
            throw error
        }
    }

    private func endFileLease(_ handle: String) async {
        if let count = records[handle]?.activeFileLeases, count > 0 { records[handle]?.activeFileLeases = count - 1 }
        await cleanupIfUnused(handle)
    }

    private func cleanupIfUnused(_ handle: String) async {
        guard let record = records[handle], record.isRevoked, record.activeFileLeases == 0 else { return }
        if let file = record.storedFile {
            do { try await HanlinFileService.removeOwnedFile(virtualPath: file.virtualPath, area: .cache, context: file.context) }
            catch { return } // Retain revoked metadata so a later cleanup can retry its own file only.
        }
        records.removeValue(forKey: handle)
    }

    private func cleanExpired() async {
        let handles = records.values.filter { $0.isRevoked || ($0.expiresAt.map { $0 <= Date() } ?? false) }.map(\.handle)
        for handle in handles { records[handle]?.isRevoked = true }
        for handle in handles { await cleanupIfUnused(handle) }
    }

    private func requirePending(_ handle: String) throws {
        guard pending[handle] != nil else { throw HanlinHostError.staleContext }
    }

    private func reserveSourceBytes(_ count: Int, handle: String) throws {
        guard let reservation = pending[handle], count >= 0 else { throw HanlinHostError.staleContext }
        try requireBudget(additionalRecords: 0, additionalBytes: count - reservation.byteCount)
        pending[handle]?.byteCount = count
    }

    private func requireBudget(additionalRecords: Int, additionalBytes: Int) throws {
        let limits = [budget.maxRecords, budget.maxTotalBytes, budget.maxAttachmentBytes].compactMap { $0 }
        guard limits.allSatisfy({ $0 >= 0 }), additionalRecords >= 0, additionalBytes >= 0 else { throw HanlinHostError.invalidArguments }
        if let limit = budget.maxAttachmentBytes, additionalBytes > limit { throw HanlinHostError.storageLimitExceeded }
        let count = records.count.addingReportingOverflow(pending.count)
        let totalCount = count.partialValue.addingReportingOverflow(additionalRecords)
        guard !count.overflow, !totalCount.overflow,
              budget.maxRecords.map({ totalCount.partialValue <= $0 }) ?? true else { throw HanlinHostError.storageLimitExceeded }
        var total = additionalBytes
        for size in records.values.map(\.byteCount) + pending.values.map(\.byteCount) {
            let next = total.addingReportingOverflow(size)
            guard !next.overflow else { throw HanlinHostError.storageLimitExceeded }
            total = next.partialValue
        }
        if let limit = budget.maxTotalBytes, total > limit { throw HanlinHostError.storageLimitExceeded }
    }

    private func expiry(_ ttl: TimeInterval?) throws -> Date? {
        guard let seconds = ttl ?? budget.defaultTTL else { return nil }
        guard seconds.isFinite, seconds > 0 else { throw HanlinHostError.invalidArguments }
        let result = Date().addingTimeInterval(seconds)
        guard result.timeIntervalSinceReferenceDate.isFinite else { throw HanlinHostError.invalidArguments }
        return result
    }

    private static func requireScope(chatID: String, requestID: String) throws {
        guard !chatID.isEmpty, chatID != "default_chat", !requestID.isEmpty, requestID != "default_request" else {
            throw HanlinHostServiceError.invalidRequest("Attachment registration requires its original chat and request.")
        }
    }

    public nonisolated static func mediaType(for source: URL) -> String {
        UTType(filenameExtension: source.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }

    private static func normalizedMediaType(_ value: String) throws -> String {
        let type = value.components(separatedBy: ";")[0].trimmingCharacters(in: .whitespaces).lowercased()
        let parts = type.split(separator: "/", omittingEmptySubsequences: false)
        let permitted = Set("abcdefghijklmnopqrstuvwxyz0123456789!#$&^_.+-".utf8)
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy(permitted.contains) }) else {
            throw HanlinHostServiceError.invalidRequest("A valid MIME media type is required.")
        }
        return type
    }

    private static func storageLeaf(for mediaType: String, source: URL? = nil) -> String {
        let suffix = source?.pathExtension ?? UTType(mimeType: mediaType)?.preferredFilenameExtension ?? ""
        return !suffix.isEmpty && suffix.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) })
            ? "payload." + suffix : "payload"
    }

    public nonisolated static func handle(for uuid: UUID) -> String {
        "att_" + uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    private static func uuid(for handle: String) -> UUID? {
        guard handle.hasPrefix("att_"), handle.utf8.count == 36 else { return nil }
        let hex = String(handle.dropFirst(4))
        guard hex.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        let chars = Array(hex)
        return UUID(uuidString: String(chars[0..<8]) + "-" + String(chars[8..<12]) + "-"
            + String(chars[12..<16]) + "-" + String(chars[16..<20]) + "-" + String(chars[20..<32]))
    }

    public nonisolated static func isValidImageData(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        #if canImport(ImageIO)
        return CGImageSourceCreateWithData(data as CFData, nil).map { CGImageSourceGetCount($0) > 0 } ?? false
        #elseif canImport(UIKit)
        return UIImage(data: data) != nil
        #else
        return data.starts(with: [0xFF, 0xD8, 0xFF]) || data.starts(with: [0x89, 0x50, 0x4E, 0x47])
        #endif
    }
}
