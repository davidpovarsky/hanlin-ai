import Foundation
#if canImport(AVFoundation) && canImport(UniformTypeIdentifiers) && canImport(CryptoKit)
import AVFoundation
import UniformTypeIdentifiers

/// Shared final-file inspection used by the actual ScreenCaptureKit writer and
/// its native package tests. Hashing reuses the existing AVFoundation media
/// service's bounded file reader, outside the main actor.
enum HanlinAppleScreenRecordingArtifact {
    static func inspect(at url: URL, destination: URL, typeIdentifier: String) async throws -> HanlinScreenCaptureRecording {
        let size = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard size.isRegularFile == true, let bytes = size.fileSize, bytes > 0 else {
            throw HanlinScreenCaptureRequest.invalid("native_recording_file_empty_or_missing")
        }
        let duration = try await AVURLAsset(url: url).load(.duration)
        guard duration.isValid, duration.isNumeric, duration.seconds.isFinite, duration.seconds >= 0 else {
            throw HanlinScreenCaptureRequest.invalid("native_recording_duration_invalid")
        }
        let task = Task.detached(priority: .utility) { try HanlinAppleMediaService.hashFile(url) }
        let fingerprint = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        guard fingerprint.count == UInt64(bytes) else {
            throw HanlinScreenCaptureRequest.invalid("native_recording_changed_before_publication")
        }
        return .init(fileURL: destination.absoluteString, typeIdentifier: typeIdentifier,
            mimeType: UTType(typeIdentifier)?.preferredMIMEType, byteCount: bytes,
            durationSeconds: duration.seconds, sha256: fingerprint.sha256)
    }
}
#endif

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ScreenCaptureKit)
@preconcurrency import ScreenCaptureKit

@MainActor
final class HanlinAppleScreenRecordingLease {
    let output: SCRecordingOutput
    let resource: HanlinAppleResourceOutput
    let stagedURL: URL
    let destinationURL: URL
    let typeIdentifier: String
    var discard = false
    var removalRequested = false
    var completion: Result<Void, any Error>?
    var waiters: [CheckedContinuation<Void, any Error>] = []
    var finishTask: Task<HanlinScreenCaptureRecording?, any Error>?
    init(output: SCRecordingOutput, resource: HanlinAppleResourceOutput, stagedURL: URL,
         destinationURL: URL, typeIdentifier: String) {
        self.output = output; self.resource = resource; self.stagedURL = stagedURL
        self.destinationURL = destinationURL; self.typeIdentifier = typeIdentifier
    }
    func complete(_ result: Result<Void, any Error>) {
        guard completion == nil else { return }
        completion = result; let current = waiters; waiters.removeAll()
        current.forEach { $0.resume(with: result) }
    }
    func wait() async throws {
        if let completion { try completion.get(); return }
        try await withCheckedThrowingContinuation { waiters.append($0) }
    }
}

extension HanlinAppleScreenCaptureKitSession {
    func startRecording(_ request: HanlinScreenCaptureRequest, outputURL: URL) throws {
        try requireCapturing()
        guard recording == nil, let stream, let bridge else { throw HanlinScreenCaptureRequest.invalid("native_recording_already_owned") }
        let configuration = SCRecordingOutputConfiguration()
        if let type = request.typeIdentifier {
            guard configuration.availableOutputFileTypes.contains(.init(rawValue: type)) else {
                throw HanlinScreenCaptureRequest.invalid("unsupported_native_recording_file_type")
            }
            configuration.outputFileType = .init(rawValue: type)
        }
        if let codec = request.videoCodec {
            guard configuration.availableVideoCodecTypes.contains(.init(rawValue: codec)) else {
                throw HanlinScreenCaptureRequest.invalid("unsupported_native_recording_codec")
            }
            configuration.videoCodecType = .init(rawValue: codec)
        }
        configuration.mixesAudioWithMicrophone = request.mixesAudioWithMicrophone ?? true
        let type = configuration.outputFileType.rawValue
        let resource = try HanlinAppleResourceOutput(newFileURL: outputURL)
        let staged = resource.fileURL(extension: UTType(type)?.preferredFilenameExtension)
        configuration.outputURL = staged
        let output = SCRecordingOutput(configuration: configuration, delegate: bridge)
        let lease = HanlinAppleScreenRecordingLease(output: output, resource: resource, stagedURL: staged,
            destinationURL: outputURL, typeIdentifier: type)
        recording = lease; value.recording = .starting
        do { try stream.addRecordingOutput(output) }
        catch { recording = nil; value.recording = .failed; resource.cleanup(); throw error }
    }

