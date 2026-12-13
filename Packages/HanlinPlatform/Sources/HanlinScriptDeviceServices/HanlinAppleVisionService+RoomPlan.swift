import Foundation
#if canImport(simd)
import simd
#endif

extension HanlinAppleVisionService {
    /// Passive facts only: no native view, capture session, AR session or permission prompt.
    @MainActor
    public func roomPlanCapabilities() -> HanlinAppleRoomPlanCapabilities {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit) && canImport(VisionKit) && canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
        let camera: HanlinAppleRoomPlanCameraAuthorization
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: camera = .notDetermined
        case .restricted: camera = .restricted
        case .denied: camera = .denied
        case .authorized: camera = .authorized
        @unknown default: camera = .unknown
        }
        let usage = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String
        return .init(platformSupported: true, hardwareSupported: RoomCaptureSession.isSupported,
                     cameraAuthorization: camera,
                     cameraUsageDescriptionPresent: !(usage?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true))
        #else
        return .init(platformSupported: false, hardwareSupported: false,
                     cameraAuthorization: .unknown, cameraUsageDescriptionPresent: false)
        #endif
    }
}

#if canImport(simd)
func roomPlanVector3(_ value: SIMD3<Float>) throws -> [Double] {
    let output = [Double(value.x), Double(value.y), Double(value.z)]
    guard output.allSatisfy(\.isFinite) else { throw HanlinAppleRoomPlanError.unavailable("non_finite_native_geometry") }
    return output
}
func roomPlanTransform(_ value: simd_float4x4) throws -> [[Double]] {
    let columns = [value.columns.0, value.columns.1, value.columns.2, value.columns.3]
    return try columns.map { column in
        let output = [Double(column.x), Double(column.y), Double(column.z), Double(column.w)]
        guard output.allSatisfy(\.isFinite) else { throw HanlinAppleRoomPlanError.unavailable("non_finite_native_geometry") }
        return output
    }
}
#endif

/// Synchronizes only value observations used by synchronous native delegate decisions.
/// No UIKit, AR session, grant, native room or unsynchronized mutable state is stored here.
final class HanlinAppleRoomPlanCallbackGate: @unchecked Sendable {
    struct Facts: Sendable {
        var open = true
        var allowsProcessing = true
        var started = false
        var ended = false
        var processingAccepted = false
        var processingCompleted = false
        var nativeError: HanlinAppleRoomPlanNativeError?
        var termination = HanlinAppleRoomPlanTerminationState()
    }
    private let lock = NSLock()
    private var facts = Facts()
    func read() -> Facts { lock.lock(); defer { lock.unlock() }; return facts }
    func began() { lock.lock(); defer { lock.unlock() }; if facts.open { facts.started = true } }
    func ended(error: HanlinAppleRoomPlanNativeError? = nil) {
        lock.lock(); defer { lock.unlock() }
        if facts.open {
            facts.ended = true
            if let error {
                facts.nativeError = facts.nativeError ?? error
                facts.termination.finish(.nativeError); facts.allowsProcessing = false
            }
        }
    }
    func shouldProcess(error: HanlinAppleRoomPlanNativeError?) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard facts.open else { return false }
        facts.ended = true
        if let error {
            facts.nativeError = facts.nativeError ?? error
            facts.termination.finish(.nativeError); facts.allowsProcessing = false
        }
        guard facts.allowsProcessing, error == nil, !facts.processingAccepted else { return false }
        facts.processingAccepted = true
        return true
    }
    func processed(error: HanlinAppleRoomPlanNativeError? = nil) {
        lock.lock(); defer { lock.unlock() }
        if facts.open {
            facts.processingCompleted = true
            facts.nativeError = facts.nativeError ?? error
            facts.termination.finish(error != nil ? .nativeError : .completed)
            facts.allowsProcessing = false
        }
    }
    func finish(_ cause: HanlinAppleRoomPlanTermination) {
        lock.lock(); defer { lock.unlock() }
        if facts.open { facts.termination.finish(cause); facts.allowsProcessing = false }
    }
    func cancelProcessing() { lock.lock(); defer { lock.unlock() }; facts.allowsProcessing = false }
    func close() { lock.lock(); defer { lock.unlock() }; facts.open = false; facts.allowsProcessing = false }
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit) && canImport(VisionKit) && canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
import ARKit
import AVFoundation
import CryptoKit
import RoomPlan
import UIKit

