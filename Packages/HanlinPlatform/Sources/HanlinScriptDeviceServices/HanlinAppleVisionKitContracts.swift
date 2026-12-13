import Foundation

public enum HanlinAppleVisionKitOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case scanDocument = "scan_document"
    case scanData = "scan_data"
}

public enum HanlinAppleVisionKitCameraAuthorization: String, Codable, Sendable {
    case notDetermined, restricted, denied, authorized, unknown
}

public struct HanlinAppleVisionKitCapabilities: Codable, Sendable {
    public let operation: HanlinAppleVisionKitOperation
    public let documentCameraSupported: Bool
    public let dataScannerSupported: Bool
    public let dataScannerAvailable: Bool
    public let cameraAuthorization: HanlinAppleVisionKitCameraAuthorization
    public let supportedTextRecognitionLanguages: [String]
    public let supportedBarcodeSymbologies: [String]
    public let documentCameraHasNativePageLimit: Bool
    public let requiresExplicitPresentation: Bool
    public let liveScannerRequiresExplicitStart: Bool
}

public struct HanlinAppleVisionKitNativeFailure: Codable, Sendable, Equatable {
    public let domain: String
    public let code: Int
    public let message: String

    init(_ error: any Error) {
        let native = error as NSError
        domain = String(native.domain.prefix(256))
        code = native.code
        message = String(native.localizedDescription.prefix(2_048))
    }
}

public enum HanlinAppleVisionKitError: Error, Sendable, Equatable {
    case invalidRequest(String)
    case unsupported(String)
    case cameraAuthorization(HanlinAppleVisionKitCameraAuthorization)
    case unavailable(String)
    case policyExceeded(String)
    case nativeFailure(HanlinAppleVisionKitNativeFailure)
    case invalidLifecycle(String)
}

/// Trusted Swift policy. This type is deliberately not Codable and is never read from model JSON.
/// Document limits apply after Apple's document camera finishes; they cannot bound its capture session.
public struct HanlinAppleVisionKitBudget: Sendable {
    public let maximumRequestBytes: Int
    public let maximumDocumentPages: Int
    public let maximumPixelDimension: Int
    public let maximumPixelsPerPage: Int
    public let maximumTotalPixels: Int
    public let maximumEncodedBytesPerPage: Int
    public let maximumTotalEncodedBytes: Int
    public let maximumPDFBytes: Int
    public let maximumItemsPerSnapshot: Int
    public let maximumPayloadBytesPerItem: Int
    public let maximumPayloadBytesPerSnapshot: Int

    public init(maximumRequestBytes: Int = 65_536, maximumDocumentPages: Int = 20,
                maximumPixelDimension: Int = 8_192, maximumPixelsPerPage: Int = 24_000_000,
                maximumTotalPixels: Int = 96_000_000, maximumEncodedBytesPerPage: Int = 16_777_216,
                maximumTotalEncodedBytes: Int = 67_108_864, maximumPDFBytes: Int = 67_108_864,
                maximumItemsPerSnapshot: Int = 100, maximumPayloadBytesPerItem: Int = 65_536,
                maximumPayloadBytesPerSnapshot: Int = 1_048_576) {
        self.maximumRequestBytes = maximumRequestBytes
        self.maximumDocumentPages = maximumDocumentPages
        self.maximumPixelDimension = maximumPixelDimension
        self.maximumPixelsPerPage = maximumPixelsPerPage
        self.maximumTotalPixels = maximumTotalPixels
        self.maximumEncodedBytesPerPage = maximumEncodedBytesPerPage
        self.maximumTotalEncodedBytes = maximumTotalEncodedBytes
        self.maximumPDFBytes = maximumPDFBytes
        self.maximumItemsPerSnapshot = maximumItemsPerSnapshot
        self.maximumPayloadBytesPerItem = maximumPayloadBytesPerItem
        self.maximumPayloadBytesPerSnapshot = maximumPayloadBytesPerSnapshot
    }

