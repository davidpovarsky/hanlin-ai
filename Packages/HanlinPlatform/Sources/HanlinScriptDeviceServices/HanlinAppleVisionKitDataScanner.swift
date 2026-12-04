import Foundation

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import UIKit
import Vision
import VisionKit

@available(iOS 16.0, *)
@MainActor
final class HanlinAppleVisionKitDataScanner: NSObject, DataScannerViewControllerDelegate {
    private let budget: HanlinAppleVisionKitBudget
    private let progress: (@MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void)?
    private let controller: DataScannerViewController
    private let session: HanlinAppleVisionKitSession<HanlinAppleVisionKitDataResult>
    private var didStart = false
    private var latest: HanlinAppleVisionKitDataSnapshot?
    private var sequence = 0

    init(request: HanlinAppleVisionKitDataRequest, presentation: HanlinAppleVisionKitPresentation,
         budget: HanlinAppleVisionKitBudget,
         progress: (@MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void)?) throws {
        try request.validate(budget: budget)
        try presentation.requireCurrent()
        self.budget = budget
        self.progress = progress
        let dataTypes = try Self.nativeDataTypes(request)
        let quality: DataScannerViewController.QualityLevel
        switch request.qualityLevel ?? .balanced {
        case .balanced: quality = .balanced
        case .fast: quality = .fast
        case .accurate: quality = .accurate
        }
        controller = DataScannerViewController(recognizedDataTypes: dataTypes, qualityLevel: quality,
            recognizesMultipleItems: request.recognizesMultipleItems ?? false,
            isHighFrameRateTrackingEnabled: request.isHighFrameRateTrackingEnabled ?? true,
            isPinchToZoomEnabled: request.isPinchToZoomEnabled ?? true,
            isGuidanceEnabled: request.isGuidanceEnabled ?? true,
            isHighlightingEnabled: request.isHighlightingEnabled ?? false)
        session = HanlinAppleVisionKitSession(controller: controller, presentation: presentation)
        super.init()
        controller.delegate = self
        session.beforeDismiss = { [weak self] in
            self?.controller.stopScanning()
            self?.controller.delegate = nil
        }
    }

    func run() async throws -> HanlinAppleVisionKitDataResult {
        try await session.run(controls: .init(
            start: { [weak self] in
                guard let self else { throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_closed") }
                try self.start()
            },
            stop: { [weak self] in
                guard let self else { throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_closed") }
                try self.stop()
            },
            cancel: { [weak self] in self?.session.cancel() }))
    }

    private func start() throws {
        try session.requireCurrent()
        guard !session.isResolved, !session.hasNativeCompletion, !didStart else {
            throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_start_once")
        }
        guard controller.isViewLoaded, controller.view.window != nil else {
            throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_visible_scanner_required")
        }
        do {
            try visionKitRequireCameraAdmission()
            guard DataScannerViewController.isAvailable else {
                throw HanlinAppleVisionKitError.unavailable("DataScannerViewController.isAvailable")
            }
            do { try controller.startScanning() }
            catch { throw HanlinAppleVisionKitError.nativeFailure(.init(error)) }
            didStart = true
            try session.requireCurrent()
        } catch {
            let failure: any Error
            let authorization = visionKitCameraAuthorization()
            if authorization == .denied || authorization == .restricted {
                failure = HanlinAppleVisionKitError.cameraAuthorization(authorization)
            } else {
                failure = error
            }
            session.resolve(.failure(failure))
            throw failure
        }
    }

    private func stop() throws {
        try session.requireCurrent()
        guard didStart, !session.isResolved, !session.hasNativeCompletion else {
            throw HanlinAppleVisionKitError.invalidLifecycle("visionkit_stop_requires_active_start")
        }
        guard try session.commitNativeCompletion() else { return }
        try session.requireCurrent()
        session.resolve(.success(.init(operation: .scanData, nativeDidStart: true,
            nativeSnapshotReceived: latest != nil, snapshot: latest)))
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        receive(allItems)
    }
    func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        receive(allItems)
    }
    func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        receive(allItems)
    }
    func dataScanner(_ dataScanner: DataScannerViewController,
                     becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
        guard !session.hasNativeCompletion else { return }
        do {
            try session.requireCurrent()
            session.resolve(.failure(HanlinAppleVisionKitError.nativeFailure(.init(error))))
        } catch {
            session.resolve(.failure(error))
        }
    }

