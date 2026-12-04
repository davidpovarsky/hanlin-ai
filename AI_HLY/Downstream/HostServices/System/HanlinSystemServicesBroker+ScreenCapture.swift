import Foundation
import CryptoKit
import UniformTypeIdentifiers
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Retains only the original FileService output grant. Native session ownership
/// remains in HanlinAppleScreenCaptureService; this is not a second session store.
struct HanlinAppleScreenCaptureHostOutputLease: Sendable {
    let id = UUID()
    let ownerID: String
    let sessionID: UUID
    let context: HanlinHostCallContext
    var destination: HanlinAppleScreenCaptureHostDestination?
    var revoked = false
}

struct HanlinAppleScreenCaptureHostDestination: Sendable {
    let url: URL
    let virtualPath: String

    nonisolated func removeIfEmpty() {
        let directory = url.deletingLastPathComponent()
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: directory.path), contents.isEmpty {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}

struct HanlinAppleScreenCaptureHostOutput: Codable, Sendable {
    let nativeReceipt: HanlinJSONValue
    let file: NativeUIFileReference?
    let artifactReceipt: HanlinAgentArtifactFileReceipt?
    let registrationError: String?
    let namingError: String?
    let automaticRetryAllowed: Bool
}

extension HanlinSystemServicesBroker {
    /// Inputs are already checked by the original executeApple policy. No JSON
    /// field supplies a caller identity, file URL, microphone lease or UI grant.
    func executeScreenCaptureRequest(_ request: HanlinScreenCaptureRequest,
                                     context: HanlinHostCallContext) async throws -> String {
        try request.validate()
        if request.operation == .requestSelection, !context.canPresentUI {
            throw HanlinHostServiceError.invalidRequest("screen_capture_requires_original_interactive_host")
        }
        if request.operation == .capabilities {
            let result = try await HanlinAppleScreenCaptureService.shared.execute(request, ownerID: "host-capability-query")
            return try Self.screenCaptureJSON(result)
        }
        let ownerID = try Self.screenCaptureOwnerID(context)
        if request.operation == .stop || request.operation == .cancel {
            revokeScreenRecording(ownerID: ownerID, sessionID: request.sessionID)
            return try await performScreenCaptureRequest(request, context: context, ownerID: ownerID)
        }
        return try await withTaskCancellationHandler {
            try await performScreenCaptureRequest(request, context: context, ownerID: ownerID)
        } onCancel: {
            // A new unstructured cleanup task is intentionally not cancelled by
            // its caller. It only revokes this already admitted original owner.
            Task { await self.cancelScreenCapture(context: context) }
        }
    }

    /// Used by original NativeAppSession disposal and cancelled agent work.
    /// Does not re-enter a creation gate that would reject an already cancelled
    /// task before its native resource has acknowledged release.
    func cancelScreenCapture(context: HanlinHostCallContext) async {
        guard let ownerID = try? Self.screenCaptureOwnerID(context) else { return }
        revokeScreenRecording(ownerID: ownerID, sessionID: nil)
        let leaseID = screenCaptureRecordingLease?.ownerID == ownerID ? screenCaptureRecordingLease?.id : nil
        do {
            let result = try await HanlinAppleScreenCaptureService.shared.cancel(ownerID: ownerID)
            releaseScreenRecordingIfFinished(ownerID: ownerID, expectedID: leaseID, result: result)
        } catch {
            // A failed native stop keeps its output grant. A subsequent owned
            // Stop/Cancel may retry cleanup, never begin a duplicate recording.
            if let leaseID, screenCaptureRecordingLease?.id == leaseID,
               screenCaptureRecordingLease?.destination == nil {
                screenCaptureRecordingLease = nil
            }
        }
    }