    public static let standard = Self()

    public func validate() throws {
        guard [maximumRequestBytes, maximumDocumentPages, maximumPixelDimension, maximumPixelsPerPage,
               maximumTotalPixels, maximumEncodedBytesPerPage, maximumTotalEncodedBytes, maximumPDFBytes,
               maximumItemsPerSnapshot, maximumPayloadBytesPerItem, maximumPayloadBytesPerSnapshot]
            .allSatisfy({ $0 > 0 }) else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_positive_trusted_budget")
        }
    }

    func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestBytes else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_request_bytes")
        }
    }

    func admittingPage(width: Int, height: Int, totalPixels: Int) throws -> Int {
        try validate()
        guard width > 0, height > 0, width <= maximumPixelDimension, height <= maximumPixelDimension,
              totalPixels >= 0, totalPixels <= maximumTotalPixels else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_dimensions")
        }
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        guard !overflow, pixels <= maximumPixelsPerPage, pixels <= maximumTotalPixels - totalPixels else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_pixels")
        }
        return totalPixels + pixels
    }

    func admittingPageBytes(_ count: Int, totalBytes: Int) throws -> Int {
        guard count > 0, count <= maximumEncodedBytesPerPage,
              totalBytes >= 0, totalBytes <= maximumTotalEncodedBytes,
              count <= maximumTotalEncodedBytes - totalBytes else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_encoded_bytes")
        }
        return totalBytes + count
    }
}

public enum HanlinAppleVisionKitDocumentOutput: String, Codable, CaseIterable, Sendable {
    case images, pdf
    case imagesAndPDF = "images_and_pdf"
}
public enum HanlinAppleVisionKitImageFormat: String, Codable, CaseIterable, Sendable { case jpeg, png }

public struct HanlinAppleVisionKitDocumentRequest: Codable, Sendable {
    public var operation: HanlinAppleVisionKitOperation
    public var output: HanlinAppleVisionKitDocumentOutput?
    public var imageFormat: HanlinAppleVisionKitImageFormat?
    public var imageCompressionQuality: Double?

    public init(output: HanlinAppleVisionKitDocumentOutput? = nil,
                imageFormat: HanlinAppleVisionKitImageFormat? = nil,
                imageCompressionQuality: Double? = nil) {
        operation = .scanDocument
        self.output = output
        self.imageFormat = imageFormat
        self.imageCompressionQuality = imageCompressionQuality
    }

    public static func decode(_ json: String, budget: HanlinAppleVisionKitBudget = .standard) throws -> Self {
        let data = try visionKitRequestData(json, keys: ["operation", "output", "imageFormat", "imageCompressionQuality"], budget: budget)
        let value = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try value.validate(budget: budget)
        return value
    }

    public func validate(budget: HanlinAppleVisionKitBudget = .standard) throws {
        try budget.validate()
        guard operation == .scanDocument else { throw HanlinAppleVisionKitError.invalidRequest("visionkit_document_operation") }
        if let quality = imageCompressionQuality {
            guard (imageFormat ?? .jpeg) == .jpeg, quality.isFinite, (0...1).contains(quality) else {
                throw HanlinAppleVisionKitError.invalidRequest("visionkit_jpeg_quality_0_to_1")
            }
        }
    }
}

public enum HanlinAppleVisionKitDataType: String, Codable, CaseIterable, Sendable { case text, barcode }
public enum HanlinAppleVisionKitQuality: String, Codable, CaseIterable, Sendable { case balanced, fast, accurate }
public enum HanlinAppleVisionKitTextContentType: String, Codable, CaseIterable, Sendable {
    case dateTimeDuration, emailAddress, flightNumber, fullStreetAddress, shipmentTrackingNumber, telephoneNumber
    case url, currency
}

