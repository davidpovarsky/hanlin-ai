import Foundation

/// A value or file already authorized by the host. This type is not a grant;
/// adapters resolve caller/profile and artifact scope before creating it.
public enum HanlinAppleResourceInput: Sendable {
    case data(Data)
    case fileURL(URL)
}

/// A call-local immutable input snapshot. The owning operation calls cleanup
/// after native parsing/encoding finishes, including cancellation and failure.
struct HanlinAppleResourceSnapshot {
    let input: HanlinAppleResourceInput
    private let temporaryURL: URL?

    init(data: Data) { input = .data(data); temporaryURL = nil }
    init(temporaryURL: URL) { input = .fileURL(temporaryURL); self.temporaryURL = temporaryURL }

    func cleanup() {
        if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
    }
}

/// Shared coordinated read primitive, not another file service or grant store.
/// File snapshots stay on disk so PDF/ImageIO can parse large inputs lazily.
enum HanlinAppleResourceAccess {
    /// File-only Apple analyzers reuse the same authorized snapshot. Values
    /// become a call-owned temporary file; original URLs retain coordinated IO.
    static func fileSnapshot(_ input: HanlinAppleResourceInput,
                             checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        let value = try snapshot(input, checkCancellation: checkCancellation)
        switch value.input {
        case .fileURL: return value
        case .data(let data):
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("hanlin-apple-snapshot-" + UUID().uuidString)
            do {
                try checkCancellation()
                try data.write(to: url, options: .atomic)
                try checkCancellation()
                return .init(temporaryURL: url)
            } catch {
                try? FileManager.default.removeItem(at: url)
                throw error
            }
        }
    }

    static func snapshot(_ input: HanlinAppleResourceInput,
                         checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        try checkCancellation()
        switch input {
        case .data(let data): return .init(data: data)
        case .fileURL(let url):
            guard url.isFileURL else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_authorized_file_url")
            }
            #if canImport(Darwin)
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("hanlin-apple-snapshot-" + UUID().uuidString)
            var coordinationError: NSError?
            var copyResult: Result<Void, Error>?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: .withoutChanges,
                                                              error: &coordinationError) { resolvedURL in
                copyResult = Result {
                    try checkCancellation()
                    let source = resolvedURL.resolvingSymlinksInPath()
                    let values = try source.resourceValues(forKeys: [.isRegularFileKey])
                    guard values.isRegularFile == true else {
                        throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_regular_file")
                    }
                    try FileManager.default.copyItem(at: source, to: destination)
                    try checkCancellation()
                }
            }
            do {
                if let coordinationError { throw coordinationError }
                guard let copyResult else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_snapshot_unavailable")
                }
                try copyResult.get()
                try checkCancellation()
                return .init(temporaryURL: destination)
            } catch {
                try? FileManager.default.removeItem(at: destination)
                throw error
            }
            #else
            throw HanlinAppleDeviceServiceError.invalidRequest("coordinated_file_access_unavailable")
            #endif
        }
    }
}
