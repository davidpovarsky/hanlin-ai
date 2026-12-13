import Foundation
#if canImport(CoreMedia) && canImport(CoreImage) && canImport(ImageIO) && canImport(Darwin)
import CoreMedia
import CoreVideo
import CoreImage
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

/// All mutable state is protected by one lock. The native callback replaces one
/// retained sample synchronously; it never creates a task per frame or queues
/// image encodes. At most one additional sample can be leased for rendering.
final class HanlinAppleScreenFrameBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var sessionID: UUID?
    private var interval: Double = 1
    private var pixelBudget: Int?
    private var lastAcceptedTime: TimeInterval?
    private var privacyGeneration: UInt64 = 0
    private var latest: Sample?
    private var leased: Sample?
    private var counters = HanlinScreenCaptureFrameStatistics()

    /// Use the native selected content's pixel dimensions by default instead of
    /// SCStreamConfiguration's implicit fixed-size default. Resizing is explicit.
    static func outputSize(nativeWidth: Double, nativeHeight: Double, scale: Double,
                           request: HanlinScreenCaptureRequest) throws -> (width: Int, height: Int) {
        guard nativeWidth.isFinite, nativeHeight.isFinite, scale.isFinite, nativeWidth > 0, nativeHeight > 0, scale > 0 else {
            throw HanlinScreenCaptureRequest.invalid("invalid_native_selection_geometry")
        }
        let width = request.width.map(Double.init) ?? (nativeWidth * scale).rounded(.up)
        let height = request.height.map(Double.init) ?? (nativeHeight * scale).rounded(.up)
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              width < Double(Int.max), height < Double(Int.max), width * height < Double(Int.max / 4) else {
            throw HanlinScreenCaptureRequest.invalid("invalid_native_output_dimensions")
        }
        if let budget = request.maximumPixelCount, width * height > Double(budget) {
            throw HanlinScreenCaptureRequest.invalid("native_selection_exceeds_requested_pixel_budget")
        }
        return (Int(width), Int(height))
    }

    /// CMSampleBuffer/its image buffer are retained and treated as immutable.
    /// ScreenCaptureKit cannot recycle an IOSurface until those references end.
    final class Sample: @unchecked Sendable {
        let buffer: CMSampleBuffer
        let orientation: CGImagePropertyOrientation
        let sequence: UInt64
        let bytes: Int
        init(_ buffer: CMSampleBuffer, orientation: CGImagePropertyOrientation, sequence: UInt64, bytes: Int) {
            self.buffer = buffer; self.orientation = orientation; self.sequence = sequence; self.bytes = bytes
        }
    }

    func begin(sessionID: UUID, interval: Double, maximumPixelCount: Int?) throws {
        try lock.withLock {
            guard self.sessionID == nil, leased == nil else { throw HanlinScreenCaptureRequest.invalid("frame_buffer_already_owned") }
            guard interval.isFinite, interval >= 0, maximumPixelCount.map({ $0 > 0 }) ?? true else {
                throw HanlinScreenCaptureRequest.invalid("invalid_frame_policy")
            }
            self.sessionID = sessionID; self.interval = interval; pixelBudget = maximumPixelCount
            latest = nil; lastAcceptedTime = nil; privacyGeneration &+= 1; counters = .init()
        }
    }

    /// `complete` comes from the native stream status; other transitions clear
    /// the old image so a blank/protected/stopped screen never exposes it again.
    func receive(_ buffer: CMSampleBuffer, sessionID: UUID, complete: Bool,
                 orientation: CGImagePropertyOrientation, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        lock.withLock {
            guard self.sessionID == sessionID else { return }
            guard complete else { clearPrivateFrame(); drop("native_frame_not_complete"); return }
            guard CMSampleBufferIsValid(buffer), CMSampleBufferDataIsReady(buffer),
                  let image = CMSampleBufferGetImageBuffer(buffer), now.isFinite else {
                clearPrivateFrame(); drop("invalid_native_frame"); return
            }
            let time = CMSampleBufferGetPresentationTimeStamp(buffer)
            guard time.isValid, time.isNumeric, time.timescale > 0 else { drop("invalid_native_timestamp"); return }
            let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
            let count = width.multipliedReportingOverflow(by: height)
            guard width > 0, height > 0, !count.overflow, pixelBudget.map({ count.partialValue <= $0 }) ?? true else {
                clearPrivateFrame(); drop("frame_exceeds_pixel_budget"); return
            }
            if let lastAcceptedTime, now >= lastAcceptedTime, now - lastAcceptedTime < interval {
                drop("sampling_interval"); return
            }
            counters.accepted &+= 1
            latest = Sample(buffer, orientation: orientation, sequence: counters.accepted, bytes: CVPixelBufferGetDataSize(image))
            lastAcceptedTime = now
            counters.latestPixelWidth = width; counters.latestPixelHeight = height
            counters.latestOrientation = Int(orientation.rawValue)
        }
    }

    /// An idle frame reports no change, unlike blank/suspended/protected output.
    func noteIdle(sessionID: UUID) {
        lock.withLock { if self.sessionID == sessionID { drop("native_frame_idle") } }
    }
    func invalidate(sessionID: UUID) {
        lock.withLock {
            guard self.sessionID == sessionID else { return }
            self.sessionID = nil; clearPrivateFrame(); lastAcceptedTime = nil
        }
    }
    func statistics() -> HanlinScreenCaptureFrameStatistics {
        lock.withLock {
            var result = counters
            result.retainedFrames = latest == nil ? 0 : 1
            result.retainedBytes = latest?.bytes ?? 0
            if let leased, leased !== latest { result.retainedFrames += 1; result.retainedBytes += leased.bytes }
            return result
        }
    }
    private func drop(_ reason: String) { counters.dropped &+= 1; counters.lastDropReason = reason }
    private func clearPrivateFrame() {
        latest = nil; privacyGeneration &+= 1
        counters.latestPixelWidth = nil; counters.latestPixelHeight = nil; counters.latestOrientation = nil
    }

    func lease(sessionID: UUID) throws -> Lease {
        try lock.withLock {
            guard self.sessionID == sessionID else { throw HanlinScreenCaptureRequest.invalid("inactive_frame_session") }
            guard leased == nil else { throw HanlinScreenCaptureRequest.invalid("frame_render_already_in_progress") }
            guard let latest else { throw HanlinScreenCaptureRequest.invalid("no_complete_frame_available") }
            leased = latest
            return Lease(sample: latest, sessionID: sessionID, generation: privacyGeneration, owner: self)
        }
    }
    private func requireActive(_ sessionID: UUID, generation: UInt64) throws {
        try lock.withLock {
            guard self.sessionID == sessionID, privacyGeneration == generation else {
                throw HanlinScreenCaptureRequest.invalid("frame_session_ended_or_became_private_before_publication")
            }
        }
    }
    private func release(_ sample: Sample) { lock.withLock { if leased === sample { leased = nil } } }

    /// Exactly one render owns this immutable native sample. Releasing the lease
    /// returns that slot even when the render throws or its owning task cancels.
    final class Lease: @unchecked Sendable {
        private let sample: Sample
        private let sessionID: UUID
        private let generation: UInt64
        private let owner: HanlinAppleScreenFrameBuffer
        init(sample: Sample, sessionID: UUID, generation: UInt64, owner: HanlinAppleScreenFrameBuffer) {
            self.sample = sample; self.sessionID = sessionID; self.generation = generation; self.owner = owner
        }
        deinit { owner.release(sample) }
        func requireActive() throws { try owner.requireActive(sessionID, generation: generation) }

        func render(outputURL: URL? = nil, previousSHA256: String? = nil) throws -> HanlinScreenCaptureFrame {
            try Task.checkCancellation(); try requireActive()
            guard let pixels = CMSampleBufferGetImageBuffer(sample.buffer) else {
                throw HanlinScreenCaptureRequest.invalid("native_image_buffer_unavailable")
            }
            let image = CIImage(cvPixelBuffer: pixels).oriented(sample.orientation)
            let normalized = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
            #if targetEnvironment(simulator)
            let context = CIContext(options: [.useSoftwareRenderer: true])
            #else
            let context = CIContext()
            #endif
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let rendered = context.createCGImage(normalized, from: normalized.extent.integral,
                                                       format: .RGBA8, colorSpace: colorSpace) else {
                throw HanlinScreenCaptureRequest.invalid("native_frame_render_failed")
            }
            try Task.checkCancellation(); try requireActive()
            let bytes = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
                throw HanlinScreenCaptureRequest.invalid("native_png_encoder_unavailable")
            }
            CGImageDestinationAddImage(destination, rendered, [kCGImagePropertyOrientation: 1] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw HanlinScreenCaptureRequest.invalid("native_frame_encoding_failed") }
            let data = bytes as Data
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            var artifact = HanlinAppleImageArtifact(typeIdentifier: UTType.png.identifier, mimeType: UTType.png.preferredMIMEType,
                pixelWidth: rendered.width, pixelHeight: rendered.height, byteCount: data.count,
                colorSpaceName: colorSpace.name.map { $0 as String })
            if let outputURL {
                let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
                defer { output.cleanup() }
                let staged = output.fileURL(extension: "png"); try data.write(to: staged)
                try output.commit(staged) { try Task.checkCancellation(); try self.requireActive() }
                artifact.fileURL = outputURL.absoluteString
                // Never convert an acknowledged exclusive commit into cancellation.
            } else {
                try Task.checkCancellation(); try requireActive()
                artifact.dataBase64 = data.base64EncodedString()
            }
            let time = CMSampleBufferGetPresentationTimeStamp(sample.buffer)
            return .init(artifact: artifact, sequence: sample.sequence, presentationTimeValue: String(time.value),
                         presentationTimeScale: time.timescale, sourceOrientation: Int(sample.orientation.rawValue),
                         sha256: digest, changedFromPrevious: previousSHA256.map { $0 != digest })
        }
    }
}
#endif