    private func performScreenCaptureRequest(_ request: HanlinScreenCaptureRequest,
                                            context: HanlinHostCallContext, ownerID: String) async throws -> String {
        var transient: HanlinAppleScreenCaptureHostDestination?
        var reservedID: UUID?
        var nativeStartAcknowledged = false
        defer { transient?.removeIfEmpty() }
        do {
            if request.operation == .startRecording {
                guard screenCaptureRecordingLease == nil, let sessionID = request.sessionID else {
                    throw HanlinHostServiceError.invalidRequest("screen_capture_recording_output_already_owned")
                }
                let lease = HanlinAppleScreenCaptureHostOutputLease(ownerID: ownerID, sessionID: sessionID, context: context)
                screenCaptureRecordingLease = lease; reservedID = lease.id
                let destination = try await Self.screenCaptureDestination(operation: .startRecording,
                    typeIdentifier: request.typeIdentifier, context: context)
                guard screenCaptureRecordingLease?.id == lease.id,
                      screenCaptureRecordingLease?.revoked == false else {
                    destination.removeIfEmpty(); throw CancellationError()
                }
                screenCaptureRecordingLease?.destination = destination
                try Task.checkCancellation()
            } else if request.operation == .captureFrame || request.operation == .exportClip {
                transient = try await Self.screenCaptureDestination(operation: request.operation,
                    typeIdentifier: request.operation == .captureFrame ? "public.png" : "public.mpeg-4", context: context)
                try Task.checkCancellation()
            } else if request.operation == .stopRecording {
                revokeScreenRecording(ownerID: ownerID, sessionID: request.sessionID)
            }

            let retainedLease = screenCaptureRecordingLease
            let destination = request.operation == .startRecording ? screenCaptureRecordingLease?.destination : transient
            let native = try await HanlinAppleScreenCaptureService.shared.execute(request, ownerID: ownerID,
                outputURL: destination?.url, prepareBackgroundMicrophone: prepareScreenCaptureBackgroundMicrophone)
            nativeStartAcknowledged = request.operation == .startRecording
            var outputs: [HanlinAppleScreenCaptureHostOutput] = []
            if let frame = native.frame, let transient {
                outputs.append(await Self.screenCaptureOutput(destination: transient,
                    receipt: frame, nativeURL: frame.artifact.fileURL, byteCount: frame.artifact.byteCount,
                    sha256: frame.sha256, typeIdentifier: frame.artifact.typeIdentifier,
                    mimeType: frame.artifact.mimeType, context: context))
            }
            if let recording = native.recording {
                // Only the output lease issued before this native operation can
                // register the result; response URLs never create a new grant.
                let retained = retainedLease
                let grant = request.operation == .exportClip ? transient :
                    (retained?.ownerID == ownerID && retained?.sessionID == request.sessionID ? retained?.destination : nil)
                let outputContext = request.operation == .exportClip ? context : retained?.context ?? context
                if let grant {
                    outputs.append(await Self.screenCaptureOutput(destination: grant, receipt: recording,
                        nativeURL: recording.fileURL, byteCount: recording.byteCount, sha256: recording.sha256,
                        typeIdentifier: recording.typeIdentifier, mimeType: recording.mimeType, context: outputContext))
                } else {
                    outputs.append(.init(nativeReceipt: try Self.screenCaptureValue(recording), file: nil,
                        artifactReceipt: nil, registrationError: "The committed recording has no matching original output lease. Its native receipt is retained.",
                        namingError: nil, automaticRetryAllowed: false))
                }
            }
            releaseScreenRecordingIfFinished(ownerID: ownerID, expectedID: retainedLease?.id, result: native)
            var value = try Self.screenCaptureValue(native)
            if case var .object(object) = value, !outputs.isEmpty {
                object["hostOutputs"] = try Self.screenCaptureValue(outputs); value = .object(object)
            }
            return String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
        } catch {
            if let reservedID, screenCaptureRecordingLease?.id == reservedID, !nativeStartAcknowledged {
                // Native startRecording is synchronous and removes its staging
                // lease when addRecordingOutput throws. No writer was admitted.
                screenCaptureRecordingLease?.destination?.removeIfEmpty(); screenCaptureRecordingLease = nil
            }
            throw error
        }
    }

