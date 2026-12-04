import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// The unified tool merges descriptor properties. Keep the union here;
    /// each selected native request still enforces its exact database scope.
    static var cloudToolScopeSchema: [String: Any] {
        ["type": "string", "enum": ["private", "public", "shared"], "default": "private",
         "description": "Core record operations may use an explicitly host-approved public/shared scope. Change feeds support private/shared only; zone/subscription/share operations remain private."]
    }

    static var cloudToolDescription: String {
        "Use the original host-configured CloudKit service for approved logical collections, actual record reads and typed queries, explicit schema-approved mutations, assets, private sharing, fixed zones/subscriptions and bounded change pages. Private is the default; public/shared require explicit host approval. No default container, SwiftData internal schema, raw predicate, filesystem path or caller-provided grant is accepted. Asset mutations reference existing scoped inputAttachments; their set must exactly match mutation.assets handles. Asset export creates a new original-host file. Native saved/deleted receipts and unknown outcomes remain distinct after cancellation or authorization revocation; never automatically repeat a write, share preparation or export. Native sharing requires the original active UI presenter. Empty configured discovery is not evidence of an iCloud account or data access. Full nativeResult receipts are retained, and a CKRecord is not an iCloud Drive file."
    }

    static func validateCloudInputs(operationID: String, parameters: HanlinObject<HanlinJSONValue>,
                                    attachments: HanlinJSONValue?) throws -> [String] {
        let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let request = try HanlinAppleCloudHostRequest.decode(operationID: operationID, parametersJSON: json)
        let supplied: [String]?
        if let attachments {
            guard case .array(let values) = attachments else {
                throw HanlinHostServiceError.invalidRequest("Cloud inputAttachments must be an exact array of authorized handles.")
            }
            supplied = try values.map { value in
                guard case .string(let handle) = value, !handle.isEmpty else {
                    throw HanlinHostServiceError.invalidRequest("Cloud attachment handles must be nonempty strings.")
                }
                return handle
            }
        } else { supplied = nil }
        return try request.validateAttachmentHandles(supplied)
    }

    static func cloudResultIsIncomplete(_ json: String) -> Bool {
        guard let response = try? cloudResponse(json) else { return true }
        return response.completionStatus != "completed" || response.presentationError != nil ||
            response.payloadWithheldAfterRevocation ||
            (response.operationID == "cloudkit.prepare_share" && response.sharingPresentation != "presented") ||
            response.hostOutputs.contains { $0.registrationError != nil || $0.metadataError != nil }
    }

    static func hasCloudWriteReceipt(_ json: String) -> Bool {
        cloudWriteReceiptAfterRevocation(json) != nil
    }

    /// Preserve effects, not read payload, after the original input lease ends.
    /// Unknown is retained as unknown and never relabeled as a committed write.
    static func cloudWriteReceiptAfterRevocation(_ json: String) -> String? {
        guard let response = try? cloudResponse(json),
              ["cloudkit.modify", "cloudkit.export_asset", "cloudkit.prepare_share",
               "cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription"].contains(response.operationID),
              case .object(let native) = response.nativeResult else { return nil }
        let effectStates: Set<String> = ["saved", "deleted", "unknown"]
        func state(_ value: HanlinJSONValue?) -> Bool {
            if case .string(let name) = value { return effectStates.contains(name) }
            return false
        }
        func hasEffects(_ value: HanlinJSONValue?) -> Bool {
            guard case .array(let items) = value else { return false }
            return items.contains { item in
                guard case .object(let fields) = item else { return false }
                return state(fields["outcome"])
            }
        }
        let committed = native["committed"] == .bool(true)
        guard committed || state(native["outcome"]) || hasEffects(native["items"]) || hasEffects(native["receipts"]) else { return nil }
        let allowed: Set<String> = [
            "operation", "operationID", "identifier", "outcome", "failure", "collectionID", "recordName",
            "field", "committed", "byteCount", "terminalFailure", "cancellationRequested",
            "accountChanged", "synchronizationOwner"
        ]
        guard var redacted = try? HanlinObject<HanlinJSONValue>(uniqueMembers: native.filter { allowed.contains($0.key) }) else { return nil }
        for key in ["items", "receipts"] {
            guard case .array(let items) = native[key] else { continue }
            redacted[key] = .array(items.compactMap { item in
                guard case .object(let fields) = item,
                      case .string(let outcome) = fields["outcome"], outcome != "fetched",
                      let receipt = try? HanlinObject<HanlinJSONValue>(
                        uniqueMembers: fields.filter { ["recordName", "outcome", "failure"].contains($0.key) }) else { return nil }
                return .object(receipt)
            })
        }
        var retained = HanlinAppleCloudHostResponse(
            operationID: response.operationID, nativeResult: .object(redacted),
            completionStatus: "partial", hostConfiguration: response.hostConfiguration, automaticRetryAllowed: false)
        retained.payloadWithheldAfterRevocation = true
        return try? HanlinSystemServicesBroker.cloudJSON(retained)
    }

    static func cloudResultBlocks(json: String) throws -> [NativeUIBlock] {
        let response = try cloudResponse(json)
        guard case .object(let native) = response.nativeResult else {
            throw HanlinHostServiceError.invalidRequest("The original CloudKit receipt is not an object.")
        }
        var fields: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.appleNative("Operation"), value: response.operationID),
            .init(key: RuntimeL10n.appleNative("Status"), value: response.completionStatus),
            .init(key: RuntimeL10n.appleNative("Host configuration"), value: response.hostConfiguration)
        ]
        for (key, title) in [
            ("accountStatus", "Account"), ("synchronizationOwner", "Synchronization owner"),
            ("outcome", "Native outcome"), ("moreComing", "More changes available"),
            ("needsReconciliation", "Reconciliation required"), ("cancellationRequested", "Cancellation requested"),
            ("accountChanged", "Account changed")
        ] {
            if let value = native[key] { fields.append(.init(key: RuntimeL10n.appleNative(title), value: cloudText(value))) }
        }
        if let state = response.sharingPresentation {
            fields.append(.init(key: RuntimeL10n.appleNative("Sharing UI"), value: state))
        }
        var children: [NativeUIBlock] = []
        if case .array(let collections) = native["collections"] {
            for value in collections {
                guard case .object(let collection) = value else { continue }
                children.append(.init(type: .card,
                    title: collection["title"].map(cloudText) ?? collection["id"].map(cloudText),
                    body: collection["id"].map(cloudText), systemImage: "tray.2",
                    keyValues: collection.filter { ["scopes", "allowsWrites"].contains($0.key) }
                        .map { .init(key: $0.key, value: cloudText($0.value)) }, allowsExpansion: true))
            }
        }
        for key in ["items", "receipts"] {
            guard case .array(let items) = native[key] else { continue }
            for value in items {
                guard case .object(let item) = value else { continue }
                var recordFields: [NativeUIKeyValue] = []
                if let outcome = item["outcome"] {
                    recordFields.append(.init(key: RuntimeL10n.appleNative("Native outcome"), value: cloudText(outcome)))
                }
                if case .object(let record) = item["record"] {
                    if let tag = record["changeTag"] {
                        recordFields.append(.init(key: RuntimeL10n.appleNative("Change tag"), value: cloudText(tag)))
                    }
                    if case .object(let values) = record["fields"] {
                        recordFields += values.map { .init(key: $0.key, value: cloudFieldText($0.value)) }
                    }
                    if case .object(let assets) = record["assets"] {
                        recordFields += assets.map { .init(key: $0.key, value: cloudText($0.value)) }
                    }
                }
                if let failure = item["failure"] {
                    recordFields.append(.init(key: RuntimeL10n.appleNative("Native error"), value: cloudText(failure)))
                }
                let failed = item["outcome"] == .string("failed") || item["outcome"] == .string("unknown")
                children.append(.init(type: failed ? .error : .card,
                    title: item["recordName"].map(cloudText) ?? RuntimeL10n.appleNative("Cloud record"),
                    systemImage: "externaldrive.badge.icloud", keyValues: recordFields, allowsExpansion: true))
            }
        }
        if case .array(let names) = native["deletedRecordNames"], !names.isEmpty {
            children.append(.init(type: .keyValueList, title: RuntimeL10n.appleNative("Deleted records"),
                keyValues: names.enumerated().map { .init(key: String($0.offset + 1), value: cloudText($0.element)) },
                allowsExpansion: true))
        }
        for output in response.hostOutputs {
            let warnings = [output.registrationError, output.metadataError].compactMap { $0 }
            let actions: [NativeUIAction] = output.file.map { file in [
                .init(type: .previewFile, title: RuntimeL10n.appleNative("Preview"), systemImage: "doc.viewfinder", file: file),
                .init(type: .shareFile, title: RuntimeL10n.appleNative("Share file"), systemImage: "square.and.arrow.up", file: file)
            ] } ?? []
            children.append(.init(type: .card, title: output.file?.fileName ?? RuntimeL10n.appleNative("Committed Cloud asset"),
                body: warnings.isEmpty ? RuntimeL10n.appleNative("The native asset is saved.") : warnings.joined(separator: "\n"),
                systemImage: "doc.badge.ellipsis", keyValues: output.file.map { file in [
                    .init(key: RuntimeL10n.appleNative("Bytes"), value: String(file.byteCount)),
                    .init(key: RuntimeL10n.appleNative("Type"), value: file.mimeType)
                ] } ?? [], actions: actions, allowsExpansion: true, file: output.file))
        }
        if let failure = native["terminalFailure"] {
            children.append(.init(type: .error, title: RuntimeL10n.appleNative("Native CloudKit error"),
                                  body: cloudText(failure), allowsExpansion: true))
        }
        if let error = response.presentationError {
            children.append(.init(type: .error, title: RuntimeL10n.appleNative("Sharing presentation"),
                                  body: error, allowsExpansion: true))
        }
        let incomplete = cloudResultIsIncomplete(json)
        let message: String
        if response.payloadWithheldAfterRevocation {
            message = "Input access ended. Actual write receipts are retained; record payloads and file actions are withheld."
        } else if response.hostConfiguration == "notConfigured" {
            message = "The original host has not configured CloudKit collections."
        } else if incomplete {
            message = "The native response is incomplete. Review each actual outcome; do not automatically repeat a write."
        } else { message = "Native CloudKit response received." }
        return [.init(type: incomplete ? .error : .card, title: "CloudKit", body: RuntimeL10n.appleNative(message),
            systemImage: "icloud", keyValues: fields,
            actions: [.init(type: .copyText, title: RuntimeL10n.appleNative("Copy response"), systemImage: "doc.on.doc", text: json)],
            children: children, allowsExpansion: true)]
    }

    private static func cloudResponse(_ json: String) throws -> HanlinAppleCloudHostResponse {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(HanlinAppleCloudHostResponse.self, from: Data(json.utf8))
    }

    private static func cloudFieldText(_ value: HanlinJSONValue) -> String {
        guard case .object(let tagged) = value, let inner = tagged["value"] else { return cloudText(value) }
        if tagged["kind"] == .string("bytes"), case .string(let encoded) = inner {
            return String(Data(base64Encoded: encoded)?.count ?? 0) + " bytes"
        }
        return cloudText(inner)
    }

    private static func cloudText(_ value: HanlinJSONValue) -> String {
        switch value {
        case .null: return "null"
        case .bool(let value): return String(value)
        case .integer(let value): return String(value)
        case .number(let value): return String(value)
        case .string(let value): return value
        case .array(let values): return values.map(cloudText).joined(separator: ", ")
        case .object:
            return (try? value.canonicalJSONData(limits: .unbounded)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }
}
