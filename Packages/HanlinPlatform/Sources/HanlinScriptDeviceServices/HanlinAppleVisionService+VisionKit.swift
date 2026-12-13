import Foundation

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit) && canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
import AVFoundation
import UIKit
import Vision
import VisionKit

extension HanlinAppleVisionService {
    /// Reads native availability only. No permission request, controller presentation or camera start occurs.
    @MainActor
    public func visionKitCapabilities() throws -> HanlinAppleVisionKitCapabilities {
        var supported = false
        var available = false
        var languages: [String] = []
        if #available(iOS 16.0, *) {
            supported = DataScannerViewController.isSupported
            available = DataScannerViewController.isAvailable
            languages = DataScannerViewController.supportedTextRecognitionLanguages
        }
        let symbologies = try VNDetectBarcodesRequest().supportedSymbologies().map(\.rawValue)
        return HanlinAppleVisionKitCapabilities(operation: .capabilities,
            documentCameraSupported: VNDocumentCameraViewController.isSupported,
            dataScannerSupported: supported, dataScannerAvailable: available,
            cameraAuthorization: visionKitCameraAuthorization(),
            supportedTextRecognitionLanguages: languages,
            supportedBarcodeSymbologies: symbologies,
            documentCameraHasNativePageLimit: false, requiresExplicitPresentation: true,
            liveScannerRequiresExplicitStart: true)
    }

    /// The trusted presenter must be supplied by a currently authorized, explicit user action.
    @MainActor
    public func scanDocument(_ request: HanlinAppleVisionKitDocumentRequest,
                             presentation: HanlinAppleVisionKitPresentation,
                             budget: HanlinAppleVisionKitBudget = .standard) async throws -> HanlinAppleVisionKitDocumentResult {
        try request.validate(budget: budget)
        try Task.checkCancellation()
        try presentation.requireCurrent()
        guard VNDocumentCameraViewController.isSupported else {
            throw HanlinAppleVisionKitError.unsupported("VNDocumentCameraViewController")
        }
        try visionKitRequireCameraAdmission()
        let driver = HanlinAppleVisionKitDocumentScanner(request: request, presentation: presentation, budget: budget)
        let result = try await driver.run()
        try presentation.requireCurrent()
        return result
    }

    /// Presents the native scanner but does not start recognition. Only the visible Host's Controls.start does so.
    @available(iOS 16.0, *)
    @MainActor
    public func scanData(_ request: HanlinAppleVisionKitDataRequest,
                         presentation: HanlinAppleVisionKitPresentation,
                         budget: HanlinAppleVisionKitBudget = .standard,
                         progress: (@MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void)? = nil) async throws -> HanlinAppleVisionKitDataResult {
        try request.validate(budget: budget)
        try Task.checkCancellation()
        try presentation.requireCurrent()
        guard DataScannerViewController.isSupported else {
            throw HanlinAppleVisionKitError.unsupported("DataScannerViewController")
        }
        try visionKitRequireCameraAdmission()
        guard DataScannerViewController.isAvailable else {
            throw HanlinAppleVisionKitError.unavailable("DataScannerViewController.isAvailable")
        }
        let driver = try HanlinAppleVisionKitDataScanner(request: request, presentation: presentation,
                                                        budget: budget, progress: progress)
        let result = try await driver.run()
        try presentation.requireCurrent()
        return result
    }
}

@MainActor
func visionKitCameraAuthorization() -> HanlinAppleVisionKitCameraAuthorization {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .notDetermined: return .notDetermined
    case .restricted: return .restricted
    case .denied: return .denied
    case .authorized: return .authorized
    @unknown default: return .unknown
    }
}

@MainActor
func visionKitRequireCameraAdmission() throws {
    let status = visionKitCameraAuthorization()
    guard status == .authorized || status == .notDetermined else {
        throw HanlinAppleVisionKitError.cameraAuthorization(status)
    }
    guard let usage = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String,
          !usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw HanlinAppleVisionKitError.invalidRequest("visionkit_camera_usage_description_required")
    }
    // A native controller may request camera permission after the explicit UI action.
    // The package never calls requestAccess or mutates an AVAudioSession.
}

/// A call-local lifetime, not a camera registry. Native output is Sendable; UIKit never crosses this actor.
@MainActor
final class HanlinAppleVisionKitSession<Output: Sendable>: NSObject, UIAdaptivePresentationControllerDelegate {
    let controller: UIViewController
    let presentation: HanlinAppleVisionKitPresentation
    var beforeDismiss: (@MainActor () -> Void)?
    private(set) var hasNativeCompletion = false
    private(set) var isResolved = false
    private var didRun = false
    private var isPresenting = false
    private var didAttemptPresentation = false
    private var isFinishing = false
    private var result: Result<Output, any Error>?
    private var continuation: CheckedContinuation<Result<Output, any Error>, Never>?

    init(controller: UIViewController, presentation: HanlinAppleVisionKitPresentation) {
        self.controller = controller
        self.presentation = presentation
        super.init()
    }

    func requireCurrent() throws {
        do { try presentation.requireCurrent() }
        catch { resolve(.failure(error)); throw error }
    }

    func run(controls: HanlinAppleVisionKitControls) async throws -> Output {
        guard !didRun else { throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_single_call") }
        didRun = true
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try requireCurrent()
            let completed = await withCheckedContinuation { continuation in
                self.continuation = continuation
                if self.result != nil {
                    Task { @MainActor in await self.finishIfReady() }
                    return
                }
                NotificationCenter.default.addObserver(self, selector: #selector(didEnterBackground),
                    name: UIApplication.didEnterBackgroundNotification, object: nil)
                self.isPresenting = true
                Task { @MainActor in
                    do {
                        try self.requireCurrent()
                        guard self.result == nil else {
                            self.isPresenting = false
                            await self.finishIfReady()
                            return
                        }
                        self.didAttemptPresentation = true
                        self.controller.presentationController?.delegate = self
                        try await self.presentation.present(self.controller, controls)
                        self.controller.presentationController?.delegate = self
                        try self.requireCurrent()
                    } catch {
                        if self.hasNativeCompletion {
                            // Capture may finish before an async presentation callback unwinds.
                            // Preserve that native outcome, while still rejecting a revoked owner.
                            do { try self.requireCurrent() }
                            catch { self.resolve(.failure(error)) }
                        } else {
                            self.resolve(.failure(error))
                        }
                    }
                    self.isPresenting = false
                    await self.finishIfReady()
                }
            }
            let value = try completed.get()
            try requireCurrent()
            return value
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    /// The native didFinish/explicit stop arrived first. A later cancellation joins its bounded handoff.
    func commitNativeCompletion() throws -> Bool {
        try requireCurrent()
        guard !isResolved, !hasNativeCompletion else { return false }
        hasNativeCompletion = true
        return true
    }

    func resolve(_ value: Result<Output, any Error>) {
        guard !isResolved else { return }
        isResolved = true
        result = value
        beforeDismiss?()
        beforeDismiss = nil
        Task { @MainActor in await self.finishIfReady() }
    }

    func cancel() {
        guard !hasNativeCompletion else { return }
        resolve(.failure(CancellationError()))
    }

    @objc private func didEnterBackground() { cancel() }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { cancel() }

    private func finishIfReady() async {
        guard !isPresenting, !isFinishing, let result, let continuation else { return }
        isFinishing = true
        NotificationCenter.default.removeObserver(self)
        if didAttemptPresentation { await presentation.dismiss(controller) }
        self.continuation = nil
        // No post-capture Task.checkCancellation: the first native outcome remains authoritative.
        continuation.resume(returning: result)
    }
}
#endif
