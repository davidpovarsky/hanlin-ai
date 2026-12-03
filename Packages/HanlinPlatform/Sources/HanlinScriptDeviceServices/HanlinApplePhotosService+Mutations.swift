import Foundation
#if canImport(Photos)
@preconcurrency import Photos
import CoreLocation
import UniformTypeIdentifiers

extension HanlinApplePhotosService {
    @concurrent
    func mutate(_ request: HanlinPhotosOperationRequest, inputs suppliedInputs: [HanlinAppleResourceInput],
                progress: (@Sendable (HanlinApplePhotosProgress) -> Void)?) async throws -> HanlinPhotosOperationResult {
        try Task.checkCancellation()
        let level = request.accessLevel ?? .readWrite
        try Self.requireAuthorization(level)
        try Self.validateVersionedFields(request.fields)
        if request.originalResourceChoice != nil {
            guard #available(iOS 27.0, macOS 27.0, *) else { throw HanlinApplePhotosError.unsupported("original_resource_choice_requires_os_27") }
        }
        var snapshots: [HanlinAppleResourceSnapshot] = []
        defer { for snapshot in snapshots { snapshot.cleanup() } }
        let state = HanlinPhotosMutationState()
        var preparedAssets: [PHAsset] = []
        var preparedAlbums: [PHAssetCollection] = []
        var albumMembers: PHFetchResult<PHAsset>?
        var creationTypes: [PHAssetResourceType] = []
        if let ids = request.assetIDs { preparedAssets = try Self.assets(ids) }
        if let id = request.albumID { preparedAlbums = [try Self.album(id)] }
        if request.operation == .deleteAlbums { preparedAlbums = try (request.albumIDs ?? []).map(Self.album) }
        if request.operation == .createAsset {
            let resources = request.resources!
            guard PHAssetCreationRequest.supportsAssetResourceTypes(resources.map { NSNumber(value: $0.type) }) else {
                throw HanlinApplePhotosError.unsupported("native_resource_combination")
            }
            for resource in resources {
                guard let type = PHAssetResourceType(rawValue: resource.type) else {
                    throw HanlinApplePhotosError.unsupported("native_resource_type:\(resource.type)")
                }
                creationTypes.append(type)
                if let contentType = resource.contentType, UTType(contentType) == nil { throw HanlinPhotosValidation.invalid("invalid_content_type") }
            }
            let inputs = suppliedInputs.isEmpty ? request.inputsBase64!.map { HanlinAppleResourceInput.data(Data(base64Encoded: $0)!) } : suppliedInputs
            for input in inputs {
                snapshots.append(try HanlinAppleResourceAccess.snapshot(input, preservingFileExtension: true,
                    checkCancellation: { try Task.checkCancellation() }))
            }
        }
        if request.operation == .updateAssets {
            for asset in preparedAssets {
                guard asset.canPerform(.properties) else { throw HanlinApplePhotosError.unsupported("asset_properties:\(asset.localIdentifier)") }
                if request.fields?.livePhotoVideoPlaybackEnabled != nil && (!asset.mediaSubtypes.contains(.photoLive) || !asset.canPerform(.content)) {
                    throw HanlinPhotosValidation.invalid("live_photo_playback_requires_live_photo_asset")
                }
            }
        }
        if request.operation == .revertAssets {
            for asset in preparedAssets where !asset.canPerform(.content) {
                throw HanlinApplePhotosError.unsupported("asset_content:\(asset.localIdentifier)")
            }
        }
        if request.operation == .deleteAssets {
            for asset in preparedAssets where !asset.canPerform(.delete) {
                throw HanlinApplePhotosError.unsupported("asset_delete:\(asset.localIdentifier)")
            }
        }
        let requiredAlbumEdit: PHCollectionEditOperation?
        switch request.operation {
        case .renameAlbum: requiredAlbumEdit = .rename
        case .deleteAlbums: requiredAlbumEdit = .delete
        case .createAsset, .addToAlbum: requiredAlbumEdit = .addContent
        case .removeFromAlbum: requiredAlbumEdit = .removeContent
        case .reorderAlbum: requiredAlbumEdit = .rearrangeContent
        default: requiredAlbumEdit = nil
        }
        if let requiredAlbumEdit {
            for album in preparedAlbums where !album.canPerform(requiredAlbumEdit) {
                throw HanlinApplePhotosError.unsupported("album_operation:\(album.localIdentifier)")
            }
        }
        if request.operation == .reorderAlbum {
            let members = PHAsset.fetchAssets(in: preparedAlbums[0], options: nil)
            var currentIDs: [Data] = []
            members.enumerateObjects { asset, _, _ in currentIDs.append(Data(asset.localIdentifier.utf8)) }
            guard Set(currentIDs) == Set((request.assetIDs ?? []).map { Data($0.utf8) }),
                  currentIDs.count == request.assetIDs!.count else {
                throw HanlinApplePhotosError.staleReference("reorder_requires_every_current_album_asset_once")
            }
            albumMembers = members
        }
        // Prepare all throwing values before entering Apple's nonthrowing,
        // atomic transaction block. No source is moved or deleted by creation.
        let fields = try request.fields.map(HanlinPhotosPreparedFields.init)
        let assets = preparedAssets, albums = preparedAlbums, members = albumMembers
        let resources = request.resources ?? [], types = creationTypes
        let immutableInputs = snapshots.map(\.input)
        try Task.checkCancellation()
        progress?(.init(operation: request.operation.rawValue, fractionCompleted: 0))
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHPhotoLibrary.shared().performChanges {
                    // The task can cancel before native mutations are admitted.
                    guard state.begin() else { return }
                    var albumRequest: PHAssetCollectionChangeRequest?
                    if [.createAsset, .renameAlbum, .addToAlbum, .removeFromAlbum, .reorderAlbum].contains(request.operation),
                       let album = albums.first {
                        albumRequest = PHAssetCollectionChangeRequest(for: album, assets: members)
                        guard albumRequest != nil else {
                            state.failPreparation(HanlinApplePhotosError.unavailable("album_change_request_unavailable")); return
                        }
                    }
                    switch request.operation {
                    case .createAsset:
                        let creation = PHAssetCreationRequest.forAsset()
                        for index in resources.indices {
                            let resource = resources[index], options = PHAssetResourceCreationOptions()
                            options.originalFilename = resource.filename
                            options.shouldMoveFile = false
                            if let type = resource.contentType { options.contentType = UTType(type) }
                            switch immutableInputs[index] {
                            case .data(let data): creation.addResource(with: types[index], data: data, options: options)
                            case .fileURL(let url): creation.addResource(with: types[index], fileURL: url, options: options)
                            }
                        }
                        fields?.apply(to: creation)
                        if #available(iOS 27.0, macOS 27.0, *), let choice = request.fields?.originalResourceChoice {
                            creation.originalResourceChoice = choice == "raw" ? .raw : .compressed
                        }
                        if let placeholder = creation.placeholderForCreatedAsset {
                            state.setIDs([placeholder.localIdentifier])
                            albumRequest?.addAssets([placeholder] as NSArray)
                        } else { state.warn("Native creation provided no placeholder identifier; reconcile the committed library before retrying.") }
                    case .updateAssets:
                        for asset in assets { fields!.apply(to: PHAssetChangeRequest(for: asset)) }
                        state.setIDs(assets.map(\.localIdentifier))
                    case .revertAssets:
                        for asset in assets {
                            let change = PHAssetChangeRequest(for: asset)
                            if #available(iOS 27.0, macOS 27.0, *), let choice = request.originalResourceChoice {
                                change.revertAssetContent(to: choice == "raw" ? .raw : .compressed)
                            } else { change.revertAssetContentToOriginal() }
                        }
                        state.setIDs(assets.map(\.localIdentifier))
                    case .deleteAssets:
                        PHAssetChangeRequest.deleteAssets(assets as NSArray)
                        state.setIDs(assets.map(\.localIdentifier))
                    case .createAlbum:
                        let creation = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: request.title!)
                        if !assets.isEmpty { creation.addAssets(assets as NSArray) }
                        state.setIDs([creation.placeholderForCreatedAssetCollection.localIdentifier])
                    case .renameAlbum:
                        albumRequest!.title = request.title!
                        state.setIDs(albums.map(\.localIdentifier))
                    case .deleteAlbums:
                        PHAssetCollectionChangeRequest.deleteAssetCollections(albums as NSArray)
                        state.setIDs(albums.map(\.localIdentifier))
                    case .addToAlbum:
                        albumRequest!.addAssets(assets as NSArray)
                        state.setIDs([request.albumID!] + assets.map(\.localIdentifier))
                    case .removeFromAlbum:
                        albumRequest!.removeAssets(assets as NSArray)
                        state.setIDs([request.albumID!] + assets.map(\.localIdentifier))
                    case .reorderAlbum:
                        if !assets.isEmpty {
                            albumRequest!.replaceAssets(at: IndexSet(integersIn: 0..<assets.count), withAssets: assets as NSArray)
                        }
                        state.setIDs([request.albumID!] + assets.map(\.localIdentifier))
                    default:
                        state.failPreparation(HanlinPhotosValidation.invalid("unexpected_mutation_operation"))
                    }
                } completionHandler: { success, error in
                    if let error { continuation.resume(throwing: error) }
                    else if !success { continuation.resume(throwing: HanlinApplePhotosError.nativeFailure("transaction_returned_false_without_error")) }
                    else if let error = state.preparationError { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
        } onCancel: { state.cancel() }
        // Apple has committed the transaction. Returning CancellationError here
        // would encourage a duplicate write; report the real acknowledgment.
        var result = HanlinPhotosOperationResult(operation: request.operation,
            authorizationStatus: Self.authorizationStatus(for: level), accessLevel: level)
        result.receipt = .init(operationID: "photos." + request.operation.rawValue, ids: state.ids, meaning: .acceptedBySystem)
        result.warnings = state.warnings
        if state.wasCancelled {
            result.warnings.append("Cancellation arrived after native transaction admission. PhotoKit cannot cancel an admitted transaction; the committed receipt is authoritative.")
        }
        if level == .addOnly {
            result.warnings.append("Add-only authorization does not grant permission to query or read the created asset.")
        }
        progress?(.init(operation: request.operation.rawValue, fractionCompleted: 1))
        return result
    }

    private static func validateVersionedFields(_ fields: HanlinPhotosAssetFields?) throws {
        guard let fields else { return }
        let requires27 = fields.rating != nil || fields.caption != nil || fields.keywordsToAdd != nil ||
            fields.keywordsToRemove != nil || fields.livePhotoVideoPlaybackEnabled != nil ||
            fields.originalResourceChoice != nil || (fields.clearFields?.contains("caption") ?? false)
        if requires27 {
            guard #available(iOS 27.0, macOS 27.0, *) else {
                throw HanlinApplePhotosError.unsupported("metadata_edit_requires_os_27")
            }
        }
    }
}

