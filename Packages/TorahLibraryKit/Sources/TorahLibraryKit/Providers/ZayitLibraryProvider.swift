import Foundation

/// Local Zayit provider exposing index presence and the executable Otzaria SQLite fallback.
/// The native Tantivy search executor is not linked into this runtime.
public final class ZayitLibraryProvider: TorahLibraryProvider, TorahLibrarySearchEngine, @unchecked Sendable {
    public let providerID = "zayit"
    public var displayName: String {
        if isUsingFallback {
            return isTantivyIndexAvailable
                ? "Zayit (Tantivy Index Present - Otzaria SQLite Fallback)"
                : "Zayit (Otzaria SQLite Fallback)"
        }
        return isTantivyIndexAvailable
            ? "Zayit (Tantivy Index Present - Search Unavailable)"
            : "Zayit (Search Unavailable)"
    }

    /// Whether the native Tantivy C/Rust search executor binary is linked into the runtime.
    public var isTantivyExecutableAvailable: Bool {
        false
    }

    public let searchIndexURL: URL?
    private let otzariaFallback: OtzariaLibraryProvider

    public init(searchIndexURL: URL? = nil, databaseURL: URL? = nil) {
        self.searchIndexURL = searchIndexURL ?? Self.resolveDefaultSearchIndexURL()
        self.otzariaFallback = OtzariaLibraryProvider(databaseURL: databaseURL)
    }

    /// Whether the dedicated Tantivy search index is installed on disk.
    public var isTantivyIndexAvailable: Bool {
        guard let url = searchIndexURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Whether Zayit search is operating under SQLite fallback mode due to uninstalled or unexecutable Tantivy index.
    public var isUsingFallback: Bool {
        (!isTantivyIndexAvailable || !isTantivyExecutableAvailable) && otzariaFallback.isAvailable
    }

    public var isAvailable: Bool {
        // Search below executes SQLite; index presence alone cannot execute a query.
        otzariaFallback.isAvailable
    }

    /// Search runs on the Otzaria SQLite fallback, so it has the same limits.
    public var canSearchText: Bool { otzariaFallback.canSearchText }

    public static func resolveDefaultSearchIndexURL() -> URL? {
        if let envPath = ProcessInfo.processInfo.environment["ZAYIT_SEARCH_INDEX_PATH"],
           !envPath.isEmpty,
           FileManager.default.fileExists(atPath: envPath) {
            return URL(fileURLWithPath: envPath)
        }

        #if os(iOS)
        if let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.davidpovarsky.itorah"
        ) {
            let candidate = containerURL.appendingPathComponent("Otzaria/SearchResources/zayit_index")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        #endif

        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let candidate = appSupport.appendingPathComponent("Otzaria/SearchResources/zayit_index")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        return nil
    }

    public func search(query: String, limit: Int = 10) async throws -> [TorahSearchHit] {
        try await search(anchors: [query], limit: limit)
    }

    public func search(anchors: [String], limit: Int = 10) async throws -> [TorahSearchHit] {
        guard isAvailable else { return [] }
        // The current executable path is the original Otzaria SQLite fallback.
        return try await otzariaFallback.search(anchors: anchors, limit: limit)
    }

    public func fetchSection(locator: SourceLocator) async throws -> String? {
        try await otzariaFallback.fetchSection(locator: locator)
    }

    public func getSection(locator: SourceLocator) async throws -> StudySource? {
        try await otzariaFallback.getSection(locator: locator)
    }

    public func getLinks(locator: SourceLocator, type: String? = nil) async throws -> [TorahLinkedSource] {
        try await otzariaFallback.getLinks(locator: locator, type: type)
    }

    public func getTopics(locator: SourceLocator) async throws -> [TorahLinkedTopic] {
        try await otzariaFallback.getTopics(locator: locator)
    }
}