    private func revokeScreenRecording(ownerID: String, sessionID: UUID?) {
        guard screenCaptureRecordingLease?.ownerID == ownerID,
              sessionID == nil || screenCaptureRecordingLease?.sessionID == sessionID else { return }
        screenCaptureRecordingLease?.revoked = true
    }

    private func releaseScreenRecordingIfFinished(ownerID: String, expectedID: UUID?, result: HanlinScreenCaptureResult) {
        guard let expectedID, screenCaptureRecordingLease?.id == expectedID,
              screenCaptureRecordingLease?.ownerID == ownerID,
              screenCaptureRecordingLease?.sessionID == result.status.sessionID,
              result.status.recording == .inactive else { return }
        // A status response during asynchronous output preparation must not
        // free the reservation and allow a second writer into that same slot.
        guard [.stop, .cancel, .stopRecording].contains(result.operation) ||
                (result.operation == .status && screenCaptureRecordingLease?.revoked == true) else { return }
        screenCaptureRecordingLease?.destination?.removeIfEmpty(); screenCaptureRecordingLease = nil
    }

    nonisolated static func screenCaptureOwnerID(_ context: HanlinHostCallContext) throws -> String {
        let scope: String
        switch context.storageScope {
        case .app(let id): scope = "app:" + id.rawValue
        case .package(let id): scope = "package:" + id.rawValue
        case .agent:
            guard let workspace = context.agentWorkspace else {
                throw HanlinHostServiceError.invalidRequest("screen_capture_original_agent_workspace_required")
            }
            scope = "agent:" + workspace.storageIdentifier
        case .system: scope = "system"
        case .shared: scope = "shared"
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let subject = String(decoding: try encoder.encode(context.subject), as: UTF8.self)
        let bytes = try encoder.encode(["screen-capture-owner-v1", scope, subject, context.appSessionID.rawValue])
        return "screen-" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func screenCaptureDestination(operation: HanlinScreenCaptureOperation,
        typeIdentifier: String?, context: HanlinHostCallContext) async throws -> HanlinAppleScreenCaptureHostDestination {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        _ = try screenCaptureOwnerID(context)
        let stem = operation == .captureFrame ? "screen-frame" : operation == .exportClip ? "screen-clip" : "screen-recording"
        let suffix = typeIdentifier.flatMap { UTType($0)?.preferredFilenameExtension }
        let path = "AppleOutputs/" + UUID().uuidString.lowercased() + "/" + stem + (suffix.map { "." + $0 } ?? "")
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: context.storageScope, context: context)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let current = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: context.storageScope, context: context)
        guard current == url else { throw HanlinHostServiceError.pathOutOfScope(path) }
        return .init(url: url, virtualPath: path)
    }

