#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
import Foundation
import Observation
import CryptoKit
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinScriptDeviceServices
import HanlinPlatformContracts

@MainActor
@Observable
final class HanlinApplePhotosController {
    typealias Operation = @MainActor (HanlinPhotosOperationRequest) async throws -> HanlinPhotosOperationResult
    struct ShareFile: Identifiable {
        let id = UUID()
        let url: URL
    }
    private struct Work: Equatable {
        let sessionID: UUID
        let generation: UUID
    }

    private(set) var assetID: String?
    private(set) var asset: HanlinPhotosAsset?
    private(set) var resources: [HanlinPhotosResource] = []
    private(set) var preview: HanlinPhotosArtifact?
    private(set) var authorizationStatus: String?
    private(set) var warnings: [String] = []
    private(set) var isWorking = false
    private(set) var statusKey = ""
    private(set) var errorMessage: String?
    var previewURL: URL?
    var sharingFile: ShareFile?

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let host: SwiftMiniAppHostServicesAdapter
    @ObservationIgnored private let invoke: Operation
    @ObservationIgnored private var generation: Work?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var registration: UUID?

    /// The injectable operation is a test seam; production always uses the original
    /// platform adapter. The caller never supplies an owner through the route.
    init(context: NativeAppContext, operation: Operation? = nil) throws {
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinApplePhotosRoute.appID else {
            throw HanlinApplePhotosRoute.Failure.invalidSession
        }
        let platform = context.platform
        guard platform.appID == session.appID,
              platform.hostServices.context.appID?.rawValue == session.appID,
              platform.hostServices.context.appSessionID.rawValue == session.id.uuidString.lowercased() else {
            throw HanlinApplePhotosRoute.Failure.invalidSession
        }
        self.session = session
        host = platform.hostServices
        assetID = try HanlinApplePhotosRoute.assetID(from: context.initialRoute)
        let services = platform.hostServices
        invoke = operation ?? { request in
            try request.validate()
            let parameters = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            let json = try await services.invokeApple(operationID: "photos." + request.operation.rawValue,
                parametersJSON: parameters)
            return try await Self.decodeOperation(json)
        }
    }

    func open(options: HanlinPhotosImageOptions) {
        start(statusKey: "photosNative.loading") { token in
            _ = try await self.request(.init(operation: .authorizationStatus), token: token)
            if let id = self.assetID { try await self.load(id, options: options, token: token) }
        }
    }

    func select(assetID: String, options: HanlinPhotosImageOptions) {
        cancel()
        self.assetID = assetID
        asset = nil; resources = []; preview = nil
        previewURL = nil; sharingFile = nil
        open(options: options)
    }

    func authorize(options: HanlinPhotosImageOptions) {
        start(statusKey: "photosNative.requestingAccess") { token in
            var request = HanlinPhotosOperationRequest(operation: .requestAuthorization)
            request.accessLevel = .readWrite
            _ = try await self.request(request, token: token)
            if let id = self.assetID { try await self.load(id, options: options, token: token) }
        }
    }

    func exportPreview(share: Bool) {
        guard let preview else { return }
        start(statusKey: "photosNative.preparingFile") { token in
            try await self.present(preview, share: share, token: token)
        }
    }

    func exportOriginal(version: HanlinPhotosImageVersion, networkAccess: Bool, share: Bool) {
        guard let id = assetID else { return }
        start(statusKey: "photosNative.readingOriginal") { token in
            var request = HanlinPhotosOperationRequest(operation: .imageData)
            request.assetID = id
            var options = HanlinPhotosImageOptions()
            options.version = version; options.networkAccessAllowed = networkAccess
            request.imageOptions = options
            let result = try await self.request(request, token: token)
            guard result.artifacts.count == 1, let artifact = result.artifacts.first, artifact.assetID == id else {
                throw HanlinApplePhotosRoute.Failure.invalidArtifact
            }
            try await self.present(artifact, share: share, token: token)
        }
    }

    func exportResource(_ reference: HanlinPhotosResourceReference, networkAccess: Bool, share: Bool) {
        guard reference.assetID == assetID else { return }
        start(statusKey: "photosNative.readingOriginal") { token in
            var request = HanlinPhotosOperationRequest(operation: .readResource)
            request.resource = reference; request.networkAccessAllowed = networkAccess
            let result = try await self.request(request, token: token)
            guard result.artifacts.count == 1, let artifact = result.artifacts.first, artifact.assetID == reference.assetID else {
                throw HanlinApplePhotosRoute.Failure.invalidArtifact
            }
            try await self.present(artifact, share: share, token: token)
        }
    }

    func selectionUnavailable() {
        cancel()
        errorMessage = HanlinApplePhotosText.string("photosNative.noIdentifier")
    }

    func cancel() {
        generation = nil
        task?.cancel(); task = nil
        if let registration { session.cancelTask(registration) }
        registration = nil
        isWorking = false
    }

    func waitForCurrentOperation() async { await task?.value }

