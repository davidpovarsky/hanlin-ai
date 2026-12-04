#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ScreenCaptureKit)
import Foundation
import UIKit
@preconcurrency import ScreenCaptureKit
import CoreMedia
import ImageIO
import AVFoundation

/// The filter is immutable after the system picker supplies it. It is moved
/// once to the main actor; no native filter is constructed from client JSON.
final class HanlinAppleScreenSelection: @unchecked Sendable {
    let filter: SCContentFilter
    init(_ filter: SCContentFilter) { self.filter = filter }
}

@MainActor
final class HanlinAppleScreenCaptureKitSession: HanlinAppleScreenNativeSession {
    let id: UUID
    let request: HanlinScreenCaptureRequest
    let frames: HanlinAppleScreenFrameBuffer
    var value: HanlinScreenCaptureStatus
    var stream: SCStream?
    var bridge: HanlinAppleScreenCaptureBridge?
    var startTask: Task<Void, Never>?
    var stopTask: Task<HanlinScreenCaptureRecording?, any Error>?
    var recording: HanlinAppleScreenRecordingLease?
    var clip: SCClipBufferingOutput?
    var clipExportTask: Task<HanlinScreenCaptureRecording, Error>?
    var pickerPending = false
    var previousPickerConfiguration: SCContentSharingPickerConfiguration?
    var backgroundObserver: (any NSObjectProtocol)?
    var microphoneLease: HanlinScreenCaptureMicrophoneLease?
    let prepareBackgroundMicrophone: (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)?
    let sampleQueue = DispatchQueue(label: "Hanlin.Apple.ScreenCapture.samples", qos: .utility)
    var startedAt: TimeInterval?
    var endedAt: TimeInterval?
    var cancellationRequested = false
    var discardRequested = false

    init(id: UUID, request: HanlinScreenCaptureRequest, frames: HanlinAppleScreenFrameBuffer,
         prepareBackgroundMicrophone: (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)?) throws {
        self.id = id; self.request = request; self.frames = frames
        self.prepareBackgroundMicrophone = prepareBackgroundMicrophone
        try HanlinAppleScreenCaptureService.requireUsageDescription("NSScreenCaptureUsageDescription")
        if request.showsMicrophoneControl == true { try HanlinAppleScreenCaptureService.requireUsageDescription("NSMicrophoneUsageDescription") }
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        if request.allowsBackgroundCapture == true {
            guard modes.contains("screen-capture") else { throw HanlinScreenCaptureRequest.invalid("host_screen_capture_background_mode_required") }
            if request.showsMicrophoneControl == true {
                guard modes.contains("audio"), prepareBackgroundMicrophone != nil else {
                    throw HanlinScreenCaptureRequest.invalid("host_background_audio_mode_and_microphone_lease_required")
                }
            }
        }
        value = .init(); value.sessionID = id; value.phase = .selecting; value.backend = .screenCaptureKit
        value.source = request.source; value.capturesAudio = request.capturesAudio ?? false
        value.allowsBackgroundCapture = request.allowsBackgroundCapture ?? false
    }

    var state: HanlinScreenCaptureStatus {
        var result = value
        if let startedAt { result.elapsedSeconds = max(0, (endedAt ?? ProcessInfo.processInfo.systemUptime) - startedAt) }
        if let recording {
            let duration = recording.output.recordedDuration
            if duration.isValid, duration.isNumeric { result.recordingDurationSeconds = max(0, duration.seconds) }
            result.recordingBytes = recording.output.recordedFileSize
        }
        return result
    }
    var isQuiescent: Bool {
        !pickerPending && stream == nil && startTask == nil && stopTask == nil && recording == nil && clip == nil && clipExportTask == nil
            && [.stopped, .cancelled, .failed].contains(value.phase)
    }

    static func populateCapabilities(_ value: inout HanlinScreenCaptureCapabilities) {
        value.screenCaptureKitCompiled = true
        value.screenCaptureKitAvailable = !value.simulator && SCContentSharingPicker.shared.isAvailable
        let recording = SCRecordingOutputConfiguration()
        value.recordingTypeIdentifiers = recording.availableOutputFileTypes.map(\.rawValue).sorted()
        value.recordingVideoCodecs = recording.availableVideoCodecTypes.map(\.rawValue).sorted()
        value.maximumNativeClipSeconds = 15
    }

