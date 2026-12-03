import Foundation
#if canImport(Photos)
@preconcurrency import Photos
import ImageIO
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
private typealias HanlinPhotosNativeImage = NSImage
#else
import UIKit
private typealias HanlinPhotosNativeImage = UIImage
#endif

extension HanlinApplePhotosService {
    /// A cancellable native image request. Rendered JPEG/PNG contains normalized
    /// pixels only; image_data returns PhotoKit's real bytes and orientation.
    @concurrent
    public func image(assetID: String, options specification: HanlinPhotosImageOptions = .init(),
                      nativeData: Bool = false,
                      progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosArtifact {
        try Task.checkCancellation(); try HanlinPhotosValidation.identifier(assetID)
        try specification.validate(imageData: nativeData); try Self.requireAuthorization(.readWrite)
        let asset = try Self.asset(assetID)
        // PHImageManager may deliver a different encoding even for .original.
        // Use the revision-checked resource stream when the original still is
        // unambiguous. Keep PhotoKit's selection for RAW pairs and HDR requests.
        if nativeData, specification.version == .original, specification.preferHDR != true,
           asset.mediaType == .image {
            let originals = Self.resourceValues(for: asset).filter {
                $0.reference.type == PHAssetResourceType.photo.rawValue ||
                    $0.reference.type == PHAssetResourceType.alternatePhoto.rawValue
            }
            if originals.count == 1, let original = originals.first,
               original.reference.type == PHAssetResourceType.photo.rawValue {
                let data = try await resourceBytes(original.reference,
                    networkAccessAllowed: specification.networkAccessAllowed ?? false) { event in
                        progress?(.init(operation: "image_data", assetID: assetID,
                            fractionCompleted: event.fractionCompleted, bytesReceived: event.bytesReceived))
                    }
                let source = CGImageSourceCreateWithData(data as CFData, nil)
                let properties = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
                let uti = original.reference.contentType
                return .init(assetID: assetID, filename: nil, contentType: uti,
                    mimeType: UTType(uti)?.preferredMIMEType, dataBase64: data.base64EncodedString(),
                    byteCount: data.count, pixelWidth: properties?[kCGImagePropertyPixelWidth] as? Int ?? original.pixelWidth,
                    pixelHeight: properties?[kCGImagePropertyPixelHeight] as? Int ?? original.pixelHeight,
                    orientation: properties?[kCGImagePropertyOrientation] as? UInt32 ?? CGImagePropertyOrientation.up.rawValue,
                    metadataStripped: false)
            }
        }
        let manager = PHImageManager.default()
        let pending = HanlinPhotosPending<HanlinPhotosArtifact>()
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = specification.networkAccessAllowed ?? false
        options.deliveryMode = .highQualityFormat; options.resizeMode = .exact
        options.version = Self.imageVersion(specification.version ?? .current)
        options.preferHDR = specification.preferHDR ?? false
        if let headroom = specification.targetHDRHeadroom { options.targetHDRHeadroom = headroom }
        if let crop = specification.crop {
            options.normalizedCropRect = CGRect(x: crop.x, y: crop.y, width: crop.width, height: crop.height)
        }
        options.progressHandler = { fraction, _, stop, _ in
            if pending.isFinished { stop.pointee = true; return }
            progress?(.init(operation: nativeData ? "image_data" : "image", assetID: assetID, fractionCompleted: fraction))
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending.install(continuation)
                if pending.isFinished { return }
                let requestID: PHImageRequestID
                if nativeData {
                    requestID = manager.requestImageDataAndOrientation(for: asset, options: options) { data, uti, orientation, info in
                        if let error = Self.imageError(info) { pending.finish(.failure(error)); return }
                        guard let data, !data.isEmpty, let uti else {
                            pending.finish(.failure(HanlinApplePhotosError.unavailable(
                                (info?[PHImageResultIsInCloudKey] as? Bool) == true ? "resource_requires_icloud_download" : "native_image_data_missing")))
                            return
                        }
                        let source = CGImageSourceCreateWithData(data as CFData, nil)
                        let properties = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
                        pending.finish(.success(.init(assetID: assetID, filename: nil, contentType: uti,
                            mimeType: UTType(uti)?.preferredMIMEType, dataBase64: data.base64EncodedString(), byteCount: data.count,
                            pixelWidth: properties?[kCGImagePropertyPixelWidth] as? Int,
                            pixelHeight: properties?[kCGImagePropertyPixelHeight] as? Int,
                            orientation: orientation.rawValue, metadataStripped: false)))
                    }
                } else {
                    let size = specification.width.map { CGSize(width: CGFloat($0), height: CGFloat(specification.height!)) } ?? PHImageManagerMaximumSize
                    requestID = manager.requestImage(for: asset, targetSize: size,
                        contentMode: specification.contentMode == .aspectFill ? .aspectFill : .aspectFit, options: options) { image, info in
                        if let error = Self.imageError(info) { pending.finish(.failure(error)); return }
                        if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                        guard !pending.isFinished else { return }
                        guard let image else {
                            pending.finish(.failure(HanlinApplePhotosError.unavailable(
                                (info?[PHImageResultIsInCloudKey] as? Bool) == true ? "resource_requires_icloud_download" : "native_image_missing")))
                            return
                        }
                        do { pending.finish(.success(try Self.encodeImage(image, assetID: assetID, options: specification))) }
                        catch { pending.finish(.failure(error)) }
                    }
                }
                pending.installNativeCancellation { manager.cancelImageRequest(requestID) }
            }
        } onCancel: { pending.cancel() }
    }

