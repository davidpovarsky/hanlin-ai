#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation
import UIKit

/// A thin consumer of the original RoomPlan Host and VisionKit presentation.
/// Routes select immutable options; only the original NativeAppSession supplies authority.
@MainActor
@Observable
final class HanlinAppleRoomPlanController {
    typealias CapabilitiesProvider = @MainActor () throws -> HanlinAppleRoomPlanCapabilities
    typealias CameraAccessOperation = @MainActor () async throws -> Bool
    typealias CaptureOperation = @MainActor (
        HanlinAppleRoomPlanRequest, HanlinAppleVisionKitPresentation,
        @escaping @MainActor @Sendable (HanlinAppleRoomPlanProgress) -> Void
    ) async throws -> HanlinAppleRoomPlanHostResult

    enum OptionalFlag: String, CaseIterable {
        case systemDefault, enabled, disabled
        var value: Bool? {
            switch self { case .systemDefault: nil; case .enabled: true; case .disabled: false }
        }
        init(_ value: Bool?) {
            self = value.map { $0 ? .enabled : .disabled } ?? .systemDefault
        }
    }
    enum ExportChoice: String, CaseIterable {
        case systemDefault, none, nativeJSON, usdz, both
        var formats: [HanlinAppleRoomPlanExportFormat]? {
            switch self {
            case .systemDefault: nil
            case .none: []
            case .nativeJSON: [.nativeJSON]
            case .usdz: [.usdz]
            case .both: [.nativeJSON, .usdz]
            }
        }
    }
    enum USDChoice: String, CaseIterable {
        case systemDefault, mesh, parametric
        var value: HanlinAppleRoomPlanUSDMode? {
            switch self { case .systemDefault: nil; case .mesh: .mesh; case .parametric: .parametric }
        }
    }

    private(set) var request: HanlinAppleRoomPlanRequest
    let hasInitialRequest: Bool
    private(set) var coachingChoice = OptionalFlag.systemDefault
    private(set) var modelChoice = OptionalFlag.systemDefault
    private(set) var exportChoice = ExportChoice.systemDefault
    private(set) var usdChoice = USDChoice.systemDefault
    private(set) var timeoutText = ""
    private(set) var configurationError: String?
    private(set) var capabilities: HanlinAppleRoomPlanCapabilities?
    private(set) var latestProgress: HanlinAppleRoomPlanProgress?
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    private(set) var isCancellationRequested = false

    private var storedResult: HanlinAppleRoomPlanHostResult?
    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let hostContext: HanlinHostCallContext
    @ObservationIgnored private let readCapabilities: CapabilitiesProvider
    @ObservationIgnored private let requestCamera: CameraAccessOperation
    @ObservationIgnored private let capture: CaptureOperation
    @ObservationIgnored private weak var anchor: UIViewController?
    @ObservationIgnored private var nativePresentation: HanlinAppleVisionKitNativePresentation?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var revokedGeneration: UUID?
    @ObservationIgnored private var resultGeneration: UUID?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var needsPassiveRefresh = false

    var canInteract: Bool { !session.isClosed && isVisible && isForeground && isActive && !isWorking }
    var canEditOptions: Bool { canInteract && !hasInitialRequest }
    var canOpen: Bool {
        canInteract && configurationError == nil
            && capabilities?.platformSupported == true && capabilities?.hardwareSupported == true
            && capabilities?.cameraUsageDescriptionPresent == true
            && capabilities?.cameraAuthorization == .authorized
    }
    var canRequestCameraAccess: Bool {
        canInteract && capabilities?.platformSupported == true && capabilities?.hardwareSupported == true
            && capabilities?.cameraUsageDescriptionPresent == true
            && capabilities?.cameraAuthorization == .notDetermined
    }
    var result: HanlinAppleRoomPlanHostResult? {
        guard let storedResult else { return nil }
        guard !session.isClosed, isForeground,
              isVisible || nativePresentation?.ownsPresentation == true else {
            return storedResult.redactingForContextFailure(HanlinAppleVisionKitRoute.Failure.invalidSession)
        }
        return storedResult
    }

