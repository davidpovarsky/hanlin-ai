import Foundation

public enum HanlinVisionOperation: String, Codable, CaseIterable, Sendable {
    case supportedLanguages = "supported_languages"
    case recognizeText = "recognize_text"
    case recognizeDocument = "recognize_document"
    case documentCapabilities = "document_capabilities"
    case supportedSymbologies = "supported_symbologies"
    case barcodes, rectangles
    case classifyImage = "classify_image"
    case faces
    case faceLandmarks = "face_landmarks"
    case humanRectangles = "human_rectangles"
    case bodyPose = "body_pose"
    case handPose = "hand_pose"
    case attentionSaliency = "attention_saliency"
    case objectSaliency = "object_saliency"
    case foregroundMask = "foreground_mask"
    case removeBackground = "remove_background"
    case personSegmentation = "person_segmentation"
    case featurePrint = "feature_print"
    case compareImages = "compare_images"

    var requiresImage: Bool { self != .supportedLanguages && self != .supportedSymbologies && self != .documentCapabilities }

    var requestKeys: Set<String> {
        let image: Set<String> = ["operation", "imageBase64", "orientation", "maximumImageDimension", "region", "revision"]
        let observations = image.union(["minimumConfidence", "limit"])
        switch self {
        case .supportedLanguages: return ["operation", "recognitionLevel", "revision"]
        case .supportedSymbologies, .documentCapabilities: return ["operation", "revision"]
        case .recognizeDocument:
            return observations.union(["recognitionLanguages", "automaticallyDetectsLanguage",
                                       "usesLanguageCorrection", "customWords", "minimumTextHeight", "topCandidates",
                                       "symbologies", "coalesceCompositeSymbologies"])
        case .recognizeText:
            return observations.union(["recognitionLevel", "recognitionLanguages", "automaticallyDetectsLanguage",
                                       "usesLanguageCorrection", "customWords", "minimumTextHeight", "topCandidates"])
        case .barcodes: return observations.union(["symbologies", "coalesceCompositeSymbologies"])
        case .rectangles: return observations.union(["minimumAspectRatio", "maximumAspectRatio", "quadratureTolerance", "minimumSize", "maximumObservations"])
        case .classifyImage, .faces, .faceLandmarks, .bodyPose: return observations
        case .humanRectangles: return observations.union(["upperBodyOnly"])
        case .handPose: return observations.union(["maximumHandCount"])
        case .attentionSaliency, .objectSaliency: return observations.union(["includeOutputImage"])
        case .foregroundMask: return image.union(["instanceIDs"])
        case .removeBackground: return image.union(["instanceIDs", "cropToInstances"])
        case .personSegmentation: return image.union(["quality"])
        case .featurePrint: return image.union(["cropAndScale"])
        case .compareImages: return image.union(["comparisonImageBase64", "comparisonOrientation", "cropAndScale"])
        }
    }
}

public struct HanlinAppleVisionRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    /// Normalized coordinates in the orientation-corrected image, top-left origin.
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public func validate() throws {
        guard [x, y, width, height].allSatisfy(\.isFinite), x >= 0, y >= 0,
              width > 0, height > 0, x + width <= 1, y + height <= 1 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_region_inside_image")
        }
    }
}

public enum HanlinAppleVisionRecognitionLevel: String, Codable, CaseIterable, Sendable { case accurate, fast }
public enum HanlinAppleVisionQuality: String, Codable, CaseIterable, Sendable { case accurate, balanced, fast }
public enum HanlinAppleVisionCropAndScale: String, Codable, CaseIterable, Sendable { case centerCrop, scaleFit, scaleFill }

/// SDK callers can pass Data or an already authorized file URL without base64.
/// Authorization is resolved by the existing host/artifact service before this
/// type crosses a consumer boundary. This is not a grant or bookmark registry.
public typealias HanlinAppleVisionInput = HanlinAppleResourceInput

public struct HanlinVisionOperationRequest: Codable, Sendable {
    public var operation: HanlinVisionOperation
    public var imageBase64: String?
    public var comparisonImageBase64: String?
    public var orientation: Int?
    public var comparisonOrientation: Int?
    public var maximumImageDimension: Int?
    public var region: HanlinAppleVisionRect?
    public var revision: Int?
    public var recognitionLevel: HanlinAppleVisionRecognitionLevel?
    public var recognitionLanguages: [String]?
    public var automaticallyDetectsLanguage: Bool?
    public var usesLanguageCorrection: Bool?
    public var customWords: [String]?
    public var minimumTextHeight: Double?
    public var topCandidates: Int?
    public var symbologies: [String]?
    public var coalesceCompositeSymbologies: Bool?
    public var minimumConfidence: Double?
    public var limit: Int?
    public var minimumAspectRatio: Double?
    public var maximumAspectRatio: Double?
    public var quadratureTolerance: Double?
    public var minimumSize: Double?
    public var maximumObservations: Int?
    public var maximumHandCount: Int?
    public var upperBodyOnly: Bool?
    public var includeOutputImage: Bool?
    public var instanceIDs: [Int]?
    public var cropToInstances: Bool?
    public var quality: HanlinAppleVisionQuality?
    public var cropAndScale: HanlinAppleVisionCropAndScale?

