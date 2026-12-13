import Foundation
#if canImport(ShazamKit) && canImport(AVFoundation)
@preconcurrency import ShazamKit
@preconcurrency import AVFoundation
#endif

/// One native ShazamKit implementation. Audio comes only from a host-authorized
/// resource; this service never starts a microphone or a recording session.
public struct HanlinAppleShazamService: Sendable {
    public init() {}

    @concurrent
    public func execute(_ request: HanlinShazamRequest,
                        input: HanlinAppleResourceInput? = nil) async throws -> HanlinShazamResult {
        try await execute(request, input: input, inputBudget: .standard)
    }

    @concurrent
    public func execute(_ request: HanlinShazamRequest,
                        input: HanlinAppleResourceInput? = nil,
                        inputBudget: HanlinAppleMediaInputBudget) async throws -> HanlinShazamResult {
        try Task.checkCancellation()
        let reservedInline = try request.validatedNonAudioAdmission(
            externalAudioProvided: input != nil, inputBudget: inputBudget)
        #if canImport(ShazamKit) && canImport(AVFoundation)
        var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        var result = HanlinShazamResult(operation: request.operation)
        switch request.operation {
        case .generateSignature, .matchAudio:
            let original: HanlinAppleResourceInput
            if let input { original = input }
            else if let bytes = request.audioBase64 {
                original = .data(try HanlinShazamRequest.bytes(bytes, name: "audio", admission: reservedInline))
            }
            else { throw HanlinShazamRequest.invalid("audio_required") }
            let kind: HanlinAppleMediaInputAdmission.SourceKind
            switch original { case .data: kind = .inline; case .fileURL: kind = .file }
            let snapshot = try HanlinAppleResourceAccess.fileSnapshot(original,
                maximumByteCount: reservedInline.maximumNextReadByteCount(for: kind),
                checkCancellation: { try Task.checkCancellation() })
            // Native async signature generation has no public cancel method.
            // Keep its snapshot alive until Apple finishes, then honor cancellation.
            defer { snapshot.cleanup() }
            guard case .fileURL(let url) = snapshot.input else { throw HanlinShazamRequest.invalid("file_snapshot_required") }
            let byteCount = try Self.snapshotByteCount(url)
            try reservedInline.validateByteCount(byteCount, kind: kind)
            try admission.recordByteCount(byteCount, kind: kind)
            let asset = HanlinAppleMediaService.nativeAsset(url: url, preciseTiming: true,
                mimeType: try HanlinAppleMediaService.snapshotMIMEType(url, original: original))
            if try await asset.load(.hasProtectedContent) { throw HanlinAppleShazamError.protectedContent }
            try Task.checkCancellation()
            let signature = try await SHSignatureGenerator.signature(from: asset)
            try Task.checkCancellation()
            result.signature = try Self.signatureValue(signature)
            if request.operation == .matchAudio {
                result.match = try await Self.match(signature, request: request, admission: admission)
            }
        case .signatureInfo:
            result.signature = try Self.signatureValue(try Self.signature(request, admission: &admission))
        case .sliceSignature:
            let signature = try Self.signature(request, admission: &admission)
            guard let start = request.startSeconds, let duration = request.durationSeconds else { throw HanlinShazamRequest.invalid("slice_range_required") }
            let slices = try signature.slices(from: start, duration: duration, stride: request.strideSeconds)
            for try await slice in slices {
                try Task.checkCancellation()
                result.slices.append(try Self.signatureValue(slice))
                if let maximum = request.maximumSlices, result.slices.count >= maximum { break }
            }
        case .catalogInfo:
            guard let source = request.catalog else { throw HanlinShazamRequest.invalid("explicit_catalog_required") }
            result.catalogInfo = Self.catalogInfo(try Self.nativeCatalog(request, admission: &admission), source: source)
        case .createCatalog:
            let catalog = SHCustomCatalog()
            for reference in request.references ?? [] {
                try Task.checkCancellation()
                let bytes = try HanlinShazamRequest.bytes(reference.signatureBase64,
                    name: "reference_signature", admission: admission)
                try admission.recordByteCount(bytes.count, kind: .inline)
                let signature = try SHSignature(dataRepresentation: bytes)
                var properties: [SHMediaItemProperty: Any] = [Self.customID: reference.identifier]
                if let title = reference.title { properties[.title] = title }
                if let subtitle = reference.subtitle { properties[.subtitle] = subtitle }
                if let artist = reference.artist { properties[.artist] = artist }
                try catalog.addReferenceSignature(signature, representing: [SHMediaItem(properties: properties)])
            }
            try Task.checkCancellation()
            result.customCatalogBase64 = catalog.dataRepresentation.base64EncodedString()
            result.catalogInfo = Self.catalogInfo(catalog, source: .custom)
        case .matchSignature:
            let signature = try Self.signature(request, admission: &admission)
            result.match = try await Self.match(signature, request: request, admission: admission)
        }
        try Task.checkCancellation()
        return result
        #else
        throw HanlinAppleShazamError.frameworkUnavailable
        #endif
    }
}