    func present() throws {
        let picker = SCContentSharingPicker.shared
        guard picker.isAvailable, !picker.isActive else { throw HanlinScreenCaptureRequest.invalid("system_picker_unavailable_or_already_owned") }
        bridge = HanlinAppleScreenCaptureBridge(id: id, frames: frames,
            selected: { [weak self] selection in self?.selected(selection.filter) },
            cancelled: { [weak self] in self?.pickerCancelled() },
            failed: { [weak self] error in self?.pickerFailed(error) },
            streamStopped: { [weak self] streamID, error in self?.streamStopped(streamID, error: error) },
            recordingEvent: { [weak self] outputID, event, error in self?.recordingEvent(outputID, event: event, error: error) },
            clipEvent: { [weak self] outputID, event, error in self?.clipEvent(outputID, event: event, error: error) })
        previousPickerConfiguration = picker.defaultConfiguration
        var configuration = SCContentSharingPickerConfiguration()
        configuration.showsMicrophoneControl = request.showsMicrophoneControl ?? false
        configuration.showsCameraControl = false
        picker.defaultConfiguration = configuration
        picker.add(bridge!); pickerPending = true; picker.isActive = true
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
            object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.value.allowsBackgroundCapture else { return }
                    self.requestCancellation(discardRecording: true)
                    do { _ = try await self.stop(cancelled: true) }
                    catch { self.value.lastError = String(describing: error) }
                }
            }
        if request.source == .currentApplication { picker.presentForCurrentApplication() }
        else { picker.present() }
    }

    private func selected(_ filter: SCContentFilter) {
        guard pickerPending else { return }
        pickerPending = false
        if cancellationRequested || value.phase == .cancellingSelection {
            finishPicker(); value.phase = .cancelled; frames.invalidate(sessionID: id); return
        }
        guard value.phase == .selecting, stream == nil, let bridge else { return }
        value.phase = .starting
        value.microphoneEnabled = filter.isMicrophoneEnabled
        startTask = Task { [weak self] in
            guard let self else { return }
            defer { self.startTask = nil }
            do {
                try Task.checkCancellation()
                if filter.isMicrophoneEnabled && self.value.allowsBackgroundCapture {
                    guard let prepare = self.prepareBackgroundMicrophone else {
                        throw HanlinScreenCaptureRequest.invalid("host_microphone_lease_required")
                    }
                    self.microphoneLease = try await prepare()
                    try Task.checkCancellation()
                }
                let configuration = SCStreamConfiguration()
                let size = try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: Double(filter.contentRect.width),
                    nativeHeight: Double(filter.contentRect.height), scale: Double(filter.pointPixelScale), request: self.request)
                configuration.width = size.width; configuration.height = size.height
                configuration.capturesAudio = self.request.capturesAudio ?? false
                configuration.captureDynamicRange = .SDR
                let stream = SCStream(filter: filter, configuration: configuration, delegate: bridge)
                self.stream = stream
                try stream.addStreamOutput(bridge, type: .screen, sampleHandlerQueue: self.sampleQueue)
                if configuration.capturesAudio { try stream.addStreamOutput(bridge, type: .audio, sampleHandlerQueue: self.sampleQueue) }
                if filter.isMicrophoneEnabled { try stream.addStreamOutput(bridge, type: .microphone, sampleHandlerQueue: self.sampleQueue) }
                try Task.checkCancellation()
                try await stream.startCapture()
                self.startedAt = ProcessInfo.processInfo.systemUptime
                if self.cancellationRequested || Task.isCancelled {
                    // The owning stop operation joins this start and then stops
                    // the actual native handle. It is never dropped mid-start.
                    self.value.phase = .stopping
                } else { self.value.phase = .capturing }
            } catch {
                self.value.lastError = String(describing: error)
                self.frames.invalidate(sessionID: self.id)
                if self.stream?.isCapturing != true { self.stream = nil }
                self.value.phase = self.cancellationRequested ? .stopping : .failed
                if self.stream == nil { await self.releaseMicrophone(); self.finishPicker() }
            }
        }
    }

    private func pickerCancelled() {
        guard pickerPending else { return }
        pickerPending = false; value.phase = .cancelled
        frames.invalidate(sessionID: id); finishPicker()
    }
    private func pickerFailed(_ error: String) {
        guard pickerPending else { return }
        pickerPending = false; value.phase = .failed; value.lastError = error
        frames.invalidate(sessionID: id); finishPicker()
    }
    private func streamStopped(_ nativeID: ObjectIdentifier, error: String) {
        guard let stream, ObjectIdentifier(stream) == nativeID else { return }
        frames.invalidate(sessionID: id); value.lastError = error
        value.phase = cancellationRequested ? .stopping : .failed
        endedAt = ProcessInfo.processInfo.systemUptime
        if !stream.isCapturing { self.stream = nil }
        clipExportTask?.cancel()
        // Recording finalization is delivered separately by its native output.
        // Retain that lease until stop/cancel consumes or discards the artifact.
        if self.stream == nil { clip = nil; value.buffering = .inactive; finishPicker() }
        Task { [weak self] in await self?.releaseMicrophone() }
    }

    func requestCancellation(discardRecording: Bool) {
        cancellationRequested = true; frames.invalidate(sessionID: id)
        if discardRecording { discardRequested = true; recording?.discard = true; recording?.finishTask?.cancel() }
        startTask?.cancel(); clipExportTask?.cancel()
        if pickerPending { value.phase = .cancellingSelection; SCContentSharingPicker.shared.isActive = false }
        else if !isQuiescent { value.phase = .stopping }
    }

    func stop(cancelled: Bool) async throws -> HanlinScreenCaptureRecording? {
        requestCancellation(discardRecording: cancelled)
        if pickerPending {
            // iOS has no public dismiss/cancel-picker API. Keep the ownership
            // until a native callback drains the pending selection; never reuse
            // this picker for another owner while its old callback is pending.
            value.warnings = ["System selection cancellation is pending; dismiss the native picker if it remains visible."]
            return nil
        }
        if let stopTask { return try await stopTask.value }
        let task = Task { try await self.performStop() }
        stopTask = task
        defer { stopTask = nil }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func performStop() async throws -> HanlinScreenCaptureRecording? {
        if let startTask { await startTask.value }
        if let clipExportTask { _ = await clipExportTask.result }
        var artifact: HanlinScreenCaptureRecording?
        var firstError: (any Error)?
        do { artifact = try await finishRecording(discard: discardRequested) } catch { firstError = error }
        do { try await stopBuffering() } catch { if firstError == nil { firstError = error } }
        if let stream {
            do { if stream.isCapturing { try await stream.stopCapture() }; self.stream = nil }
            catch { if firstError == nil { firstError = error }; if !stream.isCapturing { self.stream = nil } }
        }
        endedAt = ProcessInfo.processInfo.systemUptime
        if self.stream == nil {
            // The native stream and every pending clip export have joined. A
            // failed clip-removal callback cannot retain an inactive output or
            // make the next explicit session permanently unavailable.
            clip = nil; value.buffering = .inactive
            finishPicker(); await releaseMicrophone()
            value.phase = firstError == nil ? (discardRequested ? .cancelled : .stopped) : .failed
            if recording != nil {
                value.phase = .failed
                value.warnings = ["Native recording finalization remains owned. Retry Stop or Cancel to join its terminal callback."]
            }
        } else {
            value.phase = .failed
            value.warnings = ["Native stop did not finish. The stream remains owned; retry stop before beginning another session."]
        }
        if let firstError {
            value.lastError = String(describing: firstError)
            // finishRecording already exclusively committed this artifact. A
            // subsequent stream/clip stop failure cannot erase its receipt or
            // encourage the host to record/export it a second time.
            if artifact == nil { throw firstError }
        }
        return artifact
    }

    func requireCapturing() throws {
        guard !cancellationRequested, value.phase == .capturing, stream?.isCapturing == true else {
            throw HanlinScreenCaptureRequest.invalid("native_stream_not_capturing")
        }
    }
    private func releaseMicrophone() async {
        if let lease = microphoneLease { microphoneLease = nil; await lease.release() }
    }
    private func finishPicker() {
        guard !pickerPending else { return }
        let picker = SCContentSharingPicker.shared
        if let bridge { picker.remove(bridge) }
        picker.isActive = false
        if let configuration = previousPickerConfiguration { picker.defaultConfiguration = configuration; previousPickerConfiguration = nil }
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver); self.backgroundObserver = nil }
    }
}