    public init(operation: HanlinVisionOperation, imageBase64: String? = nil) {
        self.operation = operation; self.imageBase64 = imageBase64
    }

    public static func decode(_ json: String, externalImageProvided: Bool = false,
                              externalComparisonProvided: Bool = false) throws -> Self {
        try decode(json, externalImageProvided: externalImageProvided,
                   externalComparisonProvided: externalComparisonProvided, inputBudget: .standard)
    }

    public static func decode(_ json: String, externalImageProvided: Bool = false,
                              externalComparisonProvided: Bool = false,
                              inputBudget: HanlinAppleVisionInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let request = try JSONDecoder().decode(Self.self, from: data)
        try validateObject(data, keys: request.operation.requestKeys)
        try request.validate(externalImageProvided: externalImageProvided,
                             externalComparisonProvided: externalComparisonProvided, inputBudget: inputBudget)
        return request
    }

    public func validate(externalImageProvided: Bool = false, externalComparisonProvided: Bool = false) throws {
        try validate(externalImageProvided: externalImageProvided,
                     externalComparisonProvided: externalComparisonProvided, inputBudget: .standard)
    }

    public func validate(externalImageProvided: Bool = false, externalComparisonProvided: Bool = false,
                         inputBudget: HanlinAppleVisionInputBudget) throws {
        try inputBudget.validate()
        let supplied: [String: Bool] = [
            "imageBase64": imageBase64 != nil,
            "comparisonImageBase64": comparisonImageBase64 != nil,
            "orientation": orientation != nil,
            "comparisonOrientation": comparisonOrientation != nil,
            "maximumImageDimension": maximumImageDimension != nil,
            "region": region != nil,
            "revision": revision != nil,
            "recognitionLevel": recognitionLevel != nil,
            "recognitionLanguages": recognitionLanguages != nil,
            "automaticallyDetectsLanguage": automaticallyDetectsLanguage != nil,
            "usesLanguageCorrection": usesLanguageCorrection != nil,
            "customWords": customWords != nil,
            "minimumTextHeight": minimumTextHeight != nil,
            "topCandidates": topCandidates != nil,
            "symbologies": symbologies != nil,
            "coalesceCompositeSymbologies": coalesceCompositeSymbologies != nil,
            "minimumConfidence": minimumConfidence != nil,
            "limit": limit != nil,
            "minimumAspectRatio": minimumAspectRatio != nil,
            "maximumAspectRatio": maximumAspectRatio != nil,
            "quadratureTolerance": quadratureTolerance != nil,
            "minimumSize": minimumSize != nil,
            "maximumObservations": maximumObservations != nil,
            "maximumHandCount": maximumHandCount != nil,
            "upperBodyOnly": upperBodyOnly != nil,
            "includeOutputImage": includeOutputImage != nil,
            "instanceIDs": instanceIDs != nil,
            "cropToInstances": cropToInstances != nil,
            "quality": quality != nil,
            "cropAndScale": cropAndScale != nil
        ]
        guard Set(supplied.filter(\.value).map(\.key)).isSubset(of: operation.requestKeys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_operation_field")
        }
        if operation.requiresImage {
            guard externalImageProvided != (imageBase64 != nil) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("exactly_one_vision_image_source")
            }
        } else if externalImageProvided {
            throw HanlinAppleDeviceServiceError.invalidRequest("unexpected_vision_image")
        }
        if operation == .compareImages {
            guard externalComparisonProvided != (comparisonImageBase64 != nil) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("exactly_one_comparison_image_source")
            }
        } else if externalComparisonProvided {
            throw HanlinAppleDeviceServiceError.invalidRequest("unexpected_comparison_image")
        }
        for text in [imageBase64, comparisonImageBase64].compactMap({ $0 }) {
            guard !text.isEmpty else { throw HanlinAppleDeviceServiceError.invalidRequest("empty_vision_image") }
        }
        try inputBudget.validateInlineSourceValues(primary: imageBase64, comparison: comparisonImageBase64)
        for value in [orientation, comparisonOrientation].compactMap({ $0 }) {
            guard (1...8).contains(value) else { throw HanlinAppleDeviceServiceError.invalidRequest("vision_exif_orientation_1_to_8") }
        }
        if let maximumImageDimension, maximumImageDimension < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_vision_image_dimension") }
        if let revision, revision < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_vision_revision") }
        try region?.validate()
        for value in [minimumTextHeight, minimumConfidence, minimumAspectRatio, maximumAspectRatio, minimumSize].compactMap({ $0 }) {
            guard value.isFinite, (0...1).contains(value) else { throw HanlinAppleDeviceServiceError.invalidRequest("vision_normalized_parameter") }
        }
        if let topCandidates, !(1...10).contains(topCandidates) {
            // VNRecognizedTextObservation's actual documented maximum.
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_native_text_candidates_1_to_10")
        }
        if let limit, limit < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_vision_limit") }
        if let maximumObservations, maximumObservations < 0 { throw HanlinAppleDeviceServiceError.invalidRequest("nonnegative_vision_maximum_observations") }
        if let maximumHandCount, maximumHandCount < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_vision_hand_count") }
        if let quadratureTolerance, !quadratureTolerance.isFinite || !(0...45).contains(quadratureTolerance) {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_native_quadrature_0_to_45")
        }
        if (minimumAspectRatio ?? 0.5) > (maximumAspectRatio ?? 1) {
            throw HanlinAppleDeviceServiceError.invalidRequest("ordered_vision_aspect_ratio")
        }
        for strings in [recognitionLanguages, symbologies].compactMap({ $0 }) {
            guard !strings.isEmpty, Set(strings).count == strings.count,
                  strings.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("nonempty_unique_vision_identifiers")
            }
        }
        if let customWords, customWords.contains(where: { $0.isEmpty }) { throw HanlinAppleDeviceServiceError.invalidRequest("empty_vision_custom_word") }
        if let instanceIDs {
            guard instanceIDs.allSatisfy({ $0 > 0 }), Set(instanceIDs).count == instanceIDs.count else {
                throw HanlinAppleDeviceServiceError.invalidRequest("positive_unique_foreground_instance_ids")
            }
        }
    }

    private static func validateObject(_ data: Data, keys: Set<String>) throws {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: keys), !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_null_or_invalid_vision_field")
        }
        if let value = object["region"] {
            guard let region = value as? [String: Any],
                  Set(region.keys) == ["x", "y", "width", "height"],
                  !region.values.contains(where: { $0 is NSNull }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("invalid_vision_region")
            }
        }
    }
}