    private func load(_ id: String, options: HanlinPhotosImageOptions, token: Work) async throws {
        try options.validate()
        try requireCurrent(token)
        asset = nil; resources = []; preview = nil
        var get = HanlinPhotosOperationRequest(operation: .getAsset)
        get.assetID = id; get.includeExtendedMetadata = true
        let details = try await request(get, token: token)
        guard details.assets.count == 1, let found = details.assets.first, found.id == id else {
            throw HanlinApplePhotosError.notFound(id)
        }
        asset = found
        var list = HanlinPhotosOperationRequest(operation: .listResources); list.assetID = id
        resources = try await request(list, token: token).resources
        var image = HanlinPhotosOperationRequest(operation: .image)
        image.assetID = id; image.imageOptions = options
        let result = try await request(image, token: token)
        guard result.artifacts.count == 1, let artifact = result.artifacts.first, artifact.assetID == id else {
            throw HanlinApplePhotosRoute.Failure.invalidArtifact
        }
        _ = try await Self.decodeArtifact(artifact)
        try requireCurrent(token)
        preview = artifact
    }

    private func request(_ request: HanlinPhotosOperationRequest, token: Work) async throws -> HanlinPhotosOperationResult {
        try requireCurrent(token)
        try request.validate()
        let result = try await invoke(request)
        try requireCurrent(token)
        guard result.operation == request.operation else { throw HanlinHostError.resultMismatch }
        authorizationStatus = result.authorizationStatus
        for warning in result.warnings where !warnings.contains(warning) { warnings.append(warning) }
        return result
    }

    private func present(_ artifact: HanlinPhotosArtifact, share: Bool, token: Work) async throws {
        try requireCurrent(token)
        let bytes = try await Self.decodeArtifact(artifact)
        try requireCurrent(token)
        let name = Self.fileName(artifact)
        let path = "PhotosPreviews/" + UUID().uuidString.lowercased() + "/" + name
        try await host.writeFile(path: path, data: bytes, area: .cache)
        try requireCurrent(token)
        let url = try await HanlinFileService.physicalURL(for: path, area: .cache,
            scope: host.context.storageScope, context: host.context)
        try requireCurrent(token)
        try await Self.verifyPreparedFile(artifact, bytes: bytes, path: path, name: name,
            ownerID: session.appID, url: url)
        try requireCurrent(token)
        if share { sharingFile = .init(url: url) } else { previewURL = url }
    }

    @concurrent
    private static func decodeOperation(_ json: String) async throws -> HanlinPhotosOperationResult {
        try Task.checkCancellation()
        let result = try JSONDecoder().decode(HanlinPhotosOperationResult.self, from: Data(json.utf8))
        try Task.checkCancellation()
        return result
    }

    @concurrent
    private static func decodeArtifact(_ artifact: HanlinPhotosArtifact) async throws -> Data {
        try Task.checkCancellation()
        let bytes = try artifactData(artifact)
        try Task.checkCancellation()
        return bytes
    }

    @concurrent
    private static func verifyPreparedFile(_ artifact: HanlinPhotosArtifact, bytes: Data,
                                           path: String, name: String, ownerID: String, url: URL) async throws {
        try Task.checkCancellation()
        let proof = NativeUIFileReference(virtualPath: path, area: .cache, scope: .app,
            ownerID: ownerID, fileName: name, mimeType: artifact.mimeType ?? "application/octet-stream",
            byteCount: bytes.count, sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        try NativeUIRetainedFileResolver.verifyBytes(proof, at: url)
    }

    nonisolated static func artifactData(_ artifact: HanlinPhotosArtifact) throws -> Data {
        guard artifact.byteCount >= 0, let bytes = Data(base64Encoded: artifact.dataBase64),
              bytes.count == artifact.byteCount else { throw HanlinApplePhotosRoute.Failure.invalidArtifact }
        return bytes
    }

    static func fileName(_ artifact: HanlinPhotosArtifact) -> String {
        if let name = artifact.filename, !name.isEmpty, name != ".", name != "..",
           !name.contains("/"), !name.contains("\\"), !name.contains("\0") {
            return name
        }
        let ext = UTType(artifact.contentType)?.preferredFilenameExtension ?? "bin"
        return "photo." + ext
    }

    private func requireCurrent(_ token: Work) throws {
        try Task.checkCancellation()
        guard !session.isClosed, session.id == token.sessionID, generation == token else {
            throw HanlinApplePhotosRoute.Failure.staleSession
        }
    }

    private func start(statusKey: String, action: @escaping @MainActor (Work) async throws -> Void) {
        cancel()
        guard !session.isClosed else {
            errorMessage = HanlinApplePhotosText.string("photosNative.sessionEnded")
            return
        }
        let token = Work(sessionID: session.id, generation: UUID())
        generation = token
        self.statusKey = statusKey; isWorking = true; errorMessage = nil; warnings = []
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    self.isWorking = false; self.task = nil
                    if let registration = self.registration { self.session.cancelTask(registration) }
                    self.registration = nil; self.generation = nil
                }
            }
            do { try await action(token); try self.requireCurrent(token) }
            catch is CancellationError { }
            catch {
                if self.generation == token, !self.session.isClosed { self.errorMessage = error.localizedDescription }
            }
        }
        task = work
        registration = session.track(work)
    }
}
#endif
