import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Root catalog/host owners register these descriptors after supplying an
    /// approved native container/collection configuration to the original service.
    static var cloudOperations: [HanlinAppleCapabilityDescriptor] {
        let scope: [String: Any] = ["type": "string", "enum": HanlinAppleCloudScope.allCases.map(\.rawValue), "default": "private"]
        let value = cloudRef("HanlinAppleCloudValue")
        let filter = object([
            "field": string, "comparison": ["type": "string", "enum": HanlinAppleCloudComparison.allCases.map(\.rawValue)], "value": value
        ], required: ["field", "comparison", "value"])
        let sort = object(["field": string, "ascending": boolean], required: ["field"])
        var mutation = object([
            "kind": ["type": "string", "enum": ["create", "update", "delete"]], "recordName": string,
            "expectedChangeTag": string, "fields": ["type": "object", "additionalProperties": value],
            "assets": ["type": "object", "additionalProperties": string],
            "clearFields": ["type": "array", "items": string, "uniqueItems": true]
        ], required: ["kind", "recordName"])
        mutation["if"] = ["required": ["kind"], "properties": ["kind": ["const": "update"]]] as [String: Any]
        mutation["then"] = ["required": ["expectedChangeTag"], "properties": ["expectedChangeTag": ["minLength": 1]]] as [String: Any]
        mutation["allOf"] = [
            [
                "if": ["required": ["kind"], "properties": ["kind": ["const": "create"]]] as [String: Any],
                "then": [
                    "not": ["required": ["expectedChangeTag"]],
                    "properties": ["clearFields": ["maxItems": 0]]
                ] as [String: Any]
            ],
            [
                "if": ["required": ["kind"], "properties": ["kind": ["const": "delete"]]] as [String: Any],
                "then": [
                    "not": ["required": ["expectedChangeTag"]],
                    "properties": [
                        "fields": ["maxProperties": 0], "assets": ["maxProperties": 0],
                        "clearFields": ["maxItems": 0]
                    ]
                ] as [String: Any]
            ],
            [
                "if": ["required": ["kind"], "properties": ["kind": ["const": "update"]]] as [String: Any],
                "then": ["anyOf": [
                    ["required": ["fields"], "properties": ["fields": ["minProperties": 1]]] as [String: Any],
                    ["required": ["assets"], "properties": ["assets": ["minProperties": 1]]] as [String: Any],
                    ["required": ["clearFields"], "properties": ["clearFields": ["minItems": 1]]] as [String: Any]
                ]]
            ]
        ] as [[String: Any]]
        return HanlinAppleCloudOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation != .collections {
                properties["collectionID"] = string; properties["scope"] = scope; required.append("collectionID")
            }
            switch operation {
            case .collections, .status: break
            case .fetch:
                properties["recordNames"] = ["type": "array", "items": string, "minItems": 1, "maxItems": 200, "uniqueItems": true]
                required.append("recordNames")
            case .query:
                properties["filters"] = ["type": "array", "items": filter, "maxItems": 8]
                properties["sort"] = ["type": "array", "items": sort, "maxItems": 4]
                properties["limit"] = ["type": "integer", "minimum": 1, "maximum": 200, "default": 100]
                properties["cursor"] = string
            case .modify:
                properties["mutations"] = ["type": "array", "items": mutation, "minItems": 1, "maxItems": 100]
                required.append("mutations")
            }
            var request = object(properties, required: required)
            if operation == .query {
                request["if"] = ["required": ["cursor"]]
                request["then"] = ["properties": [
                    "filters": ["maxItems": 0],
                    "sort": ["maxItems": 0]
                ]]
            }
            var entry = descriptor(
                operationID: "cloudkit." + operation.rawValue, family: "cloudkit", framework: "CloudKit",
                english: "CloudKit: " + operation.rawValue, hebrew: "CloudKit: " + operation.rawValue,
                request: cloudSchemaDocument(request),
                response: cloudNativeResponseSchema(operationID: "cloudkit." + operation.rawValue),
                swiftSymbol: "HanlinAppleCloudService.execute(_:authorizedAssets:)",
                sourceFile: "HanlinAppleCloudService.swift",
                sideEffect: operation == .modify ? "write" : "read",
                limitations: [
                    "The host supplies existing entitled CKContainer instances and immutable approved logical collections. No default container, raw predicate, schema, zone, or container identifier comes from model arguments.",
                    "Private is the request default. Public/shared scopes require explicit selection and a separate host allowlist entry. Shared collections require the exact host-approved zone owner.",
                    "SwiftData CD_ record types and its internal CloudKit zone are excluded. The original app remains the synchronization owner; no migration, alternate storage, CKSyncEngine or offline write queue is created.",
                    "Only approved fields, typed comparisons and sorts are supported. Dates use ISO8601, bytes use base64, Int64 values use canonical decimal strings in JSON to survive JavaScript transport; native CKRecord values remain Int64. References stay in the configured zone.",
                    "Query cursors are opaque, single-use after a successful page, account/collection/scope bound, limited to 64 live handles and expire after 15 minutes. They are not a serialized native archive.",
                    "Updates require the observed change tag and CKModifyRecordsOperation.ifServerRecordUnchanged. Deletes are explicitly unconditional; CloudKit does not provide conditional delete by change tag.",
                    "Batch mutations preserve native per-record results. Saved/deleted acknowledgments survive cancellation; missing or ambiguous acknowledgments remain unknown and require reconciliation. No write is automatically retried.",
                    "Asset inputs are call-local host-authorized resource handles and reuse HanlinAppleResourceAccess. Native asset paths, account record IDs and unapproved fields are not disclosed.",
                    "Actual live account CRUD, server pagination, sharing and cross-application access require signed development-container acceptance; native value/contract tests are separate evidence."
                ])
            entry.requiredEntitlements = ["com.apple.developer.icloud-container-identifiers", "com.apple.developer.icloud-services"]
            entry.mayRequestSystemPermission = false
            entry.exposure["sdk"] = "requiresHostConfiguration"
            entry.runtimeAvailability = "requiresHostConfiguration"
            entry.presentation = ["activity": "cloudkit", "result": "approved collection/record/asset and per-item outcome",
                                  "composer": "logical collection and typed operation",
                                  "open": "host-owned source application action; CKRecord is not an iCloud Drive file"]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/cloudkit/ckcontainer",
                "https://developer.apple.com/documentation/cloudkit/ckdatabase",
                "https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation"
            ]
            return entry
        }
    }
}

