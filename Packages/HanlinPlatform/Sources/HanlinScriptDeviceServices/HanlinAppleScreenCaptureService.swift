import Foundation
#if canImport(CoreMedia) && canImport(CoreImage) && canImport(ImageIO) && canImport(Darwin)
#if canImport(UIKit)
import UIKit
#endif

/// The application's existing audio owner grants this lease when background
/// microphone capture is requested. This service never changes or deactivates
/// the shared AVAudioSession behind another audio operation's owner.
public struct HanlinScreenCaptureMicrophoneLease: Sendable {
    let release: @MainActor @Sendable () async -> Void
    public init(release: @escaping @MainActor @Sendable () async -> Void) { self.release = release }
}

@MainActor
protocol HanlinAppleScreenNativeSession: AnyObject {
    var state: HanlinScreenCaptureStatus { get }
    var isQuiescent: Bool { get }
    func present() throws
    func requestCancellation(discardRecording: Bool)
    func stop(cancelled: Bool) async throws -> HanlinScreenCaptureRecording?
    func startRecording(_ request: HanlinScreenCaptureRequest, outputURL: URL) throws
    func stopRecording() async throws -> HanlinScreenCaptureRecording?
    func startBuffering() throws
    func stopBuffering() async throws
    func exportClip(duration: Double, outputURL: URL) async throws -> HanlinScreenCaptureRecording
}

extension HanlinAppleScreenNativeSession {
    func startRecording(_ request: HanlinScreenCaptureRequest, outputURL: URL) throws {
        throw HanlinScreenCaptureRequest.invalid("recording_not_supported_by_selected_backend")
    }
    func stopRecording() async throws -> HanlinScreenCaptureRecording? {
        throw HanlinScreenCaptureRequest.invalid("recording_not_supported_by_selected_backend")
    }
    func startBuffering() throws { throw HanlinScreenCaptureRequest.invalid("clip_buffering_not_supported_by_selected_backend") }
    func stopBuffering() async throws { throw HanlinScreenCaptureRequest.invalid("clip_buffering_not_supported_by_selected_backend") }
    func exportClip(duration: Double, outputURL: URL) async throws -> HanlinScreenCaptureRecording {
        throw HanlinScreenCaptureRequest.invalid("clip_buffering_not_supported_by_selected_backend")
    }
}

/// One application-level owner, one native picker, and one native capture
/// session. A MiniApp, agent, or view calls the existing host/broker, which must
/// provide a stable ownerID and resolved artifact grants outside request JSON.
@MainActor
public final class HanlinAppleScreenCaptureService {
    public static let shared = HanlinAppleScreenCaptureService()
    private let frames = HanlinAppleScreenFrameBuffer()
    private var native: (any HanlinAppleScreenNativeSession)?
    private var ownerID: String?
    private var frameTask: Task<HanlinScreenCaptureResult, Error>?
    private var mutationID: UUID?
    private var mutationWaiters: [CheckedContinuation<Void, Never>] = []
    private init() {}

    public func execute(_ request: HanlinScreenCaptureRequest, ownerID: String,
                        outputURL: URL? = nil,
                        prepareBackgroundMicrophone: (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)? = nil)
        async throws -> HanlinScreenCaptureResult {
        try await execute(request, ownerID: ownerID, outputURL: outputURL,
                          prepareBackgroundMicrophone: prepareBackgroundMicrophone, inputBudget: .standard)
    }

