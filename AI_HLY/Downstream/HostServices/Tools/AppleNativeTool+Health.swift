import Foundation
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var healthToolDescription: String {
        "Read actual HealthKit types, units, exact sources, quantity/category samples, scoped native changes, statistics, calendar collections, characteristics, activity summaries and workout records through the original shared Health service. New reads never prompt implicitly. Explicit authorization requests finish Apple's read-authorization flow; read grants remain undisclosed, and empty rows or preferred units never prove a grant. Supply exact native type identifiers, finite dates, compatible unit IDs and caller limits. Native zero, absence, source revisions, timestamps and change anchors are preserved. This tool does not write/delete samples or schedule workouts, infer a diagnosis, fabricate a Health metric deep link, or claim Apple Watch synchronization."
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
        return result.completionStatus == "cancelledAfterAuthorizationCompleted"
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
        if healthResultIsIncomplete(json) {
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