extension HanlinAppleVisionService {
    /// A genuine visible Host presents this native view. Only Controls.start begins capture.
    @MainActor
    public func captureRoom(_ request: HanlinAppleRoomPlanRequest,
                            presentation: HanlinAppleVisionKitPresentation,
                            outputURLs: [HanlinAppleRoomPlanExportFormat: URL] = [:],
                            budget: HanlinAppleRoomPlanBudget = .standard,
                            progress: (@MainActor @Sendable (HanlinAppleRoomPlanProgress) -> Void)? = nil) async throws -> HanlinAppleRoomPlanResult {
        try request.validate(budget: budget)
        guard request.operation == .captureRoom else { throw HanlinAppleRoomPlanError.invalidRequest("capture_room_required") }
        try request.validateOutputURLs(outputURLs)
        try Task.checkCancellation()
        try presentation.requireCurrent()
        guard UIApplication.shared.applicationState == .active else {
            throw HanlinAppleRoomPlanError.unavailable("active_foreground_required")
        }
        guard RoomCaptureSession.isSupported else { throw HanlinAppleRoomPlanError.unsupported }
        try visionKitRequireCameraAdmission()
        let formats = request.exportFormats ?? []
        var outputs: [HanlinAppleRoomPlanExportFormat: HanlinAppleResourceOutput] = [:]
        defer { for output in outputs.values { output.cleanup() } }
        // All new destinations are admitted before creating a camera view.
        for format in formats {
            guard let url = outputURLs[format] else { throw HanlinAppleRoomPlanError.invalidRequest("output_destination") }
            outputs[format] = try HanlinAppleResourceOutput(newFileURL: url)
        }
        try Task.checkCancellation()
        try presentation.requireCurrent()
        let driver = HanlinAppleRoomPlanCapture(request: request, presentation: presentation, budget: budget, progress: progress)
        let captured = await driver.run()
        var result = captured.receipt.replacing(room: nil, exports: formats.map { .init(format: $0, state: .notStarted) })
        var boundaryFailure: HanlinAppleRoomPlanNativeError?
        func current() throws {
            do {
                try Task.checkCancellation()
                try presentation.requireCurrent()
                guard UIApplication.shared.applicationState != .background else {
                    throw HanlinAppleRoomPlanError.unavailable("foreground_required")
                }
            } catch {
                boundaryFailure = boundaryFailure ?? .init(error)
                throw error
            }
        }
        func checked(_ value: HanlinAppleRoomPlanResult) -> HanlinAppleRoomPlanResult {
            if let boundaryFailure {
                return value.replacing(room: nil, exports: value.exports.map { $0.redactingLocator() },
                    contextError: boundaryFailure, cancellationObserved: value.cancellationObserved || Task.isCancelled)
            }
            do { try current(); return value }
            catch {
                return value.replacing(room: nil, exports: value.exports.map { $0.redactingLocator() },
                    contextError: .init(error), cancellationObserved: value.cancellationObserved || Task.isCancelled)
            }
        }
        guard let nativeRoom = captured.room, captured.receipt.termination == .completed else { return checked(result) }
        do {
            try current()
            let room = try roomPlanProjection(nativeRoom, budget: budget)
            try current()
            result = result.replacing(room: room, exports: result.exports)
        } catch {
            if boundaryFailure != nil || Task.isCancelled { return checked(result) }
            do { try presentation.requireCurrent() }
            catch { return result.redactingForContextFailure(.init(error)) }
            return result.replacing(room: nil, exports: result.exports, projectionError: .init(error), finishedAt: Date())
        }

        var receipts = result.exports
        var remaining = budget.maximumTotalOutputBytes
        for (index, format) in formats.enumerated() {
            var encodingCompleted = false
            var attemptedCommit = false
            var evidence: HanlinAppleRoomPlanStagedEvidence?
            do {
                try current()
                progress?(.init(phase: .exporting, format: format))
                try current()
                guard let output = outputs[format], let destination = outputURLs[format] else {
                    throw HanlinAppleRoomPlanError.invalidRequest("output_destination")
                }
                let stagedURL = output.fileURL(extension: format.fileExtension)
                let allowed = min(budget.maximumOutputBytes, remaining)
                // Apple export is synchronous and not interruptible. One owned worker is
                // joined before any staging cleanup; its actual completion is recorded.
                let worker = Task.detached(priority: .userInitiated) {
                    roomPlanEncode(nativeRoom, format: format, mode: request.usdMode ?? .mesh,
                                   to: stagedURL, maximumBytes: allowed)
                }
                let stage = await withTaskCancellationHandler {
                    await worker.value
                } onCancel: { worker.cancel() }
                encodingCompleted = stage.nativeEncodingCompleted
                evidence = stage.evidence
                if let stageError = stage.error {
                    receipts[index] = .init(format: format, state: .failed,
                        nativeEncodingCompleted: encodingCompleted, byteCount: evidence.map { String($0.bytes) },
                        sha256: evidence?.sha256, error: stageError)
                    break
                }
                guard let evidence else { throw HanlinAppleRoomPlanError.unavailable("missing_native_export_receipt") }
                remaining -= evidence.bytes
                try current()
                attemptedCommit = true
                try output.commit(stagedURL) { try current() }
                receipts[index] = .init(format: format, state: .committed, nativeEncodingCompleted: encodingCompleted,
                    commitAttempted: true, byteCount: String(evidence.bytes), sha256: evidence.sha256,
                    fileURL: destination.absoluteString)
                // The original exclusive commit's acknowledgment survives this check.
                try current()
            } catch {
                if receipts[index].state != .committed {
                    receipts[index] = .init(format: format, state: .failed,
                        nativeEncodingCompleted: encodingCompleted, commitAttempted: attemptedCommit,
                        byteCount: evidence.map { String($0.bytes) }, sha256: evidence?.sha256, error: .init(error))
                }
                break
            }
        }
        result = result.replacing(room: result.room, exports: receipts,
                                  cancellationObserved: result.cancellationObserved || Task.isCancelled, finishedAt: Date())
        do {
            try current()
            progress?(.init(phase: .finished))
            try current()
        } catch { return checked(result) }
        return checked(result)
    }
}