    /// Overview is a trusted local navigation choice, never decoded from route JSON.
    /// Injected closures use the actual original Host/native DTOs for App boundary tests.
    init(context: NativeAppContext, overview: Bool = false,
         capabilities: CapabilitiesProvider? = nil, cameraAccess: CameraAccessOperation? = nil,
         capture: CaptureOperation? = nil) throws {
        let initial: HanlinAppleRoomPlanRequest?
        if overview { initial = nil }
        else {
            guard let routed = try HanlinAppleVisionKitRoute.roomPlanRequest(from: context.initialRoute) else {
                throw HanlinAppleVisionKitRoute.Failure.invalidRoute
            }
            initial = routed
        }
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
        hasInitialRequest = initial != nil
        request = initial ?? .init(operation: .captureRoom)
        readCapabilities = capabilities ?? {
            try HanlinHostServicesBroker.shared.systemServices.roomPlanCapabilities(context: original)
        }
        requestCamera = cameraAccess ?? {
            try await HanlinHostServicesBroker.shared.systemServices.requestCameraAccess(context: original)
        }
        self.capture = capture ?? { request, presentation, progress in
            #if canImport(RoomPlan)
            return try await HanlinHostServicesBroker.shared.systemServices.captureRoomPlan(
                request, presentation: presentation, context: original, progress: progress)
            #else
            throw HanlinAppleRoomPlanError.unsupported
            #endif
        }
    }