extension HanlinAppleCapabilityCatalog {
    /// Additional explicit host-native entrypoints. The global catalog owner
    /// registers these alongside cloudOperations; no agent handler is implied.
    static var cloudHostOperations: [HanlinAppleCapabilityDescriptor] {
        let scope: [String: Any] = ["type": "string", "enum": ["private", "public", "shared"], "default": "private"]
        let definitions: [(String, String, String, String, [String: Any], [String])] = [
            ("export_asset", "HanlinAppleCloudService.exportAsset(collectionID:scope:recordName:field:toNewFileURL:)",
             "HanlinAppleCloudAssetsSharing.swift", "write",
             ["collectionID": string, "scope": scope, "recordName": string, "field": string, "outputResourceID": string],
             ["collectionID", "recordName", "field", "outputResourceID"]),
            ("prepare_share", "HanlinAppleCloudService.prepareShare(collectionID:recordName:)",
             "HanlinAppleCloudAssetsSharing.swift", "write",
             ["collectionID": string, "recordName": string], ["collectionID", "recordName"]),
            ("changes", "HanlinAppleCloudService.changes(_:)",
             "HanlinAppleCloudChanges.swift", "read",
             ["collectionID": string, "scope": ["type": "string", "enum": ["private", "shared"], "default": "private"],
              "limit": ["type": "integer", "minimum": 1, "maximum": 200, "default": 100], "changeToken": string], ["collectionID"]),
            ("ensure_zone", "HanlinAppleCloudService.ensureZone(collectionID:)",
             "HanlinAppleCloudControl.swift", "write", ["collectionID": string], ["collectionID"]),
            ("ensure_subscription", "HanlinAppleCloudService.ensureSubscription(collectionID:)",
             "HanlinAppleCloudControl.swift", "write", ["collectionID": string], ["collectionID"]),
            ("remove_subscription", "HanlinAppleCloudService.removeSubscription(collectionID:)",
             "HanlinAppleCloudControl.swift", "delete", ["collectionID": string], ["collectionID"])
        ]
        return definitions.map { operation, symbol, source, effect, properties, required in
            var entry = descriptor(
                operationID: "cloudkit." + operation, family: "cloudkit", framework: "CloudKit",
                english: "CloudKit: " + operation.replacingOccurrences(of: "_", with: " "),
                hebrew: "CloudKit: " + operation,
                request: object(properties, required: required),
                response: cloudNativeResponseSchema(operationID: "cloudkit." + operation),
                swiftSymbol: symbol, sourceFile: source, sideEffect: effect,
                limitations: [
                    "Explicit host-native operation over an already configured logical collection. Caller/resource grants remain with the original host authority; no agent or JavaScript handler is installed here.",
                    "Export resolves outputResourceID through the host to a new authorized URL and uses the existing exclusive output primitive; raw paths are not model arguments.",
                    "Sharing requires an explicit host-owned native hierarchy grant and an approved private custom zone. Native UI manages participants; no invitation is sent by preparation.",
                    "Change feeds support only private/shared custom zones, one bounded native page at a time. Opaque change handles are separate from query cursors and bound to account, collection and scope.",
                    "A partial change-page failure never advances the token; unrelated record types and tombstone identifiers are filtered. Expired server tokens require explicit caller refresh, never an automatic reset.",
                    "Zone creation and subscriptions require separate host configuration. Subscriptions are private-only, silent and limited to the exact approved zone and record type. Existing subscriptions are never overwritten.",
                    "Control receipts distinguish observed presence/absence, actual native save/delete acknowledgments and unknown outcomes after cancellation. No automatic write retry or offline queue is created.",
                    "The original SwiftData/CKSyncEngine owner is unchanged; there is no new background monitor, persistent mirror or polling loop."
                ])
            entry.requiredEntitlements = ["com.apple.developer.icloud-container-identifiers", "com.apple.developer.icloud-services"]
            entry.exposure["sdk"] = "requiresHostConfiguration"
            entry.runtimeAvailability = "requiresHostConfiguration"
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/cloudkit/ckfetchrecordzonechangesoperation",
                "https://developer.apple.com/documentation/cloudkit/ckrecordzonesubscription",
                "https://developer.apple.com/documentation/cloudkit/ckshare"
            ]
            return entry
        }
    }
}
