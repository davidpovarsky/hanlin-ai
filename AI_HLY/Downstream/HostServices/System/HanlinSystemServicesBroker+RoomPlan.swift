import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// A FileService destination issued before the original native export. It is
/// never decoded from a route, caller JSON or a returned native receipt.
struct HanlinAppleRoomPlanHostDestination: Sendable {
    let url: URL
    let virtualPath: String

    func removeIfEmpty() {
        let directory = url.deletingLastPathComponent()
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: directory.path), contents.isEmpty {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}

struct HanlinAppleRoomPlanHostOutput: Codable, Sendable {
    let format: HanlinAppleRoomPlanExportFormat
    let committed: Bool
    let file: NativeUIFileReference?
    let registrationError: HanlinAppleRoomPlanNativeError?
    let automaticRetryAllowed: Bool

    func withholdingLocator() -> Self {
        .init(format: format, committed: committed, file: nil,
              registrationError: nil, automaticRetryAllowed: false)
    }
}

/// Native capture, native exports and Host file registration remain separate
/// facts. A completed capture does not imply that every export was saved.
struct HanlinAppleRoomPlanHostResult: Codable, Sendable {
    let nativeResult: HanlinAppleRoomPlanResult
    let hostOutputs: [HanlinAppleRoomPlanHostOutput]
    let resultWithheld: Bool
    let automaticRetryAllowed: Bool

    func redactingForContextFailure(_ error: any Error) -> Self {
        redactingForContextFailure(HanlinAppleRoomPlanNativeError(error))
    }

