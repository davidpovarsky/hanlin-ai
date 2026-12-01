import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Caller-selected script execution limits")
struct HanlinScriptExecutionLimitsTests {
    @Test func emptyAndNullBoundsAreUnboundedAndLegacyWireDecodes() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(HanlinScriptExecutionLimits.self, from: Data("{}".utf8)) == .unbounded)
        #expect(try decoder.decode(HanlinScriptExecutionLimits.self,
            from: Data(#"{"timeoutMilliseconds":null,"maximumOutputBytes":null}"#.utf8)) == .unbounded)
        let legacy = try decoder.decode(HanlinScriptExecutionLimits.self,
            from: Data(#"{"timeoutMilliseconds":5000,"maximumOutputBytes":1024}"#.utf8))
        #expect(legacy.timeoutMilliseconds == 5_000 && legacy.maximumOutputBytes == 1_024)
        let larger = try HanlinScriptExecutionLimits(timeoutMilliseconds: Int64.max,
            maximumOutputBytes: 16 * 1_024 * 1_024, maximumElementNodes: 12_000,
            maximumElementDepth: 2_048, maximumSnapshotEntries: 2_000, maximumActiveSnapshots: 128)
        #expect(try decoder.decode(HanlinScriptExecutionLimits.self, from: JSONEncoder().encode(larger)) == larger)
    }

    @Test(arguments: [
        #"{"timeoutMilliseconds":0}"#, #"{"maximumOutputBytes":-1}"#,
        #"{"maximumMemoryBytes":0}"#, #"{"compileTimeoutMilliseconds":-1}"#,
        #"{"maximumSourceBytes":0}"#, #"{"maximumPreparedSourceBytes":0}"#,
        #"{"maximumElementNodes":0}"#, #"{"maximumElementDepth":0}"#,
        #"{"maximumPropertiesPerElement":-1}"#, #"{"maximumMaterialBackgrounds":0}"#,
        #"{"maximumSnapshotEntries":0}"#, #"{"maximumSnapshotFileBytes":-1}"#,
        #"{"maximumSnapshotBytes":0}"#, #"{"maximumSnapshotDepth":-2}"#,
        #"{"maximumActiveSnapshots":0}"#, #"{"maximunElementNodes":8}"#,
        #"{"maximumElementNodes":1.5}"#, #"{"maximumSourceBytes":true}"#
    ])
    func invalidOrMisspelledBoundsFailInsteadOfSilentlyBecomingUnbounded(_ json: String) {
        #expect(throws: (any Error).self) {
            _ = try JSONDecoder().decode(HanlinScriptExecutionLimits.self, from: Data(json.utf8))
        }
    }
}
