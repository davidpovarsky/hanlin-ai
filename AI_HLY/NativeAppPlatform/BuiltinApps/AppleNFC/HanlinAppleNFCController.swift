#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation

@MainActor
@Observable
final class HanlinAppleNFCController {
    typealias CapabilitiesProvider = @MainActor () throws -> HanlinAppleNFCCapabilities
    typealias Operation = @MainActor (HanlinAppleNFCRequest, HanlinAppleNFCPresentation)
        async throws -> HanlinAppleNFCResult

    let request: HanlinAppleNFCRequest
    let hasInitialRequest: Bool
    private(set) var capabilities: HanlinAppleNFCCapabilities?
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    private var completedReceipt: HanlinAppleNFCResult?

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let readCapabilities: CapabilitiesProvider
    @ObservationIgnored private let invoke: Operation
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var revokedGeneration: UUID?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var needsPassiveRefresh = false

    var canInteract: Bool { !session.isClosed && isVisible && isForeground && isActive && !isWorking }
    var canStart: Bool {
        canInteract && capabilities?.platformSupported == true
            && capabilities?.readingAvailable == true && capabilities?.usageDescriptionPresent == true
    }

    /// Even a synchronous session close cannot expose a previous read through
    /// this property before SwiftUI delivers its lifecycle callback.
    var lastReceipt: HanlinAppleNFCResult? {
        guard let completedReceipt else { return nil }
        guard !session.isClosed, isVisible, isForeground else {
            return HanlinSystemServicesBroker.nfcReceipt(
                completedReceipt, afterContextFailure: HanlinAppleNFCRoute.Failure.invalidSession)
        }
        return completedReceipt
    }

    /// Closures are source-only lifecycle observation seams. The production
    /// defaults always call the original Host and native Core NFC implementation.
    init(context: NativeAppContext, capabilities: CapabilitiesProvider? = nil,
         operation: Operation? = nil) throws {
        let initial = try HanlinAppleNFCRoute.request(from: context.initialRoute)
        request = initial ?? .init(operation: .readNDEF)
        hasInitialRequest = initial != nil
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleNFCRoute.appID else {
            throw HanlinAppleNFCRoute.Failure.invalidSession
        }
        let platform = context.platform
        let original = platform.hostServices.context
        guard platform.appID == session.appID, original.appID?.rawValue == session.appID,
              original.appSessionID.rawValue == session.id.uuidString.lowercased(),
              original.canPresentUI else { throw HanlinAppleNFCRoute.Failure.invalidSession }
        self.session = session
        readCapabilities = capabilities ?? {
            try HanlinHostServicesBroker.shared.systemServices.nfcCapabilities(context: original)
        }
        invoke = operation ?? { request, presentation in
            try await HanlinHostServicesBroker.shared.systemServices.executeNFC(
                request, presentation: presentation, context: original)
        }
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
        if !visible || !foreground { invalidate() }
        else { refreshAfterPresentationRestoration() }
        // Core NFC owns its system sheet. Foreground-inactive is allowed for
        // the one existing operation; only a new explicit start needs active.
    }

    /// Called synchronously by the current View after the original operation joins.
    /// This observes availability only; the sealed request is never replayed.
    func operationDidJoin() { refreshAfterPresentationRestoration() }

    /// Only the visible Scan/Write button calls this. Launch, refresh, scene
    /// activation and a returned route never start or replay a native session.
    func begin() {
        guard canStart else { return }
        let sealedRequest = request
        let token = UUID()
        generation = token; revokedGeneration = nil
        isWorking = true; completedReceipt = nil; errorMessage = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil
                    self.generation = nil; self.revokedGeneration = nil; self.isWorking = false
                }
            }
            do {
                try self.requireCurrent(token, active: true)
                let presentation = HanlinAppleNFCPresentation(requireCurrent: { [weak self] in
                    guard let self else { throw HanlinAppleNFCRoute.Failure.invalidSession }
                    try self.requireCurrent(token, active: false)
                })
                let result = try await self.invoke(sealedRequest, presentation)
                guard self.generation == token else { return }
                guard result.operation == sealedRequest.operation else {
                    throw HanlinAppleNFCRoute.Failure.invalidResponse
                }
                do {
                    try self.requireCurrent(token, active: false)
                    self.completedReceipt = result
                } catch {
                    self.completedReceipt = HanlinSystemServicesBroker.nfcReceipt(
                        result, afterContextFailure: error)
                }
                if self.completedReceipt?.contextError != nil {
                    self.errorMessage = Self.text("sessionEnded")
                }
            } catch {
                guard self.generation == token else { return }
                if !(error is CancellationError), !self.session.isClosed,
                   self.isVisible, self.isForeground { self.errorMessage = Self.message(for: error) }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    func cancelCurrentOperation() {
        revokedGeneration = generation
        task?.cancel()
    }

    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        invalidate()
    }

    func waitForCurrentOperation() async { await task?.value }

    private func requireCurrent(_ token: UUID, active: Bool) throws {
        try Task.checkCancellation()
        guard generation == token, revokedGeneration != token, !session.isClosed,
              isVisible, isForeground, !active || isActive else {
            throw HanlinAppleNFCRoute.Failure.invalidSession
        }
    }

    private func invalidate() {
        needsPassiveRefresh = true
        revokedGeneration = generation
        task?.cancel()
        capabilities = nil
        if let completedReceipt {
            self.completedReceipt = HanlinSystemServicesBroker.nfcReceipt(
                completedReceipt, afterContextFailure: HanlinAppleNFCRoute.Failure.invalidSession)
        }
    }

    private func refreshAfterPresentationRestoration() {
        guard needsPassiveRefresh, canInteract else { return }
        needsPassiveRefresh = false
        // The current View owns this passive observation after cancelled cleanup.
        // Keep any operation error and native receipt; manual Refresh reports a
        // new availability error through the original explicit refresh path.
        do { capabilities = try readCapabilities() }
        catch { capabilities = nil }
    }

    private static func message(for error: any Error) -> String {
        if let route = error as? HanlinAppleNFCRoute.Failure { return route.localizedDescription }
        guard let native = error as? HanlinAppleNFCError else { return text("operationFailed") }
        let key: String = switch native {
        case .invalidRequest: "invalidRequest"
        case .unsupportedPlatform: "unsupported"
        case .unavailable: "unavailable"
        case .requiresForeground: "foregroundRequired"
        case .missingUsageDescription: "configurationUnavailable"
        }
        return text(key)
    }

    private static func text(_ key: String) -> String { RuntimeL10n.appleNative("nfcNative." + key) }
}
#endif
