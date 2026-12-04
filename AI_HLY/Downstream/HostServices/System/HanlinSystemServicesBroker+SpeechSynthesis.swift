import Foundation
import Darwin
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Publication metadata supplements the unchanged native receipt. A locator is
/// never a grant, and an indexing failure never authorizes repeating synthesis.
struct HanlinAppleSpeechSynthesisHostOutput: Codable, Sendable {
    let nativeReceipt: HanlinSpeechSynthesisReceipt
    let file: NativeUIFileReference?
    let artifactReceipt: HanlinAgentArtifactFileReceipt?
    let registrationError: String?
    let automaticRetryAllowed: Bool
}

/// Encode the original native DTO at the root, then the disjoint Host field.
/// This preserves exact integer fields and the original fractional Date codec.
struct HanlinAppleSpeechSynthesisHostResult: Encodable, Sendable {
    let nativeResult: HanlinSpeechSynthesisResult
    let hostOutputs: [HanlinAppleSpeechSynthesisHostOutput]?
    private enum CodingKeys: String, CodingKey { case hostOutputs }
    func encode(to encoder: any Encoder) throws {
        try nativeResult.encode(to: encoder)
        if let hostOutputs {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(hostOutputs, forKey: .hostOutputs)
        }
    }
}

extension HanlinSystemServicesBroker {
    func executeSpeechSynthesisRequest(_ request: HanlinSpeechSynthesisRequest,
        context: HanlinHostCallContext, progress: ProgressHandler?) async throws -> String {
        try requireCapability("speechSynthesis", in: context)
        try Task.checkCancellation()
        try request.validate()
        let writesFile = request.operation == .synthesize && request.effectiveOutputMode == .file
        let destination = writesFile ? try await Self.speechSynthesisDestination(request, context: context) : nil
        defer { destination?.removeEmptyDirectory() }
        try Task.checkCancellation()
        let result = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination?.url) { event in
            if let progress, let data = try? HanlinAppleJSONValueTransport.encodedDTOData(event) {
                await progress(String(decoding: data, as: UTF8.self))
            }
        }
        let outputs: [HanlinAppleSpeechSynthesisHostOutput]?
        if let receipt = result.output, receipt.committed, receipt.outputMode == .file {
            // Do not throw a cancellation or indexing error across this native
            // effect boundary. Keep the actual receipt even if publication fails.
            if let destination {
                outputs = [await Self.publishSpeechSynthesisOutput(receipt,
                    destination: destination, context: context)]
            } else {
                outputs = [.init(nativeReceipt: receipt, file: nil, artifactReceipt: nil,
                    registrationError: "The native commit has no matching original Host destination.",
                    automaticRetryAllowed: false)]
            }
        } else {
            try Task.checkCancellation()
            try requireCapability("speechSynthesis", in: context)
            outputs = nil
        }
        return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(
            HanlinAppleSpeechSynthesisHostResult(nativeResult: result, hostOutputs: outputs)), as: UTF8.self)
    }

    nonisolated private static func speechSynthesisDestination(_ request: HanlinSpeechSynthesisRequest,
        context: HanlinHostCallContext) async throws -> SpeechSynthesisHostDestination {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        if case .agent = context.storageScope, context.agentWorkspace == nil {
            throw HanlinHostServiceError.invalidRequest("Speech file output requires the original agent workspace context.")
        }
        let name = "speech." + request.effectiveContainer.rawValue
        let path = "AppleOutputs/" + UUID().uuidString.lowercased() + "/" + name
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory,
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let destination = try SpeechSynthesisHostDestination(url: url, virtualPath: path)
        do {
            let current = try await HanlinFileService.physicalURL(for: path, area: .documents,
                scope: context.storageScope, context: context)
            guard current == url else { throw HanlinHostServiceError.pathOutOfScope(path) }
            try Task.checkCancellation()
            return destination
        } catch { destination.removeEmptyDirectory(); throw error }
    }

    nonisolated private static func publishSpeechSynthesisOutput(_ receipt: HanlinSpeechSynthesisReceipt,
        destination: SpeechSynthesisHostDestination, context: HanlinHostCallContext
    ) async -> HanlinAppleSpeechSynthesisHostOutput {
        var file: NativeUIFileReference?
        var artifactReceipt: HanlinAgentArtifactFileReceipt?
        var registrationError: String?
        do {
            guard let count = Int(receipt.byteCount), count > 0,
                  count <= HanlinSpeechSynthesisRequest.outputByteLimit,
                  receipt.fileExtension == destination.url.pathExtension else {
                throw HanlinHostServiceError.invalidRequest("Native speech output has an invalid file fingerprint or container.")
            }
            let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: destination.virtualPath,
                area: .documents, context: context, expectedByteCount: count, expectedSHA256: receipt.sha256)
            defer { try? snapshot.handle.close() }
            try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
            let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
            case .agent: (.agent, nil)
            case .app(let id): (.app, id.rawValue)
            case .package(let id): (.package, id.rawValue)
            case .system: (.system, nil)
            case .shared: (.shared, nil)
            }
            let issued = NativeUIFileReference(virtualPath: destination.virtualPath, area: .documents,
                scope: ownership.0, ownerID: ownership.1, fileName: destination.url.lastPathComponent,
                mimeType: receipt.contentType, byteCount: count, sha256: receipt.sha256,
                agentWorkspace: ownership.0 == .agent ? context.agentWorkspace : nil)
            file = issued
            if ownership.0 == .agent {
                guard let access = context.agentWorkspaceAccess else {
                    throw HanlinHostServiceError.invalidRequest("The original agent workspace artifact handle is unavailable. The committed file is retained.")
                }
                let artifact = try await access.register(issued, title: issued.fileName)
                artifactReceipt = .init(file: issued, artifact: artifact,
                    registrationError: nil, publicationDurable: nil)
            }
        } catch {
            registrationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
            if let file, case .agent = context.storageScope {
                artifactReceipt = .init(file: file, artifact: nil,
                    registrationError: registrationError, publicationDurable: nil)
            }
        }
        return .init(nativeReceipt: receipt, file: file, artifactReceipt: artifactReceipt,
            registrationError: registrationError, automaticRetryAllowed: false)
    }
}

private struct SpeechSynthesisHostDestination: Sendable {
    let url: URL
    let virtualPath: String
    let directoryDevice: dev_t
    let directoryInode: ino_t

    init(url: URL, virtualPath: String) throws {
        let directory = url.deletingLastPathComponent()
        var information = stat()
        guard directory.path.withCString({ Darwin.lstat($0, &information) }) == 0,
              (information.st_mode & S_IFMT) == S_IFDIR else {
            throw HanlinHostServiceError.pathOutOfScope(virtualPath)
        }
        self.url = url; self.virtualPath = virtualPath
        directoryDevice = information.st_dev; directoryInode = information.st_ino
    }

    /// Remove only this unchanged, empty UUID directory. rmdir performs the
    /// emptiness check atomically; native committed files can never be removed.
    func removeEmptyDirectory() {
        let directory = url.deletingLastPathComponent()
        guard directory.resolvingSymlinksInPath().standardizedFileURL == directory.standardizedFileURL else { return }
        var information = stat()
        guard directory.path.withCString({ Darwin.lstat($0, &information) }) == 0,
              (information.st_mode & S_IFMT) == S_IFDIR,
              information.st_dev == directoryDevice,
              information.st_ino == directoryInode else { return }
        _ = directory.path.withCString { Darwin.rmdir($0) }
    }
}