    /// Streams original bytes without materializing a video or RAW file in
    /// memory. The caller supplies an already-authorized artifact sink. This
    /// helper does not accept paths, create grants or replace host storage.
    @concurrent
    @discardableResult
    public func streamResource(_ reference: HanlinPhotosResourceReference,
                               networkAccessAllowed: Bool = false,
                               progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil,
                               receive: @escaping @Sendable (Data) throws -> Void) async throws -> Int {
        var request = HanlinPhotosOperationRequest(operation: .readResource)
        request.resource = reference; request.networkAccessAllowed = networkAccessAllowed
        try request.validate(); try Task.checkCancellation(); try Self.requireAuthorization(.readWrite)
        let resource = try Self.resolveResource(reference)
        let manager = PHAssetResourceManager.default()
        let pending = HanlinPhotosPending<Int>()
        let counter = HanlinPhotosByteCounter()
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = networkAccessAllowed
        options.progressHandler = { fraction in
            guard !pending.isFinished else { return }
            progress?(.init(operation: "read_resource", assetID: reference.assetID,
                fractionCompleted: fraction, bytesReceived: counter.value))
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending.install(continuation)
                if pending.isFinished { return }
                let requestID = manager.requestData(for: resource, options: options) { data in
                    guard !pending.isFinished else { return }
                    do {
                        // Apple's callback buffer lifetime is not guaranteed
                        // after return. Copy before handing it to a public sink.
                        let owned = data.withUnsafeBytes { Data($0) }
                        try receive(owned)
                        let count = try counter.add(owned.count)
                        progress?(.init(operation: "read_resource", assetID: reference.assetID, bytesReceived: count))
                    } catch { pending.abort(error) }
                } completionHandler: { error in
                    if let error { pending.finish(.failure(error)) }
                    else { pending.finish(.success(counter.value)) }
                }
                pending.installNativeCancellation { manager.cancelDataRequest(requestID) }
            }
        } onCancel: { pending.cancel() }
    }

    @concurrent
    public func resourceData(_ reference: HanlinPhotosResourceReference, networkAccessAllowed: Bool = false,
                             progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosArtifact {
        let data = try await resourceBytes(reference, networkAccessAllowed: networkAccessAllowed, progress: progress)
        return .init(assetID: reference.assetID, filename: reference.filename, contentType: reference.contentType,
            mimeType: UTType(reference.contentType)?.preferredMIMEType, dataBase64: data.base64EncodedString(),
            byteCount: data.count, pixelWidth: nil, pixelHeight: nil, orientation: nil, metadataStripped: false)
    }

    @concurrent
    private func resourceBytes(_ reference: HanlinPhotosResourceReference, networkAccessAllowed: Bool,
                               progress: (@Sendable (HanlinApplePhotosProgress) -> Void)?) async throws -> Data {
        let buffer = HanlinPhotosDataBuffer()
        try await streamResource(reference, networkAccessAllowed: networkAccessAllowed, progress: progress) {
            buffer.append($0)
        }
        try Task.checkCancellation()
        return buffer.data
    }

    private static func imageVersion(_ value: HanlinPhotosImageVersion) -> PHImageRequestOptionsVersion {
        switch value { case .current: .current; case .unadjusted: .unadjusted; case .original: .original }
    }
    private static func imageError(_ info: [AnyHashable: Any]?) -> Error? {
        if (info?[PHImageCancelledKey] as? Bool) == true { return CancellationError() }
        return info?[PHImageErrorKey] as? Error
    }
    private static func encodeImage(_ image: HanlinPhotosNativeImage, assetID: String,
                                    options: HanlinPhotosImageOptions) throws -> HanlinPhotosArtifact {
        let format = options.format ?? .jpeg
        #if os(macOS)
        var rect = CGRect(origin: .zero, size: image.size)
        guard let original = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            throw HanlinApplePhotosError.nativeFailure("image_has_no_native_pixels")
        }
        let scale = min(1, min(options.width.map { Double($0) / Double(original.width) } ?? 1,
                               options.height.map { Double($0) / Double(original.height) } ?? 1))
        let width = max(1, Int(floor(Double(original.width) * scale)))
        let height = max(1, Int(floor(Double(original.height) * scale)))
        guard let drawing = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw HanlinApplePhotosError.nativeFailure("image_pixel_allocation_failed")
        }
        drawing.interpolationQuality = .high
        if format == .jpeg { drawing.setFillColor(CGColor(gray: 1, alpha: 1)); drawing.fill(CGRect(x: 0, y: 0, width: width, height: height)) }
        drawing.draw(original, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let cg = drawing.makeImage() else { throw HanlinApplePhotosError.nativeFailure("image_render_failed") }
        #else
        let originalWidth = image.size.width * image.scale, originalHeight = image.size.height * image.scale
        guard originalWidth.isFinite, originalHeight.isFinite, originalWidth > 0, originalHeight > 0 else {
            throw HanlinApplePhotosError.nativeFailure("invalid_native_image_dimensions")
        }
        let scale = min(1, min(options.width.map { CGFloat($0) / originalWidth } ?? 1,
                               options.height.map { CGFloat($0) / originalHeight } ?? 1))
        let size = CGSize(width: max(1, floor(originalWidth * scale)), height: max(1, floor(originalHeight * scale)))
        let renderFormat = UIGraphicsImageRendererFormat(); renderFormat.scale = 1
        renderFormat.opaque = format == .jpeg; renderFormat.preferredRange = .standard
        let normalized = UIGraphicsImageRenderer(size: size, format: renderFormat).image { context in
            if format == .jpeg { UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size)) }
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cg = normalized.cgImage else { throw HanlinApplePhotosError.nativeFailure("image_render_failed") }
        #endif
        let type = format == .jpeg ? UTType.jpeg : .png
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw HanlinApplePhotosError.nativeFailure("image_encoder_unavailable")
        }
        let properties: [CFString: Any] = format == .jpeg ? [kCGImageDestinationLossyCompressionQuality: options.compressionQuality ?? 0.85] : [:]
        CGImageDestinationAddImage(destination, cg, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw HanlinApplePhotosError.nativeFailure("image_encoding_failed") }
        let bytes = data as Data
        return .init(assetID: assetID, filename: nil, contentType: type.identifier,
            mimeType: type.preferredMIMEType, dataBase64: bytes.base64EncodedString(), byteCount: bytes.count,
            pixelWidth: cg.width, pixelHeight: cg.height, orientation: 1, metadataStripped: true)
    }
}