    func recordingEvent(_ identifier: ObjectIdentifier, event: String, error: String?) {
        guard let recording, ObjectIdentifier(recording.output) == identifier else { return }
        switch event {
        case "started": if !recording.removalRequested { value.recording = .active }
        case "finished":
            value.recording = .stopping; recording.complete(.success(()))
        case "failed":
            value.recording = .failed; value.lastError = error
            recording.complete(.failure(HanlinScreenCaptureRequest.invalid("native_recording_failed:" + (error ?? "unknown"))))
        default: break
        }
    }

    func stopRecording() async throws -> HanlinScreenCaptureRecording? { try await finishRecording(discard: false) }

    func finishRecording(discard: Bool) async throws -> HanlinScreenCaptureRecording? {
        guard let lease = recording else { return nil }
        if discard { lease.discard = true }
        let task: Task<HanlinScreenCaptureRecording?, any Error>
        if let existing = lease.finishTask { task = existing }
        else {
            task = Task { [self] in
                // Cancellation cannot delete a file the native writer still
                // owns. Always join its terminal delegate before cleanup.
                defer {
                    if lease.completion != nil {
                        if self.recording === lease { self.recording = nil; self.value.recording = .inactive }
                        lease.resource.cleanup()
                    } else {
                        // removeRecordingOutput may fail while the native writer
                        // remains live. Keep its staging lease and allow retry.
                        lease.finishTask = nil; self.value.recording = .failed
                    }
                }
                if !lease.removalRequested, lease.completion == nil {
                    guard let stream else {
                        // The native stream ended; its recording delegate is
                        // still authoritative for finalizing the pending file.
                        try await lease.wait()
                        return try await self.publishRecording(lease)
                    }
                    try stream.removeRecordingOutput(lease.output)
                    lease.removalRequested = true; self.value.recording = .stopping
                }
                try await lease.wait()
                return try await self.publishRecording(lease)
            }
            lease.finishTask = task
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func publishRecording(_ lease: HanlinAppleScreenRecordingLease) async throws -> HanlinScreenCaptureRecording? {
        if lease.discard { return nil }
        try Task.checkCancellation()
        let artifact = try await HanlinAppleScreenRecordingArtifact.inspect(at: lease.stagedURL, destination: lease.destinationURL,
                                                       typeIdentifier: lease.typeIdentifier)
        if lease.discard { return nil }
        try lease.resource.commit(lease.stagedURL) {
            try Task.checkCancellation()
            guard !lease.discard else { throw CancellationError() }
        }
        return artifact // Acknowledged exclusive commit is authoritative.
    }

    func startBuffering() throws {
        try requireCapturing()
        guard clip == nil, let stream, let bridge else { throw HanlinScreenCaptureRequest.invalid("native_clip_buffer_already_owned") }
        let output = SCClipBufferingOutput(delegate: bridge)
        clip = output; value.buffering = .starting
        do { try stream.addClipBufferingOutput(output) }
        catch { clip = nil; value.buffering = .failed; throw error }
    }
    func clipEvent(_ identifier: ObjectIdentifier, event: String, error: String?) {
        guard let clip, ObjectIdentifier(clip) == identifier else { return }
        switch event {
        case "started": if value.buffering == .starting { value.buffering = .active }
        case "failed":
            value.buffering = .failed; value.lastError = error; clipExportTask?.cancel()
        case "stopped": self.clip = nil; value.buffering = .inactive
        default: break
        }
    }
    func stopBuffering() async throws {
        if let clipExportTask { clipExportTask.cancel(); _ = await clipExportTask.result }
        guard let clip else { value.buffering = .inactive; return }
        if let stream { try stream.removeClipBufferingOutput(clip) }
        // Removal stops future buffering. Export callbacks have already joined,
        // so no staged file or native output is abandoned while still in use.
        self.clip = nil; value.buffering = .inactive
    }
    func exportClip(duration: Double, outputURL: URL) async throws -> HanlinScreenCaptureRecording {
        try requireCapturing()
        guard value.buffering == .active, let clip, clipExportTask == nil else {
            throw HanlinScreenCaptureRequest.invalid("native_clip_buffer_not_ready_or_export_in_progress")
        }
        guard duration.isFinite, duration > 0, duration <= 15 else { throw HanlinScreenCaptureRequest.invalid("native_clip_duration_out_of_range") }
        let task = Task { [self] in
            let resource = try HanlinAppleResourceOutput(newFileURL: outputURL)
            defer { resource.cleanup() }
            let staged = resource.fileURL(extension: "mp4")
            // The system export can overwrite its destination. It only receives
            // our private staging URL, never the user's authorized final URL.
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                clip.exportClip(to: staged, duration: duration) { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            }
            try Task.checkCancellation(); try self.requireCapturing()
            let artifact = try await HanlinAppleScreenRecordingArtifact.inspect(at: staged, destination: outputURL, typeIdentifier: AVFileType.mp4.rawValue)
            try resource.commit(staged) { try Task.checkCancellation(); try self.requireCapturing() }
            return artifact
        }
        clipExportTask = task
        defer { clipExportTask = nil }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
}
#endif
