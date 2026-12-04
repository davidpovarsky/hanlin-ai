#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ReplayKit)
import Foundation
import UIKit
@preconcurrency import ReplayKit
import CoreMedia
import ImageIO

/// Explicit fallback for foreground own-app video frames. ReplayKit's global
/// recorder cannot run its recording/clip modes alongside startCapture; those
/// modes are intentionally not advertised as this fallback's capabilities.
@MainActor
final class HanlinAppleReplayKitCaptureSession: HanlinAppleScreenNativeSession {
    static var isAvailable: Bool { RPScreenRecorder.shared().isAvailable }
    let id: UUID
    let frames: HanlinAppleScreenFrameBuffer
    var value: HanlinScreenCaptureStatus
    var recorder: RPScreenRecorder?
    var bridge: HanlinAppleReplayKitBridge?
    var previousDelegate: (any RPScreenRecorderDelegate)?
    var previousMicrophone = false
    var previousCamera = false
    var startTask: Task<Void, Never>?
    var stopTask: Task<Void, any Error>?
    var backgroundObserver: (any NSObjectProtocol)?
    var cancellationRequested = false
    var discardRequested = false
    var startedAt: TimeInterval?
    var endedAt: TimeInterval?
    init(id: UUID, request: HanlinScreenCaptureRequest, frames: HanlinAppleScreenFrameBuffer) {
        self.id = id; self.frames = frames
        value = .init(); value.sessionID = id; value.phase = .starting
        value.backend = .replayKit; value.source = .currentApplication
        value.warnings = ["Explicit ReplayKit fallback: native own-application video frames only. ScreenCaptureKit is preferred on iOS 27."]
    }
    var state: HanlinScreenCaptureStatus {
        var result = value
        if let startedAt { result.elapsedSeconds = max(0, (endedAt ?? ProcessInfo.processInfo.systemUptime) - startedAt) }
        return result
    }
    var isQuiescent: Bool { recorder == nil && startTask == nil && stopTask == nil && [.stopped, .cancelled, .failed].contains(value.phase) }
    func present() throws {
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable, !recorder.isRecording else { throw HanlinScreenCaptureRequest.invalid("replaykit_unavailable_or_already_owned") }
        self.recorder = recorder; previousDelegate = recorder.delegate
        previousMicrophone = recorder.isMicrophoneEnabled; previousCamera = recorder.isCameraEnabled
        recorder.isMicrophoneEnabled = false; recorder.isCameraEnabled = false
        let bridge = HanlinAppleReplayKitBridge(id: id, frames: frames) { [weak self] message in self?.nativeStopped(message) }
        self.bridge = bridge; recorder.delegate = bridge
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
            object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.requestCancellation(discardRecording: true)
                    do { _ = try await self.stop(cancelled: true) }
                    catch { self.value.lastError = String(describing: error) }
                }
            }
        startTask = Task { [self] in
            defer { startTask = nil }
            do {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    recorder.startCapture(handler: { buffer, type, error in bridge.receive(buffer, type: type, error: error) }) { error in
                        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                    }
                }
                startedAt = ProcessInfo.processInfo.systemUptime
                value.phase = cancellationRequested || Task.isCancelled ? .stopping : .capturing
            } catch {
                value.lastError = String(describing: error); frames.invalidate(sessionID: id)
                value.phase = cancellationRequested ? .stopping : .failed
                if !recorder.isRecording { restoreRecorder() }
            }
        }
    }
    func requestCancellation(discardRecording: Bool) {
        cancellationRequested = true; frames.invalidate(sessionID: id); startTask?.cancel()
        if discardRecording { discardRequested = true }
        if !isQuiescent { value.phase = .stopping }
    }
    func stop(cancelled: Bool) async throws -> HanlinScreenCaptureRecording? {
        requestCancellation(discardRecording: cancelled)
        if let stopTask { try await stopTask.value; return nil }
        let task = Task { try await self.performStop() }
        stopTask = task
        defer { stopTask = nil }
        try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        return nil
    }
    private func performStop() async throws {
        if let startTask { await startTask.value }
        if let recorder, recorder.isRecording {
            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    recorder.stopCapture { error in
                        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                    }
                }
            } catch {
                value.phase = .failed; value.lastError = String(describing: error)
                if !recorder.isRecording { restoreRecorder() }
                throw error
            }
        }
        endedAt = ProcessInfo.processInfo.systemUptime; restoreRecorder()
        value.phase = discardRequested ? .cancelled : .stopped
    }
    private func nativeStopped(_ message: String?) {
        frames.invalidate(sessionID: id); endedAt = ProcessInfo.processInfo.systemUptime
        value.phase = cancellationRequested ? .cancelled : .failed
        value.lastError = message ?? "native_replaykit_capture_ended"
        if recorder?.isRecording != true { restoreRecorder() }
    }
    private func restoreRecorder() {
        if let recorder, !recorder.isRecording {
            if recorder.delegate === bridge { recorder.delegate = previousDelegate }
            recorder.isMicrophoneEnabled = previousMicrophone; recorder.isCameraEnabled = previousCamera
            self.recorder = nil; previousDelegate = nil
        }
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver); self.backgroundObserver = nil }
    }
}

final class HanlinAppleReplayKitBridge: NSObject, RPScreenRecorderDelegate, @unchecked Sendable {
    let id: UUID
    let frames: HanlinAppleScreenFrameBuffer
    let stopped: @MainActor @Sendable (String?) -> Void
    init(id: UUID, frames: HanlinAppleScreenFrameBuffer, stopped: @escaping @MainActor @Sendable (String?) -> Void) {
        self.id = id; self.frames = frames; self.stopped = stopped
    }
    func receive(_ buffer: CMSampleBuffer, type: RPSampleBufferType, error: (any Error)?) {
        if let error {
            frames.invalidate(sessionID: id)
            let message = String(describing: error); Task { @MainActor in stopped(message) }; return
        }
        guard type == .video else { return }
        let raw = (CMGetAttachment(buffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber)?.uint32Value
        guard let raw, let orientation = CGImagePropertyOrientation(rawValue: raw) else {
            frames.receive(buffer, sessionID: id, complete: false, orientation: .up); return
        }
        frames.receive(buffer, sessionID: id, complete: true, orientation: orientation)
    }
    func screenRecorder(_ screenRecorder: RPScreenRecorder, didStopRecordingWith previewViewController: RPPreviewViewController?, error: (any Error)?) {
        frames.invalidate(sessionID: id)
        let message = error.map { String(describing: $0) }; Task { @MainActor in stopped(message) }
    }
    func screenRecorderDidChangeAvailability(_ screenRecorder: RPScreenRecorder) {
        if !screenRecorder.isAvailable {
            frames.invalidate(sessionID: id); Task { @MainActor in stopped("native_replaykit_became_unavailable") }
        }
    }
}
#endif
