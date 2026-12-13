import Foundation
#if canImport(MusicKit)
@preconcurrency import MusicKit
#endif

/// The original Apple Music service. Discovery is passive. Library mutations
/// and app-player control are explicit calls through the host's authority.
public struct HanlinAppleMusicService: Sendable {
    public init() {}

    @MainActor
    public func execute(_ request: HanlinMusicRequest) async throws -> HanlinMusicResult {
        try await execute(request, inputBudget: .standard)
    }

    @MainActor
    public func execute(_ request: HanlinMusicRequest,
                        inputBudget: HanlinAppleMusicInputBudget) async throws -> HanlinMusicResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        #if canImport(MusicKit) && (os(iOS) || os(macOS))
        if request.operation.mutatesLibrary {
            #if os(macOS) || targetEnvironment(macCatalyst)
            throw HanlinAppleMusicError.operationUnavailable(request.operation.rawValue)
            #endif
        }
        var result = HanlinMusicResult(operation: request.operation)
        if request.operation == .authorizationStatus {
            result.authorizationStatus = MusicAuthorization.currentStatus.rawValue
            try Task.checkCancellation()
            return result
        }
        if request.operation == .requestAuthorization {
            guard let usage = Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") as? String,
                  !usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleMusicError.missingUsageDescription
            }
            try Task.checkCancellation()
            result.authorizationStatus = await MusicAuthorization.request().rawValue
            result.acknowledged = true
            return result
        }
        try Self.requireAuthorization()
        if request.operation.controlsPlayback {
            guard !HanlinMusicPlaybackMutation.inProgress else { throw HanlinAppleMusicError.playbackBusy }
            HanlinMusicPlaybackMutation.inProgress = true
        }
        defer { if request.operation.controlsPlayback { HanlinMusicPlaybackMutation.inProgress = false } }
        do {
            switch request.operation {
            case .subscriptionStatus:
                let value = try await MusicSubscription.current
                result.subscription = .init(canPlayCatalogContent: value.canPlayCatalogContent,
                    canBecomeSubscriber: value.canBecomeSubscriber, hasCloudLibraryEnabled: value.hasCloudLibraryEnabled)
            case .catalogSearch:
                var native = MusicCatalogSearchRequest(term: request.term!, types: Self.catalogTypes(request.kinds))
                native.limit = request.limit; native.offset = request.offset
                let response = try await native.response()
                let kinds = request.kinds ?? HanlinMusicKind.allCases
                if kinds.contains(.song) { result.pages.append(Self.page(response.songs, kind: .song, offset: request.offset ?? 0) { Self.value($0, source: .catalog) }) }
                if kinds.contains(.album) { result.pages.append(Self.page(response.albums, kind: .album, offset: request.offset ?? 0) { Self.value($0, source: .catalog) }) }
                if kinds.contains(.artist) { result.pages.append(Self.page(response.artists, kind: .artist, offset: request.offset ?? 0) { Self.value($0, source: .catalog) }) }
                if kinds.contains(.playlist) { result.pages.append(Self.page(response.playlists, kind: .playlist, offset: request.offset ?? 0) { Self.value($0, source: .catalog) }) }
            case .librarySearch:
                var native = MusicLibrarySearchRequest(term: request.term!, types: Self.libraryTypes(request.kinds))
                if let limit = request.limit { native.limit = limit }
                let response = try await native.response()
                let kinds = request.kinds ?? HanlinMusicKind.allCases
                if kinds.contains(.song) { result.pages.append(Self.page(response.songs, kind: .song, offset: nil) { Self.value($0, source: .library) }) }
                if kinds.contains(.album) { result.pages.append(Self.page(response.albums, kind: .album, offset: nil) { Self.value($0, source: .library) }) }
                if kinds.contains(.artist) { result.pages.append(Self.page(response.artists, kind: .artist, offset: nil) { Self.value($0, source: .library) }) }
                if kinds.contains(.playlist) { result.pages.append(Self.page(response.playlists, kind: .playlist, offset: nil) { Self.value($0, source: .library) }) }
                if result.pages.contains(where: \.hasNextBatch) {
                    result.warnings.append("MusicLibrarySearchRequest does not expose an offset. Use library_items with the kind, term, limit and offset to page through the native library.")
                }
            case .libraryItems:
                result.pages = [try await Self.libraryPage(request)]
            case .catalogItem, .libraryItem:
                let reference = HanlinMusicItemReference(source: request.operation == .catalogItem ? .catalog : .library,
                                                        kind: request.kind!, identifier: request.identifier!)
                result.item = try await Self.resolveValue(reference)
            case .createPlaylist, .editPlaylist, .addToLibrary, .addToPlaylist:
                #if os(iOS) && !targetEnvironment(macCatalyst)
                result = try await Self.mutateLibrary(request)
                #else
                throw HanlinAppleMusicError.operationUnavailable(request.operation.rawValue)
                #endif
            case .playbackStatus:
                result.playback = Self.playback()
            case .setQueue, .insertQueue:
                let entries = try await Self.queueEntries(request.items!)
                try Self.requireAuthorization(); try Task.checkCancellation()
                let player = ApplicationMusicPlayer.shared
                if request.operation == .setQueue {
                    player.queue = .init(entries, startingAt: request.startIndex.map { entries[$0] })
                } else {
                    try await player.queue.insert(entries, position: request.position == .afterCurrentEntry ? .afterCurrentEntry : .tail)
                }
                result.acknowledged = true
                result.playback = Self.playback()
            case .play, .pause, .stop, .next, .previous, .restart, .seek, .setRepeat, .setShuffle:
                try Task.checkCancellation(); try Self.requireAuthorization()
                let player = ApplicationMusicPlayer.shared
                switch request.operation {
                case .play: try await player.play()
                case .pause: player.pause()
                case .stop: player.stop()
                case .next: try await player.skipToNextEntry()
                case .previous: try await player.skipToPreviousEntry()
                case .restart: player.restartCurrentEntry()
                case .seek: player.playbackTime = request.seconds!
                case .setRepeat:
                    switch request.repeatMode! {
                    case .none: player.state.repeatMode = MusicPlayer.RepeatMode.none
                    case .one: player.state.repeatMode = .one
                    case .all: player.state.repeatMode = .all
                    }
                case .setShuffle: player.state.shuffleMode = request.shuffleMode == .songs ? .songs : .off
                default: break
                }
                result.acknowledged = true
                result.playback = Self.playback()
            case .authorizationStatus, .requestAuthorization: break
            }
        } catch {
            // A failed native mutation can have an indeterminate side effect.
            // Preserve Apple's error; do not replay or replace it with a late
            // cancellation. Pure reads normalize cancellation.
            if !request.operation.mayChangeSystemState { try Task.checkCancellation() }
            throw error
        }
        if !result.acknowledged {
            try Task.checkCancellation()
            try Self.requireAuthorization()
        } else if Task.isCancelled {
            result.warnings.append("MusicKit acknowledged the operation before cancellation was observed. Its effect was not undone or replayed.")
        }
        return result
        #else
        throw HanlinAppleMusicError.frameworkUnavailable
        #endif
    }
}

