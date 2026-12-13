import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Fixed original Host DTO fields whose Codable representation is storage,
    /// while the installed API exposes ordinary JSON. Never supplied by a model.
    public static var cloudTransportValuePaths: [[HanlinAppleJSONValueTransport.PathComponent]] {
        [[.key("nativeResult")], [.key("hostOutputs"), .elements, .key("nativeReceipt")]]
    }

    /// One metadata projection for both the public SDK catalog and the original
    /// Host. This does not install a service, an entitlement, or a caller grant.
    /// Reapplying it is safe: native schemas are selected by operation, so the
    /// Host never nests an already projected envelope inside nativeResult.
    public static func cloudTransportDescriptor(
        _ descriptor: HanlinAppleCapabilityDescriptor
    ) -> HanlinAppleCapabilityDescriptor {
        guard let native = cloudNativeResponseBody(operationID: descriptor.operationID) else { return descriptor }
        var entry = descriptor
        if entry.operationID == "cloudkit.export_asset",
           var request = try? entry.requestSchemaObject(),
           var properties = request["properties"] as? [String: Any] {
            properties.removeValue(forKey: "outputResourceID")
            request["properties"] = properties
            request["required"] = (request["required"] as? [String] ?? []).filter { $0 != "outputResourceID" }
            entry.requestSchemaJSON = jsonSchema(request)
        }
        let configuration: [String: Any]
        if entry.operationID == "cloudkit.collections" {
            configuration = ["type": "string", "enum": ["configured", "notConfigured"]]
        } else {
            configuration = ["const": "configured"]
        }
        var properties: [String: Any] = [
            "operationID": ["const": entry.operationID], "nativeResult": native,
            "completionStatus": ["type": "string", "enum": ["completed", "partial"]],
            "hostConfiguration": configuration,
            "hostOutputs": ["type": "array", "items": cloudRef("HanlinAppleCloudHostOutput"),
                            "minItems": entry.operationID == "cloudkit.export_asset" ? 1 : 0,
                            "maxItems": entry.operationID == "cloudkit.export_asset" ? 1 : 0],
            "payloadWithheldAfterRevocation": ["const": false],
            "automaticRetryAllowed": ["const": false]
        ]
        var required = ["operationID", "nativeResult", "completionStatus", "hostConfiguration",
                        "hostOutputs", "payloadWithheldAfterRevocation", "automaticRetryAllowed"]
        if entry.operationID == "cloudkit.prepare_share" {
            properties["sharingPresentation"] = ["type": "string", "enum": ["notPresented", "presented", "presentationFailed"]]
            properties["presentationError"] = string
            required.append("sharingPresentation")
        }
        let normal = object(properties, required: required)
        let response: [String: Any]
        if let effectReceipt = cloudRevokedResponseBody(operationID: entry.operationID) {
            let revoked = object([
                "operationID": ["const": entry.operationID], "nativeResult": effectReceipt,
                "completionStatus": ["const": "partial"], "hostConfiguration": ["const": "configured"],
                "hostOutputs": ["type": "array", "items": cloudRef("HanlinAppleCloudHostOutput"), "maxItems": 0],
                "payloadWithheldAfterRevocation": ["const": true], "automaticRetryAllowed": ["const": false]
            ], required: ["operationID", "nativeResult", "completionStatus", "hostConfiguration",
                          "hostOutputs", "payloadWithheldAfterRevocation", "automaticRetryAllowed"])
            response = ["oneOf": [normal, revoked]]
        } else { response = normal }
        entry.responseSchemaJSON = jsonSchema(cloudSchemaDocument(response))
        let nativeExportLimitation = "Export resolves outputResourceID through the host to a new authorized URL and uses the existing exclusive output primitive; raw paths are not model arguments."
        entry.limitations = entry.limitations.map { limitation in
            limitation == nativeExportLimitation
                ? "The original Host selects the authorized new-file destination and uses the existing exclusive output primitive; no model outputResourceID or physical path is accepted."
                : limitation
        }
        let limitations = [
            "The original Host returns an additive operationID/nativeResult receipt envelope. Operational calls require its explicitly injected entitled service; unconfigured collections returns an honest empty list. No schema or container is installed from arguments.",
            "Asset input resources follow unique sorted mutation.assets handle order and retain the original attachment authority. Export uses original scoped new-file storage; no raw output path or model output resource ID is accepted.",
            "prepare_share requires the original active UI context and an injected trusted presenter before native access. A later presentation or artifact failure retains native receipts and never permits automatic replay. Actual signed account, UI and device acceptance is separate.",
            "File, artifact and call identities in receipts are metadata only. Their original Host must revalidate authority; a serialized identity cannot grant access."
        ]
        for limitation in limitations where !entry.limitations.contains(limitation) { entry.limitations.append(limitation) }
        return entry
    }

    /// The direct Swift DTO shape remains available to native descriptors before
    /// transport projection. Export and sharing expose only the original Host's
    /// sanitized receipt: their URL/CKShare/CKContainer Swift results are not JSON.
    static func cloudNativeResponseSchema(operationID: String) -> [String: Any] {
        guard let body = cloudNativeResponseBody(operationID: operationID) else {
            preconditionFailure("Unknown CloudKit operation: \(operationID)")
        }
        return cloudSchemaDocument(body)
    }

    static func cloudSchemaDocument(_ body: [String: Any]) -> [String: Any] {
        var document = body
        let definitions = reachableDefinitions(in: body, definitions: cloudResultDefinitions)
        if !definitions.isEmpty { document["$defs"] = definitions }
        return document
    }

    static func cloudRef(_ name: String) -> [String: Any] { ["$ref": "#/$defs/" + name] }

    private static func cloudNativeResponseBody(operationID: String) -> [String: Any]? {
        if let operation = HanlinAppleCloudOperation.allCases.first(where: { "cloudkit." + $0.rawValue == operationID }) {
            return ["$ref": "#/$defs/HanlinAppleCloudResult",
                    "properties": ["operation": ["const": operation.rawValue]], "required": ["operation"]]
        }
        switch operationID {
        case "cloudkit.changes": return cloudRef("HanlinAppleCloudChangesPage")
        case "cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription":
            return ["$ref": "#/$defs/HanlinAppleCloudControlReceipt",
                    "properties": ["operationID": ["const": operationID]], "required": ["operationID"]]
        case "cloudkit.export_asset": return cloudRef("HanlinAppleCloudAssetExportReceipt")
        case "cloudkit.prepare_share": return cloudRef("HanlinAppleCloudShareReceipt")
        default: return nil
        }
    }

    /// Existing late-revocation handling retains effects while removing read
    /// payloads and file actions. The true/false flag is a transport discriminator;
    /// redacted receipts are not falsely typed as complete native record results.
    private static func cloudRevokedResponseBody(operationID: String) -> [String: Any]? {
        switch operationID {
        case "cloudkit.modify": return cloudRef("HanlinAppleCloudMutationEffectReceipt")
        case "cloudkit.prepare_share": return cloudRef("HanlinAppleCloudShareEffectReceipt")
        case "cloudkit.export_asset": return cloudRef("HanlinAppleCloudAssetExportReceipt")
        case "cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription":
            return ["$ref": "#/$defs/HanlinAppleCloudControlReceipt", "properties": [
                "operationID": ["const": operationID], "outcome": ["enum": ["saved", "deleted", "unknown"]]
            ], "required": ["operationID", "outcome"]]
        default: return nil
        }
    }

    /// Named definitions describe the existing Codable wire types; no parallel
    /// DTO, store, synchronization engine, or native serialization is introduced.
    static var cloudResultDefinitions: [String: Any] {
        let date: [String: Any] = ["type": "string", "format": "date-time"]
        let uuid: [String: Any] = ["type": "string", "format": "uuid"]
        let count: [String: Any] = ["type": "integer", "minimum": 0]
        let hash: [String: Any] = ["type": "string", "pattern": "^[0-9a-f]{64}$"]
        func array(_ schema: [String: Any]) -> [String: Any] { ["type": "array", "items": schema] }
        func dictionary(_ schema: [String: Any]) -> [String: Any] { ["type": "object", "additionalProperties": schema] }
        func choices(_ values: [String]) -> [String: Any] { ["type": "string", "enum": values] }
        let scope = choices(HanlinAppleCloudScope.allCases.map(\.rawValue))
        let value: [String: Any] = ["oneOf": [
            object(["kind": ["const": "string"], "value": string], required: ["kind", "value"]),
            object(["kind": ["const": "integer"], "value": ["type": "string",
                "pattern": "^(0|-[1-9][0-9]*|[1-9][0-9]*)$",
                "description": "Canonical signed Int64 decimal string; never a JavaScript number. Native decoding also enforces the Int64 range."]],
                required: ["kind", "value"]),
            object(["kind": ["const": "number"], "value": number], required: ["kind", "value"]),
            object(["kind": ["const": "boolean"], "value": boolean], required: ["kind", "value"]),
            object(["kind": ["const": "date"], "value": date], required: ["kind", "value"]),
            object(["kind": ["const": "bytes"], "value": ["type": "string", "contentEncoding": "base64"]], required: ["kind", "value"]),
            object(["kind": ["const": "strings"], "value": array(string)], required: ["kind", "value"]),
            object(["kind": ["const": "reference"], "value": ["type": "string", "minLength": 1]], required: ["kind", "value"])
        ]]
        var definitions: [String: Any] = [
            "HanlinAppleCloudValue": value,
            "HanlinAppleCloudFailure": object([
                "code": string, "retryAfterSeconds": ["type": "number", "minimum": 0], "mayRetryRead": boolean
            ], required: ["code", "mayRetryRead"]),
            "HanlinAppleCloudAssetMetadata": object([
                "byteCount": count, "available": boolean
            ], required: ["available"]),
            "HanlinAppleCloudRecord": object([
                "collectionID": string, "recordName": string, "changeTag": string,
                "createdAt": date, "modifiedAt": date,
                "fields": dictionary(cloudRef("HanlinAppleCloudValue")),
                "assets": dictionary(cloudRef("HanlinAppleCloudAssetMetadata"))
            ], required: ["collectionID", "recordName", "fields", "assets"]),
            "HanlinAppleCloudItemResult": object([
                "recordName": string, "outcome": choices(["fetched", "saved", "deleted", "failed", "unknown"]),
                "record": cloudRef("HanlinAppleCloudRecord"), "failure": cloudRef("HanlinAppleCloudFailure")
            ], required: ["recordName", "outcome"]),
            "HanlinAppleCloudCollectionInfo": object([
                "id": string, "title": string, "scopes": array(scope), "allowsWrites": boolean,
                "fields": dictionary(choices(["string", "integer", "number", "boolean", "date", "bytes", "strings", "reference", "asset"]))
            ], required: ["id", "title", "scopes", "allowsWrites", "fields"]),
            "HanlinAppleCloudResult": object([
                "operation": choices(HanlinAppleCloudOperation.allCases.map(\.rawValue)),
                "collections": array(cloudRef("HanlinAppleCloudCollectionInfo")),
                "items": array(cloudRef("HanlinAppleCloudItemResult")),
                "accountStatus": choices(["available", "noAccount", "restricted", "couldNotDetermine", "temporarilyUnavailable", "unknown"]),
                "cursor": string, "terminalFailure": cloudRef("HanlinAppleCloudFailure"),
                "cancellationRequested": boolean, "accountChanged": boolean, "synchronizationOwner": ["const": "host"]
            ], required: ["operation", "collections", "items", "cancellationRequested", "accountChanged", "synchronizationOwner"]),
            "HanlinAppleCloudChangesPage": object([
                "collectionID": string, "items": array(cloudRef("HanlinAppleCloudItemResult")),
                "deletedRecordNames": array(string), "changeToken": string, "moreComing": boolean,
                "terminalFailure": cloudRef("HanlinAppleCloudFailure"), "needsReconciliation": boolean
            ], required: ["collectionID", "items", "deletedRecordNames", "moreComing", "needsReconciliation"]),
            "HanlinAppleCloudControlReceipt": object([
                "operationID": choices(["cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription"]),
                "identifier": string, "outcome": choices(["observedPresent", "observedAbsent", "saved", "deleted", "failed", "unknown"]),
                "failure": cloudRef("HanlinAppleCloudFailure"), "cancellationRequested": boolean, "accountChanged": boolean
            ], required: ["operationID", "identifier", "outcome", "cancellationRequested", "accountChanged"]),
            "HanlinAppleCloudAssetExportReceipt": object([
                "collectionID": string, "recordName": string, "field": string, "byteCount": count, "committed": ["const": true]
            ], required: ["collectionID", "recordName", "field", "byteCount", "committed"]),
            "HanlinAppleCloudShareReceipt": object([
                "collectionID": string, "recordName": string, "receipts": array(cloudRef("HanlinAppleCloudItemResult")),
                "terminalFailure": cloudRef("HanlinAppleCloudFailure"), "cancellationRequested": boolean, "accountChanged": boolean
            ], required: ["collectionID", "recordName", "receipts", "cancellationRequested", "accountChanged"]),
            "HanlinAppleCloudHostOutput": object([
                "nativeReceipt": cloudRef("HanlinAppleCloudAssetExportReceipt"),
                "file": cloudRef("HanlinAppleCloudFileReference"), "artifactReceipt": cloudRef("HanlinAppleCloudArtifactFileReceipt"),
                "registrationError": string, "metadataError": string
            ], required: ["nativeReceipt"]),
            "HanlinAppleCloudItemEffectReceipt": object([
                "recordName": string, "outcome": choices(["saved", "deleted", "failed", "unknown"]),
                "failure": cloudRef("HanlinAppleCloudFailure")
            ], required: ["recordName", "outcome"]),
            "HanlinAppleCloudMutationEffectReceipt": object([
                "operation": ["const": "modify"], "items": array(cloudRef("HanlinAppleCloudItemEffectReceipt")),
                "terminalFailure": cloudRef("HanlinAppleCloudFailure"), "cancellationRequested": boolean,
                "accountChanged": boolean, "synchronizationOwner": ["const": "host"]
            ], required: ["operation", "items", "cancellationRequested", "accountChanged", "synchronizationOwner"]),
            "HanlinAppleCloudShareEffectReceipt": object([
                "collectionID": string, "recordName": string, "receipts": array(cloudRef("HanlinAppleCloudItemEffectReceipt")),
                "terminalFailure": cloudRef("HanlinAppleCloudFailure"), "cancellationRequested": boolean, "accountChanged": boolean
            ], required: ["collectionID", "recordName", "receipts", "cancellationRequested", "accountChanged"])
        ]
        // Cloud-prefixed names avoid claiming ownership of another family's
        // definitions while accurately projecting the original shared metadata.
        definitions["HanlinAppleCloudWorkspaceIdentity"] = object([
            "app": string, "account": string, "workspace": string, "space": string,
            "conversationID": uuid, "profileID": uuid, "isTemporary": boolean
        ], required: ["app", "account", "workspace", "space", "conversationID", "isTemporary"])
        definitions["HanlinAppleCloudFileReference"] = object([
            "virtualPath": string, "area": choices(["data", "documents", "state", "cache"]),
            "scope": choices(["app", "package", "agent", "system", "shared"]), "ownerID": string,
            "agentWorkspace": cloudRef("HanlinAppleCloudWorkspaceIdentity"), "fileName": string, "mimeType": string,
            "byteCount": count, "sha256": hash
        ], required: ["virtualPath", "area", "scope", "fileName", "mimeType", "byteCount", "sha256"])
        definitions["HanlinAppleCloudArtifactFileReceipt"] = object([
            "file": cloudRef("HanlinAppleCloudFileReference"), "artifact": cloudRef("HanlinAppleCloudArtifactDescriptor"),
            "registrationError": string, "publicationDurable": boolean
        ], required: ["file"])
        definitions["HanlinAppleCloudArtifactDescriptor"] = object([
            "id": uuid, "version": count, "metadataRevision": count, "referenceID": string,
            "owner": cloudRef("HanlinAppleCloudWorkspaceIdentity"), "title": string, "mimeType": string,
            "byteCount": count, "sha256": hash, "createdAt": date, "updatedAt": date,
            "source": cloudRef("HanlinAppleCloudArtifactSource"), "provenance": cloudRef("HanlinAppleCloudArtifactProvenance"),
            "dependencies": array(cloudRef("HanlinAppleCloudArtifactVersionReference")),
            "retention": cloudRef("HanlinAppleCloudArtifactRetention"), "removedAt": date
        ], required: ["id", "version", "metadataRevision", "referenceID", "owner", "title", "mimeType", "byteCount",
                      "sha256", "createdAt", "updatedAt", "source", "provenance", "dependencies", "retention"])
        definitions["HanlinAppleCloudArtifactSource"] = object([
            "kind": choices(["toolResult", "hostFile"]), "resultReference": string, "file": cloudRef("HanlinAppleCloudFileReference")
        ], required: ["kind"])
        definitions["HanlinAppleCloudArtifactVersionReference"] = object([
            "id": uuid, "version": count, "sha256": hash
        ], required: ["id", "version", "sha256"])
        definitions["HanlinAppleCloudArtifactRetention"] = object([
            "kind": choices(["durable", "cache"]), "expiresAt": date
        ], required: ["kind"])
        definitions["HanlinAppleCloudArtifactProvenance"] = object([
            "call": cloudRef("HanlinAppleCloudHostCallIdentity"), "workflowRunID": uuid, "checkpointPath": string
        ], required: [])
        definitions["HanlinAppleCloudHostCallIdentity"] = object([
            "session": cloudRef("HanlinAppleCloudHostSession"), "runID": uuid, "step": ["type": "integer"],
            "providerCallID": string, "invocationID": string, "logicalToolID": cloudRef("HanlinAppleCloudLogicalToolID")
        ], required: ["session", "runID", "step", "providerCallID", "invocationID", "logicalToolID"])
        definitions["HanlinAppleCloudLogicalToolID"] = object([
            "providerInstanceID": string, "localToolID": string
        ], required: ["providerInstanceID", "localToolID"])
        definitions["HanlinAppleCloudHostSession"] = object([
            "id": uuid, "conversationID": uuid, "context": cloudRef("HanlinAppleCloudHostContextMetadata")
        ], required: ["id", "conversationID", "context"])
        definitions["HanlinAppleCloudHostContextMetadata"] = object([
            "namespace": cloudRef("HanlinAppleCloudConversationNamespace"), "sceneID": uuid, "generation": uuid,
            "objectReference": string, "selectionReferences": array(string), "sourceRevision": string, "localeIdentifier": string
        ], required: ["namespace", "sceneID", "generation", "selectionReferences", "localeIdentifier"])
        definitions["HanlinAppleCloudConversationNamespace"] = object([
            "app": string, "account": string, "workspace": string, "space": string
        ], required: ["app", "account", "workspace", "space"])
        return definitions
    }
}
