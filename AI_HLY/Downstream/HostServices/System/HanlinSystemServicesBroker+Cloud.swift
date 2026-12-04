import Foundation
import CryptoKit
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Issued by the original visible Host. The closure must revalidate the supplied
/// execution context before presenting Apple's controller in its owned scene.
public typealias HanlinCloudSharingPresenter = @MainActor @Sendable (
    HanlinAppleCloudSharingContext, HanlinHostCallContext
) async throws -> Void

struct HanlinAppleCloudHostOutput: Codable, Sendable {
    let nativeReceipt: HanlinJSONValue
    let file: NativeUIFileReference?
    let artifactReceipt: HanlinAgentArtifactFileReceipt?
    let registrationError: String?
    let metadataError: String?
}

struct HanlinAppleCloudHostResponse: Codable, Sendable {
    let operationID: String
    let nativeResult: HanlinJSONValue
    var completionStatus: String
    let hostConfiguration: String
    var hostOutputs: [HanlinAppleCloudHostOutput] = []
    var sharingPresentation: String?
    var presentationError: String?
    var payloadWithheldAfterRevocation = false
    let automaticRetryAllowed: Bool
}

extension HanlinSystemServicesBroker {
    /// Root dispatch checks the original revision, cloud capability and operation
    /// allowlist before entering this helper. No JSON installs trusted services.
    func executeCloudOperation(operationID: String, parametersJSON: String,
                               inputs: [HanlinAppleResourceInput], context: HanlinHostCallContext) async throws -> String {
        try Task.checkCancellation()
        let request = try HanlinAppleCloudHostRequest.decode(operationID: operationID, parametersJSON: parametersJSON)
        let assets = try request.bindAlreadyAuthorizedAssets(inputs)
        if case .prepareShare = request {
            guard context.canPresentUI, cloudSharingPresenter != nil else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Cloud sharing requires the original active UI context and its trusted native presenter.")
            }
        }
        guard let service = cloudService else {
            if case .core(let native) = request, native.operation == .collections {
                return try Self.cloudJSON(HanlinAppleCloudHostResponse(
                    operationID: operationID, nativeResult: try Self.cloudValue(HanlinAppleCloudResult(operation: .collections)),
                    completionStatus: "completed", hostConfiguration: "notConfigured", automaticRetryAllowed: false))
            }
            throw HanlinHostServiceError.systemCapabilityUnavailable(
                "The original host has not configured an entitled CloudKit service and approved logical collections.")
        }

