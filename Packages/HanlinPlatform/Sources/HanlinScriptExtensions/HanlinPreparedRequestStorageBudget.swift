import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts

/// Admission limits for new prepared-request artifacts belonging to one
/// installed package, across its generations. Existing verified artifacts and
/// generic storeArtifact publishers are outside this growth accounting.
public struct HanlinPreparedRequestStorageBudget: Hashable, Sendable {
    public let maximumStorageBytes: Int64
    public let maximumArtifacts: Int

    public init(maximumStorageBytes: Int64, maximumArtifacts: Int = HanlinValueLimits.canonical.maximumObjectMembers) throws {
        guard maximumStorageBytes >= 0, maximumArtifacts >= 0,
              maximumArtifacts <= HanlinValueLimits.canonical.maximumObjectMembers else {
            throw HanlinScriptExtensionStoreError.invalidPreparedRequestBudget
        }
        self.maximumStorageBytes = maximumStorageBytes
        self.maximumArtifacts = maximumArtifacts
    }

    /// The original App Intent policy supplies the byte budget. The reservation
    /// map uses the original canonical JSON object-member bound.
    public static func appIntent() throws -> Self {
        try Self(maximumStorageBytes: HanlinScriptExecutionPolicy.standard(for: .appIntent).maximumStorageBytes)
    }
}
