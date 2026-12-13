import Foundation
import UniformTypeIdentifiers
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Additive Host metadata. The native result and its committed receipt remain
/// unchanged; serialized locators never issue a workspace or attachment grant.
struct HanlinAppleMediaHostOutput: Codable, Sendable {
    let requestIndex: Int?
    let nativeReceipt: HanlinJSONValue
    let file: NativeUIFileReference?
    let artifactReceipt: HanlinAgentArtifactFileReceipt?
    let registrationError: String?
    let namingError: String?
    let automaticRetryAllowed: Bool
}

extension HanlinSystemServicesBroker {
    /// Reuses the same native service for every original Host consumer. Only
    /// the original host chooses destinations; no path is accepted in JSON.
    func executeMediaRequest(_ request: HanlinMediaRequest, inputs: [HanlinAppleResourceInput],
                             context: HanlinHostCallContext, progress: ProgressHandler?) async throws -> String {
        let writesFiles = request.operation.writesOutput && request.effectiveOutputMode == .file
        let count = writesFiles ? (request.operation == .extractFrames ? request.times?.count ?? 0 : 1) : 0
        var destinations: [MediaHostDestination] = []
        // An uncommitted directory is removed only when empty. A native commit
        // can never be erased by cancellation, indexing or presentation errors.
        defer { for destination in destinations { destination.removeIfEmpty() } }
        for index in 0..<count {
            try Task.checkCancellation()
            destinations.append(try await Self.mediaDestination(request: request, index: index, context: context))
        }
        let result = try await HanlinAppleMediaService().execute(request, inputs: inputs,
            outputURL: request.operation == .extractFrames ? nil : destinations.first?.url,
            frameOutputURLs: request.operation == .extractFrames ? destinations.map(\.url) : []) { event in
                if let progress, let json = try? Self.mediaJSON(event) { await progress(json) }
            }
        guard writesFiles else { return try Self.mediaJSON(result) }

        var outputs: [HanlinAppleMediaHostOutput] = []
        if let receipt = result.export, receipt.committed, receipt.outputMode == .file,
           let destination = destinations.first {
            outputs.append(await Self.mediaOutput(destination: destination, requestIndex: nil,
                receipt: receipt, byteCount: receipt.byteCount, sha256: receipt.sha256,
                fileExtension: receipt.fileExtension, contentType: receipt.contentType, context: context))
        }
        for frame in result.frames where frame.committed && frame.outputMode == .file {
            // Indices come from the one native service and preserve the caller's
            // ordering, including gaps caused by failed or cancelled frames.
            guard destinations.indices.contains(frame.requestIndex),
                  let count = frame.byteCount, let hash = frame.sha256,
                  let type = frame.contentType else {
                outputs.append(.init(requestIndex: frame.requestIndex,
                    nativeReceipt: (try? Self.mediaValue(frame)) ?? .object(["receiptEncodingFailed": .bool(true)]),
                    file: nil, artifactReceipt: nil,
                    registrationError: "The committed native frame did not contain a matching destination and complete file fingerprint. See its original receipt.",
                    namingError: nil, automaticRetryAllowed: false))
                continue
            }
            outputs.append(await Self.mediaOutput(destination: destinations[frame.requestIndex],
                requestIndex: frame.requestIndex, receipt: frame, byteCount: count, sha256: hash,
                fileExtension: frame.fileExtension, contentType: type, context: context))
        }
        var value = try Self.mediaValue(result)
        guard case var .object(object) = value else {
            // The native value is a typed struct; retain its actual acknowledgment
            // if a future encoder changes its shape.
            return try Self.mediaJSON(result)
        }
        object["hostOutputs"] = try Self.mediaValue(outputs)
        value = .object(object)
        return String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    nonisolated private static func mediaDestination(request: HanlinMediaRequest, index: Int,
                                                     context: HanlinHostCallContext) async throws -> MediaHostDestination {
        let stem = request.operation == .extractFrames ? "frame-\(index)" : "media-output"
        let suffix: String?
        if request.operation == .extractFrames {
            suffix = switch request.imageEncoding ?? .png { case .png: "png"; case .jpeg: "jpg"; case .heic: "heic" }
        } else {
            // The actual default export format is chosen by the native service.
            // Do not duplicate AVFoundation's compatibility/default decisions.
            suffix = request.fileType.flatMap { UTType($0)?.preferredFilenameExtension }
        }
        return try await mediaDestination(stem: stem, suffix: suffix, context: context)
    }

    /// Shared original scoped destination policy for native Media operations.
    /// Callers choose fixed stems and native container extensions, never wire paths.
    nonisolated static func mediaDestination(stem: String, suffix: String?,
                                             context: HanlinHostCallContext) async throws -> MediaHostDestination {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        if case .agent = context.storageScope, context.agentWorkspace == nil {
            throw HanlinHostServiceError.invalidRequest("File-mode media output requires the original agent workspace context.")
        }
        let name = suffix.map { stem + "." + $0 } ?? stem
        let path = "AppleOutputs/" + UUID().uuidString.lowercased() + "/" + name
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Revalidate after preparation under the original scope/path policy.
        let current = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        guard current == url else { throw HanlinHostServiceError.pathOutOfScope(path) }
        return .init(url: url, virtualPath: path, stem: stem)
    }

    nonisolated static func mediaOutput<Receipt: Encodable & Sendable>(
        destination: MediaHostDestination, requestIndex: Int?, receipt: Receipt,
        byteCount: String, sha256: String, fileExtension: String?, contentType: String,
        context: HanlinHostCallContext
    ) async -> HanlinAppleMediaHostOutput {
        var retained = destination
        var namingError: String?
        // The native file is already in original scoped storage. Assign its
        // actual extension in that same directory, never a copy or second export.
        if let suffix = fileExtension, !suffix.isEmpty,
           suffix.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }),
           destination.url.pathExtension != suffix {
            do {
                let name = destination.stem + "." + suffix
                let path = String(destination.virtualPath.prefix(through: destination.virtualPath.lastIndex(of: "/")!)) + name
                let target = try await HanlinFileService.physicalURL(for: path, area: .documents,
                    scope: context.storageScope, context: context)
                // Finish this small publication bookkeeping even when cancellation
                // arrives after the native commit. It never repeats media work.
                try FileManager.default.moveItem(at: destination.url, to: target)
                retained = .init(url: target, virtualPath: path, stem: destination.stem)
            } catch {
                namingError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
            }
        }
        let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
        case .agent: (.agent, nil)
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        // Native file sizes are exact decimal UInt64 strings. A platform file
        // cannot exceed its addressable Int range; avoid a trapping conversion.
        guard let count = Int(byteCount), count >= 0 else {
            return .init(requestIndex: requestIndex,
                nativeReceipt: (try? mediaValue(receipt)) ?? .object(["receiptEncodingFailed": .bool(true)]),
                file: nil, artifactReceipt: nil,
                registrationError: "The committed native byte count cannot be represented by NativeUIFileReference. See nativeReceipt.byteCount.",
                namingError: namingError, automaticRetryAllowed: false)
        }
        let file = NativeUIFileReference(virtualPath: retained.virtualPath, area: .documents,
            scope: ownership.0, ownerID: ownership.1, fileName: retained.url.lastPathComponent,
            mimeType: contentType, byteCount: count, sha256: sha256,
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
                registrationError = "The original host did not issue an agent workspace artifact handle. The scoped file is retained."
            }
        }
        // Encodable native receipts contain finite, validated values. A fallback
        // never invents a committed receipt or discards its original outer value.
        let native = (try? mediaValue(receipt)) ?? .object(["receiptEncodingFailed": .bool(true)])
        return .init(requestIndex: requestIndex, nativeReceipt: native, file: file,
            artifactReceipt: artifactReceipt, registrationError: registrationError, namingError: namingError,
            automaticRetryAllowed: false)
    }

    nonisolated static func mediaJSON<Value: Encodable>(_ value: Value) throws -> String {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    nonisolated static func mediaValue<Value: Encodable>(_ value: Value) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(Data(mediaJSON(value).utf8), limits: .unbounded)
    }

    /// The installed Host describes its additive output field. The native SDK
    /// descriptor remains valid for direct Swift callers supplying their own URL.
    nonisolated static func mediaHostDescriptor(_ descriptor: HanlinAppleCapabilityDescriptor,
        nativeReceiptSchema: [String: Any]? = nil) -> HanlinAppleCapabilityDescriptor {
        var entry = descriptor
        guard var schema = (try? JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))) as? [String: Any],
              var properties = schema["properties"] as? [String: Any] else { return entry }
        let file: [String: Any] = ["type": "object", "required": ["virtualPath", "area", "scope", "fileName", "mimeType", "byteCount", "sha256"],
            "description": "Existing NativeUIFileReference. Owner metadata does not grant access; the original consumer supplies its current authority.",
            "properties": ["virtualPath": ["type": "string"], "area": ["const": "documents"],
                "scope": ["enum": ["app", "package", "agent", "system", "shared"]], "ownerID": ["type": "string"],
                "agentWorkspace": ["type": "object"], "fileName": ["type": "string"], "mimeType": ["type": "string"],
                "byteCount": ["type": "integer", "minimum": 0], "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"]]]
        let artifact: [String: Any] = ["type": "object",
            "description": "Existing HanlinAgentArtifactFileReceipt from the issued original workspace handle; no alternate artifact registry.",
            "required": ["file"], "properties": ["file": file, "artifact": ["type": "object"],
                "registrationError": ["type": "string"], "publicationDurable": ["type": "boolean"]]]
        let outputProperties: [String: Any] = ["requestIndex": ["type": "integer", "minimum": 0],
            "nativeReceipt": nativeReceiptSchema ?? ["oneOf": [["$ref": "#/$defs/HanlinMediaFrame"], ["$ref": "#/$defs/HanlinMediaExportReceipt"]]],
            "file": file, "artifactReceipt": artifact,
            "registrationError": ["type": "string"], "namingError": ["type": "string"],
            "automaticRetryAllowed": ["const": false]]
        let output: [String: Any] = ["type": "object", "additionalProperties": false,
            "required": ["nativeReceipt", "automaticRetryAllowed"], "properties": outputProperties]
        properties["hostOutputs"] = ["type": "array", "description": "File-mode native commits only. Omitted for inspection/inline results. Do not replay a committed operation after an indexing or naming failure.",
            "items": output]
        schema["properties"] = properties
        if let data = try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) { entry.responseSchemaJSON = json }
        entry.limitations.append("Installed Host file outputs use original scoped AppleOutputs storage and the issued agent artifact handle when present. MiniApp references retain that application's/package's scope. A missing index receipt does not undo a native commit.")
        return entry
    }
}

struct MediaHostDestination: Sendable {
    let url: URL
    let virtualPath: String
    let stem: String

    nonisolated func removeIfEmpty() {
        let directory = url.deletingLastPathComponent()
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: directory.path), contents.isEmpty {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