/// All callback fields are immutable. Frames stay on the native sample queue;
/// only bounded lifecycle events hop to the main actor.
final class HanlinAppleScreenCaptureBridge: NSObject, SCContentSharingPickerObserver, SCStreamDelegate,
    SCStreamOutput, SCRecordingOutputDelegate, SCClipBufferingOutputDelegate, @unchecked Sendable {
    let id: UUID
    let frames: HanlinAppleScreenFrameBuffer
    let selected: @MainActor @Sendable (HanlinAppleScreenSelection) -> Void
    let cancelled: @MainActor @Sendable () -> Void
    let failed: @MainActor @Sendable (String) -> Void
    let streamStopped: @MainActor @Sendable (ObjectIdentifier, String) -> Void
    let recordingEvent: @MainActor @Sendable (ObjectIdentifier, String, String?) -> Void
    let clipEvent: @MainActor @Sendable (ObjectIdentifier, String, String?) -> Void
    init(id: UUID, frames: HanlinAppleScreenFrameBuffer,
         selected: @escaping @MainActor @Sendable (HanlinAppleScreenSelection) -> Void,
         cancelled: @escaping @MainActor @Sendable () -> Void,
         failed: @escaping @MainActor @Sendable (String) -> Void,
         streamStopped: @escaping @MainActor @Sendable (ObjectIdentifier, String) -> Void,
         recordingEvent: @escaping @MainActor @Sendable (ObjectIdentifier, String, String?) -> Void,
         clipEvent: @escaping @MainActor @Sendable (ObjectIdentifier, String, String?) -> Void) {
        self.id = id; self.frames = frames; self.selected = selected; self.cancelled = cancelled
        self.failed = failed; self.streamStopped = streamStopped; self.recordingEvent = recordingEvent; self.clipEvent = clipEvent
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in cancelled() }
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        guard stream == nil else { return }
        let selection = HanlinAppleScreenSelection(filter)
        Task { @MainActor in selected(selection) }
    }
    func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        let message = String(describing: error); Task { @MainActor in failed(message) }
    }
    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        let identifier = ObjectIdentifier(stream), message = String(describing: error)
        frames.invalidate(sessionID: id)
        Task { @MainActor in streamStopped(identifier, message) }
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return } // Audio remains in native outputs.
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let values = attachments.first, let raw = values[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else {
            frames.receive(buffer, sessionID: id, complete: false, orientation: .up); return
        }
        if status == .idle { frames.noteIdle(sessionID: id); return }
        guard let orientationRaw = values[.videoOrientation] as? UInt32,
              let orientation = CGImagePropertyOrientation(rawValue: orientationRaw) else {
            frames.receive(buffer, sessionID: id, complete: false, orientation: .up); return
        }
        frames.receive(buffer, sessionID: id, complete: status == .complete || status == .started, orientation: orientation)
    }
    func recordingOutputDidStartRecording(_ output: SCRecordingOutput) {
        let identifier = ObjectIdentifier(output); Task { @MainActor in recordingEvent(identifier, "started", nil) }
    }
    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: any Error) {
        let identifier = ObjectIdentifier(output), message = String(describing: error)
        Task { @MainActor in recordingEvent(identifier, "failed", message) }
    }
    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) {
        let identifier = ObjectIdentifier(output); Task { @MainActor in recordingEvent(identifier, "finished", nil) }
    }
    func clipBufferingOutputDidStartBuffering(_ output: SCClipBufferingOutput) {
        let identifier = ObjectIdentifier(output); Task { @MainActor in clipEvent(identifier, "started", nil) }
    }
    func clipBufferingOutput(_ output: SCClipBufferingOutput, didFailWithError error: any Error) {
        let identifier = ObjectIdentifier(output), message = String(describing: error)
        Task { @MainActor in clipEvent(identifier, "failed", message) }
    }
    func clipBufferingOutputDidStopBuffering(_ output: SCClipBufferingOutput) {
        let identifier = ObjectIdentifier(output); Task { @MainActor in clipEvent(identifier, "stopped", nil) }
    }
}
#endif
