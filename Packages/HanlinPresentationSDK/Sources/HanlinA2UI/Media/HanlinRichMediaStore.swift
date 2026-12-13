#if canImport(UIKit)
import Foundation
import Darwin
import ImageIO
import UniformTypeIdentifiers
import SwiftSoup

/// Bounded, on-demand retrieval for the custom gallery and source card. The
/// official A2UI Image/Video/Audio builders remain their original implementations.
public actor HanlinRichMediaStore {
    public static let shared = HanlinRichMediaStore()

    public struct ImageFile: Sendable {
        public let url: URL
        public let bytes: Int
        public let created: Date
    }

    // Internal ownership for the original SwiftUI consumers. The public file
    // value stays unchanged; copies of this reference retain the same lease.
    final class ImagePresentationLease: Sendable {
        let file: ImageFile
        private let releaseFile: @Sendable () -> Void

        init(file: ImageFile, releaseFile: @escaping @Sendable () -> Void) {
            self.file = file
            self.releaseFile = releaseFile
        }

        deinit { releaseFile() }
    }

    public struct LinkMetadata: Sendable {
        public let source: URL
        public let title: String
        /// Optional display metadata supplied by the fetched page, not verified publisher identity.
        public let siteName: String?
        public let summary: String
        public let thumbnail: URL?
        public let created: Date
    }

    public enum Failure: Error {
        case invalidSource, privateAddress, unavailable, responseTooLarge
        case unsupportedContent, imageTooLarge, busy
    }

    private enum Kind: Hashable, Sendable { case image, document }
    private struct Request: Hashable, Sendable { let url: URL; let kind: Kind }
    private enum Payload: Sendable {
        case image(ImageFile)
        case document(LinkMetadata)
    }
    private struct Pending: Sendable {
        let id: UUID
        let task: Task<Payload, any Error>
        var consumers: Set<UUID>
    }
    private struct ReceivedPayload: Sendable {
        let payload: Payload
        let imageLease: ImagePresentationLease?
    }
    private struct ImageEntry {
        let source: URL
        let file: ImageFile
        var requestID: UUID
        var leases: Set<UUID>
    }
    private var pending: [Request: Pending] = [:]
    // A cancelled last consumer retires Pending before uncooperative work can
    // drain. Keep that exact task charged to the same four-request capacity.
    private var loadingRequests: Set<UUID> = []
    // One physical-file ledger and its current source-URL index. Expired or
    // superseded files stay in this same budget while a consumer retains them.
    private var images: [URL: URL] = [:]
    private var imageEntries: [URL: ImageEntry] = [:]
    private var links: [URL: LinkMetadata] = [:]
    private let ttl: TimeInterval = 300
    private let maximumCacheBytes = 48 * 1024 * 1024
    private let maximumCacheEntries = 20
    private let directory: URL
    private let imageData: @Sendable (URL) async throws -> Data
    private let documentData: @Sendable (URL) async throws -> Data
    private let thumbnailData: @Sendable (Data) async throws -> Data
    private let metadataFromData: @Sendable (Data, URL) async throws -> LinkMetadata
    private let pendingConsumersDidChange: (@Sendable (URL, Bool, Int) -> Void)?
    private let imageClock: @Sendable () -> Date

    private init() {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "HanlinRichMedia", directoryHint: .isDirectory)
        imageData = { try await Self.fetch($0, kind: .image) }
        documentData = { try await Self.fetch($0, kind: .document) }
        thumbnailData = { try await Self.thumbnail($0) }
        metadataFromData = { try await Self.parseMetadata($0, source: $1) }
        pendingConsumersDidChange = nil
        imageClock = { Date() }
        // This actor is a singleton. A new process has no live preview lease from
        // its predecessor; remove only this feature's disposable cache.
        try? FileManager.default.removeItem(at: directory)
    }

    // Internal fixture seam: production keeps the original transport/decoder
    // above. Tests use a unique directory and synchronously observe admission,
    // then suspend those operations to exercise the real actor and file writes.
    init(cacheDirectory: URL,
         imageData: @escaping @Sendable (URL) async throws -> Data,
         documentData: @escaping @Sendable (URL) async throws -> Data,
         thumbnailData: @escaping @Sendable (Data) async throws -> Data,
         metadataFromData: (@Sendable (Data, URL) async throws -> LinkMetadata)? = nil,
         pendingConsumersDidChange: (@Sendable (URL, Bool, Int) -> Void)? = nil,
         imageClock: @escaping @Sendable () -> Date = { Date() }) {
        directory = cacheDirectory
        self.imageData = imageData
        self.documentData = documentData
        self.thumbnailData = thumbnailData
        self.metadataFromData = metadataFromData ?? { try await Self.parseMetadata($0, source: $1) }
        self.pendingConsumersDidChange = pendingConsumersDidChange
        self.imageClock = imageClock
    }

    public func image(for url: URL) async throws -> ImageFile {
        if let cached = cachedImage(for: url) { return cached }
        let received = try await payload(for: url, kind: .image)
        guard case .image(let result) = received.payload
        else { throw Failure.unavailable }
        return result
    }

    func imageForPresentation(for url: URL) async throws -> ImagePresentationLease {
        try Task.checkCancellation()
        if let cached = cachedImage(for: url) { return try retainImage(cached) }
        let received = try await payload(for: url, kind: .image, retainImageForPresentation: true)
        guard let lease = received.imageLease else { throw Failure.unavailable }
        return lease
    }

    public func metadata(for url: URL) async throws -> LinkMetadata {
        if let cached = links[url], Date().timeIntervalSince(cached.created) < ttl { return cached }
        let received = try await payload(for: url, kind: .document)
        guard case .document(let result) = received.payload
        else { throw Failure.unavailable }
        return result
    }

    private func payload(for url: URL, kind: Kind,
                         retainImageForPresentation: Bool = false) async throws -> ReceivedPayload {
        try Task.checkCancellation()
        guard HanlinRemoteMediaURL(url.absoluteString) != nil else { throw Failure.invalidSource }
        let key = Request(url: url, kind: kind)
        let consumer = UUID()
        let request: Pending
        if var existing = pending[key] {
            existing.consumers.insert(consumer)
            pending[key] = existing
            request = existing
        } else {
            let admitted = Set(pending.values.map(\.id)).union(loadingRequests)
            guard admitted.count < 4 else { throw Failure.busy }
            let requestID = UUID()
            loadingRequests.insert(requestID)
            request = Pending(id: requestID, task: Task {
                defer { self.loadingRequests.remove(requestID) }
                try Task.checkCancellation()
                return try await self.load(url, kind: kind, requestID: requestID)
            },
                              consumers: [consumer])
            pending[key] = request
        }
        pendingConsumersDidChange?(url, kind == .image, request.consumers.count)
        defer { release(key, requestID: request.id, consumer: consumer) }
        return try await withTaskCancellationHandler {
            let result = try await request.task.value
            try Task.checkCancellation()
            let lease: ImagePresentationLease?
            if retainImageForPresentation {
                guard case .image(let file) = result else { throw Failure.unavailable }
                // Pin each uncancelled waiter's file before its Pending consumer
                // is released by defer. The shared task never owns a lease.
                lease = try retainImage(file)
            } else { lease = nil }
            return ReceivedPayload(payload: result, imageLease: lease)
        } onCancel: {
            // Cancel this fetch/decode/parse transaction only after its last consumer leaves.
            Task { await self.release(key, requestID: request.id, consumer: consumer) }
        }
    }

    private func release(_ key: Request, requestID: UUID, consumer: UUID) {
        guard var request = pending[key], request.id == requestID,
              request.consumers.remove(consumer) != nil else { return }
        if request.consumers.isEmpty {
            request.task.cancel()
            pending.removeValue(forKey: key)
        } else { pending[key] = request }
        pendingConsumersDidChange?(key.url, key.kind == .image, request.consumers.count)
        if key.kind == .image, request.consumers.isEmpty {
            let files = imageEntries.values.filter { $0.source == key.url && $0.requestID == requestID }
                .map { $0.file.url }
            for file in files { removeRetiredImageIfPossible(file) }
        }
    }

    private func load(_ url: URL, kind: Kind, requestID: UUID) async throws -> Payload {
        switch kind {
        case .document:
            let data = try await documentData(url)
            try Task.checkCancellation()
            let result = try await metadataFromData(data, url)
            try Task.checkCancellation()
            // Parsing and publication belong to the same Pending transaction.
            // A cancelled old parser cannot publish over its replacement.
            if links.count >= maximumCacheEntries,
               let oldest = links.min(by: { $0.value.created < $1.value.created })?.key {
                links.removeValue(forKey: oldest)
            }
            links[url] = result
            return .document(result)
        case .image:
            let encoded = try await imageData(url)
            try Task.checkCancellation()
            let thumbnail = try await thumbnailData(encoded)
            try Task.checkCancellation()
            // The same Pending task owns decoding and this actor-isolated
            // publication. A second consumer cannot install an untracked file.
            if let cached = cachedImage(for: url), var entry = imageEntries[cached.url] {
                entry.requestID = requestID
                imageEntries[cached.url] = entry
                return .image(cached)
            }
            try evictImages(adding: thumbnail.count)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appending(path: UUID().uuidString + ".jpg")
            try thumbnail.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
            let result = ImageFile(url: file, bytes: thumbnail.count, created: imageClock())
            imageEntries[file] = ImageEntry(source: url, file: result,
                requestID: requestID, leases: [])
            images[url] = file
            return .image(result)
        }
    }

    private func cachedImage(for url: URL) -> ImageFile? {
        guard let file = images[url], let entry = imageEntries[file],
              imageClock().timeIntervalSince(entry.file.created) < ttl,
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return entry.file
    }

    private func retainImage(_ file: ImageFile) throws -> ImagePresentationLease {
        guard var entry = imageEntries[file.url],
              FileManager.default.fileExists(atPath: file.url.path) else { throw Failure.unavailable }
        let id = UUID()
        entry.leases.insert(id)
        imageEntries[file.url] = entry
        return ImagePresentationLease(file: entry.file) { [self, fileURL = file.url] in
            Task { await self.releaseImage(fileURL, leaseID: id) }
        }
    }

    private func releaseImage(_ file: URL, leaseID: UUID) {
        guard var entry = imageEntries[file], entry.leases.remove(leaseID) != nil else { return }
        imageEntries[file] = entry
        removeRetiredImageIfPossible(file)
    }

    private func isProtected(_ entry: ImageEntry) -> Bool {
        !entry.leases.isEmpty ||
            pending[Request(url: entry.source, kind: .image)]?.id == entry.requestID
    }

    private func removeRetiredImageIfPossible(_ file: URL) {
        guard let entry = imageEntries[file], !isProtected(entry),
              images[entry.source] != file || imageClock().timeIntervalSince(entry.file.created) >= ttl
        else { return }
        _ = removeImage(entry)
    }

    private func removeImage(_ entry: ImageEntry) -> Bool {
        do { try FileManager.default.removeItem(at: entry.file.url) }
        catch {
            let error = error as NSError
            // A genuinely absent file consumes no bytes. Every other deletion
            // failure keeps the original ledger entry and its budget charge.
            guard error.domain == NSCocoaErrorDomain, error.code == NSFileNoSuchFileError else { return false }
        }
        imageEntries.removeValue(forKey: entry.file.url)
        if images[entry.source] == entry.file.url { images.removeValue(forKey: entry.source) }
        return true
    }

    private func evictImages(adding bytes: Int) throws {
        guard bytes <= maximumCacheBytes else { throw Failure.busy }
        let now = imageClock()
        var attempted: Set<URL> = []
        let ordered = imageEntries.values.sorted { $0.file.created < $1.file.created }
        for entry in ordered where !isProtected(entry) &&
            (images[entry.source] != entry.file.url || now.timeIntervalSince(entry.file.created) >= ttl) {
            attempted.insert(entry.file.url)
            _ = removeImage(entry)
        }
        func hasCapacity() -> Bool {
            imageEntries.count < maximumCacheEntries &&
                imageEntries.values.reduce(0, { $0 + $1.file.bytes }) <= maximumCacheBytes - bytes
        }
        for entry in ordered where !hasCapacity() && !attempted.contains(entry.file.url) && !isProtected(entry) {
            _ = removeImage(entry)
        }
        guard hasCapacity() else { throw Failure.busy }
    }

    @concurrent
    private static func fetch(_ url: URL, kind: Kind) async throws -> Data {
        guard let host = url.host else { throw Failure.invalidSource }
        // getaddrinfo is blocking; isolate that work from the cooperative executor.
        let resolution = Task.detached(priority: .utility) { try requirePublicHost(host) }
        try await withTaskCancellationHandler {
            try await resolution.value
        } onCancel: { resolution.cancel() }
        try Task.checkCancellation()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration,
                                 delegate: HanlinMediaNoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue(kind == .image ? "image/jpeg,image/png,image/webp,image/heic,image/gif" : "text/html,application/xhtml+xml",
                         forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        let limit = kind == .image ? 4 * 1024 * 1024 : 1024 * 1024
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url == url else { throw Failure.unavailable }
        guard response.expectedContentLength <= Int64(limit) else { throw Failure.responseTooLarge }
        let mime = response.mimeType?.lowercased() ?? ""
        let permitted = kind == .image
            ? ["image/jpeg", "image/png", "image/webp", "image/heic", "image/heif", "image/gif"].contains(mime)
            : ["text/html", "application/xhtml+xml"].contains(mime)
        guard permitted else { throw Failure.unsupportedContent }
        var result = Data()
        result.reserveCapacity(min(limit, max(0, Int(response.expectedContentLength))))
        for try await byte in bytes {
            if result.count % 1024 == 0 { try Task.checkCancellation() }
            guard result.count < limit else { throw Failure.responseTooLarge }
            result.append(byte)
        }
        return result
    }

    @concurrent
    private static func thumbnail(_ data: Data) async throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData,
                [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0, width <= 20_000, height <= 20_000,
              width <= 20_000_000 / height else { throw Failure.imageTooLarge }
        try Task.checkCancellation()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary) else { throw Failure.unsupportedContent }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output as CFMutableData,
            UTType.jpeg.identifier as CFString, 1, nil) else { throw Failure.unsupportedContent }
        CGImageDestinationAddImage(destination, image,
            [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= 4 * 1024 * 1024
        else { throw Failure.imageTooLarge }
        return output as Data
    }

    @concurrent
    static func parseMetadata(_ data: Data, source: URL) async throws -> LinkMetadata {
        // Reuse Hanlin's already-pinned HTML parser. It executes no page scripts
        // and fetches no linked resource while parsing these bounded bytes.
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self), source.absoluteString)
        let ogTitle = try document.select("meta[property=og:title]").first()?.attr("content")
        let title: String
        if let ogTitle, !ogTitle.isEmpty { title = ogTitle }
        else { title = try document.title() }
        let description = try document.select("meta[property=og:description]").first()?.attr("content")
            ?? document.select("meta[name=description]").first()?.attr("content") ?? ""
        let rawSiteName = try document.select("meta[property=og:site_name]").first()?.attr("content")
        let siteName = rawSiteName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let image = try document.select("meta[property=og:image]").first()?.attr("content")
        let imageURL = image.flatMap { URL(string: $0, relativeTo: source)?.absoluteURL }
            .flatMap { HanlinRemoteMediaURL($0.absoluteString)?.url }
        return LinkMetadata(source: source,
            title: String((title.isEmpty ? (source.host ?? "") : title).prefix(512)),
            siteName: siteName.flatMap { $0.isEmpty ? nil : String($0.prefix(256)) },
            summary: String(description.prefix(2048)), thumbnail: imageURL, created: Date())
    }

    /// Reject every resolved private/special address before URLSession starts.
    /// URLSession resolves independently: this is not DNS-rebinding pinning.
    private static func requirePublicHost(_ host: String) throws {
        try Task.checkCancellation()
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = Int32(IPPROTO_TCP)
        var first: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &first) == 0, let first else { throw Failure.unavailable }
        defer { freeaddrinfo(first) }
        var current: UnsafeMutablePointer<addrinfo>? = first
        var found = false
        while let info = current {
            guard let address = info.pointee.ai_addr else { throw Failure.privateAddress }
            switch Int32(address.pointee.sa_family) {
            case AF_INET:
                let raw = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
                guard HanlinMediaAddressPolicy.publicIPv4(UInt32(bigEndian: raw)) else { throw Failure.privateAddress }
            case AF_INET6:
                let raw = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                let bytes = withUnsafeBytes(of: raw) { Array($0) }
                guard HanlinMediaAddressPolicy.publicIPv6(bytes) else { throw Failure.privateAddress }
            default: throw Failure.privateAddress
            }
            found = true
            current = info.pointee.ai_next
        }
        guard found else { throw Failure.unavailable }
        try Task.checkCancellation()
    }

}

/// Every redirect requires a new user-approved source; never forward cookies,
/// credentials or a signed source query to a redirect destination.
private final class HanlinMediaNoRedirect: NSObject, URLSessionTaskDelegate {
    // Use the original delegate completion handler: the async Objective-C thunk
    // crashes Swift 6.4.2 SIL generation when the full app enables C++ interop.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