    func attach(_ controller: UIViewController?) {
        anchor = controller
        if controller == nil { invalidate() }
    }
    func open() { refreshAvailability() }
    func refreshAvailability() {
        guard !session.isClosed, isVisible, isForeground, !isWorking else { return }
        needsPassiveRefresh = false
        do { capabilities = try readCapabilities(); errorMessage = nil }
        catch { capabilities = nil; errorMessage = Self.message(for: error) }
    }
    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        isVisible = visible; isForeground = foreground; isActive = active
        if !foreground || (!visible && nativePresentation?.ownsPresentation != true) { invalidate() }
        else { refreshAfterJoinOrRestoration() }
    }
    /// The real current View calls this synchronously; cancelled tasks never perform the passive Host read.
    func operationDidJoin() { refreshAfterJoinOrRestoration() }

    func chooseCoaching(_ value: OptionalFlag) {
        guard canEditOptions else { return }; coachingChoice = value; rebuildDraft()
    }
    func chooseModel(_ value: OptionalFlag) {
        guard canEditOptions else { return }; modelChoice = value; rebuildDraft()
    }
    func chooseExports(_ value: ExportChoice) {
        guard canEditOptions else { return }
        exportChoice = value
        if value.formats?.contains(.usdz) != true { usdChoice = .systemDefault }
        rebuildDraft()
    }
    func chooseUSDMode(_ value: USDChoice) {
        guard canEditOptions, exportChoice.formats?.contains(.usdz) == true else { return }
        usdChoice = value; rebuildDraft()
    }
    func setTimeoutText(_ value: String) {
        guard canEditOptions else { return }; timeoutText = value; rebuildDraft()
    }
    private func rebuildDraft() {
        let text = timeoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeout: Double?
        if text.isEmpty { timeout = nil }
        else {
            guard let number = Double(text), number.isFinite else {
                configurationError = Self.text("invalidTimeout"); return
            }
            timeout = number
        }
        let candidate = HanlinAppleRoomPlanRequest(operation: .captureRoom,
            isCoachingEnabled: coachingChoice.value, isModelEnabled: modelChoice.value,
            exportFormats: exportChoice.formats, usdMode: usdChoice.value, timeoutSeconds: timeout)
        do {
            try candidate.validate()
            request = candidate; configurationError = nil
        } catch { configurationError = Self.text("invalidOptions") }
    }

    /// This separate explicit action only requests camera authorization; it never starts a capture.
    func requestCameraAccess() {
        guard canRequestCameraAccess else { return }
        let token = startOperation()
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.finishOperation(token) }
            do {
                try Task.checkCancellation(); try self.requireCurrent(token)
                _ = try await self.requestCamera()
                try Task.checkCancellation(); try self.requireCurrent(token)
            } catch { self.report(error, token: token) }
        }
        task = work; taskRegistration = session.track(work)
    }

    /// Only the explicit Open button reaches this method. Native Start/Stop/Cancel
    /// remain the original presentation controls over the single RoomCaptureView.
    func beginCapture() {
        guard canOpen else { return }
        let sealedRequest = request
        let token = startOperation()
        storedResult = nil; resultGeneration = nil; latestProgress = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.finishOperation(token) }
            do {
                try sealedRequest.validate()
                try Task.checkCancellation(); try self.requireCurrent(token)
                let returned = try await self.capture(sealedRequest, self.presentation(token)) { [weak self] progress in
                    guard let self else { return }
                    do { try self.requireCurrent(token); try Task.checkCancellation() }
                    catch { return }
                    self.latestProgress = progress
                }
                guard returned.nativeResult.operation == .captureRoom else {
                    throw HanlinAppleVisionKitRoute.Failure.invalidRoute
                }
                // Native exports may already be committed. Later cancellation or
                // context loss annotates and withholds locators, never discards receipts.
                let accepted: HanlinAppleRoomPlanHostResult
                do {
                    try Task.checkCancellation(); try self.requireCurrent(token)
                    accepted = returned
                } catch { accepted = returned.redactingForContextFailure(error) }
                self.storedResult = accepted
                self.resultGeneration = token
                if accepted.resultWithheld { self.latestProgress = nil }
            } catch { self.report(error, token: token) }
        }
        task = work; taskRegistration = session.track(work)
    }

    func cancelCurrentCapture() {
        guard isWorking else { return }
        isCancellationRequested = true
        revokedGeneration = generation
        nativePresentation?.cancel()
        task?.cancel()
    }
    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        invalidate()
    }
    func waitForCurrentOperation() async { await task?.value }

    func verifiedFileURL(_ file: NativeUIFileReference) async throws -> URL {
        guard canInteract, let result, let identity = resultGeneration else {
            throw HanlinAppleVisionKitRoute.Failure.outputNotOwned
        }
        try Self.requireOwnedFile(file, result: result, context: hostContext)
        let snapshot = try await HanlinFileService.openReadSnapshot(
            virtualPath: file.virtualPath, area: .documents, context: hostContext,
            expectedByteCount: file.byteCount, expectedSHA256: file.sha256)
        defer { try? snapshot.handle.close() }
        try Task.checkCancellation()
        try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
        guard canInteract, resultGeneration == identity, let current = self.result else {
            throw HanlinAppleVisionKitRoute.Failure.invalidSession
        }
        try Self.requireOwnedFile(file, result: current, context: hostContext)
        return snapshot.url
    }

    /// Pure receipt/scope checks precede the original FileService snapshot. This
    /// does not resolve a path or manufacture file authorization.
    static func requireOwnedFile(_ file: NativeUIFileReference, result: HanlinAppleRoomPlanHostResult,
                                 context: HanlinHostCallContext) throws {
        guard !result.resultWithheld,
              result.hostOutputs.contains(where: { $0.committed && $0.file == file }) else {
            throw HanlinAppleVisionKitRoute.Failure.outputNotOwned
        }
        let expected: (NativeUIFileScope, String?) = switch context.storageScope {
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .agent: (.agent, nil)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        guard file.scope == expected.0, file.ownerID == expected.1, file.area == .documents,
              file.scope != .agent || file.agentWorkspace == context.agentWorkspace else {
            throw HanlinAppleVisionKitRoute.Failure.outputNotOwned
        }
    }

    private func startOperation() -> UUID {
        let token = UUID()
        generation = token; revokedGeneration = nil
        isWorking = true; isCancellationRequested = false; errorMessage = nil
        return token
    }
    private func finishOperation(_ token: UUID) {
        guard generation == token else { return }
        if let registration = taskRegistration { session.finishTask(registration) }
        taskRegistration = nil; task = nil; generation = nil; nativePresentation = nil
        needsPassiveRefresh = true
        isWorking = false
    }
    private func refreshAfterJoinOrRestoration() {
        guard needsPassiveRefresh, canInteract else { return }
        needsPassiveRefresh = false
        do { capabilities = try readCapabilities() }
        catch { capabilities = nil }
    }
    private func report(_ error: any Error, token: UUID) {
        guard generation == token, !(error is CancellationError), !session.isClosed, isForeground,
              isVisible || nativePresentation?.ownsPresentation == true else { return }
        errorMessage = Self.message(for: error)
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
        needsPassiveRefresh = true; revokedGeneration = generation
        nativePresentation?.cancel(); task?.cancel()
        capabilities = nil; latestProgress = nil
        if let storedResult {
            self.storedResult = storedResult.redactingForContextFailure(HanlinAppleVisionKitRoute.Failure.invalidSession)
        }
    }
    private static func message(for error: any Error) -> String {
        if let route = error as? HanlinAppleVisionKitRoute.Failure { return route.localizedDescription }
        guard let native = error as? HanlinAppleRoomPlanError else { return text("operationFailed") }
        switch native {
        case .invalidRequest: return text("invalidOptions")
        case .unsupported: return text("unsupported")
        case .unavailable: return text("unavailable")
        case .workLimit: return text("processingLimit")
        }
    }
    private static func text(_ key: String) -> String { RuntimeL10n.appleNative("roomPlanNative." + key) }
}
#endif
