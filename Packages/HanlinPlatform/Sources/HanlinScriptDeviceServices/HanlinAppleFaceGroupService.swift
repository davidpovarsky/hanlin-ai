import Foundation
#if canImport(MediaIntelligence) && canImport(ImageIO)
import MediaIntelligence
import ImageIO
import UniformTypeIdentifiers
#endif

/// Call/lifetime evidence issued by the original Host from its existing file
/// scope. Neither URL is a JSON argument or a substitute for that Host's grant.
/// The dedicated native directory must be a direct child of the owned root.
public struct HanlinFaceGroupDirectoryGrant: Sendable {
    fileprivate let ownedRoot: URL
    fileprivate let workingDirectory: URL
    private let rootIdentity: Identity
    private let directoryIdentity: Identity
    private let canonicalRoot: String
    private let canonicalDirectory: String

    public init(workingDirectory: URL, withinOwnedRoot ownedRoot: URL) throws {
        let access = Self.beginAccess(root: ownedRoot, directory: workingDirectory)
        defer { Self.endAccess(access, root: ownedRoot, directory: workingDirectory) }
        let admitted = try Self.inspect(root: ownedRoot, directory: workingDirectory)
        self.ownedRoot = ownedRoot
        self.workingDirectory = workingDirectory
        self.rootIdentity = admitted.root
        self.directoryIdentity = admitted.directory
        self.canonicalRoot = admitted.rootPath
        self.canonicalDirectory = admitted.directoryPath
    }

    fileprivate func validate() throws {
        let current = try Self.inspect(root: ownedRoot, directory: workingDirectory)
        guard current.root == rootIdentity, current.directory == directoryIdentity,
              current.rootPath == canonicalRoot, current.directoryPath == canonicalDirectory else {
            throw HanlinAppleFaceGroupError.workingDirectoryChanged
        }
    }
    fileprivate func beginAccess() -> (Bool, Bool) {
        Self.beginAccess(root: ownedRoot, directory: workingDirectory)
    }
    fileprivate func endAccess(_ access: (Bool, Bool)) {
        Self.endAccess(access, root: ownedRoot, directory: workingDirectory)
    }
    private struct Identity: Sendable, Equatable { let device: UInt64; let inode: UInt64 }
    private static func inspect(root: URL, directory: URL) throws ->
        (root: Identity, directory: Identity, rootPath: String, directoryPath: String) {
        func isLocal(_ url: URL) -> Bool {
            url.isFileURL && (url.host == nil || url.host == "" || url.host == "localhost") &&
                url.query == nil && url.fragment == nil &&
                !url.pathComponents.contains("..") && !url.pathComponents.contains(".")
        }
        guard isLocal(root), isLocal(directory), root.path != "/",
              directory.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path,
              directory.standardizedFileURL.path != root.standardizedFileURL.path else {
            throw HanlinAppleFaceGroupError.invalidWorkingDirectory
        }
        func identity(_ url: URL) throws -> Identity {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw HanlinAppleFaceGroupError.invalidWorkingDirectory
            }
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory,
                  let device = attributes[.systemNumber] as? NSNumber,
                  let inode = attributes[.systemFileNumber] as? NSNumber,
                  FileManager.default.isWritableFile(atPath: url.path) else {
                throw HanlinAppleFaceGroupError.invalidWorkingDirectory
            }
            return Identity(device: device.uint64Value, inode: inode.uint64Value)
        }
        let rootID = try identity(root), directoryID = try identity(directory)
        let resolvedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        let resolvedDirectory = directory.standardizedFileURL.resolvingSymlinksInPath()
        guard rootID != directoryID, resolvedRoot.path != "/",
              resolvedDirectory.deletingLastPathComponent().path == resolvedRoot.path,
              resolvedDirectory.lastPathComponent == directory.lastPathComponent else {
            throw HanlinAppleFaceGroupError.invalidWorkingDirectory
        }
        return (rootID, directoryID, resolvedRoot.path, resolvedDirectory.path)
    }
    private static func beginAccess(root: URL, directory: URL) -> (Bool, Bool) {
        #if canImport(Darwin)
        return (root.startAccessingSecurityScopedResource(), directory.startAccessingSecurityScopedResource())
        #else
        return (false, false)
        #endif
    }
    private static func endAccess(_ access: (Bool, Bool), root: URL, directory: URL) {
        #if canImport(Darwin)
        if access.1 { directory.stopAccessingSecurityScopedResource() }
        if access.0 { root.stopAccessingSecurityScopedResource() }
        #endif
    }
}

