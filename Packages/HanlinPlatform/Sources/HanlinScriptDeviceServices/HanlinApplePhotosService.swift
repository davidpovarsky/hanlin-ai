import Foundation
#if canImport(Photos)
@preconcurrency import Photos
import CoreLocation
import UniformTypeIdentifiers

/// Native PhotoKit business is shared by SDK, host adapters and original widgets.
/// This service never owns an application grant, artifact registry or UI prompt policy.
public struct HanlinApplePhotosService: Sendable {
    public init() {}

    public static func authorizationStatus(for level: HanlinPhotosAccessLevel = .readWrite) -> String {
        switch PHPhotoLibrary.authorizationStatus(for: nativeAccess(level)) {
        case .authorized: "authorized"
        case .limited: "limited"
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .restricted: "restricted"
        @unknown default: "unknown"
        }
    }

    @MainActor
    public static func requestAuthorization(for level: HanlinPhotosAccessLevel = .readWrite) async throws -> String {
        try Task.checkCancellation()
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else {
            throw HanlinApplePhotosError.unavailable("permission_prompt_requires_host_application")
        }
        let key = level == .addOnly ? "NSPhotoLibraryAddUsageDescription" : "NSPhotoLibraryUsageDescription"
        guard let description = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinApplePhotosError.missingUsageDescription(key)
        }
        _ = await PHPhotoLibrary.requestAuthorization(for: nativeAccess(level))
        // Authorization already changed even if a caller cancelled the prompt.
        return authorizationStatus(for: level)
    }

    @concurrent
    public func execute(_ request: HanlinPhotosOperationRequest,
                        inputs: [HanlinAppleResourceInput] = [],
                        progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosOperationResult {
        try await execute(request, inputs: inputs, inputBudget: .standard, progress: progress)
    }

    @concurrent
    public func execute(_ request: HanlinPhotosOperationRequest,
                        inputs: [HanlinAppleResourceInput] = [],
                        inputBudget: HanlinAppleMediaInputBudget,
                        progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosOperationResult {
        try Task.checkCancellation()
        try request.validate(externalInputCount: inputs.count, inputBudget: inputBudget)
        let level = request.accessLevel ?? .readWrite
        var result = HanlinPhotosOperationResult(operation: request.operation,
            authorizationStatus: Self.authorizationStatus(for: level), accessLevel: level)
        switch request.operation {
        case .authorizationStatus: return result
        case .requestAuthorization:
            result.authorizationStatus = try await Self.requestAuthorization(for: level)
            return result
        default: break
        }
        try Self.requireAuthorization(level)
        if request.operation.changesData {
            return try await mutate(request, inputs: inputs, inputBudget: inputBudget, progress: progress)
        }
        switch request.operation {
        case .queryAssets:
            let page = try Self.queryAssets(request.query ?? .init())
            result.assets = page.assets; result.totalCount = page.totalCount
            result.offset = page.offset; result.truncated = page.truncated
            result.inaccessibleAssetIDs = page.inaccessibleAssetIDs
            result.inaccessibleAlbumIDs = page.inaccessibleAlbumIDs
        case .getAsset:
            result.assets = [Self.assetValue(try Self.asset(request.assetID!),
                extended: request.includeExtendedMetadata ?? false)]
        case .listAlbums, .getAlbum:
            let page = try Self.albums(request)
            result.albums = page.items; result.totalCount = page.total
            result.offset = request.offset ?? 0; result.truncated = page.truncated
            result.inaccessibleAlbumIDs = page.inaccessible
        case .listResources:
            result.resources = Self.resourceValues(for: try Self.asset(request.assetID!))
        case .image, .imageData:
            result.artifacts = [try await image(assetID: request.assetID!,
                options: request.imageOptions ?? .init(), nativeData: request.operation == .imageData, progress: progress)]
        case .readResource:
            result.artifacts = [try await resourceData(request.resource!,
                networkAccessAllowed: request.networkAccessAllowed ?? false, progress: progress)]
        case .currentChangeToken:
            result.changeTokenBase64 = try Self.encodeToken(PHPhotoLibrary.shared().currentChangeToken)
        case .changes:
            let bytes = Data(base64Encoded: request.changeTokenBase64!)!
            guard let token = try NSKeyedUnarchiver.unarchivedObject(ofClass: PHPersistentChangeToken.self, from: bytes) else {
                throw HanlinPhotosValidation.invalid("invalid_native_change_token")
            }
            let changes = try PHPhotoLibrary.shared().fetchPersistentChanges(since: token)
            let types = request.objectTypes ?? ["asset", "assetCollection", "collectionList"]
            var latest = request.changeTokenBase64
            for change in changes {
                try Task.checkCancellation()
                latest = try Self.encodeToken(change.changeToken)
                for type in types {
                    let native: PHObjectType = type == "asset" ? .asset : type == "assetCollection" ? .assetCollection : .collectionList
                    let details = try change.changeDetails(for: native)
                    result.changes.append(.init(changeTokenBase64: latest!, objectType: type,
                        insertedIDs: details.insertedLocalIdentifiers.sorted(),
                        updatedIDs: details.updatedLocalIdentifiers.sorted(),
                        deletedIDs: details.deletedLocalIdentifiers.sorted()))
                }
            }
            // Do not replace this with currentChangeToken: changes arriving after
            // enumeration must remain visible to the next incremental request.
            result.changeTokenBase64 = latest
        default: throw HanlinPhotosValidation.invalid("unexpected_read_operation")
        }
        try Task.checkCancellation()
        return result
    }

    /// Synchronous metadata boundary reused by legacy widget providers. Native
    /// fetching and filtering live here once; callers run it off the main actor.
    public static func queryAssets(_ query: HanlinPhotosQuery, cancellationCheck: @escaping @Sendable () -> Bool = { Task.isCancelled }) throws -> HanlinPhotosAssetPage {
        try query.validate(); try requireAuthorization(.readWrite)
        try Task.checkCancellation()
        let options = PHFetchOptions()
        options.includeHiddenAssets = query.includeHidden ?? query.hidden ?? false
        options.includeAllBurstAssets = query.includeAllBurstAssets ?? false
        if #available(iOS 27.0, macOS 27.0, *) { options.prefetchAssetExtendedMetadata = query.includeExtendedMetadata ?? false }
        if let sourceTypes = query.sourceTypes {
            options.includeAssetSourceTypes = sourceTypes.reduce(into: PHAssetSourceType()) { value, type in
                switch type {
                case .userLibrary: value.insert(.typeUserLibrary)
                case .cloudShared: value.insert(.typeCloudShared)
                case .iTunesSynced: value.insert(.typeiTunesSynced)
                }
            }
        }
        var found: [Data: PHAsset] = [:]
        var visibleIDs = Set<Data>(), visibleAlbums = Set<Data>()
        var cancelled = false
        func collect(_ fetch: PHFetchResult<PHAsset>) {
            fetch.enumerateObjects { asset, _, stop in
                if Task.isCancelled || cancellationCheck() { cancelled = true; stop.pointee = true; return }
                let key = Data(asset.localIdentifier.utf8)
                visibleIDs.insert(key)
                found[key] = asset
            }
        }
        if query.assetIDs != nil || query.albumIDs != nil {
            if let ids = query.assetIDs, !ids.isEmpty {
                collect(PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil))
            }
            if let ids = query.albumIDs, !ids.isEmpty {
                let albums = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: ids, options: nil)
                albums.enumerateObjects { album, _, stop in
                    if Task.isCancelled || cancellationCheck() { cancelled = true; stop.pointee = true; return }
                    visibleAlbums.insert(Data(album.localIdentifier.utf8))
                    collect(PHAsset.fetchAssets(in: album, options: options))
                }
            }
        } else if let burst = query.burstIdentifier {
            collect(PHAsset.fetchAssets(withBurstIdentifier: burst, options: options))
        } else {
            collect(PHAsset.fetchAssets(with: options))
        }
        if cancelled || cancellationCheck() { throw CancellationError() }
        let creationStart = try query.creationStart.map(HanlinPhotosValidation.date)
        let creationEnd = try query.creationEnd.map(HanlinPhotosValidation.date)
        let modificationStart = try query.modificationStart.map(HanlinPhotosValidation.date)
        let modificationEnd = try query.modificationEnd.map(HanlinPhotosValidation.date)
        func inDates(_ value: Date?, _ lower: Date?, _ upper: Date?) -> Bool {
            if lower == nil && upper == nil { return true }
            guard let value else { return false }
            return (lower.map { value >= $0 } ?? true) && (upper.map { value <= $0 } ?? true)
        }
        let filtered = found.values.filter { asset in
            (query.mediaTypes.map { $0.contains(mediaName(asset.mediaType)) } ?? true) &&
            (query.subtypeMask.map { asset.mediaSubtypes.rawValue & $0 == $0 } ?? true) &&
            (query.sourceTypes.map { !$0.isEmpty && !asset.sourceType.intersection(options.includeAssetSourceTypes).isEmpty } ?? true) &&
            (options.includeHiddenAssets || !asset.isHidden) &&
            (query.favorite.map { asset.isFavorite == $0 } ?? true) &&
            (query.hidden.map { asset.isHidden == $0 } ?? true) &&
            (query.burstIdentifier.map { asset.burstIdentifier == $0 } ?? true) &&
            inDates(asset.creationDate, creationStart, creationEnd) &&
            inDates(asset.modificationDate, modificationStart, modificationEnd) &&
            (query.minimumDuration.map { asset.duration >= $0 } ?? true) &&
            (query.maximumDuration.map { asset.duration <= $0 } ?? true) &&
            (query.minimumPixelWidth.map { asset.pixelWidth >= $0 } ?? true) &&
            (query.minimumPixelHeight.map { asset.pixelHeight >= $0 } ?? true) &&
            (query.maximumPixelWidth.map { asset.pixelWidth <= $0 } ?? true) &&
            (query.maximumPixelHeight.map { asset.pixelHeight <= $0 } ?? true)
        }.sorted { lhs, rhs in
            for order in query.sort ?? [.init(key: .creationDate)] {
                let comparison: ComparisonResult
                switch order.key {
                case .creationDate: comparison = (lhs.creationDate ?? .distantPast).compare(rhs.creationDate ?? .distantPast)
                case .modificationDate: comparison = (lhs.modificationDate ?? .distantPast).compare(rhs.modificationDate ?? .distantPast)
                case .addedDate: comparison = (lhs.addedDate ?? .distantPast).compare(rhs.addedDate ?? .distantPast)
                case .duration: comparison = compare(lhs.duration, rhs.duration)
                case .pixelWidth: comparison = compare(lhs.pixelWidth, rhs.pixelWidth)
                case .pixelHeight: comparison = compare(lhs.pixelHeight, rhs.pixelHeight)
                case .identifier: comparison = compareIDs(lhs.localIdentifier, rhs.localIdentifier)
                }
                if comparison != .orderedSame { return order.ascending ? comparison == .orderedAscending : comparison == .orderedDescending }
            }
            return compareIDs(lhs.localIdentifier, rhs.localIdentifier) == .orderedAscending
        }
        try Task.checkCancellation()
        if cancellationCheck() { throw CancellationError() }
        let offset = query.offset ?? 0
        let page = Array(filtered.dropFirst(offset).prefix(query.limit ?? filtered.count))
        return .init(assets: page.map { assetValue($0, extended: query.includeExtendedMetadata ?? false) },
            totalCount: filtered.count, offset: offset,
            truncated: offset < filtered.count && page.count < filtered.count - offset,
            inaccessibleAssetIDs: (query.assetIDs ?? []).filter { !visibleIDs.contains(Data($0.utf8)) },
            inaccessibleAlbumIDs: (query.albumIDs ?? []).filter { !visibleAlbums.contains(Data($0.utf8)) })
    }

    static func requireAuthorization(_ level: HanlinPhotosAccessLevel) throws {
        let status = authorizationStatus(for: level)
        guard status == "authorized" || (level == .readWrite && status == "limited") else {
            throw HanlinApplePhotosError.denied(status)
        }
    }
    static func nativeAccess(_ level: HanlinPhotosAccessLevel) -> PHAccessLevel { level == .addOnly ? .addOnly : .readWrite }
    static func mediaName(_ type: PHAssetMediaType) -> HanlinPhotosMediaType {
        switch type { case .image: .image; case .video: .video; case .audio: .audio; default: .unknown }
    }
    static func asset(_ id: String) throws -> PHAsset {
        guard let value = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            throw HanlinApplePhotosError.notFound(id)
        }
        return value
    }
    static func assets(_ ids: [String]) throws -> [PHAsset] {
        var values: [Data: PHAsset] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { value, _, _ in values[Data(value.localIdentifier.utf8)] = value }
        return try ids.map { id in
            guard let value = values[Data(id.utf8)] else { throw HanlinApplePhotosError.notFound(id) }
            return value
        }
    }
    static func album(_ id: String) throws -> PHAssetCollection {
        guard let value = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject else {
            throw HanlinApplePhotosError.notFound(id)
        }
        return value
    }
    static func revision(_ asset: PHAsset) -> Double { (asset.modificationDate ?? asset.creationDate ?? .distantPast).timeIntervalSince1970 }
    static func dateString(_ value: Date?) -> String? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: value)
    }
    static func locationValue(_ location: CLLocation?) -> HanlinPhotosLocation? {
        location.map { .init(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude,
            altitude: $0.altitude, horizontalAccuracy: $0.horizontalAccuracy, verticalAccuracy: $0.verticalAccuracy,
            timestamp: dateString($0.timestamp)) }
    }
    static func assetValue(_ asset: PHAsset, extended: Bool) -> HanlinPhotosAsset {
        var value = HanlinPhotosAsset(id: asset.localIdentifier, revision: revision(asset),
            mediaType: mediaName(asset.mediaType).rawValue, mediaSubtypes: asset.mediaSubtypes.rawValue,
            sourceTypes: asset.sourceType.rawValue, contentType: asset.contentType.identifier,
            pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight,
            creationDate: dateString(asset.creationDate), modificationDate: dateString(asset.modificationDate),
            addedDate: dateString(asset.addedDate), duration: asset.duration, favorite: asset.isFavorite, hidden: asset.isHidden,
            location: locationValue(asset.location), burstIdentifier: asset.burstIdentifier,
            representsBurst: asset.representsBurst, burstSelectionTypes: asset.burstSelectionTypes.rawValue,
            playbackStyle: asset.playbackStyle.rawValue, playbackVariation: asset.playbackVariation.rawValue,
            hasAdjustments: asset.hasAdjustments, adjustmentFormatIdentifier: asset.adjustmentFormatIdentifier,
            adjustmentsState: asset.adjustmentsState.rawValue, adjustmentTimestamp: dateString(asset.adjustmentTimestamp),
            canEditProperties: asset.canPerform(.properties), canEditContent: asset.canPerform(.content), canDelete: asset.canPerform(.delete))
        if #available(iOS 27.0, macOS 27.0, *) {
            value.rating = asset.rating.rawValue
            switch asset.originalResourceChoice {
            case .raw: value.originalResourceChoice = "raw"
            case .compressed: value.originalResourceChoice = "compressed"
            @unknown default: value.originalResourceChoice = "unknown"
            }
            if extended {
                let metadata = asset.extendedMetadata
                value.caption = metadata.caption; value.originalFilename = metadata.originalFilename; value.keywords = metadata.keywords
            }
        }
        return value
    }
    static func albumValue(_ album: PHAssetCollection, count: Bool) -> HanlinPhotosAlbum {
        .init(id: album.localIdentifier, title: album.localizedTitle,
            type: album.assetCollectionType == .smartAlbum ? "smartAlbum" : "album",
            subtype: album.assetCollectionSubtype.rawValue,
            estimatedAssetCount: album.estimatedAssetCount == NSNotFound ? nil : album.estimatedAssetCount,
            assetCount: count ? PHAsset.fetchAssets(in: album, options: nil).count : nil,
            startDate: dateString(album.startDate), endDate: dateString(album.endDate),
            localizedLocationNames: album.localizedLocationNames,
            canAdd: album.canPerform(.addContent), canRemove: album.canPerform(.removeContent),
            canReorder: album.canPerform(.rearrangeContent), canRename: album.canPerform(.rename), canDelete: album.canPerform(.delete))
    }
    static func albums(_ request: HanlinPhotosOperationRequest) throws -> (items: [HanlinPhotosAlbum], total: Int, truncated: Bool, inaccessible: [String]) {
        if request.operation == .getAlbum {
            return ([albumValue(try album(request.albumID!), count: request.includeAssetCount ?? false)], 1, false, [])
        }
        var values: [PHAssetCollection] = []
        if let ids = request.albumIDs {
            PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: ids, options: nil).enumerateObjects { value, _, _ in values.append(value) }
        } else {
            for type in request.albumTypes ?? [.album, .smartAlbum] {
                PHAssetCollection.fetchAssetCollections(with: type == .album ? .album : .smartAlbum, subtype: .any, options: nil)
                    .enumerateObjects { value, _, _ in values.append(value) }
            }
        }
        let found = Set(values.map { Data($0.localIdentifier.utf8) })
        values = values.filter { value in
            (request.albumSubtype.map { value.assetCollectionSubtype.rawValue == $0 } ?? true) &&
            (request.albumTypes.map { $0.contains(value.assetCollectionType == .smartAlbum ? .smartAlbum : .album) } ?? true) &&
            (request.titleContains.map { value.localizedTitle?.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil } ?? true)
        }.sorted {
            let comparison = ($0.localizedTitle ?? "").localizedStandardCompare($1.localizedTitle ?? "")
            return comparison == .orderedSame ? compareIDs($0.localIdentifier, $1.localIdentifier) == .orderedAscending : comparison == .orderedAscending
        }
        let offset = request.offset ?? 0
        let page = Array(values.dropFirst(offset).prefix(request.limit ?? values.count))
        return (page.map { albumValue($0, count: request.includeAssetCount ?? false) }, values.count,
            offset < values.count && page.count < values.count - offset,
            (request.albumIDs ?? []).filter { !found.contains(Data($0.utf8)) })
    }
    static func resourceValues(for asset: PHAsset) -> [HanlinPhotosResource] {
        PHAssetResource.assetResources(for: asset).enumerated().map { index, resource in
            var byteCount: Int?
            let filename: String?
            if #available(iOS 27.0, macOS 27.0, *) { filename = resource.filename; byteCount = resource.dataSize }
            else { filename = resource.originalFilename }
            return .init(reference: .init(assetID: asset.localIdentifier, index: index + 1,
                assetRevision: revision(asset), type: resource.type.rawValue,
                contentType: resource.contentType.identifier, filename: filename),
                pixelWidth: resource.pixelWidth, pixelHeight: resource.pixelHeight, byteCount: byteCount)
        }
    }
    static func resolveResource(_ reference: HanlinPhotosResourceReference) throws -> PHAssetResource {
        let asset = try asset(reference.assetID)
        let resources = PHAssetResource.assetResources(for: asset)
        guard reference.index <= resources.count, reference.index > 0,
              resourceValues(for: asset)[reference.index - 1].reference == reference else {
            throw HanlinApplePhotosError.staleReference(reference.assetID)
        }
        return resources[reference.index - 1]
    }
    static func compare<T: Comparable>(_ a: T, _ b: T) -> ComparisonResult { a == b ? .orderedSame : a < b ? .orderedAscending : .orderedDescending }
    static func compareIDs(_ a: String, _ b: String) -> ComparisonResult {
        a.utf8.elementsEqual(b.utf8) ? .orderedSame : a.utf8.lexicographicallyPrecedes(b.utf8) ? .orderedAscending : .orderedDescending
    }
    static func encodeToken(_ token: PHPersistentChangeToken) throws -> String {
        try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true).base64EncodedString()
    }
}
#else
public struct HanlinApplePhotosService: Sendable {
    public init() {}
    public static func authorizationStatus(for level: HanlinPhotosAccessLevel = .readWrite) -> String { "unsupported" }
    public static func requestAuthorization(for level: HanlinPhotosAccessLevel = .readWrite) async throws -> String {
        throw HanlinApplePhotosError.unsupported("PhotoKit_framework_unavailable")
    }
    public static func queryAssets(_ query: HanlinPhotosQuery, cancellationCheck: @escaping @Sendable () -> Bool = { Task.isCancelled }) throws -> HanlinPhotosAssetPage {
        throw HanlinApplePhotosError.unsupported("PhotoKit_framework_unavailable")
    }
    public func execute(_ request: HanlinPhotosOperationRequest, inputs: [HanlinAppleResourceInput] = [],
                        progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosOperationResult {
        try await execute(request, inputs: inputs, inputBudget: .standard, progress: progress)
    }
    public func execute(_ request: HanlinPhotosOperationRequest, inputs: [HanlinAppleResourceInput] = [],
                        inputBudget: HanlinAppleMediaInputBudget,
                        progress: (@Sendable (HanlinApplePhotosProgress) -> Void)? = nil) async throws -> HanlinPhotosOperationResult {
        throw HanlinApplePhotosError.unsupported("PhotoKit_framework_unavailable")
    }
}
#endif
