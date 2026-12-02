import Foundation
import Synchronization
import HanlinHostContracts

/// A short-lived lease issued by the authenticated composing host, never reconstructed from
/// history. The host must revoke it BEFORE sign-out, account/workspace/scene replacement.
/// Revocation and each database operation are mutually exclusive, including the commit.
/// This is not an authentication provider, OAuth token, membership or tool-execution grant.
public final class HanlinSharedConversationAccess: Sendable {
    public let context: HanlinHostContext
    private let live = Mutex(true)
    public init(verifiedContext: HanlinHostContext, isTemporary: Bool, isPrivate: Bool) throws {
        guard !isTemporary, !isPrivate else { throw HanlinHostError.denied }
        self.context = verifiedContext
    }
    public func revoke() { live.withLock { $0 = false } }
    func withAccess<Result>(_ operation: () throws -> Result) throws -> Result {
        try live.withLock { active in
            guard active else { throw HanlinHostError.staleContext }
            return try operation()
        }
    }
}

public struct HanlinSharedConversationLimits: Sendable {
    public let maximumScopeBytes: Int64
    public let maximumMessageBytes: Int
    public let maximumExecutionRecordBytes: Int
    public let maximumAttachmentBytes: Int
    public let maximumMigrationBytes: Int
    /// Serialized message bytes returned in one page, independent of the requested row count.
    public let maximumPageBytes: Int
    public init(maximumScopeBytes: Int64 = 256 * 1_048_576,
                maximumMessageBytes: Int = 2 * 1_048_576,
                maximumExecutionRecordBytes: Int = 16 * 1_048_576,
                maximumAttachmentBytes: Int = 16 * 1_048_576,
                maximumMigrationBytes: Int = 64 * 1_048_576,
                maximumPageBytes: Int? = nil) {
        self.maximumScopeBytes = maximumScopeBytes; self.maximumMessageBytes = maximumMessageBytes
        self.maximumExecutionRecordBytes = maximumExecutionRecordBytes
        self.maximumAttachmentBytes = maximumAttachmentBytes; self.maximumMigrationBytes = maximumMigrationBytes
        self.maximumPageBytes = maximumPageBytes ?? max(8 * 1_048_576, maximumMessageBytes)
    }
    func validate() throws {
        guard maximumScopeBytes > 0, maximumScopeBytes <= 4_096 * 1_048_576,
              (1...16 * 1_048_576).contains(maximumMessageBytes),
              (1...32 * 1_048_576).contains(maximumExecutionRecordBytes),
              (1...64 * 1_048_576).contains(maximumAttachmentBytes),
              (1...128 * 1_048_576).contains(maximumMigrationBytes),
              maximumPageBytes >= maximumMessageBytes, maximumPageBytes <= 64 * 1_048_576 else {
            throw HanlinHostError.invalidArguments
        }
    }
}