/// The Host retains this one original analyzer for one admitted directory and
/// owner lifetime. No registry shares native analyzers between owners.
public actor HanlinAppleFaceGroupSession {
    private static let processAdmission = HanlinFaceGroupNativeConstructionAdmission()
    private let grant: HanlinFaceGroupDirectoryGrant
    private var nativeStorage: AnyObject?
    private var busy = false
    private var retired = false

    /// Passive: no native analyzer is constructed until the first admitted call.
    public init(directoryGrant: HanlinFaceGroupDirectoryGrant) { self.grant = directoryGrant }

    fileprivate static func newNativeSessionAvailable() async -> Bool {
        await processAdmission.isAvailable
    }

    /// Revoke further calls after the original Host has drained this lifetime.
    /// The SDK exposes no explicit close receipt; this releases our reference.
    public func close() throws {
        guard !busy else { throw HanlinAppleFaceGroupError.workingDirectoryBusy }
        retired = true
        nativeStorage = nil
    }

    fileprivate func execute(_ request: HanlinFaceGroupRequest, inputs: [HanlinAppleResourceInput]?,
        onObservation: (@Sendable (HanlinFaceGroupImageFaces) async -> Void)?) async throws -> HanlinFaceGroupResult {
        try Task.checkCancellation()
        guard !retired else { throw HanlinAppleFaceGroupError.sessionRetired }
        guard !busy else { throw HanlinAppleFaceGroupError.workingDirectoryBusy }
        busy = true
        defer { busy = false }
        let access = grant.beginAccess()
        defer { grant.endAccess(access) }
        try grant.validate()
        #if canImport(MediaIntelligence) && canImport(ImageIO)
        if #available(macOS 27.0, iOS 27.0, *) {
            return try await native(request, inputs: inputs, onObservation: onObservation)
        }
        #endif
        throw HanlinAppleFaceGroupError.frameworkUnavailable
    }

    #if canImport(MediaIntelligence) && canImport(ImageIO)
    @available(macOS 27.0, iOS 27.0, *)
    private func native(_ request: HanlinFaceGroupRequest,
                        inputs: [HanlinAppleResourceInput]?,
                        onObservation: (@Sendable (HanlinFaceGroupImageFaces) async -> Void)?) async throws -> HanlinFaceGroupResult {
        try Task.checkCancellation()
        var result = HanlinFaceGroupResult(operation: request.operation)
        if request.operation == .purge {
            guard nativeStorage != nil else { throw HanlinAppleFaceGroupError.nativeSessionNotInitialized }
            // Retire before irreversible dispatch, including an uncertain error.
            retired = true
            nativeStorage = nil
            try grant.validate()
            try await FaceGroupAnalyzer.purge(workingDirectory: grant.workingDirectory)
            result.acknowledged = true
            Self.preserveAcknowledgment(&result)
            // Opening an analyzer here would recreate the data just purged.
            return result
        }

        var snapshots: [HanlinAppleResourceSnapshot] = []
        defer { snapshots.forEach { $0.cleanup() } }
        var typedDirectory: URL?
        defer { if let typedDirectory { try? FileManager.default.removeItem(at: typedDirectory) } }
        var assets: [MediaIntelligenceImageAsset] = []
        if request.operation.usesImages {
            let originals: [HanlinAppleResourceInput]
            if let inputs { originals = inputs }
            else { originals = try (request.imagesBase64 ?? []).map { .data(try HanlinFaceGroupRequest.bytes($0)) } }
            let typed = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-face-inputs-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: typed, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            typedDirectory = typed
            for (index, input) in originals.enumerated() {
                try Task.checkCancellation()
                let snapshot = try HanlinAppleResourceAccess.fileSnapshot(input, checkCancellation: { try Task.checkCancellation() })
                snapshots.append(snapshot)
                guard case .fileURL(let url) = snapshot.input else { throw HanlinAppleFaceGroupError.undecodableImage }
                let extensionHint = try Self.validateImage(url)
                var typedURL = typed.appendingPathComponent(String(index))
                if let extensionHint { typedURL.appendPathExtension(extensionHint) }
                try FileManager.default.copyItem(at: url, to: typedURL)
                assets.append(.init(id: .init(request.sourceIdentifiers![index]), kind: .url(typedURL)))
            }
        }
        try Task.checkCancellation()
        // Native image decodability is checked before opening or modifying native state.
        // The framework alone owns the data format and its persistent store.
        try grant.validate()
        let analyzer: FaceGroupAnalyzer
        if let existing = nativeStorage as? FaceGroupAnalyzer { analyzer = existing }
        else {
            // The public SDK has crashed after repeated analyzer construction
            // in one process. Consume this Boolean fence only after resource
            // admission, and never release it on failure, retirement or purge.
            try await Self.processAdmission.admit()
            try Task.checkCancellation()
            // Recheck identity after awaiting the process fence. A changed
            // grant never reaches Apple; the consumed fence remains retired.
            try grant.validate()
            analyzer = try FaceGroupAnalyzer(workingDirectory: grant.workingDirectory)
            nativeStorage = analyzer
        }
        switch request.operation {
        case .state: break
        case .insertOrUpdateImages:
            result.imageObservations = try await collectImages(try await analyzer.insertOrUpdateAssets(assets), observer: onObservation)
            result.acknowledged = true
        case .identifyImages:
            result.imageObservations = try await collectImages(try await analyzer.identifyFaces(in: assets), observer: onObservation)
        case .updateGroups:
            try await analyzer.update()
            result.acknowledged = true
        case .allFaces:
            result.faces = []
            for try await face in analyzer.allFaces { result.faces?.append(Self.face(face)) }
        case .allEntities:
            result.entityIDs = []
            for try await entity in analyzer.allEntities { result.entityIDs?.append(entity.id.rawValue) }
        case .allAssets:
            result.assetIDs = []
            for try await id in analyzer.allAssetIDs { result.assetIDs?.append(id.rawValue) }
        case .allFacesByEntity:
            result.facesByEntity = []
            for try await value in analyzer.allFacesByEntityID {
                result.facesByEntity?.append(.init(entityID: value.entityID.rawValue, faces: value.faces.map(Self.face)))
            }
        case .allAssetsByEntity:
            result.assetsByEntity = []
            for try await value in analyzer.allAssetIDsByEntityID {
                result.assetsByEntity?.append(.init(entityID: value.entityID.rawValue, assetIDs: value.assetIDs.map(\.rawValue)))
            }
        case .facesByID:
            result.faces = []
            let sequence = try analyzer.fetchFaces(request.faceIDs!.map { .init($0) })
            for try await face in sequence { result.faces?.append(Self.face(face)) }
        case .facesForEntities:
            result.facesByEntity = []
            let sequence = try analyzer.fetchFaces(for: request.entityIDs!.map { .init($0) })
            for try await value in sequence {
                result.facesByEntity?.append(.init(entityID: value.entityID.rawValue, faces: value.faces.map(Self.face)))
            }
        case .facesInAssets:
            let sequence = try analyzer.fetchFaces(in: request.assetIDs!.map { .init($0) })
            result.imageObservations = try await collectImages(sequence, observer: nil)
        case .assetsForEntities:
            result.assetsByEntity = []
            let sequence = try analyzer.fetchAssetIDs(for: request.entityIDs!.map { .init($0) })
            for try await value in sequence {
                result.assetsByEntity?.append(.init(entityID: value.entityID.rawValue, assetIDs: value.assetIDs.map(\.rawValue)))
            }
        case .deleteAssets:
            try await analyzer.deleteAssets(request.assetIDs!.map { .init($0) })
            result.acknowledged = true
        case .deleteAllAssets:
            try await analyzer.deleteAllAssets()
            result.acknowledged = true
        case .capabilities, .purge: preconditionFailure("Non-session operations are handled before opening the native analyzer")
        }
        result.state = Self.state(await analyzer.state)
        if result.acknowledged { Self.preserveAcknowledgment(&result) }
        else { try Task.checkCancellation() }
        return result
    }

    /// Consume the actual native sequence to termination before releasing image
    /// snapshots. Observations may precede a native rollback; they are provisional.
    @available(macOS 27.0, iOS 27.0, *)
    private func collectImages<S: AsyncSequence>(_ sequence: S,
        observer: (@Sendable (HanlinFaceGroupImageFaces) async -> Void)?) async throws -> [HanlinFaceGroupImageFaces]
        where S.Element == (assetID: MediaIntelligenceImageAsset.ID, faces: [FaceGroupAnalyzer.Face]) {
        var values: [HanlinFaceGroupImageFaces] = []
        for try await row in sequence {
            let value = HanlinFaceGroupImageFaces(assetID: row.assetID.rawValue, faces: row.faces.map(Self.face))
            values.append(value)
            await observer?(value)
        }
        return values
    }

    @available(macOS 27.0, iOS 27.0, *)
    private static func face(_ value: FaceGroupAnalyzer.Face) -> HanlinFaceGroupFace {
        .init(faceID: value.id.rawValue, assetID: value.assetID.rawValue, entityID: value.entityID?.rawValue,
            bounds: .init(x: Double(value.bounds.origin.x), y: Double(value.bounds.origin.y),
                          width: Double(value.bounds.size.width), height: Double(value.bounds.size.height), coordinateSpace: "native"))
    }
    @available(macOS 27.0, iOS 27.0, *)
    private static func state(_ value: FaceGroupAnalyzer.State) -> String {
        switch value { case .ready: "ready"; case .stale: "stale"; case .updating: "updating"; @unknown default: "unknown_\(value.rawValue)" }
    }
    private static func validateImage(_ url: URL) throws -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetStatus(source) == .statusComplete, CGImageSourceGetCount(source) > 0 else {
            throw HanlinAppleFaceGroupError.undecodableImage
        }
        for index in 0..<CGImageSourceGetCount(source) {
            try Task.checkCancellation()
            guard let image = CGImageSourceCreateImageAtIndex(source, index,
                    [kCGImageSourceShouldCacheImmediately: true] as CFDictionary), image.width > 0, image.height > 0,
                  CGImageSourceGetStatusAtIndex(source, index) == .statusComplete else {
                throw HanlinAppleFaceGroupError.undecodableImage
            }
        }
        guard let uti = CGImageSourceGetType(source) else { throw HanlinAppleFaceGroupError.undecodableImage }
        return UTType(uti as String)?.preferredFilenameExtension
    }
    #endif

    private static func preserveAcknowledgment(_ result: inout HanlinFaceGroupResult) {
        if Task.isCancelled { result.warnings.append("The native mutation completed; cancellation does not undo this acknowledgment.") }
    }
}

