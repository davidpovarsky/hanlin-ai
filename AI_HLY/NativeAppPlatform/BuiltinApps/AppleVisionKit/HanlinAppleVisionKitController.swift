#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation
import UIKit

@MainActor
@Observable
final class HanlinAppleVisionKitController {
    typealias CapabilitiesProvider = @MainActor () throws -> HanlinAppleVisionKitCapabilities
    typealias CameraAccessOperation = @MainActor () async throws -> Bool
    typealias DocumentOperation = @MainActor (HanlinAppleVisionKitDocumentRequest, HanlinAppleVisionKitPresentation)
        async throws -> HanlinAppleVisionKitDocumentHostResult
    typealias DataOperation = @MainActor (HanlinAppleVisionKitDataRequest, HanlinAppleVisionKitPresentation,
        @escaping @MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void) async throws -> HanlinAppleVisionKitDataResult
    enum Mode: String, CaseIterable { case document, data }

    private(set) var mode: Mode
    private(set) var request: HanlinAppleVisionKitRoute.Request
    private(set) var capabilities: HanlinAppleVisionKitCapabilities?
    private(set) var documentResult: HanlinAppleVisionKitDocumentHostResult?
    private(set) var dataResult: HanlinAppleVisionKitDataResult?
    private(set) var latestSnapshot: HanlinAppleVisionKitDataSnapshot?
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    let hasInitialRequest: Bool

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let hostContext: HanlinHostCallContext
    @ObservationIgnored private let readCapabilities: CapabilitiesProvider
    @ObservationIgnored private let requestCamera: CameraAccessOperation
    @ObservationIgnored private let document: DocumentOperation
    @ObservationIgnored private let data: DataOperation
    @ObservationIgnored private weak var anchor: UIViewController?
    @ObservationIgnored private var nativePresentation: HanlinAppleVisionKitNativePresentation?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var revokedGeneration: UUID?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false

    var canInteract: Bool { !session.isClosed && isVisible && isForeground && isActive && !isWorking }
    var canOpen: Bool {
        guard canInteract, capabilities?.cameraAuthorization == .authorized else { return false }
        return mode == .document ? capabilities?.documentCameraSupported == true
            : capabilities?.dataScannerSupported == true && capabilities?.dataScannerAvailable == true
    }

    var canRequestCameraAccess: Bool {
        canInteract && capabilities?.cameraAuthorization == .notDetermined
            && (capabilities?.documentCameraSupported == true || capabilities?.dataScannerSupported == true)
    }

    /// Lifecycle test seams use original request/result/presentation types, never route authority.
    init(context: NativeAppContext, capabilities: CapabilitiesProvider? = nil,
         cameraAccess: CameraAccessOperation? = nil, document: DocumentOperation? = nil, data: DataOperation? = nil) throws {
        let initial = try HanlinAppleVisionKitRoute.request(from: context.initialRoute)
        hasInitialRequest = initial != nil
        let resolvedRequest = initial ?? .document(.init())
        request = resolvedRequest
        mode = if case .document = resolvedRequest { .document } else { .data }
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleVisionKitRoute.appID else {
            throw HanlinAppleVisionKitRoute.Failure.invalidSession
        }
        let platform = context.platform
        let original = platform.hostServices.context
        guard platform.appID == session.appID, original.appID?.rawValue == session.appID,
              original.appSessionID.rawValue == session.id.uuidString.lowercased(), original.canPresentUI else {
            throw HanlinAppleVisionKitRoute.Failure.invalidSession
        }
        self.session = session
        hostContext = original
        readCapabilities = capabilities ?? {
            try HanlinHostServicesBroker.shared.systemServices.visionKitCapabilities(context: original)
        }
        requestCamera = cameraAccess ?? {
            try await HanlinHostServicesBroker.shared.systemServices.requestCameraAccess(context: original)
        }
        self.document = document ?? { request, presentation in
            try await HanlinHostServicesBroker.shared.systemServices.scanVisionKitDocument(
                request, presentation: presentation, context: original)
        }
        self.data = data ?? { request, presentation, progress in
            try await HanlinHostServicesBroker.shared.systemServices.scanVisionKitData(
                request, presentation: presentation, context: original, progress: progress)
        }
    }

