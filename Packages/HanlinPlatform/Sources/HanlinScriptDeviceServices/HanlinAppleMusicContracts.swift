import Foundation

/// Music identifiers are scoped to their native catalog/library source. They
/// must never be reconstructed from titles or silently exchanged across sources.
public enum HanlinMusicSource: String, Codable, Sendable { case catalog, library }
public enum HanlinMusicKind: String, Codable, CaseIterable, Sendable { case song, album, artist, playlist }
public enum HanlinMusicRepeatMode: String, Codable, Sendable { case none, one, all }
public enum HanlinMusicShuffleMode: String, Codable, Sendable { case off, songs }
public enum HanlinMusicQueuePosition: String, Codable, Sendable { case afterCurrentEntry, tail }

public enum HanlinMusicOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status", requestAuthorization = "request_authorization"
    case subscriptionStatus = "subscription_status"
    case catalogSearch = "catalog_search", librarySearch = "library_search"
    case libraryItems = "library_items", catalogItem = "catalog_item", libraryItem = "library_item"
    case createPlaylist = "create_playlist", editPlaylist = "edit_playlist"
    case addToLibrary = "add_to_library", addToPlaylist = "add_to_playlist"
    case playbackStatus = "playback_status", setQueue = "set_queue", insertQueue = "insert_queue"
    case play, pause, stop, next, previous, restart, seek
    case setRepeat = "set_repeat", setShuffle = "set_shuffle"

    public var mutatesLibrary: Bool { [.createPlaylist, .editPlaylist, .addToLibrary, .addToPlaylist].contains(self) }
    public var controlsPlayback: Bool {
        [.setQueue, .insertQueue, .play, .pause, .stop, .next, .previous, .restart, .seek, .setRepeat, .setShuffle].contains(self)
    }
    public var mayChangeSystemState: Bool { self == .requestAuthorization || mutatesLibrary || controlsPlayback }
    public var requestKeys: Set<String> {
        let keys: Set<String>
        switch self {
        case .catalogSearch: keys = ["term", "kinds", "limit", "offset"]
        case .librarySearch: keys = ["term", "kinds", "limit"]
        case .libraryItems: keys = ["kind", "term", "limit", "offset", "downloadedOnly"]
        case .catalogItem, .libraryItem: keys = ["kind", "identifier"]
        case .createPlaylist: keys = ["name", "description", "authorDisplayName", "items"]
        case .editPlaylist: keys = ["identifier", "name", "description", "authorDisplayName", "items"]
        case .addToLibrary: keys = ["item"]
        case .addToPlaylist: keys = ["identifier", "item"]
        case .setQueue: keys = ["items", "startIndex"]
        case .insertQueue: keys = ["items", "position"]
        case .seek: keys = ["seconds"]
        case .setRepeat: keys = ["repeatMode"]
        case .setShuffle: keys = ["shuffleMode"]
        default: keys = []
        }
        return keys.union(["operation"])
    }
}

public struct HanlinMusicItemReference: Codable, Sendable, Hashable {
    public var source: HanlinMusicSource
    public var kind: HanlinMusicKind
    public var identifier: String
    public init(source: HanlinMusicSource, kind: HanlinMusicKind, identifier: String) {
        self.source = source; self.kind = kind; self.identifier = identifier
    }
    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    /// The admission policy is supplied by trusted Swift callers, never JSON.
    public func validate(inputBudget: HanlinAppleMusicInputBudget) throws {
        try inputBudget.validateReferenceValue(self)
        guard !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinMusicRequest.invalid("empty_identifier")
        }
    }
}