#if canImport(MusicKit) && (os(iOS) || os(macOS))
/// Serializes changes made by this service to Apple's one application player;
/// it is not a player, queue store, dispatcher, or permission authority.
@MainActor
private enum HanlinMusicPlaybackMutation { static var inProgress = false }

@MainActor
extension HanlinAppleMusicService {
    private static func requireAuthorization() throws {
        guard let usage = Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") as? String,
              !usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAppleMusicError.missingUsageDescription
        }
        let status = MusicAuthorization.currentStatus
        guard status == .authorized else { throw HanlinAppleMusicError.authorizationRequired(status.rawValue) }
    }
    private static func catalogTypes(_ requested: [HanlinMusicKind]?) -> [any MusicCatalogSearchable.Type] {
        (requested ?? HanlinMusicKind.allCases).map {
            switch $0 { case .song: Song.self; case .album: Album.self; case .artist: Artist.self; case .playlist: Playlist.self }
        }
    }
    private static func libraryTypes(_ requested: [HanlinMusicKind]?) -> [any MusicLibrarySearchable.Type] {
        (requested ?? HanlinMusicKind.allCases).map {
            switch $0 { case .song: Song.self; case .album: Album.self; case .artist: Artist.self; case .playlist: Playlist.self }
        }
    }
    private static func page<T: MusicItem>(_ values: MusicItemCollection<T>, kind: HanlinMusicKind,
                                           offset: Int?, map: (T) -> HanlinAppleMusicItem) -> HanlinAppleMusicPage {
        var next: Int?
        if values.hasNextBatch, let offset {
            let sum = offset.addingReportingOverflow(values.count)
            if !sum.overflow && values.count > 0 { next = sum.partialValue }
        }
        return .init(kind: kind, items: values.map(map), hasNextBatch: values.hasNextBatch, nextOffset: next)
    }
    private static func libraryPage(_ request: HanlinMusicRequest) async throws -> HanlinAppleMusicPage {
        func read<T: MusicLibraryRequestable>(_ type: T.Type) async throws -> MusicItemCollection<T> {
            var native = MusicLibraryRequest<T>()
            if let limit = request.limit { native.limit = limit }
            if let offset = request.offset { native.offset = offset }
            if let only = request.downloadedOnly { native.includeOnlyDownloadedContent = only }
            if let term = request.term { native.filter(text: term) }
            return try await native.response().items
        }
        let offset = request.offset ?? 0
        switch request.kind! {
        case .song: return page(try await read(Song.self), kind: .song, offset: offset) { value($0, source: .library) }
        case .album: return page(try await read(Album.self), kind: .album, offset: offset) { value($0, source: .library) }
        case .artist: return page(try await read(Artist.self), kind: .artist, offset: offset) { value($0, source: .library) }
        case .playlist: return page(try await read(Playlist.self), kind: .playlist, offset: offset) { value($0, source: .library) }
        }
    }

    private static func song(_ reference: HanlinMusicItemReference) async throws -> Song {
        let id = MusicItemID(reference.identifier)
        let items: MusicItemCollection<Song>
        if reference.source == .catalog {
            items = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: id).response().items
        } else {
            var request = MusicLibraryRequest<Song>(); request.filter(matching: \.id, equalTo: id)
            items = try await request.response().items
        }
        guard let item = items.first(where: { $0.id == id }) else { throw HanlinAppleMusicError.itemNotFound(reference) }
        try Task.checkCancellation()
        return item
    }
    private static func album(_ reference: HanlinMusicItemReference) async throws -> Album {
        let id = MusicItemID(reference.identifier)
        let items: MusicItemCollection<Album>
        if reference.source == .catalog {
            items = try await MusicCatalogResourceRequest<Album>(matching: \.id, equalTo: id).response().items
        } else {
            var request = MusicLibraryRequest<Album>(); request.filter(matching: \.id, equalTo: id)
            items = try await request.response().items
        }
        guard let item = items.first(where: { $0.id == id }) else { throw HanlinAppleMusicError.itemNotFound(reference) }
        try Task.checkCancellation()
        return item
    }
    private static func artist(_ reference: HanlinMusicItemReference) async throws -> Artist {
        let id = MusicItemID(reference.identifier)
        let items: MusicItemCollection<Artist>
        if reference.source == .catalog {
            items = try await MusicCatalogResourceRequest<Artist>(matching: \.id, equalTo: id).response().items
        } else {
            var request = MusicLibraryRequest<Artist>(); request.filter(matching: \.id, equalTo: id)
            items = try await request.response().items
        }
        guard let item = items.first(where: { $0.id == id }) else { throw HanlinAppleMusicError.itemNotFound(reference) }
        try Task.checkCancellation()
        return item
    }
    private static func playlist(_ reference: HanlinMusicItemReference) async throws -> Playlist {
        let id = MusicItemID(reference.identifier)
        let items: MusicItemCollection<Playlist>
        if reference.source == .catalog {
            items = try await MusicCatalogResourceRequest<Playlist>(matching: \.id, equalTo: id).response().items
        } else {
            var request = MusicLibraryRequest<Playlist>(); request.filter(matching: \.id, equalTo: id)
            items = try await request.response().items
        }
        guard let item = items.first(where: { $0.id == id }) else { throw HanlinAppleMusicError.itemNotFound(reference) }
        try Task.checkCancellation()
        return item
    }
    private static func resolveValue(_ reference: HanlinMusicItemReference) async throws -> HanlinAppleMusicItem {
        switch reference.kind {
        case .song: return value(try await song(reference), source: reference.source)
        case .album: return value(try await album(reference), source: reference.source)
        case .artist: return value(try await artist(reference), source: reference.source)
        case .playlist: return value(try await playlist(reference), source: reference.source)
        }
    }
    private static func songs(_ references: [HanlinMusicItemReference]) async throws -> [Song] {
        var result: [Song] = []
        for reference in references { try Task.checkCancellation(); result.append(try await song(reference)) }
        return result
    }

    #if os(iOS) && !targetEnvironment(macCatalyst)
    private static func mutateLibrary(_ request: HanlinMusicRequest) async throws -> HanlinMusicResult {
        var result = HanlinMusicResult(operation: request.operation)
        switch request.operation {
        case .createPlaylist:
            let songs = try await songs(request.items ?? [])
            try Task.checkCancellation(); try requireAuthorization()
            let created: Playlist
            if request.items == nil {
                created = try await MusicLibrary.shared.createPlaylist(name: request.name!,
                    description: request.description, authorDisplayName: request.authorDisplayName)
            } else {
                created = try await MusicLibrary.shared.createPlaylist(name: request.name!,
                    description: request.description, authorDisplayName: request.authorDisplayName, items: songs)
            }
            result.item = value(created, source: .library)
        case .editPlaylist:
            let original = try await playlist(.init(source: .library, kind: .playlist, identifier: request.identifier!))
            let songs = try await songs(request.items ?? [])
            try Task.checkCancellation(); try requireAuthorization()
            let edited: Playlist
            if request.items == nil {
                edited = try await MusicLibrary.shared.edit(original, name: request.name,
                    description: request.description, authorDisplayName: request.authorDisplayName)
            } else {
                edited = try await MusicLibrary.shared.edit(original, name: request.name,
                    description: request.description, authorDisplayName: request.authorDisplayName, items: songs)
            }
            result.item = value(edited, source: .library)
        case .addToLibrary:
            let reference = request.item!
            switch reference.kind {
            case .song:
                let native = try await song(reference); try Task.checkCancellation(); try requireAuthorization()
                try await MusicLibrary.shared.add(native); result.item = value(native, source: reference.source)
            case .album:
                let native = try await album(reference); try Task.checkCancellation(); try requireAuthorization()
                try await MusicLibrary.shared.add(native); result.item = value(native, source: reference.source)
            case .playlist:
                let native = try await playlist(reference); try Task.checkCancellation(); try requireAuthorization()
                try await MusicLibrary.shared.add(native); result.item = value(native, source: reference.source)
            case .artist: throw HanlinMusicRequest.invalid("artist_is_not_library_addable")
            }
            result.warnings.append("MusicKit acknowledged adding the item. The returned item retains its original source identifier; a new library identifier is not invented.")
        case .addToPlaylist:
            let original = try await playlist(.init(source: .library, kind: .playlist, identifier: request.identifier!))
            let native = try await song(request.item!)
            try Task.checkCancellation(); try requireAuthorization()
            let edited = try await MusicLibrary.shared.add(native, to: original)
            result.item = value(edited, source: .library)
        default: throw HanlinMusicRequest.invalid("unexpected_library_mutation")
        }
        result.acknowledged = true
        return result
    }
    #endif

    private static func queueEntries(_ references: [HanlinMusicItemReference]) async throws -> sending [MusicPlayer.Queue.Entry] {
        var result: [MusicPlayer.Queue.Entry] = []
        for reference in references {
            try Task.checkCancellation()
            switch reference.kind {
            case .song: result.append(.init(try await song(reference)))
            case .album: result.append(.init(try await album(reference)))
            case .playlist: result.append(.init(try await playlist(reference)))
            case .artist: throw HanlinMusicRequest.invalid("artist_not_playable")
            }
        }
        return result
    }

    static func playback() -> HanlinAppleMusicPlayback {
        let player = ApplicationMusicPlayer.shared
        let state = player.state
        let status: String
        switch state.playbackStatus {
        case .stopped: status = "stopped"; case .playing: status = "playing"; case .paused: status = "paused"
        case .interrupted: status = "interrupted"; case .seekingForward: status = "seekingForward"
        case .seekingBackward: status = "seekingBackward"; @unknown default: status = "unknown"
        }
        let repeatMode: HanlinMusicRepeatMode?
        switch state.repeatMode {
        case .some(.none): repeatMode = HanlinMusicRepeatMode.none
        case .some(.one): repeatMode = .one
        case .some(.all): repeatMode = .all
        default: repeatMode = nil
        }
        let shuffle: HanlinMusicShuffleMode?
        switch state.shuffleMode { case .some(.off): shuffle = .off; case .some(.songs): shuffle = .songs; default: shuffle = nil }
        return .init(status: status, seconds: player.playbackTime.isFinite ? player.playbackTime : nil,
            playbackRate: state.playbackRate.isFinite ? state.playbackRate : nil, isPreparedToPlay: player.isPreparedToPlay,
            repeatMode: repeatMode, shuffleMode: shuffle, currentEntry: player.queue.currentEntry.map(queueValue),
            entries: player.queue.entries.map(queueValue))
    }
    private static func queueValue(_ entry: MusicPlayer.Queue.Entry) -> HanlinAppleMusicQueueEntry {
        var kind: String?
        switch entry.item { case .song?: kind = "song"; case .musicVideo?: kind = "musicVideo"; default: break }
        return .init(id: entry.id, title: entry.title, subtitle: entry.subtitle,
            nativeItemID: entry.item?.id.rawValue, nativeItemKind: kind,
            artworkURL: entry.artwork?.url(width: 512, height: 512)?.absoluteString)
    }

    private static func value(_ item: Song, source: HanlinMusicSource) -> HanlinAppleMusicItem {
        .init(reference: .init(source: source, kind: .song, identifier: item.id.rawValue), title: item.title,
              subtitle: item.artistName, albumTitle: item.albumTitle,
              durationSeconds: item.duration.flatMap { $0.isFinite ? $0 : nil }, url: item.url?.absoluteString,
              artworkURL: item.artwork?.url(width: 512, height: 512)?.absoluteString, genreNames: item.genreNames,
              hasLyrics: item.hasLyrics, releaseDate: item.releaseDate, libraryAddedDate: item.libraryAddedDate,
              nativePlayParametersAvailable: item.playParameters != nil)
    }
    private static func value(_ item: Album, source: HanlinMusicSource) -> HanlinAppleMusicItem {
        .init(reference: .init(source: source, kind: .album, identifier: item.id.rawValue), title: item.title,
              subtitle: item.artistName, url: item.url?.absoluteString,
              artworkURL: item.artwork?.url(width: 512, height: 512)?.absoluteString, genreNames: item.genreNames,
              trackCount: item.trackCount, releaseDate: item.releaseDate, libraryAddedDate: item.libraryAddedDate,
              nativePlayParametersAvailable: item.playParameters != nil)
    }
    private static func value(_ item: Artist, source: HanlinMusicSource) -> HanlinAppleMusicItem {
        .init(reference: .init(source: source, kind: .artist, identifier: item.id.rawValue), title: item.name,
              url: item.url?.absoluteString, artworkURL: item.artwork?.url(width: 512, height: 512)?.absoluteString,
              genreNames: item.genreNames ?? [], libraryAddedDate: item.libraryAddedDate)
    }
    private static func value(_ item: Playlist, source: HanlinMusicSource) -> HanlinAppleMusicItem {
        .init(reference: .init(source: source, kind: .playlist, identifier: item.id.rawValue), title: item.name,
              subtitle: item.curatorName, url: item.url?.absoluteString,
              artworkURL: item.artwork?.url(width: 512, height: 512)?.absoluteString, libraryAddedDate: item.libraryAddedDate,
              nativePlayParametersAvailable: item.playParameters != nil)
    }
}
#endif