private struct HanlinAppleRoomPlanStagedEvidence: Sendable {
    let bytes: Int
    let sha256: String
}
private struct HanlinAppleRoomPlanStagedResult: Sendable {
    let nativeEncodingCompleted: Bool
    let evidence: HanlinAppleRoomPlanStagedEvidence?
    let error: HanlinAppleRoomPlanNativeError?
}
private func roomPlanEncode(_ room: CapturedRoom, format: HanlinAppleRoomPlanExportFormat,
                            mode: HanlinAppleRoomPlanUSDMode, to url: URL,
                            maximumBytes: Int) -> HanlinAppleRoomPlanStagedResult {
    var completed = false
    do {
        try Task.checkCancellation()
        guard maximumBytes > 0 else { throw HanlinAppleRoomPlanError.workLimit("aggregate_export_bytes") }
        switch format {
        case .nativeJSON:
            let data = try JSONEncoder().encode(room)
            completed = true
            guard data.count <= maximumBytes else { throw HanlinAppleRoomPlanError.workLimit("native_export_bytes") }
            try Task.checkCancellation()
            try data.write(to: url, options: .withoutOverwriting)
        case .usdz:
            try room.export(to: url, exportOptions: mode == .mesh ? .mesh : .parametric)
            completed = true
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.int64Value >= 0,
              size.uint64Value <= UInt64(maximumBytes) else {
            throw HanlinAppleRoomPlanError.workLimit("native_export_bytes")
        }
        let reader = try FileHandle(forReadingFrom: url)
        defer { try? reader.close() }
        var hasher = SHA256()
        var read = 0
        while true {
            try Task.checkCancellation()
            let chunk = try reader.read(upToCount: 65_536) ?? Data()
            if chunk.isEmpty { break }
            guard chunk.count <= maximumBytes - read else { throw HanlinAppleRoomPlanError.workLimit("native_export_bytes") }
            read += chunk.count; hasher.update(data: chunk)
        }
        guard read == size.intValue else { throw HanlinAppleRoomPlanError.unavailable("native_export_changed") }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return .init(nativeEncodingCompleted: completed, evidence: .init(bytes: read, sha256: digest), error: nil)
    } catch { return .init(nativeEncodingCompleted: completed, evidence: nil, error: .init(error)) }
}

private func roomPlanProjection(_ native: CapturedRoom, budget: HanlinAppleRoomPlanBudget) throws -> HanlinAppleRoomPlanRoom {
    try budget.admitCounts([native.walls.count, native.doors.count, native.windows.count, native.openings.count,
                           native.floors.count, native.objects.count, native.sections.count],
                          maximum: budget.maximumGeometryElements)
    var corners = budget.maximumPolygonCorners
    var attributes = budget.maximumGeometryElements
    func surfaces(_ values: [CapturedRoom.Surface]) throws -> [HanlinAppleRoomPlanSurface] {
        try values.map { value in
            guard value.polygonCorners.count <= corners else { throw HanlinAppleRoomPlanError.workLimit("polygon_processing") }
            corners -= value.polygonCorners.count
            let category = roomPlanSurfaceCategory(value.category)
            let curve: HanlinAppleRoomPlanCurve?
            if let nativeCurve = value.curve {
                let center = [Double(nativeCurve.center.x), Double(nativeCurve.center.y)]
                let radius = Double(nativeCurve.radius)
                guard center.allSatisfy(\.isFinite), radius.isFinite,
                      nativeCurve.startAngle.value.isFinite, nativeCurve.endAngle.value.isFinite else {
                    throw HanlinAppleRoomPlanError.unavailable("non_finite_native_geometry")
                }
                curve = .init(center: center, radiusMetres: radius,
                    startAngle: .init(value: nativeCurve.startAngle.value, unitSymbol: nativeCurve.startAngle.unit.symbol),
                    endAngle: .init(value: nativeCurve.endAngle.value, unitSymbol: nativeCurve.endAngle.unit.symbol))
            } else { curve = nil }
            return .init(identifier: value.identifier.uuidString, parentIdentifier: value.parentIdentifier?.uuidString,
                category: category.name, confidence: roomPlanConfidence(value.confidence),
                dimensionsMetres: try roomPlanVector3(value.dimensions), transformColumns: try roomPlanTransform(value.transform),
                story: String(value.story), completedEdges: CapturedRoom.Surface.Edge.allCases
                    .filter { value.completedEdges.contains($0) }.map(roomPlanEdge),
                doorIsOpen: category.doorIsOpen, curve: curve, polygonCorners: try value.polygonCorners.map(roomPlanVector3))
        }
    }
    let walls = try surfaces(native.walls); let doors = try surfaces(native.doors)
    let windows = try surfaces(native.windows); let openings = try surfaces(native.openings); let floors = try surfaces(native.floors)
    let objects: [HanlinAppleRoomPlanObject] = try native.objects.map { value in
        guard value.attributes.count <= attributes else { throw HanlinAppleRoomPlanError.workLimit("attribute_processing") }
        attributes -= value.attributes.count
        return .init(identifier: value.identifier.uuidString, parentIdentifier: value.parentIdentifier?.uuidString,
            category: roomPlanObjectCategory(value.category), confidence: roomPlanConfidence(value.confidence),
            dimensionsMetres: try roomPlanVector3(value.dimensions), transformColumns: try roomPlanTransform(value.transform),
            story: String(value.story), attributes: value.attributes.map {
                .init(shortIdentifier: $0.shortIdentifier, rawValue: $0.rawValue)
            })
    }
    let sections = try native.sections.map {
        HanlinAppleRoomPlanSection(label: $0.label.rawValue, center: try roomPlanVector3($0.center), story: String($0.story))
    }
    let output = HanlinAppleRoomPlanRoom(identifier: native.identifier.uuidString, version: String(native.version),
        story: String(native.story), walls: walls, doors: doors, windows: windows, openings: openings,
        floors: floors, objects: objects, sections: sections)
    guard try JSONEncoder().encode(output).count <= budget.maximumResponseBytes else {
        throw HanlinAppleRoomPlanError.workLimit("room_response_bytes")
    }
    return output
}

func roomPlanConfidence(_ value: CapturedRoom.Confidence) -> HanlinAppleRoomPlanConfidence {
    switch value { case .high: .high; case .medium: .medium; case .low: .low; @unknown default: .unknown }
}
func roomPlanSurfaceCategory(_ value: CapturedRoom.Surface.Category) -> (name: String, doorIsOpen: Bool?) {
    switch value {
    case .wall: ("wall", nil)
    case .opening: ("opening", nil)
    case .window: ("window", nil)
    case .door(let isOpen): ("door", isOpen)
    case .floor: ("floor", nil)
    @unknown default: ("unknown", nil)
    }
}
func roomPlanEdge(_ value: CapturedRoom.Surface.Edge) -> String {
    switch value { case .top: "top"; case .right: "right"; case .bottom: "bottom"; case .left: "left"; @unknown default: "unknown" }
}
func roomPlanObjectCategory(_ value: CapturedRoom.Object.Category) -> String {
    switch value {
    case .storage: "storage"; case .refrigerator: "refrigerator"; case .stove: "stove"
    case .bed: "bed"; case .sink: "sink"; case .washerDryer: "washerDryer"; case .toilet: "toilet"
    case .bathtub: "bathtub"; case .oven: "oven"; case .dishwasher: "dishwasher"; case .table: "table"
    case .sofa: "sofa"; case .chair: "chair"; case .fireplace: "fireplace"; case .television: "television"
    case .stairs: "stairs"; @unknown default: "unknown"
    }
}

private enum HanlinAppleRoomPlanNativeEvent: Sendable {
    case started, ended(HanlinAppleRoomPlanNativeError?)
    case processing(HanlinAppleRoomPlanNativeError?)
    case processed(CapturedRoom, HanlinAppleRoomPlanNativeError?)
}

/// Apple's delegate protocols are not MainActor annotated. Only Sendable values
/// cross to the call's MainActor; no assumeIsolated or queue assumption is used.
@objc(HanlinAppleRoomPlanNativeDelegate)
private final class HanlinAppleRoomPlanNativeDelegate: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
    let gate: HanlinAppleRoomPlanCallbackGate
    let receive: @Sendable (HanlinAppleRoomPlanNativeEvent) -> Void
    init(gate: HanlinAppleRoomPlanCallbackGate, receive: @escaping @Sendable (HanlinAppleRoomPlanNativeEvent) -> Void) {
        self.gate = gate; self.receive = receive; super.init()
    }
    required init?(coder: NSCoder) { return nil }
    func encode(with coder: NSCoder) {}
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
        let nativeError = error.map(HanlinAppleRoomPlanNativeError.init)
        let accepted = gate.shouldProcess(error: nativeError)
        if gate.read().open { receive(.processing(nativeError)) }
        return accepted
    }
    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
        let nativeError = error.map(HanlinAppleRoomPlanNativeError.init)
        gate.processed(error: nativeError)
        if gate.read().open { receive(.processed(processedResult, nativeError)) }
    }
    func captureSession(_ session: RoomCaptureSession, didStartWith configuration: RoomCaptureSession.Configuration) {
        gate.began(); if gate.read().open { receive(.started) }
    }
    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) {
        let nativeError = error.map(HanlinAppleRoomPlanNativeError.init)
        gate.ended(error: nativeError); if gate.read().open { receive(.ended(nativeError)) }
    }
}