/// The original Host supplies a retained session, never a model-supplied path.
public struct HanlinAppleFaceGroupService: Sendable {
    public init() {}

    @concurrent
    public func execute(_ request: HanlinFaceGroupRequest, session: HanlinAppleFaceGroupSession? = nil,
                        inputs: [HanlinAppleResourceInput]? = nil,
                        onObservation: (@Sendable (HanlinFaceGroupImageFaces) async -> Void)? = nil) async throws -> HanlinFaceGroupResult {
        try Task.checkCancellation()
        try request.validate(externalImageCount: inputs?.count)
        if request.operation == .capabilities {
            guard session == nil else { throw HanlinFaceGroupRequest.invalid("capabilities_does_not_use_a_session") }
            var result = HanlinFaceGroupResult(operation: .capabilities)
            result.capabilities = await Self.capabilities
            return result
        }
        guard let session else { throw HanlinAppleFaceGroupError.workingDirectoryRequired }
        return try await session.execute(request, inputs: inputs, onObservation: onObservation)
    }
    static var capabilities: HanlinFaceGroupCapabilities {
      get async {
        let policy = "oneNativeConstructionAdmissionPerProcess;retainOriginalHostSession;neverResetAfterFailureCloseOrPurge"
        #if canImport(MediaIntelligence) && canImport(ImageIO)
        if #available(macOS 27.0, iOS 27.0, *) {
            return .init(apiAvailable: true, minimumOSVersion: "27.0", modelReadiness: "notExposedByNativeAPI",
                workingDirectoryRequirement: "hostIssuedDedicatedDirectoryGrantAndRetainedNativeSession",
                nativeSessionPolicy: policy, newNativeSessionAvailable: await HanlinAppleFaceGroupSession.newNativeSessionAvailable(), unavailableReason: nil)
        }
        #endif
        return .init(apiAvailable: false, minimumOSVersion: "27.0", modelReadiness: "notExposedByNativeAPI",
            workingDirectoryRequirement: "hostIssuedDedicatedDirectoryGrantAndRetainedNativeSession",
            nativeSessionPolicy: policy, newNativeSessionAvailable: false, unavailableReason: "public_MediaIntelligence_API_unavailable")
      }
    }
}

/// A process-lifetime construction fence for the observed native SDK limit.
/// It retains no analyzer, directory or owner and has no release/reset API.
actor HanlinFaceGroupNativeConstructionAdmission {
    private var admitted = false
    var isAvailable: Bool { !admitted }
    func admit() throws {
        try Task.checkCancellation()
        guard !admitted else { throw HanlinAppleFaceGroupError.nativeProcessAlreadyAdmitted }
        admitted = true
    }
}