/// Exactly-once continuation ownership handles cancellation before a request ID
/// exists, native synchronous completion and callbacks arriving after cancellation.
final class HanlinPhotosPending<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var terminal: Result<Value, Error>?
    private var nativeCancellation: (@Sendable () -> Void)?
    private var abortNative = false
    var isFinished: Bool { lock.withLock { terminal != nil } }
    func install(_ value: CheckedContinuation<Value, Error>) {
        let result = lock.withLock { () -> Result<Value, Error>? in
            if let terminal { return terminal }
            continuation = value; return nil
        }
        if let result { value.resume(with: result) }
    }
    func installNativeCancellation(_ action: @escaping @Sendable () -> Void) {
        let run = lock.withLock { () -> Bool in
            if abortNative { return true }
            if terminal == nil { nativeCancellation = action }
            return false
        }
        if run { action() }
    }
    func finish(_ result: Result<Value, Error>) {
        let target = lock.withLock { () -> CheckedContinuation<Value, Error>? in
            guard terminal == nil else { return nil }
            terminal = result; let value = continuation; continuation = nil; nativeCancellation = nil; return value
        }
        target?.resume(with: result)
    }
    func cancel() { abort(CancellationError()) }
    func abort(_ error: Error) {
        let state = lock.withLock { () -> (CheckedContinuation<Value, Error>?, (@Sendable () -> Void)?) in
            guard terminal == nil else { return (nil, nil) }
            abortNative = true; terminal = .failure(error)
            let value = continuation, action = nativeCancellation
            continuation = nil; nativeCancellation = nil
            return (value, action)
        }
        state.1?(); state.0?.resume(throwing: error)
    }
}
private final class HanlinPhotosByteCounter: @unchecked Sendable {
    private let lock = NSLock(); private var count = 0
    var value: Int { lock.withLock { count } }
    func add(_ amount: Int) throws -> Int {
        try lock.withLock {
            let value = count.addingReportingOverflow(amount)
            guard !value.overflow else { throw HanlinApplePhotosError.nativeFailure("byte_count_overflow") }
            count = value.partialValue; return count
        }
    }
}
private final class HanlinPhotosDataBuffer: @unchecked Sendable {
    private let lock = NSLock(); private var value = Data()
    var data: Data { lock.withLock { value } }
    func append(_ data: Data) { lock.withLock { value.append(data) } }
}
#endif