    private func receive(_ nativeItems: [RecognizedItem]) {
        guard didStart || controller.isScanning, !session.isResolved, !session.hasNativeCompletion else { return }
        do {
            try session.requireCurrent()
            let bounds = controller.view.bounds
            let viewport = HanlinAppleVisionKitViewport(x: Double(bounds.minX), y: Double(bounds.minY),
                                                        width: Double(bounds.width), height: Double(bounds.height))
            guard viewport.width > 0, viewport.height > 0,
                  [viewport.x, viewport.y, viewport.width, viewport.height].allSatisfy(\.isFinite) else {
                throw HanlinAppleVisionKitError.unavailable("visionkit_native_viewport")
            }
            let (next, overflow) = sequence.addingReportingOverflow(1)
            guard !overflow else { throw HanlinAppleVisionKitError.policyExceeded("visionkit_snapshot_sequence") }
            let snapshot = try Self.makeSnapshot(nativeItemCount: nativeItems.count, sequence: next,
                viewport: viewport, budget: budget) { index in
                    let native = nativeItems[index]
                    let quad = native.bounds
                    func point(_ value: CGPoint) -> HanlinAppleVisionKitPoint { .init(x: Double(value.x), y: Double(value.y)) }
                    let geometry = HanlinAppleVisionKitQuadrilateral(topLeft: point(quad.topLeft), topRight: point(quad.topRight),
                        bottomRight: point(quad.bottomRight), bottomLeft: point(quad.bottomLeft))
                    switch native {
                    case .text(let item):
                        return .init(id: item.id, kind: .text, bounds: geometry, confidence: Double(item.observation.confidence),
                                     transcript: item.transcript, payloadStringValue: nil, symbology: nil)
                    case .barcode(let item):
                        return .init(id: item.id, kind: .barcode, bounds: geometry, confidence: Double(item.observation.confidence),
                                     transcript: nil, payloadStringValue: item.payloadStringValue,
                                     symbology: item.observation.symbology.rawValue)
                    @unknown default:
                        throw HanlinAppleVisionKitError.unsupported("visionkit_unknown_recognized_item")
                    }
                }
            sequence = next
            latest = snapshot
            try session.requireCurrent()
            // Synchronous callback + one retained latest value: this layer never accumulates a progress queue.
            progress?(snapshot)
            try session.requireCurrent()
        } catch {
            session.resolve(.failure(error))
        }
    }

    static func makeSnapshot(nativeItemCount: Int, sequence: Int, viewport: HanlinAppleVisionKitViewport,
                             budget: HanlinAppleVisionKitBudget,
                             itemAt: (Int) throws -> HanlinAppleVisionKitDataItem) throws -> HanlinAppleVisionKitDataSnapshot {
        try budget.validate()
        guard nativeItemCount >= 0, sequence > 0 else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_snapshot_counts")
        }
        guard viewport.width > 0, viewport.height > 0,
              [viewport.x, viewport.y, viewport.width, viewport.height].allSatisfy(\.isFinite) else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_snapshot_viewport")
        }
        var items: [HanlinAppleVisionKitDataItem] = []
        var limits: [HanlinAppleVisionKitSnapshotLimit] = []
        var totalBytes = 0
        if nativeItemCount > budget.maximumItemsPerSnapshot { limits.append(.itemCount) }
        for index in 0..<min(nativeItemCount, budget.maximumItemsPerSnapshot) {
            let item = try itemAt(index)
            let points = [item.bounds.topLeft, item.bounds.topRight, item.bounds.bottomRight, item.bounds.bottomLeft]
            guard item.confidence.isFinite, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else {
                throw HanlinAppleVisionKitError.unavailable("visionkit_nonfinite_native_observation")
            }
            let payload = item.transcript ?? item.payloadStringValue ?? ""
            let count = payload.utf8.count
            if count > budget.maximumPayloadBytesPerItem {
                if !limits.contains(.itemPayloadBytes) { limits.append(.itemPayloadBytes) }
                continue
            }
            if count > budget.maximumPayloadBytesPerSnapshot - totalBytes {
                if !limits.contains(.totalPayloadBytes) { limits.append(.totalPayloadBytes) }
                continue
            }
            totalBytes += count
            items.append(item)
        }
        let omitted = nativeItemCount - items.count
        return .init(sequence: sequence, coordinateSpace: "scannerViewPoints", viewport: viewport,
            nativeItemCount: nativeItemCount, omittedItemCount: omitted, isIncomplete: omitted > 0, limits: limits, items: items)
    }

    private static func nativeDataTypes(_ request: HanlinAppleVisionKitDataRequest) throws -> Set<DataScannerViewController.RecognizedDataType> {
        var types = Set<DataScannerViewController.RecognizedDataType>()
        for type in request.dataTypes ?? [.text, .barcode] {
            switch type {
            case .text:
                let languages = request.textLanguages ?? []
                let supported = Set(DataScannerViewController.supportedTextRecognitionLanguages)
                guard languages.allSatisfy(supported.contains) else {
                    throw HanlinAppleVisionKitError.unsupported("visionkit_text_language")
                }
                let content: DataScannerViewController.TextContentType?
                switch request.textContentType {
                case nil: content = nil
                case .dateTimeDuration: content = .dateTimeDuration
                case .emailAddress: content = .emailAddress
                case .flightNumber: content = .flightNumber
                case .fullStreetAddress: content = .fullStreetAddress
                case .shipmentTrackingNumber: content = .shipmentTrackingNumber
                case .telephoneNumber: content = .telephoneNumber
                case .url: content = .URL
                case .currency:
                    guard #available(iOS 17.0, *) else { throw HanlinAppleVisionKitError.unsupported("visionkit_currency_requires_ios_17") }
                    content = .currency
                }
                types.insert(.text(languages: languages, textContentType: content))
            case .barcode:
                let names = request.barcodeSymbologies ?? []
                let supported = Set(try VNDetectBarcodesRequest().supportedSymbologies().map(\.rawValue))
                guard names.allSatisfy(supported.contains) else {
                    throw HanlinAppleVisionKitError.unsupported("visionkit_barcode_symbology")
                }
                types.insert(.barcode(symbologies: names.map(VNBarcodeSymbology.init(rawValue:))))
            }
        }
        return types
    }
}
#endif
