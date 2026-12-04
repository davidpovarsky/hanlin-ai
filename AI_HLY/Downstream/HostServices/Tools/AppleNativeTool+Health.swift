import Foundation
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var healthToolDescription: String {
        "Read actual HealthKit types, units, exact sources, quantity/category samples, scoped native changes, statistics, calendar collections, characteristics, activity summaries and workout records through the original shared Health service. New reads never prompt implicitly. Explicit authorization uses typeIdentifiers for reads and writeTypeIdentifiers for supported writes; read grants remain undisclosed, and empty rows, preferred units or prompt completion never prove a grant. Save supported caller-supplied samples or delete exact verified app-owned UUIDs only with current native sharing authorization for every type. Supply exact native identifiers, finite dates, compatible explicit units and caller limits. Native zero, absence, sources, timestamps and anchors are preserved. Inspect mutationReceipt for the actual native outcome and any late cancellation; a submitted request must not be automatically retried. requestID is correlation only. This tool does not schedule workouts, infer a diagnosis, fabricate a Health metric deep link, or claim Apple Watch synchronization."
    }

    /// The original tool schema merges operation fields. Preserve every valid
    /// Health query shape instead of letting the last operation force its limit
    /// requirement onto statistics, sources and inclusive activity-day reads.
    static var healthToolQuerySchema: [String: Any] {
        ["anyOf": ["HanlinHealthSampleQuery", "HanlinHealthChangeQuery", "HanlinHealthRangeQuery", "HanlinHealthActivityQuery"].map {
            ["$ref": "#/$defs/" + $0]
        }, "description": "Use the selected operation's exact query contract. Samples, changes and workouts require limit; sources and statistics reject sample limit/sort; activity summaries use inclusive days and an explicit calendar."]
    }

    static func healthResultIsIncomplete(_ json: String) -> Bool {
        guard let result = try? JSONDecoder().decode(HanlinHealthResult.self, from: Data(json.utf8)) else { return true }
        if let receipt = result.mutationReceipt {
            return receipt.outcome != .committed || receipt.cancellationRequestedAfterSubmission
        }
        return result.completionStatus == "cancelledAfterAuthorizationCompleted"
            || ["cancelledAfterSubmission", "notCommitted", "unconfirmed"].contains(result.completionStatus)
    }

    static func healthResultBlocks(json: String) throws -> [NativeUIBlock] {
        let result = try JSONDecoder().decode(HanlinHealthResult.self, from: Data(json.utf8))
        var fields: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.string("Status"), value: result.completionStatus),
            .init(key: RuntimeL10n.string("Read authorization"), value: result.readAuthorization)
        ]
        if let capabilities = result.capabilities {
            fields += [
                .init(key: RuntimeL10n.string("Platform"), value: capabilities.platform),
                .init(key: RuntimeL10n.string("Health data available"), value: String(capabilities.healthDataAvailable))
            ]
        }
        if !result.types.isEmpty {
            fields.append(.init(key: RuntimeL10n.string("Supported types"), value: String(result.types.count)))
        }
        if let authorization = result.authorization {
            fields += [
                .init(key: RuntimeL10n.string("Authorization request completed"), value: String(authorization.requestCompleted)),
                .init(key: RuntimeL10n.string("Request status"), value: authorization.requestStatus),
                .init(key: RuntimeL10n.string("Observation phase"), value: authorization.requestStatusObservedPhase)
            ]
        }
        if let receipt = result.mutationReceipt {
            fields += [
                .init(key: RuntimeL10n.string("Native outcome"), value: receipt.outcome.rawValue),
                .init(key: RuntimeL10n.string("Cancelled after submission"), value: String(receipt.cancellationRequestedAfterSubmission))
            ]
            if receipt.operation == .writeSamples {
                fields.append(.init(key: RuntimeL10n.string("Confirmed saved samples"), value: String(receipt.confirmedSavedSampleIDs.count)))
            }
            if let count = receipt.confirmedDeletedCount {
                fields.append(.init(key: RuntimeL10n.string("Confirmed deleted samples"), value: count))
            }
        }
        if [.querySamples, .queryChanges, .workouts].contains(result.operation) {
            fields.append(.init(key: RuntimeL10n.string("Returned samples"), value: String(result.samples.count)))
            if result.operation == .queryChanges {
                fields.append(.init(key: RuntimeL10n.string("Returned deleted identifiers"), value: String(result.deletedSampleIDs.count)))
            }
        }
        if result.operation == .queryStatisticsCollection {
            fields.append(.init(key: RuntimeL10n.string("Returned intervals"), value: String(result.buckets.count)))
        }
        if let continuation = result.continuation {
            fields.append(.init(key: RuntimeL10n.string("Continuation"), value: continuation))
        }
        let message: String
        if let receipt = result.mutationReceipt {
            switch receipt.outcome {
            case .committed:
                message = receipt.cancellationRequestedAfterSubmission
                    ? "HealthKit confirmed the mutation after submission. Cancellation did not undo it. The native receipt is retained; do not repeat the mutation automatically."
                    : "HealthKit confirmed the mutation. The native receipt records the actual saved identifiers or aggregate deletion count."
            case .notCommitted:
                message = "HealthKit reported that the atomic sample batch was not saved. The native error is retained; no automatic retry was performed."
            case .unconfirmed:
                message = "HealthKit did not confirm the requested mutation. Inspect the retained native completion and error before any further action; do not retry automatically."
            }
        } else if result.completionStatus == "cancelledAfterAuthorizationCompleted" {
            message = "The system authorization flow completed before cancellation. HealthKit does not disclose read grants."
        } else if result.completionStatus == "noData" {
            message = "HealthKit returned no readable data in this result page. This is not a zero measurement or an authorization conclusion."
        } else { message = "Native Health response received. Read authorization remains undisclosed." }
        return [.init(type: healthResultIsIncomplete(json) ? .error : .keyValueList,
            title: RuntimeL10n.string("Health"), body: RuntimeL10n.string(message), systemImage: "heart.text.square",
            keyValues: fields, actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy response"),
                systemImage: "doc.on.doc", text: json)], allowsExpansion: true)]
    }

    static func deliverHealthProgress(_ encoded: String, sink: @MainActor @Sendable (String) -> Void) {
        guard let event = try? JSONDecoder().decode(HanlinHealthProgress.self, from: Data(encoded.utf8)) else { return }
        sink(RuntimeL10n.string("Health") + ": " + event.stage + " · " + event.observedRecordCount)
    }
}
