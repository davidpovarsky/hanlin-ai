import Foundation

extension HanlinAppleCapabilityCatalog {
    static var musicOperations: [HanlinAppleCapabilityDescriptor] {
        let kind: [String: Any] = ["type": "string", "enum": HanlinMusicKind.allCases.map(\.rawValue)]
        func referenceSchema(_ kinds: [HanlinMusicKind]) -> [String: Any] {
            object(["source": ["type": "string", "enum": ["catalog", "library"]],
                    "kind": ["type": "string", "enum": kinds.map(\.rawValue)],
                    "identifier": ["type": "string", "minLength": 1]],
                   required: ["source", "kind", "identifier"])
        }
        let reference = referenceSchema(HanlinMusicKind.allCases)
        let playlistReference = referenceSchema([.song])
        let playableReference = referenceSchema(HanlinMusicKind.allCases.filter { $0 != .artist })
        let item = object([
            "reference": reference, "title": string, "subtitle": string, "albumTitle": string,
            "durationSeconds": number, "url": ["type": "string", "format": "uri"],
            "artworkURL": ["type": "string", "format": "uri"], "genreNames": ["type": "array", "items": string],
            "trackCount": integer, "hasLyrics": boolean, "releaseDate": ["type": "string", "format": "date-time"],
            "libraryAddedDate": ["type": "string", "format": "date-time"], "nativePlayParametersAvailable": boolean
        ], required: ["reference", "title", "genreNames"])
        let queueEntry = object([
            "id": string, "title": string, "subtitle": string, "nativeItemID": string, "nativeItemKind": string,
            "artworkURL": ["type": "string", "format": "uri"]
        ], required: ["id", "title"])
        let response = object([
            "operation": string, "authorizationStatus": string,
            "subscription": object(["canPlayCatalogContent": boolean, "canBecomeSubscriber": boolean, "hasCloudLibraryEnabled": boolean],
                                   required: ["canPlayCatalogContent", "canBecomeSubscriber", "hasCloudLibraryEnabled"]),
            "pages": ["type": "array", "items": object([
                "kind": kind, "items": ["type": "array", "items": item], "hasNextBatch": boolean,
                "nextOffset": ["type": "integer", "minimum": 0]
            ], required: ["kind", "items", "hasNextBatch"])],
            "item": item,
            "playback": object([
                "status": string, "seconds": number, "playbackRate": number, "isPreparedToPlay": boolean,
                "repeatMode": ["type": "string", "enum": ["none", "one", "all"]],
                "shuffleMode": ["type": "string", "enum": ["off", "songs"]],
                "currentEntry": queueEntry, "entries": ["type": "array", "items": queueEntry]
            ], required: ["status", "isPreparedToPlay", "entries"]),
            "acknowledged": boolean, "warnings": ["type": "array", "items": string]
        ], required: ["operation", "pages", "acknowledged", "warnings"])
        let allFields: [String: Any] = [
            "term": ["type": "string", "minLength": 1],
            "kinds": ["type": "array", "minItems": 1, "uniqueItems": true, "items": kind],
            "kind": kind, "identifier": ["type": "string", "minLength": 1],
            "limit": ["type": "integer", "minimum": 1], "offset": ["type": "integer", "minimum": 0],
            "downloadedOnly": boolean, "name": ["type": "string", "minLength": 1],
            "description": string, "authorDisplayName": string,
            "item": reference, "items": ["type": "array", "items": reference],
            "startIndex": ["type": "integer", "minimum": 0],
            "position": ["type": "string", "enum": ["afterCurrentEntry", "tail"], "default": "tail"],
            "seconds": ["type": "number", "minimum": 0],
            "repeatMode": ["type": "string", "enum": ["none", "one", "all"]],
            "shuffleMode": ["type": "string", "enum": ["off", "songs"]]
        ]
        let titles: [HanlinMusicOperation: (String, String)] = [
            .authorizationStatus: ("Read Music authorization status", "בדיקת הרשאת מוזיקה"),
            .requestAuthorization: ("Request native Music authorization", "בקשת הרשאת מוזיקה"),
            .subscriptionStatus: ("Read native Music subscription capabilities", "בדיקת יכולות מינוי המוזיקה"),
            .catalogSearch: ("Search Apple Music catalog", "חיפוש בקטלוג Apple Music"),
            .librarySearch: ("Search the authorized music library", "חיפוש בספריית המוזיקה"),
            .libraryItems: ("Read a page of native library items", "קריאת פריטים מספריית המוזיקה"),
            .catalogItem: ("Read an exact Apple Music catalog item", "קריאת פריט מדויק מקטלוג המוזיקה"),
            .libraryItem: ("Read an exact native library item", "קריאת פריט מדויק מספריית המוזיקה"),
            .createPlaylist: ("Create a native music playlist", "יצירת רשימת השמעה"),
            .editPlaylist: ("Edit an app-created native playlist", "עריכת רשימת השמעה שהאפליקציה יצרה"),
            .addToLibrary: ("Add a music item to the native library", "הוספת פריט לספריית המוזיקה"),
            .addToPlaylist: ("Add a song to an existing native playlist", "הוספת שיר לרשימת השמעה"),
            .playbackStatus: ("Read app music playback and queue", "בדיקת ניגון המוזיקה ותור ההשמעה"),
            .setQueue: ("Set the application music queue", "קביעת תור ההשמעה של האפליקציה"),
            .insertQueue: ("Insert music into the application queue", "הוספת מוזיקה לתור ההשמעה"),
            .play: ("Play the current application music queue", "ניגון תור המוזיקה"),
            .pause: ("Pause application music", "השהיית המוזיקה"),
            .stop: ("Stop application music", "עצירת המוזיקה"),
            .next: ("Skip to the next music entry", "מעבר לפריט המוזיקה הבא"),
            .previous: ("Skip to the previous music entry", "מעבר לפריט המוזיקה הקודם"),
            .restart: ("Restart the current music entry", "ניגון פריט המוזיקה מתחילתו"),
            .seek: ("Seek within the current music entry", "מעבר לזמן בפריט המוזיקה"),
            .setRepeat: ("Set native music repeat mode", "הגדרת חזרה בניגון המוזיקה"),
            .setShuffle: ("Set native music shuffle mode", "הגדרת סדר ניגון אקראי")
        ]
        return HanlinMusicOperation.allCases.map { operation in
            var fields = allFields.filter { operation.requestKeys.contains($0.key) }
            fields["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            switch operation {
            case .catalogSearch, .librarySearch: required += ["term"]
            case .libraryItems: required += ["kind"]
            case .catalogItem, .libraryItem: required += ["kind", "identifier"]
            case .createPlaylist:
                required += ["name"]
                fields["items"] = ["type": "array", "items": playlistReference]
            case .editPlaylist:
                required += ["identifier"]
                fields["items"] = ["type": "array", "items": playlistReference]
            case .addToLibrary:
                required += ["item"]
                fields["item"] = playableReference
            case .addToPlaylist:
                required += ["identifier", "item"]
                fields["item"] = playlistReference
            case .setQueue, .insertQueue:
                required += ["items"]
                fields["items"] = ["type": "array", "minItems": 1, "items": playableReference]
            case .seek: required += ["seconds"]
            case .setRepeat: required += ["repeatMode"]
            case .setShuffle: required += ["shuffleMode"]
            default: break
            }
            var request = object(fields, required: required)
            if operation == .editPlaylist {
                request["anyOf"] = ["name", "description", "authorDisplayName", "items"].map {
                    ["required": [$0]]
                }
            }
            let title = titles[operation]!
            var descriptor = descriptor(operationID: "music." + operation.rawValue, family: "music", framework: "MusicKit",
                english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleMusicService.execute(_: HanlinMusicRequest) async throws -> HanlinMusicResult",
                sourceFile: "HanlinAppleMusicService.swift",
                sideEffect: operation.mutatesLibrary ? "write" : (operation.controlsPlayback ? "controlPlayback" :
                    (operation == .requestAuthorization ? "requestPermission" : "read")),
                usageDescriptions: ["NSAppleMusicUsageDescription"], requiresPermission: operation == .requestAuthorization,
                limitations: [
                    "MusicAuthorization is checked without prompting for every read, library change and player action. Only request_authorization may display Apple's consent UI.",
                    "Apple Music automatic tokens require the MusicKit App Service on the app's registered bundle ID. MusicKit does not require an invented com.apple.developer.musickit entitlement. Account, region, network and subscription capabilities are reported by the native framework.",
                    "Catalog and library identifiers remain distinct. Exact lookup never falls back to a title or substitutes a different item. Item links and artwork URLs come directly from MusicKit; a missing native URL remains absent.",
                    "Native library write APIs are available on iOS/iPadOS, but unavailable on macOS and Mac Catalyst. edit_playlist applies only to playlists the app is permitted to edit. Public MusicKit has no playlist-delete method in this contract.",
                    "Playlist item edits accept songs and preserve their native order, including duplicates. Omitting items preserves entries; an explicit empty array clears the entries of an editable playlist.",
                    "Playback uses ApplicationMusicPlayer, not a replacement player or general control of other audio apps. Setting/inserting a queue does not implicitly start playback. A concurrent change through this service fails before changing the native player.",
                    "Apple's actual playback/queue state is returned. Player entry IDs are distinct from catalog/library IDs; native queue provenance is not invented.",
                    "Catalog search and library_items accept real native pagination. Library search does not expose an offset; its result reports hasNextBatch and directs callers to library_items.",
                    "No protected audio bytes are extracted. Native subscription and playback restrictions remain in effect."
                ])
            descriptor.requiresForeground = operation == .requestAuthorization || operation.controlsPlayback
            if descriptor.requiresForeground { descriptor.allowedContexts = ["mainApplication"] }
            descriptor.presentation = [
                "activity": "native music search, library change or player action with explicit authorization and native errors",
                "result": "original music item artwork, native title/artist, scoped identifier, subscription or playback state",
                "composer": "search text, catalog/library source, exact item IDs and explicit playlist/playback action",
                "open": "use only the optional URL returned by MusicKit for the actual item; no invented deep link"
            ]
            descriptor.documentationURLs = [
                "https://developer.apple.com/documentation/musickit",
                "https://developer.apple.com/documentation/musickit/musiclibrary",
                "https://developer.apple.com/documentation/musickit/applicationmusicplayer",
                "https://developer.apple.com/documentation/musickit/using-automatic-token-generation-for-apple-music-api"
            ]
            descriptor.errorSemantics += [
                "A native successful write/player return sets acknowledged:true; late cancellation does not erase or replay that committed effect.",
                "Native mutation errors retain their original domain/code. The effect may be indeterminate; reconcile current state before retrying.",
                "Unknown fields, nulls, irrelevant parameters, invalid IDs/indices and nonfinite seek times are rejected before any permission request or native operation."
            ]
            let payload = musicExample(operation)
            descriptor.examples = [
                .init(consumer: "swift", language: "swift",
                      code: "let request = try HanlinMusicRequest.decode(#\"" + payload + "\"#)\nlet result = try await HanlinAppleMusicService().execute(request)",
                      verification: "SDK declarations verified; live Music account acceptance NOT_RUN")
            ]
            return descriptor
        }
    }