public struct HanlinMusicRequest: Codable, Sendable {
    public var operation: HanlinMusicOperation
    public var term: String?
    public var kinds: [HanlinMusicKind]?
    public var kind: HanlinMusicKind?
    public var identifier: String?
    public var limit: Int?
    public var offset: Int?
    public var downloadedOnly: Bool?
    public var name: String?
    public var description: String?
    public var authorDisplayName: String?
    public var item: HanlinMusicItemReference?
    public var items: [HanlinMusicItemReference]?
    public var startIndex: Int?
    public var position: HanlinMusicQueuePosition?
    public var seconds: Double?
    public var repeatMode: HanlinMusicRepeatMode?
    public var shuffleMode: HanlinMusicShuffleMode?
    public init(operation: HanlinMusicOperation) { self.operation = operation }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String, inputBudget: HanlinAppleMusicInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinMusicOperation(rawValue: raw) else { throw invalid("operation_required") }
        try inputBudget.validateDecodedCollectionCounts(object)
        try validateObject(object, keys: operation.requestKeys)
        if let item = object["item"] {
            guard let value = item as? [String: Any] else { throw invalid("invalid_item") }
            try validateObject(value, keys: ["source", "kind", "identifier"])
        }
        if let items = object["items"] {
            guard let values = items as? [[String: Any]] else { throw invalid("invalid_items") }
            for value in values { try validateObject(value, keys: ["source", "kind", "identifier"]) }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(inputBudget: inputBudget)
        return request
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleMusicInputBudget) throws {
        try inputBudget.validateRequestValues(self)
        let encoded = try JSONEncoder().encode(self)
        try inputBudget.validateWireByteCount(encoded.count)
        guard let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            throw Self.invalid("object_required")
        }
        try Self.validateObject(object, keys: operation.requestKeys)
        if let limit, limit <= 0 { throw Self.invalid("limit_must_be_positive") }
        if let offset, offset < 0 { throw Self.invalid("offset_must_be_nonnegative") }
        if let kinds, kinds.isEmpty || Set(kinds).count != kinds.count { throw Self.invalid("unique_nonempty_kinds_required") }
        if let term, term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw Self.invalid("empty_term") }
        if let name, name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw Self.invalid("empty_name") }
        if let identifier, identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw Self.invalid("empty_identifier") }
        try item?.validate(inputBudget: inputBudget)
        try items?.forEach { try $0.validate(inputBudget: inputBudget) }
        switch operation {
        case .catalogSearch, .librarySearch:
            guard term != nil else { throw Self.invalid("term_required") }
        case .libraryItems:
            guard kind != nil else { throw Self.invalid("kind_required") }
        case .catalogItem, .libraryItem:
            guard kind != nil, identifier != nil else { throw Self.invalid("kind_and_identifier_required") }
        case .createPlaylist:
            guard name != nil else { throw Self.invalid("name_required") }
            try requirePlaylistSongs()
        case .editPlaylist:
            guard identifier != nil else { throw Self.invalid("playlist_identifier_required") }
            guard name != nil || description != nil || authorDisplayName != nil || items != nil else { throw Self.invalid("playlist_edit_required") }
            try requirePlaylistSongs()
        case .addToLibrary:
            guard let item, item.kind != .artist else { throw Self.invalid("addable_item_required") }
        case .addToPlaylist:
            guard identifier != nil, let item, item.kind == .song else { throw Self.invalid("playlist_and_song_required") }
        case .setQueue, .insertQueue:
            guard let items, !items.isEmpty, items.allSatisfy({ $0.kind != .artist }) else {
                throw Self.invalid("playable_items_required")
            }
            if let startIndex, !items.indices.contains(startIndex) { throw Self.invalid("start_index_out_of_range") }
        case .seek:
            guard let seconds, seconds.isFinite, seconds >= 0 else { throw Self.invalid("finite_nonnegative_seconds_required") }
        case .setRepeat:
            guard repeatMode != nil else { throw Self.invalid("repeat_mode_required") }
        case .setShuffle:
            guard shuffleMode != nil else { throw Self.invalid("shuffle_mode_required") }
        default: break
        }
    }

    private func requirePlaylistSongs() throws {
        guard (items ?? []).allSatisfy({ $0.kind == .song }) else { throw Self.invalid("playlist_items_must_be_songs") }
    }
    private static func validateObject(_ value: [String: Any], keys: Set<String>) throws {
        guard value.count <= keys.count, Set(value.keys).isSubset(of: keys) else { throw invalid("unknown_or_irrelevant_field") }
        guard !value.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_not_supported") }
    }
    static func invalid(_ value: String) -> HanlinAppleDeviceServiceError { .invalidRequest("music_" + value) }
}

public struct HanlinAppleMusicItem: Codable, Sendable, Equatable {
    public var reference: HanlinMusicItemReference
    public var title: String
    public var subtitle: String?
    public var albumTitle: String?
    public var durationSeconds: Double?
    public var url: String?
    public var artworkURL: String?
    public var genreNames: [String] = []
    public var trackCount: Int?
    public var hasLyrics: Bool?
    public var releaseDate: Date?
    public var libraryAddedDate: Date?
    public var nativePlayParametersAvailable: Bool?
}

public struct HanlinAppleMusicPage: Codable, Sendable {
    public var kind: HanlinMusicKind
    public var items: [HanlinAppleMusicItem]
    public var hasNextBatch: Bool
    /// An offset is returned only for APIs that actually accept an offset.
    public var nextOffset: Int?
}

public struct HanlinAppleMusicSubscription: Codable, Sendable {
    public var canPlayCatalogContent: Bool
    public var canBecomeSubscriber: Bool
    public var hasCloudLibraryEnabled: Bool
}

public struct HanlinAppleMusicQueueEntry: Codable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String?
    /// Native entry IDs are not catalog or library IDs. The source is not
    /// guessed for MusicPlayer entries whose provenance Apple does not expose.
    public var nativeItemID: String?
    public var nativeItemKind: String?
    public var artworkURL: String?
}

public struct HanlinAppleMusicPlayback: Codable, Sendable {
    public var status: String
    public var seconds: Double?
    public var playbackRate: Float?
    public var isPreparedToPlay: Bool
    public var repeatMode: HanlinMusicRepeatMode?
    public var shuffleMode: HanlinMusicShuffleMode?
    public var currentEntry: HanlinAppleMusicQueueEntry?
    public var entries: [HanlinAppleMusicQueueEntry]
}

public struct HanlinMusicResult: Codable, Sendable {
    public var operation: HanlinMusicOperation
    public var authorizationStatus: String?
    public var subscription: HanlinAppleMusicSubscription?
    public var pages: [HanlinAppleMusicPage] = []
    public var item: HanlinAppleMusicItem?
    public var playback: HanlinAppleMusicPlayback?
    public var acknowledged = false
    public var warnings: [String] = []
    public init(operation: HanlinMusicOperation) { self.operation = operation }
}

public enum HanlinAppleMusicError: Error, LocalizedError, Sendable, Equatable {
    case frameworkUnavailable
    case operationUnavailable(String)
    case missingUsageDescription
    case authorizationRequired(String)
    case itemNotFound(HanlinMusicItemReference)
    case playbackBusy
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "MusicKit is unavailable on this platform."
        case .operationUnavailable(let operation): "The native MusicKit operation \(operation) is unavailable on this platform."
        case .missingUsageDescription: "NSAppleMusicUsageDescription is required before requesting Music access."
        case .authorizationRequired(let status): "Music authorization is \(status). Request access explicitly before this operation."
        case .itemNotFound(let item): "The exact \(item.source.rawValue) \(item.kind.rawValue) identifier \(item.identifier) was not returned by MusicKit."
        case .playbackBusy: "Another native music playback change is still in progress. No new playback change was started."
        }
    }
}