private struct HanlinPhotosPreparedFields: Sendable {
    let original: HanlinPhotosAssetFields
    let creationDate: Date?
    let location: CLLocation?
    init(_ value: HanlinPhotosAssetFields) throws {
        original = value; creationDate = try value.creationDate.map(HanlinPhotosValidation.date)
        if let item = value.location {
            location = CLLocation(coordinate: .init(latitude: item.latitude, longitude: item.longitude),
                altitude: item.altitude ?? 0, horizontalAccuracy: item.horizontalAccuracy ?? -1,
                verticalAccuracy: item.verticalAccuracy ?? -1,
                timestamp: try item.timestamp.map(HanlinPhotosValidation.date) ?? Date())
        } else { location = nil }
    }
    func apply(to request: PHAssetChangeRequest) {
        if original.creationDate != nil { request.creationDate = creationDate }
        if original.location != nil { request.location = location }
        if let favorite = original.favorite { request.isFavorite = favorite }
        if let hidden = original.hidden { request.isHidden = hidden }
        if original.clearFields?.contains("creationDate") == true { request.creationDate = nil }
        if original.clearFields?.contains("location") == true { request.location = nil }
        if #available(iOS 27.0, macOS 27.0, *) {
            if let value = original.rating {
                switch value { case 1: request.rating = .one; case 2: request.rating = .two; case 3: request.rating = .three
                case 4: request.rating = .four; case 5: request.rating = .five; default: request.rating = .unset }
            }
            if let caption = original.caption { request.caption = caption }
            if original.clearFields?.contains("caption") == true { request.caption = nil }
            for keyword in original.keywordsToAdd ?? [] { request.addKeyword(keyword) }
            for keyword in original.keywordsToRemove ?? [] { request.removeKeyword(keyword) }
            if let enabled = original.livePhotoVideoPlaybackEnabled { request.setLivePhotoVideoPlaybackEnabled(enabled) }
        }
    }
}

private final class HanlinPhotosMutationState: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var error: Error?
    private var identifiers: [String] = []
    private var messages: [String] = []
    func begin() -> Bool {
        lock.withLock {
            if cancelled { error = CancellationError(); return false }
            return true
        }
    }
    func cancel() { lock.withLock { cancelled = true } }
    func failPreparation(_ value: Error) { lock.withLock { error = value } }
    func setIDs(_ value: [String]) { lock.withLock { identifiers = value } }
    func warn(_ value: String) { lock.withLock { messages.append(value) } }
    var ids: [String] { lock.withLock { identifiers } }
    var preparationError: Error? { lock.withLock { error } }
    var warnings: [String] { lock.withLock { messages } }
    var wasCancelled: Bool { lock.withLock { cancelled } }
}
#endif