    func attach(_ controller: UIViewController?) {
        anchor = controller
        if controller == nil { invalidate() }
    }
    func open() { refreshAvailability() }
    func refreshAvailability() {
        guard !session.isClosed, isVisible, isForeground, !isWorking else { return }
        do { capabilities = try readCapabilities(); errorMessage = nil }
        catch { capabilities = nil; errorMessage = Self.message(for: error) }
    }
    /// A separate user action uses the existing camera authorization path. It never opens or starts scanning.
    func requestCameraAccess() {
        guard canRequestCameraAccess else { return }
        let token = UUID()
        generation = token; revokedGeneration = nil; isWorking = true; errorMessage = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil; self.generation = nil; self.isWorking = false
                    if self.isVisible && self.isForeground && !self.session.isClosed { self.refreshAvailability() }
                }
            }
            do {
                try Task.checkCancellation()
                try self.requireCurrent(token)
                _ = try await self.requestCamera()
                try self.requireCurrent(token)
            } catch {
                if !self.session.isClosed && self.isVisible && self.isForeground && !(error is CancellationError) {
                    self.errorMessage = Self.text("cameraDenied")
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    func chooseMode(_ mode: Mode) {
        guard canInteract, !hasInitialRequest else { return }
        self.mode = mode
        request = mode == .document ? .document(.init()) : .data(.init())
        clearResults()
    }
    func chooseDocumentOutput(_ output: HanlinAppleVisionKitDocumentOutput) {
        guard canInteract, !hasInitialRequest, case var .document(value) = request else { return }
        value.output = output
        request = .document(value)
    }
    var documentOutput: HanlinAppleVisionKitDocumentOutput {
        if case .document(let value) = request { return value.output ?? .imagesAndPDF }
        return .imagesAndPDF
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        isVisible = visible; isForeground = foreground; isActive = active
        // A native modal may cover its own root view. It remains the original
        // visible session while UIKit confirms that this invocation owns it.
        if !foreground || (!visible && nativePresentation?.ownsPresentation != true) { invalidate() }
    }

    /// Only the visible Open button calls this. Launch/refresh/foreground never replay a scan.
    func beginScan() {
        guard canOpen else { return }
        let sealedRequest = request
        let token = UUID()
        generation = token
        revokedGeneration = nil
        isWorking = true
        clearResults()
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil; self.generation = nil
                    self.nativePresentation = nil; self.isWorking = false
                }
            }
            do {
                try Task.checkCancellation()
                try self.requireCurrent(token)
                let presentation = self.presentation(token)
                switch sealedRequest {
                case .document(let request):
                    let result = try await self.document(request, presentation)
                    try self.requireCurrent(token)
                    self.documentResult = result
                    if result.resultWithheld { self.errorMessage = Self.text("sessionEnded") }
                case .data(let request):
                    let result = try await self.data(request, presentation) { [weak self] snapshot in
                        guard let self else { return }
                        do { try self.requireCurrent(token) } catch { return }
                        self.latestSnapshot = snapshot
                        self.nativePresentation?.update(snapshot)
                    }
                    try self.requireCurrent(token)
                    self.dataResult = result
                    self.latestSnapshot = result.snapshot
                }
            } catch {
                guard self.generation == token else { return }
                if !(error is CancellationError), !self.session.isClosed, self.isForeground,
                   self.isVisible || self.nativePresentation?.ownsPresentation == true {
                    self.errorMessage = Self.message(for: error)
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    func cancelCurrentScan() {
        nativePresentation?.cancel()
        task?.cancel()
    }
    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        invalidate()
    }
    func waitForCurrentOperation() async { await task?.value }

    func verifiedFileURL(_ file: NativeUIFileReference) async throws -> URL {
        guard canInteract, documentResult?.hostOutputs.contains(where: { $0.committed && $0.file == file }) == true else {
            throw HanlinAppleVisionKitRoute.Failure.outputNotOwned
        }
        let expected: (NativeUIFileScope, String?) = switch hostContext.storageScope {
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .agent: (.agent, nil)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        guard file.scope == expected.0, file.ownerID == expected.1, file.area == .documents,
              file.scope != .agent || file.agentWorkspace == hostContext.agentWorkspace else {
            throw HanlinAppleVisionKitRoute.Failure.outputNotOwned
        }
        let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath, area: .documents,
            context: hostContext, expectedByteCount: file.byteCount, expectedSHA256: file.sha256)
        defer { try? snapshot.handle.close() }
        try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
        guard canInteract, documentResult?.hostOutputs.contains(where: { $0.file == file }) == true else {
            throw HanlinAppleVisionKitRoute.Failure.invalidSession
        }
        return snapshot.url
    }

    private func presentation(_ token: UUID) -> HanlinAppleVisionKitPresentation {
        .init(requireCurrent: { [weak self] in
            guard let self else { throw HanlinAppleVisionKitRoute.Failure.invalidSession }
            try self.requireCurrent(token)
        }, present: { [weak self] native, controls in
            guard let self else { throw HanlinAppleVisionKitRoute.Failure.invalidSession }
            try self.requireCurrent(token)
            guard let anchor = self.anchor, self.nativePresentation == nil else {
                throw HanlinAppleVisionKitRoute.Failure.unavailable
            }
            let display = HanlinAppleVisionKitNativePresentation(controller: native, controls: controls,
                requireUserAction: { [weak self] in
                    guard let self, self.isActive else { throw HanlinAppleVisionKitRoute.Failure.invalidSession }
                    try self.requireCurrent(token)
                })
            self.nativePresentation = display
            try await display.present(from: anchor)
            try self.requireCurrent(token)
        }, dismiss: { [weak self] native in
            guard let self, let display = self.nativePresentation, display.nativeController === native else { return }
            await display.dismiss()
            if self.nativePresentation === display { self.nativePresentation = nil }
        })
    }

    private func requireCurrent(_ token: UUID) throws {
        guard generation == token, revokedGeneration != token, !session.isClosed, isForeground,
              isVisible || nativePresentation?.ownsPresentation == true else {
            throw HanlinAppleVisionKitRoute.Failure.invalidSession
        }
    }
    private func invalidate() {
        revokedGeneration = generation
        nativePresentation?.cancel()
        task?.cancel()
        clearResults()
        capabilities = nil
    }
    private func clearResults() {
        documentResult = nil; dataResult = nil; latestSnapshot = nil; errorMessage = nil
    }
    private static func message(for error: Error) -> String {
        guard let error = error as? HanlinAppleVisionKitError else { return text("operationFailed") }
        switch error {
        case .cameraAuthorization: return text("cameraDenied")
        case .unsupported: return text("unsupported")
        case .unavailable: return text("unavailable")
        case .invalidRequest: return text("invalidRoute")
        case .policyExceeded: return text("limitExceeded")
        case .nativeFailure, .invalidLifecycle: return text("operationFailed")
        }
    }
    private static func text(_ key: String) -> String { RuntimeL10n.appleNative("visionKitNative." + key) }
}
#endif