public struct HanlinAppleVisionKitDataRequest: Codable, Sendable {
    public var operation: HanlinAppleVisionKitOperation
    public var dataTypes: [HanlinAppleVisionKitDataType]?
    public var textLanguages: [String]?
    public var textContentType: HanlinAppleVisionKitTextContentType?
    public var barcodeSymbologies: [String]?
    public var qualityLevel: HanlinAppleVisionKitQuality?
    public var recognizesMultipleItems: Bool?
    public var isHighFrameRateTrackingEnabled: Bool?
    public var isPinchToZoomEnabled: Bool?
    public var isGuidanceEnabled: Bool?
    public var isHighlightingEnabled: Bool?

    public init(dataTypes: [HanlinAppleVisionKitDataType]? = nil, textLanguages: [String]? = nil,
                textContentType: HanlinAppleVisionKitTextContentType? = nil, barcodeSymbologies: [String]? = nil,
                qualityLevel: HanlinAppleVisionKitQuality? = nil, recognizesMultipleItems: Bool? = nil,
                isHighFrameRateTrackingEnabled: Bool? = nil, isPinchToZoomEnabled: Bool? = nil,
                isGuidanceEnabled: Bool? = nil, isHighlightingEnabled: Bool? = nil) {
        operation = .scanData
        self.dataTypes = dataTypes
        self.textLanguages = textLanguages
        self.textContentType = textContentType
        self.barcodeSymbologies = barcodeSymbologies
        self.qualityLevel = qualityLevel
        self.recognizesMultipleItems = recognizesMultipleItems
        self.isHighFrameRateTrackingEnabled = isHighFrameRateTrackingEnabled
        self.isPinchToZoomEnabled = isPinchToZoomEnabled
        self.isGuidanceEnabled = isGuidanceEnabled
        self.isHighlightingEnabled = isHighlightingEnabled
    }

    public static func decode(_ json: String, budget: HanlinAppleVisionKitBudget = .standard) throws -> Self {
        let keys: Set<String> = ["operation", "dataTypes", "textLanguages", "textContentType", "barcodeSymbologies",
                                 "qualityLevel", "recognizesMultipleItems", "isHighFrameRateTrackingEnabled",
                                 "isPinchToZoomEnabled", "isGuidanceEnabled", "isHighlightingEnabled"]
        let data = try visionKitRequestData(json, keys: keys, budget: budget)
        let value = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try value.validate(budget: budget)
        return value
    }

    public func validate(budget: HanlinAppleVisionKitBudget = .standard) throws {
        try budget.validate()
        let types = dataTypes ?? [.text, .barcode]
        guard operation == .scanData, !types.isEmpty, Set(types).count == types.count else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_unique_data_types")
        }
        guard types.contains(.text) || (textLanguages == nil && textContentType == nil),
              types.contains(.barcode) || barcodeSymbologies == nil else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_options_require_matching_data_type")
        }
        for values in [textLanguages, barcodeSymbologies].compactMap({ $0 }) {
            guard values.count <= 64, Set(values).count == values.count,
                  values.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 128 }) else {
                throw HanlinAppleVisionKitError.invalidRequest("visionkit_unique_bounded_native_names")
            }
        }
    }
}

private func visionKitRequestData(_ json: String, keys: Set<String>, budget: HanlinAppleVisionKitBudget) throws -> Data {
    try budget.validateWireByteCount(json.utf8.count)
    let data = Data(json.utf8)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          Set(object.keys).isSubset(of: keys), object["operation"] is String,
          !object.values.contains(where: { $0 is NSNull }) else {
        throw HanlinAppleVisionKitError.invalidRequest("visionkit_unknown_null_or_invalid_field")
    }
    return data
}

public struct HanlinAppleVisionKitDocumentPage: Codable, Sendable {
    public let pageNumber: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let image: HanlinAppleImageArtifact?
}

public struct HanlinAppleVisionKitDocumentResult: Codable, Sendable {
    public let operation: HanlinAppleVisionKitOperation
    public let nativePageCount: Int
    public let nativeTitle: String
    public let pages: [HanlinAppleVisionKitDocumentPage]
    public let pdf: HanlinApplePDFArtifact?
    public let warnings: [String]
}

