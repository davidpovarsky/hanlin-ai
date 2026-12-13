#if canImport(CloudKit)
import Foundation
@preconcurrency import CloudKit

enum HanlinAppleCloudMutationReceipts {
    static func result(mutations: [HanlinAppleCloudMutation], preflight: [String: HanlinAppleCloudItemResult],
                       native: HanlinAppleCloudNativeModifyResult, collection: HanlinAppleCloudCollection,
                       accountChanged: Bool, taskCancelled: Bool) -> HanlinAppleCloudResult {
        var outcomes = preflight
        var result = HanlinAppleCloudResult(operation: .modify)
        result.cancellationRequested = native.cancellationRequested || taskCancelled
        result.accountChanged = accountChanged
        result.terminalFailure = native.failure.map(HanlinAppleCloudRecordCodec.failure)
        for mutation in mutations where outcomes[mutation.recordName] == nil {
            let id = HanlinAppleCloudRecordCodec.recordID(mutation.recordName, collection: collection)
            if mutation.kind == .delete {
                if let receipt = native.deleted[id] {
                    switch receipt {
                    case .success: outcomes[mutation.recordName] = .init(recordName: mutation.recordName, outcome: .deleted)
                    case .failure(let error): outcomes[mutation.recordName] = writeFailure(id.recordName, error: error)
                    }
                }
            } else if let receipt = native.saved[id] {
                switch receipt {
                case .success(let record):
                    let snapshot = accountChanged ? nil : try? HanlinAppleCloudRecordCodec.snapshot(record, collection: collection)
                    outcomes[mutation.recordName] = .init(
                        recordName: mutation.recordName, outcome: .saved, record: snapshot,
                        failure: snapshot == nil && !accountChanged ? .init(code: "saved_readback_unavailable") : nil
                    )
                case .failure(let error): outcomes[mutation.recordName] = writeFailure(id.recordName, error: error)
                }
            }
            if outcomes[mutation.recordName] == nil {
                outcomes[mutation.recordName] = .init(recordName: mutation.recordName, outcome: .unknown,
                                                     failure: .init(code: "cloud_write_outcome_unknown_reconcile"))
            }
        }
        result.items = mutations.compactMap { outcomes[$0.recordName] }
        return result
    }

    static func writeFailure(_ name: String, error: any Error) -> HanlinAppleCloudItemResult {
        let failure = HanlinAppleCloudRecordCodec.failure(error)
        let unknown = ["cancelled", "network_unavailable", "network_failure", "service_unavailable", "cloud_native_failure"].contains(failure.code)
        return .init(recordName: name, outcome: unknown ? .unknown : .failed, failure: failure)
    }
}
#endif