        switch request {
        case .core(let native):
            let result = try await service.execute(native, authorizedAssets: assets)
            let incomplete = result.terminalFailure != nil || result.cancellationRequested || result.accountChanged ||
                result.items.contains { $0.outcome == .failed || $0.outcome == .unknown }
            return try Self.cloudResponse(operationID, value: result, incomplete: incomplete)
        case .changes(let native):
            let result = try await service.changes(native)
            return try Self.cloudResponse(operationID, value: result,
                incomplete: result.needsReconciliation || result.terminalFailure != nil)
        case .ensureZone(let native):
            let result = try await service.ensureZone(collectionID: native.collectionID)
            return try Self.cloudResponse(operationID, value: result, incomplete: Self.cloudControlIncomplete(result))
        case .ensureSubscription(let native):
            let result = try await service.ensureSubscription(collectionID: native.collectionID)
            return try Self.cloudResponse(operationID, value: result, incomplete: Self.cloudControlIncomplete(result))
        case .removeSubscription(let native):
            let result = try await service.removeSubscription(collectionID: native.collectionID)
            return try Self.cloudResponse(operationID, value: result, incomplete: Self.cloudControlIncomplete(result))
        case .exportAsset(let native):
            let destination = try await Self.cloudDestination(context: context)
            defer { destination.removeIfEmpty() }
            let result = try await service.exportAsset(collectionID: native.collectionID, scope: native.scope,
                recordName: native.recordName, field: native.field, toNewFileURL: destination.url)
            // The actual native output has committed. No cancellation or artifact
            // indexing failure below may discard that receipt or repeat export.
            let receipt: HanlinJSONValue = .object([
                "collectionID": .string(result.collectionID), "recordName": .string(result.recordName),
                "field": .string(result.field), "byteCount": .integer(Int64(result.byteCount)), "committed": .bool(true)
            ])
            let output = await Self.cloudOutput(result, nativeReceipt: receipt, destination: destination, context: context)
            var response = HanlinAppleCloudHostResponse(
                operationID: operationID, nativeResult: receipt, completionStatus: "completed",
                hostConfiguration: "configured", automaticRetryAllowed: false)
            response.hostOutputs = [output]
            if output.registrationError != nil || output.metadataError != nil { response.completionStatus = "partial" }
            return try Self.cloudJSON(response)
        case .prepareShare(let native):
            // Captured from the trusted original Host before any native access.
            guard let presenter = cloudSharingPresenter, context.canPresentUI else {
                throw HanlinHostServiceError.invalidCallerContext("The original Cloud sharing presenter is unavailable.")
            }
            let result = try await service.prepareShare(collectionID: native.collectionID, recordName: native.recordName)
            struct ShareReceipt: Codable, Sendable {
                let collectionID: String
                let recordName: String
                let receipts: [HanlinAppleCloudItemResult]
                let terminalFailure: HanlinAppleCloudFailure?
                let cancellationRequested: Bool
                let accountChanged: Bool
            }
            let nativeReceipt = ShareReceipt(collectionID: native.collectionID, recordName: native.recordName,
                receipts: result.receipts, terminalFailure: result.terminalFailure,
                cancellationRequested: result.cancellationRequested, accountChanged: result.accountChanged)
            let incomplete = result.context == nil || result.terminalFailure != nil ||
                result.cancellationRequested || result.accountChanged ||
                result.receipts.contains { $0.outcome == .failed || $0.outcome == .unknown }
            var response = HanlinAppleCloudHostResponse(
                operationID: operationID, nativeResult: try Self.cloudValue(nativeReceipt),
                completionStatus: incomplete ? "partial" : "completed",
                hostConfiguration: "configured", automaticRetryAllowed: false)
            response.sharingPresentation = "notPresented"
            if let nativeContext = result.context, !result.accountChanged, !result.cancellationRequested, !Task.isCancelled {
                do {
                    try await presenter(nativeContext, context)
                    response.sharingPresentation = "presented"
                } catch {
                    response.sharingPresentation = "presentationFailed"
                    response.completionStatus = "partial"
                    response.presentationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                }
            }
            if response.sharingPresentation != "presented" { response.completionStatus = "partial" }
            return try Self.cloudJSON(response)
        }
    }

    nonisolated private static func cloudControlIncomplete(_ value: HanlinAppleCloudControlReceipt) -> Bool {
        value.outcome == .failed || value.outcome == .unknown || value.failure != nil ||
            value.cancellationRequested || value.accountChanged
    }

    nonisolated private static func cloudResponse<Value: Encodable>(
        _ operationID: String, value: Value, incomplete: Bool
    ) throws -> String {
        try cloudJSON(HanlinAppleCloudHostResponse(
            operationID: operationID, nativeResult: cloudValue(value), completionStatus: incomplete ? "partial" : "completed",
            hostConfiguration: "configured", automaticRetryAllowed: false))
    }

    nonisolated static func cloudJSON<Value: Encodable>(_ value: Value) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    nonisolated static func cloudValue<Value: Encodable>(_ value: Value) throws -> HanlinJSONValue {
        // The canonical parser retains Int64 rather than routing through Double.
        try HanlinJSONValue.decodeCanonicalJSON(Data(cloudJSON(value).utf8), limits: .unbounded)
    }

    nonisolated private static func cloudDestination(context: HanlinHostCallContext) async throws -> CloudHostDestination {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        if case .agent = context.storageScope, context.agentWorkspace == nil {
            throw HanlinHostServiceError.invalidCallerContext("Cloud asset output requires the original agent workspace.")
        }
        let path = "AppleOutputs/" + UUID().uuidString.lowercased() + "/cloud-asset"
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let checked = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        guard checked == url else { throw HanlinHostServiceError.pathOutOfScope(path) }
        return .init(url: url, virtualPath: path)
    }

    nonisolated private static func cloudOutput(
        _ native: HanlinAppleCloudAssetExport, nativeReceipt: HanlinJSONValue,
        destination: CloudHostDestination, context: HanlinHostCallContext
    ) async -> HanlinAppleCloudHostOutput {
        let hash: String
        do {
            let handle = try FileHandle(forReadingFrom: native.fileURL)
            defer { try? handle.close() }
            var digest = SHA256(), count = 0
            while let bytes = try handle.read(upToCount: 65_536), !bytes.isEmpty {
                count += bytes.count
                guard count <= native.byteCount else {
                    throw HanlinHostServiceError.invalidRequest("The committed asset changed during fingerprinting.")
                }
                digest.update(data: bytes)
            }
            guard count == native.byteCount else {
                throw HanlinHostServiceError.invalidRequest("The committed asset length changed during fingerprinting.")
            }
            hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
        } catch {
            return .init(nativeReceipt: nativeReceipt, file: nil, artifactReceipt: nil, registrationError: nil,
                metadataError: AgentDiagnosticsRedactor.sanitize(error.localizedDescription))
        }
        let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
        case .agent: (.agent, nil)
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        // CKAsset carries no authoritative MIME type or original filename.
        let file = NativeUIFileReference(virtualPath: destination.virtualPath, area: .documents,
            scope: ownership.0, ownerID: ownership.1, fileName: destination.url.lastPathComponent,
            mimeType: "application/octet-stream", byteCount: native.byteCount, sha256: hash,
            agentWorkspace: ownership.0 == .agent ? context.agentWorkspace : nil)
        var artifactReceipt: HanlinAgentArtifactFileReceipt?
        var registrationError: String?
        if ownership.0 == .agent {
            if let access = context.agentWorkspaceAccess {
                do {
                    let artifact = try await access.register(file, title: file.fileName)
                    artifactReceipt = .init(file: file, artifact: artifact, registrationError: nil, publicationDurable: nil)
                } catch {
                    registrationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                    artifactReceipt = .init(file: file, artifact: nil, registrationError: registrationError, publicationDurable: nil)
                }
            } else {
                registrationError = "The original host did not issue an artifact handle. The committed scoped file is retained."
            }
        }
        return .init(nativeReceipt: nativeReceipt, file: file, artifactReceipt: artifactReceipt,
                     registrationError: registrationError, metadataError: nil)
    }

    nonisolated static func cloudHostDescriptor(_ descriptor: HanlinAppleCapabilityDescriptor) -> HanlinAppleCapabilityDescriptor {
        var entry = descriptor
        guard entry.family == "cloudkit" || entry.operationID.hasPrefix("cloudkit.") else { return entry }
        if entry.operationID == "cloudkit.export_asset",
           var request = try? entry.requestSchemaObject(),
           var properties = request["properties"] as? [String: Any] {
            properties.removeValue(forKey: "outputResourceID")
            request["properties"] = properties
            request["required"] = (request["required"] as? [String] ?? []).filter { $0 != "outputResourceID" }
            if let data = try? JSONSerialization.data(withJSONObject: request, options: [.sortedKeys]) {
                entry.requestSchemaJSON = String(decoding: data, as: UTF8.self)
            }
        }
        let native = (try? JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))) as? [String: Any] ?? ["type": "object"]
        let response: [String: Any] = [
            "type": "object", "additionalProperties": false,
            "required": ["operationID", "nativeResult", "completionStatus", "hostConfiguration", "hostOutputs", "automaticRetryAllowed"],
            "properties": [
                "operationID": ["const": entry.operationID], "nativeResult": native,
                "completionStatus": ["enum": ["completed", "partial"]],
                "hostConfiguration": ["enum": ["configured", "notConfigured"]],
                "hostOutputs": ["type": "array", "items": ["type": "object"]],
                "sharingPresentation": ["enum": ["notPresented", "presented", "presentationFailed"]],
                "presentationError": ["type": "string"], "payloadWithheldAfterRevocation": ["type": "boolean"],
                "automaticRetryAllowed": ["const": false]
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]) {
            entry.responseSchemaJSON = String(decoding: data, as: UTF8.self)
        }
        entry.limitations.append(
            "The original Host returns an additive operationID/nativeResult receipt envelope. Operational calls require its explicitly injected entitled service; unconfigured collections returns an honest empty list. No schema or container is installed from arguments.")
        entry.limitations.append(
            "Asset input resources follow unique sorted mutation.assets handle order and retain the original attachment authority. Export uses original scoped new-file storage; no raw output path or model output resource ID is accepted.")
        entry.limitations.append(
            "prepare_share requires the original active UI context and an injected trusted presenter before native access. A later presentation or artifact failure retains native receipts and never permits automatic replay. Actual signed account, UI and device acceptance is separate.")
        return entry
    }
}

private struct CloudHostDestination: Sendable {
    let url: URL
    let virtualPath: String
    nonisolated func removeIfEmpty() {
        let directory = url.deletingLastPathComponent()
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: directory.path), contents.isEmpty {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