/// Coordinates are copied from RecognizedItem.Bounds in the native scanner view's coordinate space.
public struct HanlinAppleVisionKitPoint: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct HanlinAppleVisionKitQuadrilateral: Codable, Sendable, Equatable {
    public let topLeft: HanlinAppleVisionKitPoint
    public let topRight: HanlinAppleVisionKitPoint
    public let bottomRight: HanlinAppleVisionKitPoint
    public let bottomLeft: HanlinAppleVisionKitPoint
    public init(topLeft: HanlinAppleVisionKitPoint, topRight: HanlinAppleVisionKitPoint,
                bottomRight: HanlinAppleVisionKitPoint, bottomLeft: HanlinAppleVisionKitPoint) {
        self.topLeft = topLeft; self.topRight = topRight
        self.bottomRight = bottomRight; self.bottomLeft = bottomLeft
    }
}

public struct HanlinAppleVisionKitViewport: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct HanlinAppleVisionKitDataItem: Codable, Sendable {
    public let id: UUID
    public let kind: HanlinAppleVisionKitDataType
    public let bounds: HanlinAppleVisionKitQuadrilateral
    public let confidence: Double
    public let transcript: String?
    public let payloadStringValue: String?
    public let symbology: String?
}

public enum HanlinAppleVisionKitSnapshotLimit: String, Codable, Sendable {
    case itemCount, itemPayloadBytes, totalPayloadBytes
}

public struct HanlinAppleVisionKitDataSnapshot: Codable, Sendable {
    public let sequence: Int
    public let coordinateSpace: String
    public let viewport: HanlinAppleVisionKitViewport
    public let nativeItemCount: Int
    public let omittedItemCount: Int
    public let isIncomplete: Bool
    public let limits: [HanlinAppleVisionKitSnapshotLimit]
    public let items: [HanlinAppleVisionKitDataItem]
}

public struct HanlinAppleVisionKitDataResult: Codable, Sendable {
    public let operation: HanlinAppleVisionKitOperation
    public let nativeDidStart: Bool
    public let nativeSnapshotReceived: Bool
    public let snapshot: HanlinAppleVisionKitDataSnapshot?
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(UIKit) && canImport(VisionKit)
import UIKit

/// An original Host must construct this only for a live, explicit UI action with immutable caller authority.
/// It cannot be decoded from routes, model arguments or stored session identifiers.
@MainActor
public struct HanlinAppleVisionKitPresentation {
    public let requireCurrent: @MainActor @Sendable () throws -> Void
    public let present: @MainActor @Sendable (UIViewController, HanlinAppleVisionKitControls) async throws -> Void
    public let dismiss: @MainActor @Sendable (UIViewController) async -> Void

    public init(requireCurrent: @escaping @MainActor @Sendable () throws -> Void,
                present: @escaping @MainActor @Sendable (UIViewController, HanlinAppleVisionKitControls) async throws -> Void,
                dismiss: @escaping @MainActor @Sendable (UIViewController) async -> Void) {
        self.requireCurrent = requireCurrent
        self.present = present
        self.dismiss = dismiss
    }
}

/// The original visible Host UI invokes these actions. start/stop are nil for Apple's document-camera UI.
@MainActor
public struct HanlinAppleVisionKitControls {
    public let start: (@MainActor @Sendable () throws -> Void)?
    public let stop: (@MainActor @Sendable () throws -> Void)?
    public let cancel: @MainActor @Sendable () -> Void

    init(start: (@MainActor @Sendable () throws -> Void)? = nil,
         stop: (@MainActor @Sendable () throws -> Void)? = nil,
         cancel: @escaping @MainActor @Sendable () -> Void) {
        self.start = start; self.stop = stop; self.cancel = cancel
    }
}
#endif