    private static func musicExample(_ operation: HanlinMusicOperation) -> String {
        let extra: String
        switch operation {
        case .catalogSearch, .librarySearch: extra = #","term":"piano","kinds":["song"],"limit":10"#
        case .libraryItems: extra = #","kind":"song","limit":10,"offset":0"#
        case .catalogItem, .libraryItem: extra = #","kind":"song","identifier":"<native item ID>""#
        case .createPlaylist: extra = #","name":"Hanlin playlist""#
        case .editPlaylist: extra = #","identifier":"<native library playlist ID>","name":"Updated playlist""#
        case .addToLibrary: extra = #","item":{"source":"catalog","kind":"song","identifier":"<native song ID>"}"#
        case .addToPlaylist: extra = #","identifier":"<native library playlist ID>","item":{"source":"catalog","kind":"song","identifier":"<native song ID>"}"#
        case .setQueue, .insertQueue: extra = #","items":[{"source":"catalog","kind":"song","identifier":"<native song ID>"}]"#
        case .seek: extra = #","seconds":30"#
        case .setRepeat: extra = #","repeatMode":"none""#
        case .setShuffle: extra = #","shuffleMode":"off""#
        default: extra = ""
        }
        return "{\"operation\":\"" + operation.rawValue + "\"" + extra + "}"
    }
}