public struct HanlinAppleVisionPoint: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public var confidence: Double?
}

public struct HanlinAppleVisionTextCandidate: Codable, Hashable, Sendable {
    public let text: String
    public let confidence: Double
}

public struct HanlinAppleVisionObservation: Codable, Sendable {
    public let id: UUID
    public let kind: String
    public let confidence: Double
    public var bounds: HanlinAppleVisionRect?
    public var corners: [String: HanlinAppleVisionPoint]?
    public var text: String?
    public var textCandidates: [HanlinAppleVisionTextCandidate]?
    public var identifier: String?
    public var symbology: String?
    public var payloadBase64: String?
    public var supplementalText: String?
    public var supplementalPayloadBase64: String?
    public var isGS1DataCarrier: Bool?
    public var isColorInverted: Bool?
    public var rollRadians: Double?
    public var yawRadians: Double?
    public var pitchRadians: Double?
    public var points: [String: HanlinAppleVisionPoint]?
    public var landmarks: [String: [HanlinAppleVisionPoint]]?
    public var chirality: String?
    public var upperBodyOnly: Bool?
}

public struct HanlinAppleVisionImageInfo: Codable, Hashable, Sendable {
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let orientation: Int
    public let originalPixelWidth: Int
    public let originalPixelHeight: Int
    public let wasDownsampled: Bool
}

public struct HanlinAppleVisionImageResult: Codable, Sendable {
    public let kind: String
    public let mimeType: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let dataBase64: String
}

public struct HanlinAppleVisionFeaturePrint: Codable, Sendable {
    public let revision: Int
    public let elementType: String
    public let elementCount: Int
    public let dataBase64: String
}

public struct HanlinVisionOperationResult: Codable, Sendable {
    public let operation: HanlinVisionOperation
    public var image: HanlinAppleVisionImageInfo?
    public var requestRevision: Int?
    public var supportedLanguages: [String]?
    public var effectiveLanguages: [String]?
    public var supportedSymbologies: [String]?
    public var text: String?
    public var observations: [HanlinAppleVisionObservation] = []
    public var totalObservations: Int?
    public var truncated: Bool?
    public var outputImages: [HanlinAppleVisionImageResult] = []
    public var instanceIDs: [Int]?
    public var featurePrint: HanlinAppleVisionFeaturePrint?
    public var distance: Double?
    /// Present only for document recognition. Nil preserves older result decoding.
    public var documents: [HanlinAppleVisionDocument]?
    public var warnings: [String] = []
}