#if canImport(ShazamKit) && canImport(AVFoundation)
extension HanlinAppleShazamService {
    static var customID: SHMediaItemProperty { SHMediaItemProperty("com.hanlin.referenceIdentifier") }

    static func signature(_ request: HanlinShazamRequest) throws -> SHSignature {
        var admission = try HanlinAppleMediaInputAdmission(budget: .standard)
        return try signature(request, admission: &admission)
    }

    static func signature(_ request: HanlinShazamRequest,
                          admission: inout HanlinAppleMediaInputAdmission) throws -> SHSignature {
        guard let bytes = request.signatureBase64 else { throw HanlinShazamRequest.invalid("signature_required") }
        let data = try HanlinShazamRequest.bytes(bytes, name: "signature", admission: admission)
        try admission.recordByteCount(data.count, kind: .inline)
        return try SHSignature(dataRepresentation: data)
    }

    static func signatureValue(_ signature: SHSignature) throws -> HanlinShazamSignature {
        guard signature.duration.isFinite, signature.duration >= 0, !signature.dataRepresentation.isEmpty else {
            throw HanlinAppleShazamError.invalidNativeSignature
        }
        return .init(dataBase64: signature.dataRepresentation.base64EncodedString(), durationSeconds: signature.duration)
    }

    static func nativeCatalog(_ request: HanlinShazamRequest) throws -> SHCatalog {
        var admission = try HanlinAppleMediaInputAdmission(budget: .standard)
        return try nativeCatalog(request, admission: &admission)
    }

    static func nativeCatalog(_ request: HanlinShazamRequest,
                              admission: inout HanlinAppleMediaInputAdmission) throws -> SHCatalog {
        guard let source = request.catalog else { throw HanlinShazamRequest.invalid("explicit_catalog_required") }
        switch source {
        case .shazam: return SHSession().catalog
        case .custom:
            guard let bytes = request.customCatalogBase64 else { throw HanlinShazamRequest.invalid("custom_catalog_required") }
            let data = try HanlinShazamRequest.bytes(bytes, name: "custom_catalog", admission: admission)
            try admission.recordByteCount(data.count, kind: .inline)
            return try SHCustomCatalog(dataRepresentation: data)
        }
    }

    static func catalogInfo(_ catalog: SHCatalog, source: HanlinShazamCatalogSource) -> HanlinShazamCatalogInfo {
        .init(source: source, minimumQueryDurationSeconds: catalog.minimumQuerySignatureDuration,
              maximumQueryDurationSeconds: catalog.maximumQuerySignatureDuration)
    }

    static func mediaItem(_ item: SHMatchedMediaItem) -> HanlinShazamMediaItem {
        .init(customIdentifier: item[customID] as? String, shazamID: item.shazamID,
              appleMusicID: item.appleMusicID, title: item.title, subtitle: item.subtitle,
              artist: item.artist, genres: item.genres, isrc: item.isrc, explicitContent: item.explicitContent,
              webURL: item.webURL?.absoluteString, appleMusicURL: item.appleMusicURL?.absoluteString,
              artworkURL: item.artworkURL?.absoluteString, videoURL: item.videoURL?.absoluteString,
              matchOffsetSeconds: item.matchOffset,
              predictedCurrentMatchOffsetSeconds: item.predictedCurrentMatchOffset,
              frequencySkew: item.frequencySkew, confidence: item.confidence)
    }