@MainActor
private final class HanlinAppleRoomPlanViewController: UIViewController {
    let roomView = RoomCaptureView(frame: .zero)
    override func loadView() { view = roomView }
}

@MainActor
private final class HanlinAppleRoomPlanCapture: NSObject, UIAdaptivePresentationControllerDelegate {
    struct Captured: Sendable {
        let room: CapturedRoom?
        let receipt: HanlinAppleRoomPlanResult
    }
    let request: HanlinAppleRoomPlanRequest
    let presentation: HanlinAppleVisionKitPresentation
    let budget: HanlinAppleRoomPlanBudget
    let progress: (@MainActor @Sendable (HanlinAppleRoomPlanProgress) -> Void)?
    let controller = HanlinAppleRoomPlanViewController()
    let gate = HanlinAppleRoomPlanCallbackGate()
    let startedAt = Date()
    var delegate: HanlinAppleRoomPlanNativeDelegate?
    var terminal: HanlinAppleRoomPlanTerminationState { gate.read().termination }
    var contextError: HanlinAppleRoomPlanNativeError?
    var room: CapturedRoom?
    var processedPayloadReceived = false
    var startRequested = false
    var stopRequested = false
    var presenting = false
    var presentationAttempted = false
    var finishing = false
    var resolved = false
    var cleanupExpired = false
    var backgroundObserver: (any NSObjectProtocol)?
    var continuation: CheckedContinuation<Captured, Never>?
    var presentationTask: Task<Void, Never>?
    var timeoutTask: Task<Void, Never>?
    var cleanupTask: Task<Void, Never>?
    var finishTask: Task<Void, Never>?