    nonisolated private static func screenCaptureOutput<Receipt: Encodable & Sendable>(
        destination: HanlinAppleScreenCaptureHostDestination, receipt: Receipt, nativeURL: String?,
        byteCount: Int, sha256: String?, typeIdentifier: String, mimeType: String?, context: HanlinHostCallContext
    ) async -> HanlinAppleScreenCaptureHostOutput {
        let native = (try? screenCaptureValue(receipt)) ?? .object(["receiptEncodingFailed": .bool(true)])
        var file: NativeUIFileReference?
        var artifactReceipt: HanlinAgentArtifactFileReceipt?
        var registrationError: String?
        var namingError: String?
        var retained = destination
        do {
            guard nativeURL == destination.url.absoluteString, byteCount > 0, let sha256,
                  sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else {
                throw HanlinHostServiceError.invalidRequest("Committed screen output lacks the original destination or complete native fingerprint.")
            }
            let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: destination.virtualPath,
                area: .documents, context: context, expectedByteCount: byteCount, expectedSHA256: sha256)
            defer { try? snapshot.handle.close() }
            try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
            if let suffix = UTType(typeIdentifier)?.preferredFilenameExtension,
               suffix.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }),
               destination.url.pathExtension != suffix {
                do {
                    let path = destination.virtualPath + "." + suffix
                    let url = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: context.storageScope, context: context)
                    try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
                    try FileManager.default.moveItem(at: destination.url, to: url)
                    retained = .init(url: url, virtualPath: path)
                } catch { namingError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
            }
            let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
            case .agent: (.agent, nil)
            case .app(let id): (.app, id.rawValue)
            case .package(let id): (.package, id.rawValue)
            case .system: (.system, nil)
            case .shared: (.shared, nil)
            }
            let reference = NativeUIFileReference(virtualPath: retained.virtualPath, area: .documents,
                scope: ownership.0, ownerID: ownership.1, fileName: retained.url.lastPathComponent,
                mimeType: mimeType ?? UTType(typeIdentifier)?.preferredMIMEType ?? "application/octet-stream",
                byteCount: byteCount, sha256: sha256, agentWorkspace: ownership.0 == .agent ? context.agentWorkspace : nil)
            file = reference
            if ownership.0 == .agent {
                if let access = context.agentWorkspaceAccess {
                    do {
                        let artifact = try await access.register(reference, title: reference.fileName)
                        artifactReceipt = .init(file: reference, artifact: artifact, registrationError: nil, publicationDurable: nil)
                    } catch {
                        registrationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                        artifactReceipt = .init(file: reference, artifact: nil, registrationError: registrationError, publicationDurable: nil)
                    }
                } else { registrationError = "The original host did not issue an agent artifact handle. The scoped native file remains saved." }
            }
        } catch { registrationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        return .init(nativeReceipt: native, file: file, artifactReceipt: artifactReceipt,
            registrationError: registrationError, namingError: namingError, automaticRetryAllowed: false)
    }

    nonisolated static func screenCaptureJSON<Value: Encodable>(_ value: Value) throws -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
    nonisolated static func screenCaptureValue<Value: Encodable>(_ value: Value) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(Data(screenCaptureJSON(value).utf8), limits: .unbounded)
    }

    nonisolated static func screenCaptureHostDescriptor(_ descriptor: HanlinAppleCapabilityDescriptor) -> HanlinAppleCapabilityDescriptor {
        var entry = descriptor
        let writes = ["capture_frame", "stop", "stop_recording", "export_clip"].contains(String(entry.operationID.dropFirst("screen_capture.".count)))
        guard writes, var schema = (try? JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))) as? [String: Any],
              var properties = schema["properties"] as? [String: Any] else { return entry }
        let file: [String: Any] = ["type": "object", "required": ["virtualPath", "area", "scope", "fileName", "mimeType", "byteCount", "sha256"],
            "description": "Original NativeUIFileReference. Serialized ownership metadata does not issue access.",
            "properties": ["virtualPath": ["type": "string"], "area": ["const": "documents"],
                "scope": ["enum": ["app", "package", "agent", "system", "shared"]], "ownerID": ["type": "string"],
                "agentWorkspace": ["type": "object"], "fileName": ["type": "string"], "mimeType": ["type": "string"],
                "byteCount": ["type": "integer", "minimum": 1], "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"]]]
        let receipt = entry.operationID == "screen_capture.capture_frame" ? "HanlinScreenCaptureFrame" : "HanlinScreenCaptureRecording"
        properties["hostOutputs"] = ["type": "array", "items": ["type": "object", "additionalProperties": false,
            "required": ["nativeReceipt", "automaticRetryAllowed"], "properties": [
                "nativeReceipt": ["$ref": "#/$defs/" + receipt], "file": file,
                "artifactReceipt": ["type": "object", "required": ["file"], "properties": ["file": file,
                    "artifact": ["type": "object"], "registrationError": ["type": "string"], "publicationDurable": ["type": "boolean"]]],
                "registrationError": ["type": "string"], "namingError": ["type": "string"], "automaticRetryAllowed": ["const": false]]]]
        schema["properties"] = properties
        if let data = try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]) {
            entry.responseSchemaJSON = String(decoding: data, as: UTF8.self)
        }
        entry.limitations.append("Installed Host outputs retain original FileService ownership and actual native receipts. Indexing or later stop failure never authorizes repeating a committed capture. Native UI routes open a separate native application session; they cannot adopt serialized agent ownership.")
        return entry
    }
}
