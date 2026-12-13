#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
import Foundation
import ImageIO
import UniformTypeIdentifiers
import HanlinPresentationKit

/// The existing bounded citation thumbnail path is shared with declared tool
/// artwork. URLSession retains its existing HTTP cache; decoding stays off the
/// main actor and returns only a small PNG, never executable image content.
enum HanlinIconThumbnailLoader {
    static func png(from url: URL) async throws -> Data? {
        guard let url = HanlinToolIcon.safeURL(url.absoluteString) else { return nil }
        return try await cache.image(url)
    }

    private static let cache = Cache()
    private actor Cache {
        private let images = NSCache<NSURL, NSData>()
        private var requests: [URL: Task<Data?, Error>] = [:]

        init() {
            images.totalCostLimit = 4 * 1_024 * 1_024
            images.countLimit = 256
        }

        func image(_ url: URL) async throws -> Data? {
            if let image = images.object(forKey: url as NSURL) { return image as Data }
            if let task = requests[url] { return try await task.value }
            let task = Task { try await HanlinIconThumbnailLoader.download(url) }
            requests[url] = task
            defer { requests[url] = nil }
            let result = try await task.value
            if let result { images.setObject(result as NSData, forKey: url as NSURL, cost: result.count) }
            return result
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 12
        return URLSession(configuration: configuration)
    }()

    private static func download(_ url: URL) async throws -> Data? {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 6)
        request.httpShouldHandleCookies = false
        let (bytes, response) = try await session.bytes(for: request, delegate: HanlinIconRedirectPolicy())
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, response.expectedContentLength <= 131_072,
              let finalURL = response.url,
              HanlinToolIcon.safeURL(finalURL.absoluteString) != nil else { return nil }
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < 131_072 else { throw CocoaError(.fileReadTooLarge) }
            data.append(byte)
        }
        return thumbnail(data)
    }

    static func importedFile(_ url: URL) async throws -> Data? {
        guard url.isFileURL else { return nil }
        return try await Task.detached(priority: .utility) {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let properties = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard properties.isRegularFile == true, let size = properties.fileSize,
                  size > 0, size <= 20 * 1_024 * 1_024 else { return nil }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            guard let data = try handle.read(upToCount: size + 1), data.count == size else { return nil }
            return thumbnail(data)
        }.value
    }

    /// Preserve original color and alpha, strip metadata and retain only a small
    /// raster. No file permission, provider credential or original photo is saved.
    static func thumbnail(_ data: Data) -> Data? {
        guard !data.isEmpty, data.count <= 20 * 1_024 * 1_024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              let format = UTType(type), format.conforms(to: .image), !format.conforms(to: .svg),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...16_384).contains(width), (1...16_384).contains(height),
              width * height <= 64_000_000,
              let icon = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 128,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: false,
              ] as CFDictionary) else { return nil }
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, icon, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return png as Data
    }
}

private final class HanlinIconRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard let url = request.url, HanlinToolIcon.safeURL(url.absoluteString) != nil else {
            completionHandler(nil)
            return
        }
        var next = request
        next.httpShouldHandleCookies = false
        completionHandler(next)
    }
}
#endif