    func redactingForContextFailure(_ error: HanlinAppleRoomPlanNativeError) -> Self {
        .init(nativeResult: nativeResult.redactingForContextFailure(
                nativeResult.contextError ?? error),
              hostOutputs: hostOutputs.map { $0.withholdingLocator() },
              resultWithheld: true, automaticRetryAllowed: false)
    }
}

extension HanlinSystemServicesBroker {
    nonisolated static var roomPlanHostIsInstalled: Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit) && canImport(VisionKit)
        true
        #else
        false
        #endif
    }

    /// One shared admission path for this original Host and apple_visionkit.
    /// Duplicate keys are rejected by the existing canonical JSON decoder.
    nonisolated static func roomPlanRequest(operationID: String, parametersJSON: String,
                                            inputCount: Int = 0) throws -> HanlinAppleRoomPlanRequest {
        try HanlinAppleRoomPlanBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        guard inputCount == 0, operationID.hasPrefix("roomplan."),
              let operation = HanlinAppleRoomPlanOperation(
                rawValue: String(operationID.dropFirst("roomplan.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinHostServiceError.invalidRequest("Select an original RoomPlan operation without input resources.")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinHostServiceError.invalidRequest("RoomPlan operationID and operation disagree.")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded)
        return try .decode(String(decoding: nativeJSON, as: UTF8.self))
    }

    @MainActor
    func roomPlanCapabilities(context: HanlinHostCallContext) throws -> HanlinAppleRoomPlanCapabilities {
        try Task.checkCancellation()
        try requireCapability("camera", in: context)
        try requireAppleOperation("roomplan.capabilities", context: context)
        return HanlinAppleVisionService().roomPlanCapabilities()
    }

    nonisolated func requireRoomPlanAuthority(writesFiles: Bool, context: HanlinHostCallContext) throws {
        try requireCapability("camera", in: context)
        try requireAppleOperation("roomplan.capture_room", context: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext("Room capture requires the original visible NativeApp continuation.")
        }
        if writesFiles { try requireCapability("files", in: context) }
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit) && canImport(VisionKit)
    @MainActor
    func captureRoomPlan(_ request: HanlinAppleRoomPlanRequest,
        presentation: HanlinAppleVisionKitPresentation, context: HanlinHostCallContext,
        progress: (@MainActor @Sendable (HanlinAppleRoomPlanProgress) -> Void)? = nil
    ) async throws -> HanlinAppleRoomPlanHostResult {
        try request.validate()
        guard request.operation == .captureRoom else {
            throw HanlinHostServiceError.invalidRequest("The visible capture requires roomplan.capture_room.")
        }
        try Task.checkCancellation()
        let formats = request.exportFormats ?? []
        let require: @MainActor @Sendable () throws -> Void = {
            try self.requireRoomPlanAuthority(writesFiles: !formats.isEmpty, context: context)
            try presentation.requireCurrent()
        }
        try require()
        var destinations: [HanlinAppleRoomPlanExportFormat: HanlinAppleRoomPlanHostDestination] = [:]
        defer { destinations.values.forEach { $0.removeIfEmpty() } }
        for format in formats {
            try Task.checkCancellation()
            try require()
            destinations[format] = try await Self.roomPlanDestination(format: format, context: context)
            try require()
        }
        let current = HanlinAppleVisionKitPresentation(requireCurrent: require,
            present: { controller, controls in
                try require()
                try await presentation.present(controller, controls)
                try require()
            }, dismiss: { controller in
                // Cleanup remains permitted after the original UI owner is revoked.
                await presentation.dismiss(controller)
            })
        let native = try await HanlinAppleVisionService().captureRoom(request,
            presentation: current, outputURLs: destinations.mapValues(\.url),
            progress: { event in
                do { try require(); progress?(event) } catch { }
            })
        // Native ResourceOutput has already decided which exports committed.
        // No throwing exit after this boundary may erase an acknowledged effect.
        return await registerRoomPlanResult(native, destinations: destinations,
                                           context: context, requireCurrent: require)
    }
    #endif

    nonisolated static func roomPlanDestination(format: HanlinAppleRoomPlanExportFormat,
        context: HanlinHostCallContext) async throws -> HanlinAppleRoomPlanHostDestination {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        let path = "AppleRooms/" + UUID().uuidString.lowercased() + "/room." + format.fileExtension
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents,
            scope: context.storageScope, context: context)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        do {
            let current = try await HanlinFileService.physicalURL(for: path, area: .documents,
                scope: context.storageScope, context: context)
            guard current == url else { throw HanlinHostServiceError.pathOutOfScope(path) }
            return .init(url: url, virtualPath: path)
        } catch {
            HanlinAppleRoomPlanHostDestination(url: url, virtualPath: path).removeIfEmpty()
            throw error
        }
    }

    /// Reads only a committed file at the previously issued destination. This
    /// registers an existing native effect, not a second encoder or file writer.
    @MainActor
    func registerRoomPlanResult(_ native: HanlinAppleRoomPlanResult,
        destinations: [HanlinAppleRoomPlanExportFormat: HanlinAppleRoomPlanHostDestination],
        context: HanlinHostCallContext,
        requireCurrent: @escaping @MainActor @Sendable () throws -> Void
    ) async -> HanlinAppleRoomPlanHostResult {
        var outputs = native.exports.map {
            HanlinAppleRoomPlanHostOutput(format: $0.format, committed: $0.state == .committed,
                file: nil, registrationError: nil, automaticRetryAllowed: false)
        }
        func result() -> HanlinAppleRoomPlanHostResult {
            .init(nativeResult: native, hostOutputs: outputs,
                  resultWithheld: native.contextError != nil, automaticRetryAllowed: false)
        }
        func current() throws {
            try Task.checkCancellation()
            try requireCurrent()
            try requireRoomPlanAuthority(writesFiles: !destinations.isEmpty, context: context)
        }
        if let error = native.contextError {
            return result().redactingForContextFailure(error)
        }
        do { try current() }
        catch { return result().redactingForContextFailure(error) }

        var seen = Set<HanlinAppleRoomPlanExportFormat>()
        for (index, receipt) in native.exports.enumerated() where receipt.state == .committed {
            do {
                try current()
                guard seen.insert(receipt.format).inserted,
                      let destination = destinations[receipt.format],
                      receipt.nativeEncodingCompleted, receipt.commitAttempted,
                      receipt.fileURL == destination.url.absoluteString,
                      let rawCount = receipt.byteCount, let count = Int(rawCount),
                      count > 0, String(count) == rawCount, let hash = receipt.sha256,
                      hash.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else {
                    throw HanlinHostServiceError.invalidRequest("The native room export has no matching issued destination and fingerprint.")
                }
                let snapshot = try await HanlinFileService.openReadSnapshot(
                    virtualPath: destination.virtualPath, area: .documents, context: context,
                    expectedByteCount: count, expectedSHA256: hash)
                defer { try? snapshot.handle.close() }
                try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
                try current()
                let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
                case .app(let id): (.app, id.rawValue)
                case .package(let id): (.package, id.rawValue)
                case .agent: (.agent, nil)
                case .system: (.system, nil)
                case .shared: (.shared, nil)
                }
                let reference = NativeUIFileReference(virtualPath: destination.virtualPath,
                    area: .documents, scope: ownership.0, ownerID: ownership.1,
                    fileName: destination.url.lastPathComponent, mimeType: receipt.format.contentType,
                    byteCount: count, sha256: hash,
                    agentWorkspace: ownership.0 == .agent ? context.agentWorkspace : nil)
                outputs[index] = .init(format: receipt.format, committed: true, file: reference,
                                      registrationError: nil, automaticRetryAllowed: false)
            } catch {
                outputs[index] = .init(format: receipt.format, committed: true, file: nil,
                                      registrationError: .init(error), automaticRetryAllowed: false)
                do { try current() }
                catch { return result().redactingForContextFailure(error) }
            }
        }
        do { try current() }
        catch { return result().redactingForContextFailure(error) }
        return result()
    }
}