    init(request: HanlinAppleRoomPlanRequest, presentation: HanlinAppleVisionKitPresentation,
         budget: HanlinAppleRoomPlanBudget,
         progress: (@MainActor @Sendable (HanlinAppleRoomPlanProgress) -> Void)?) {
        self.request = request; self.presentation = presentation; self.budget = budget; self.progress = progress
        super.init()
        if let enabled = request.isModelEnabled { controller.roomView.isModelEnabled = enabled }
    }

    func run() async -> Captured {
        let callbackGate = gate
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                let delegate = HanlinAppleRoomPlanNativeDelegate(gate: gate) { [weak self] event in
                    Task { @MainActor in self?.received(event) }
                }
                self.delegate = delegate
                controller.roomView.delegate = delegate
                controller.roomView.captureSession?.delegate = delegate
                backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                    object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.requestFinish(.backgrounded) }
                }
                timeoutTask = Task { @MainActor [weak self, budget, request] in
                    do { try await Task.sleep(nanoseconds: budget.nanoseconds(request.effectiveTimeout(budget: budget))) }
                    catch { return }
                    self?.requestFinish(.timedOut)
                }
                presenting = true; presentationAttempted = true
                presentationTask = Task { @MainActor [self] in
                    do {
                        try requireCurrent()
                        try await presentation.present(controller, .init(
                            start: { [weak self] in try self?.start() },
                            stop: { [weak self] in try self?.stop() },
                            cancel: { [weak self] in self?.requestFinish(.cancelled) }))
                        presenting = false
                        controller.presentationController?.delegate = self
                        try requireCurrent()
                        if !startRequested { emit(.waitingForStart) }
                    } catch {
                        presenting = false
                        if contextError == nil { contextError = .init(error) }
                        requestFinish(.presentationFailed)
                    }
                    advanceFinish()
                }
            }
        } onCancel: {
            callbackGate.finish(.cancelled)
            Task { @MainActor [weak self] in self?.requestFinish(.cancelled) }
        }
    }

    func requireCurrent() throws {
        do {
            guard !terminal.cancellationObserved else { throw CancellationError() }
            try presentation.requireCurrent()
            guard UIApplication.shared.applicationState != .background else {
                throw HanlinAppleRoomPlanError.unavailable("foreground_required")
            }
        } catch {
            contextError = .init(error)
            requestFinish(terminal.cancellationObserved ? .cancelled : .contextInvalidated)
            throw error
        }
    }

    func start() throws {
        try requireCurrent()
        guard !resolved, !finishing, terminal.first == nil, !startRequested, !stopRequested,
              UIApplication.shared.applicationState == .active,
              controller.viewIfLoaded?.window != nil else {
            throw HanlinAppleRoomPlanError.unavailable("visible_single_start_required")
        }
        try visionKitRequireCameraAdmission()
        guard let session = controller.roomView.captureSession else { throw HanlinAppleRoomPlanError.unsupported }
        var configuration = RoomCaptureSession.Configuration()
        if let coaching = request.isCoachingEnabled { configuration.isCoachingEnabled = coaching }
        startRequested = true
        session.run(configuration: configuration)
    }

    func stop() throws {
        try requireCurrent()
        guard !resolved, terminal.first == nil, startRequested, !stopRequested else {
            throw HanlinAppleRoomPlanError.unavailable("active_capture_required")
        }
        stopNative()
        emit(.stopping)
    }

    func stopNative() {
        guard startRequested, !stopRequested else { return }
        stopRequested = true
        controller.roomView.captureSession?.stop(pauseARSession: true)
    }

    func emit(_ phase: HanlinAppleRoomPlanProgressPhase) {
        guard terminal.first == nil else { return }
        do {
            try requireCurrent()
            progress?(.init(phase: phase))
            try requireCurrent()
        } catch {}
    }

    func received(_ event: HanlinAppleRoomPlanNativeEvent) {
        guard !resolved else { return }
        switch event {
        case .started: emit(.capturing)
        case .ended(let error):
            if error != nil { requestFinish(.nativeError) }
        case .processing(let error):
            if error != nil { requestFinish(.nativeError) }
            else { emit(.processing) }
        case .processed(let value, let error):
            processedPayloadReceived = true
            if error != nil { requestFinish(.nativeError) }
            else {
                do { try requireCurrent() }
                catch { advanceFinish(); return }
                if terminal.first == .completed { room = value }
            }
        }
        advanceFinish()
    }

    func requestFinish(_ cause: HanlinAppleRoomPlanTermination) {
        guard !resolved else { return }
        gate.finish(cause)
        gate.cancelProcessing()
        stopNative()
        let facts = gate.read()
        let joinedNative = !startRequested || (facts.ended && (!facts.processingAccepted || facts.processingCompleted))
        if !finishing, !joinedNative, cause != .completed, cleanupTask == nil, startRequested {
            cleanupTask = Task { @MainActor [weak self, budget] in
                do { try await Task.sleep(nanoseconds: budget.nanoseconds(budget.cleanupTimeoutSeconds)) }
                catch { return }
                self?.cleanupExpired = true; self?.advanceFinish()
            }
        }
        advanceFinish()
    }

    func advanceFinish() {
        guard !resolved, !finishing, !presenting, terminal.first != nil else { return }
        let facts = gate.read()
        if terminal.first == .completed, !processedPayloadReceived, !cleanupExpired { return }
        let joinedNative = !startRequested || (facts.ended && (!facts.processingAccepted || facts.processingCompleted))
        guard joinedNative || cleanupExpired else { return }
        finishing = true
        timeoutTask?.cancel(); cleanupTask?.cancel()
        finishTask = Task { @MainActor [self] in
            await presentationTask?.value
            await timeoutTask?.value
            await cleanupTask?.value
            // No native writer is owned here. A bounded missing native callback
            // is reported honestly; no late callback can create a second result.
            gate.close()
            stopNative()
            controller.roomView.delegate = nil
            controller.roomView.captureSession?.delegate = nil
            if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
            backgroundObserver = nil
            if presentationAttempted { await presentation.dismiss(controller) }
            do { try presentation.requireCurrent() }
            catch { contextError = .init(error); room = nil }
            let facts = gate.read()
            let receipt = HanlinAppleRoomPlanResult(termination: terminal.first ?? .nativeError,
                startedAt: startedAt, finishedAt: Date(), startRequested: startRequested,
                nativeStartObserved: facts.started, stopRequested: stopRequested,
                nativeEndObserved: facts.ended, nativeProcessingAccepted: facts.processingAccepted,
                nativeProcessingCompleted: facts.processingCompleted, cleanupDeadlineExpired: cleanupExpired,
                dismissalCompleted: presentationAttempted, cancellationObserved: terminal.cancellationObserved,
                nativeError: facts.nativeError, contextError: contextError)
            resolved = true
            let next = continuation; continuation = nil
            next?.resume(returning: .init(room: contextError == nil && terminal.first == .completed ? room : nil,
                                         receipt: receipt))
            delegate = nil; presentationTask = nil; timeoutTask = nil; cleanupTask = nil; finishTask = nil
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        requestFinish(.dismissed)
    }
}
#endif