    public func execute(_ request: HanlinScreenCaptureRequest, ownerID: String,
                        outputURL: URL? = nil,
                        prepareBackgroundMicrophone: (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)? = nil,
                        inputBudget: HanlinAppleScreenCaptureInputBudget)
        async throws -> HanlinScreenCaptureResult {
        // A cancelled owner task must still be able to release its session.
        if request.operation != .stop && request.operation != .cancel { try Task.checkCancellation() }
        try request.validate(inputBudget: inputBudget)
        guard !ownerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinScreenCaptureRequest.invalid("host_owner_required")
        }
        if outputURL != nil, ![.captureFrame, .startRecording, .exportClip].contains(request.operation) {
            throw HanlinScreenCaptureRequest.invalid("output_not_applicable")
        }
        if [.startRecording, .exportClip].contains(request.operation), outputURL == nil {
            throw HanlinScreenCaptureRequest.invalid("host_authorized_new_output_file_required")
        }
        if request.operation == .capabilities {
            var result = HanlinScreenCaptureResult(operation: .capabilities, status: .init())
            result.capabilities = Self.capabilities(); return result
        }
        if request.operation == .requestSelection {
            guard mutationID == nil, frameTask == nil, native?.isQuiescent != false else {
                throw HanlinScreenCaptureRequest.invalid("capture_session_already_owned")
            }
            try Self.requireForegroundApplication()
            let id = UUID(), capabilities = Self.capabilities()
            let backend = request.backend ?? .automatic
            let driver: any HanlinAppleScreenNativeSession
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ScreenCaptureKit)
            if backend != .replayKit {
                guard capabilities.screenCaptureKitAvailable else {
                    throw HanlinScreenCaptureRequest.invalid("screen_capture_kit_unavailable_no_implicit_fallback")
                }
                driver = try HanlinAppleScreenCaptureKitSession(id: id, request: request, frames: frames,
                    prepareBackgroundMicrophone: prepareBackgroundMicrophone)
            } else {
                driver = try Self.replayKitSession(id: id, request: request, frames: frames, available: capabilities.replayKitAvailable)
            }
            #else
            guard backend == .replayKit else {
                throw HanlinScreenCaptureRequest.invalid("screen_capture_kit_not_present_in_this_sdk_or_platform")
            }
            driver = try Self.replayKitSession(id: id, request: request, frames: frames, available: capabilities.replayKitAvailable)
            #endif
            try frames.begin(sessionID: id, interval: request.samplingIntervalSeconds ?? 1,
                             maximumPixelCount: request.maximumPixelCount)
            native = driver; self.ownerID = ownerID
            do { try driver.present() }
            catch { frames.invalidate(sessionID: id); native = nil; self.ownerID = nil; throw error }
            return .init(operation: request.operation, status: snapshot())
        }
        guard self.ownerID == ownerID || native == nil else { throw HanlinScreenCaptureRequest.invalid("session_owned_by_another_host_scope") }
        if request.operation == .status {
            if let id = request.sessionID, id != native?.state.sessionID { throw HanlinScreenCaptureRequest.invalid("stale_session_id") }
            return .init(operation: .status, status: snapshot())
        }
        guard let native, let id = request.sessionID, id == native.state.sessionID else {
            throw HanlinScreenCaptureRequest.invalid("stale_or_missing_session")
        }
        if request.operation == .captureFrame || request.operation == .recognizeText {
            guard mutationID == nil, frameTask == nil, native.state.phase == .capturing else {
                throw HanlinScreenCaptureRequest.invalid("capture_not_ready_or_frame_work_in_progress")
            }
            let lease = try frames.lease(sessionID: id)
            let initialStatus = snapshot()
            let task = Task.detached(priority: .userInitiated) {
                let frame = try autoreleasepool { try lease.render(outputURL: outputURL, previousSHA256: request.previousFrameSHA256) }
                var result = HanlinScreenCaptureResult(operation: request.operation, status: initialStatus)
                if request.operation == .recognizeText {
                    try Task.checkCancellation(); try lease.requireActive()
                    guard let encoded = frame.artifact.dataBase64, let bytes = Data(base64Encoded: encoded) else {
                        throw HanlinScreenCaptureRequest.invalid("native_frame_bytes_unavailable")
                    }
                    var vision = HanlinVisionOperationRequest(operation: .recognizeText)
                    vision.recognitionLanguages = request.recognitionLanguages
                    vision.recognitionLevel = request.recognitionLevel
                    vision.usesLanguageCorrection = request.usesLanguageCorrection
                    result.recognition = try await HanlinAppleVisionService().execute(vision, input: .data(bytes))
                    try Task.checkCancellation(); try lease.requireActive()
                } else { result.frame = frame }
                return result
            }
            frameTask = task
            defer { frameTask = nil }
            var result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            result.status = snapshot()
            return result
        }
        // Native mutations are serialized across actor reentrancy. Status is
        // still available while the native stop/export completion is pending.
        while [.stop, .cancel].contains(request.operation), mutationID != nil {
            native.requestCancellation(discardRecording: request.operation == .cancel)
            frames.invalidate(sessionID: id)
            if let frameTask { frameTask.cancel() }
            await withCheckedContinuation { mutationWaiters.append($0) }
            guard self.ownerID == ownerID, let current = self.native, ObjectIdentifier(current) == ObjectIdentifier(native) else {
                throw HanlinScreenCaptureRequest.invalid("session_owner_changed_while_waiting_for_stop")
            }
        }
        guard mutationID == nil else { throw HanlinScreenCaptureRequest.invalid("native_transition_in_progress") }
        let mutation = UUID(); mutationID = mutation
        defer {
            if mutationID == mutation {
                mutationID = nil; let waiters = mutationWaiters; mutationWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
        }
        var result = HanlinScreenCaptureResult(operation: request.operation, status: snapshot())
        switch request.operation {
        case .stop, .cancel:
            frames.invalidate(sessionID: id)
            if let frameTask { frameTask.cancel(); _ = await frameTask.result }
            result.recording = try await native.stop(cancelled: request.operation == .cancel)
        case .startRecording: try native.startRecording(request, outputURL: outputURL!)
        case .stopRecording: result.recording = try await native.stopRecording()
        case .startBuffering: try native.startBuffering()
        case .stopBuffering: try await native.stopBuffering()
        case .exportClip: result.recording = try await native.exportClip(duration: request.durationSeconds!, outputURL: outputURL!)
        default: throw HanlinScreenCaptureRequest.invalid("inapplicable_operation")
        }
        result.status = snapshot(); return result
    }

    /// The host calls this when its window/workspace/agent owner is disposed.
    /// Selection cancellation remains owned until the system picker acknowledges
    /// cancellation or returns a selection, which is discarded without starting.
    public func cancel(ownerID: String) async throws -> HanlinScreenCaptureResult {
        guard self.ownerID == ownerID, let id = native?.state.sessionID else {
            throw HanlinScreenCaptureRequest.invalid("owner_has_no_session")
        }
        return try await execute(.init(operation: .cancel, sessionID: id), ownerID: ownerID)
    }

    private func snapshot() -> HanlinScreenCaptureStatus {
        var value = native?.state ?? .init(); value.frames = frames.statistics(); return value
    }
    static func requireForegroundApplication() throws {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        guard Bundle.main.bundleURL.pathExtension != "appex", UIApplication.shared.applicationState == .active else {
            throw HanlinScreenCaptureRequest.invalid("foreground_main_application_required")
        }
        #else
        throw HanlinScreenCaptureRequest.invalid("ios_main_application_required")
        #endif
    }
    static func requireUsageDescription(_ key: String) throws {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinScreenCaptureRequest.invalid("host_usage_description_required:" + key)
        }
    }
    static func capabilities() -> HanlinScreenCaptureCapabilities {
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        var value = HanlinScreenCaptureCapabilities(screenCaptureKitCompiled: false, screenCaptureKitAvailable: false,
            replayKitAvailable: false, simulator: simulator, preferredBackend: .screenCaptureKit,
            recordingTypeIdentifiers: [], recordingVideoCodecs: [], maximumNativeClipSeconds: nil,
            backgroundModes: Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? [],
            limitations: ["Capture requires explicit native system consent and a foreground main application.",
                "No raw audio or continuous screen stream is sent to a model. Frame/OCR operations are local and explicitly requested.",
                "ReplayKit fallback is explicit, foreground own-application video frames only; recording and native rolling clips require ScreenCaptureKit.",
                "Physical-device picker, protected content, interruptions, background modes, and recording require host/device verification."])
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ScreenCaptureKit)
        HanlinAppleScreenCaptureKitSession.populateCapabilities(&value)
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ReplayKit)
        value.replayKitAvailable = !simulator && HanlinAppleReplayKitCaptureSession.isAvailable
        #endif
        return value
    }
    private static func replayKitSession(id: UUID, request: HanlinScreenCaptureRequest,
                                         frames: HanlinAppleScreenFrameBuffer, available: Bool) throws -> any HanlinAppleScreenNativeSession {
        guard available else { throw HanlinScreenCaptureRequest.invalid("explicit_replaykit_fallback_unavailable") }
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ReplayKit)
        return HanlinAppleReplayKitCaptureSession(id: id, request: request, frames: frames)
        #else
        throw HanlinScreenCaptureRequest.invalid("replaykit_not_present_on_this_platform")
        #endif
    }
}
#endif