    private static func snapshotByteCount(_ url: URL) throws -> Int {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let count = Int(exactly: try file.seekToEnd()) else {
            throw HanlinMediaRequest.invalid("snapshot_byte_count_overflow")
        }
        return count
    }

    private static func match(_ signature: SHSignature, request: HanlinShazamRequest,
                              admission: HanlinAppleMediaInputAdmission) async throws -> HanlinShazamMatch {
        let operation = await HanlinShazamMatchOperation()
        return try await withTaskCancellationHandler {
            try await operation.run(signature: signature, request: request, admission: admission)
        } onCancel: {
            Task { @MainActor in operation.cancel() }
        }
    }
}

/// SHSession has no public cancel method for supplied signatures. A per-call
/// delegate is therefore used instead of its uncancellable async convenience:
/// cancellation/deadline removes the delegate, releases the session, and resumes
/// the caller exactly once. This does not claim that a submitted server request
/// can be recalled. No global queue, audio capture or persistent session exists.
@MainActor
private final class HanlinShazamMatchOperation: NSObject, SHSessionDelegate {
    private var session: SHSession?
    private var continuation: CheckedContinuation<HanlinShazamMatch, any Error>?
    private var deadline: Task<Void, Never>?
    private var finished = false
    private var info: HanlinShazamCatalogInfo?

    func run(signature: SHSignature, request: HanlinShazamRequest,
             admission: HanlinAppleMediaInputAdmission) async throws -> HanlinShazamMatch {
        try Task.checkCancellation()
        var admission = admission
        let catalog = try HanlinAppleShazamService.nativeCatalog(request, admission: &admission)
        guard let source = request.catalog else { throw HanlinShazamRequest.invalid("explicit_catalog_required") }
        let info = HanlinAppleShazamService.catalogInfo(catalog, source: source)
        guard signature.duration.isFinite,
              signature.duration >= info.minimumQueryDurationSeconds,
              signature.duration <= info.maximumQueryDurationSeconds else {
            throw HanlinAppleShazamError.queryDurationOutOfRange(actual: signature.duration,
                minimum: info.minimumQueryDurationSeconds, maximum: info.maximumQueryDurationSeconds)
        }
        self.info = info
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            if finished || Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
            self.continuation = continuation
            let session = SHSession(catalog: catalog)
            self.session = session
            session.delegate = self
            if let seconds = request.timeoutSeconds {
                deadline = Task { [weak self] in
                    do {
                        try await Task.sleep(for: .seconds(seconds))
                        self?.finish(.failure(HanlinAppleShazamError.timedOut))
                    } catch { /* The native result or caller cancellation owns completion. */ }
                }
            }
            session.match(signature)
        }
    }

    func cancel() { finish(.failure(CancellationError())) }

    nonisolated func session(_ session: SHSession, didFind match: SHMatch) {
        let items = match.mediaItems.map(HanlinAppleShazamService.mediaItem)
        let duration = match.querySignature.duration
        Task { @MainActor [weak self] in
            guard let self, let info = self.info else { return }
            self.finish(.success(.init(status: "match", queryDurationSeconds: duration, catalog: info, items: items)))
        }
    }

    nonisolated func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: (any Error)?) {
        let duration = signature.duration
        Task { @MainActor [weak self] in
            guard let self, let info = self.info else { return }
            if let error { self.finish(.failure(error)) }
            else { self.finish(.success(.init(status: "no_match", queryDurationSeconds: duration, catalog: info, items: []))) }
        }
    }

    private func finish(_ result: Result<HanlinShazamMatch, any Error>) {
        guard !finished else { return }
        finished = true
        deadline?.cancel(); deadline = nil
        session?.delegate = nil; session = nil
        let continuation = continuation
        self.continuation = nil
        continuation?.resume(with: result)
    }
}
#endif
