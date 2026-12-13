import Foundation
import HanlinPlatformContracts

public enum HanlinImageOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, metadata, render
    case generateQR = "generate_qr"

    public var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .metadata: ["operation", "imageBase64", "imageIndex"]
        case .render: ["operation", "imageBase64", "imageIndex", "orientation", "edits", "encoding", "metadata", "maximumPixelCount"]
        case .generateQR: ["operation", "message", "correctionLevel", "moduleScale", "quietZoneModules", "encoding", "maximumPixelCount"]
        }
    }
}

public enum HanlinImageEditKind: String, Codable, CaseIterable, Sendable {
    case crop, resize, rotate, flip, blur, sepia, perspective, composite, text
    case colorControls = "color_controls"
    case drawRectangle = "draw_rectangle"
    case drawLine = "draw_line"

    var keys: Set<String> {
        switch self {
        case .crop: ["kind", "rect"]
        case .resize: ["kind", "width", "height", "resizeMode"]
        case .rotate: ["kind", "degrees"]
        case .flip: ["kind", "horizontal", "vertical"]
        case .blur: ["kind", "radius"]
        case .sepia: ["kind", "intensity"]
        case .colorControls: ["kind", "saturation", "brightness", "contrast"]
        case .perspective: ["kind", "points"]
        case .composite: ["kind", "rect", "overlayImageBase64", "overlayInputIndex", "opacity"]
        case .text: ["kind", "rect", "text", "fontName", "fontSize", "color"]
        case .drawRectangle: ["kind", "rect", "color", "lineWidth", "fill"]
        case .drawLine: ["kind", "points", "color", "lineWidth"]
        }
    }
}

public enum HanlinImageResizeMode: String, Codable, CaseIterable, Sendable { case fit, fill, stretch }
public enum HanlinImageColorSpace: String, Codable, CaseIterable, Sendable { case source, sRGB, displayP3 }
public enum HanlinImageQRCorrectionLevel: String, Codable, CaseIterable, Sendable { case L, M, Q, H }

/// All edit coordinates are pixels with a top-left origin in the current,
/// orientation-corrected image, after the preceding edits. No normalized ROI.
public struct HanlinAppleImageRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    func validate() throws {
        guard [x, y, width, height].allSatisfy(\.isFinite), x >= 0, y >= 0,
              width > 0, height > 0, (x + width).isFinite, (y + height).isFinite else {
            throw HanlinImageOperationRequest.invalid("invalid_pixel_rectangle")
        }
    }
}

public struct HanlinAppleImagePoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// Unpremultiplied sRGB components shared by Core Image, Graphics and Text.
public struct HanlinAppleImageColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    func validate() throws {
        guard [red, green, blue, alpha].allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
            throw HanlinImageOperationRequest.invalid("color_components_must_be_in_0_to_1")
        }
    }
}

/// This is a closed, typed subset of native Core Image/Graphics operations.
/// Unknown fields, inapplicable fields and unavailable filters fail explicitly.
public struct HanlinAppleImageEdit: Codable, Sendable {
    public var kind: HanlinImageEditKind
    public var rect: HanlinAppleImageRect?
    public var width: Int?
    public var height: Int?
    public var resizeMode: HanlinImageResizeMode?
    public var degrees: Double?
    public var horizontal: Bool?
    public var vertical: Bool?
    public var radius: Double?
    public var intensity: Double?
    public var saturation: Double?
    public var brightness: Double?
    public var contrast: Double?
    public var points: [HanlinAppleImagePoint]?
    public var overlayImageBase64: String?
    public var overlayInputIndex: Int?
    public var opacity: Double?
    public var text: String?
    public var fontName: String?
    public var fontSize: Double?
    public var color: HanlinAppleImageColor?
    public var lineWidth: Double?
    public var fill: Bool?
    public init(kind: HanlinImageEditKind) { self.kind = kind }

    func validate(externalOverlayCount: Int) throws {
        var admission = try HanlinAppleImageInputAdmission(budget: .standard)
        try validate(externalOverlayCount: externalOverlayCount, inputAdmission: &admission)
    }

    func validate(externalOverlayCount: Int, inputAdmission: inout HanlinAppleImageInputAdmission) throws {
        guard externalOverlayCount >= 0 else {
            throw HanlinImageOperationRequest.invalid("unused_or_missing_authorized_overlay")
        }
        if let overlayImageBase64 {
            try inputAdmission.validateEncodedByteCount(overlayImageBase64.utf8.count)
        }
        try HanlinImageOperationRequest.validateObject(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:], keys: kind.keys)
        try rect?.validate(); try color?.validate()
        for value in [degrees, radius, intensity, saturation, brightness, contrast, opacity, fontSize, lineWidth].compactMap({ $0 }) {
            guard value.isFinite else { throw HanlinImageOperationRequest.invalid("finite_edit_parameter_required") }
        }
        switch kind {
        case .crop, .drawRectangle:
            guard rect != nil else { throw HanlinImageOperationRequest.invalid("rectangle_required") }
        case .resize:
            guard let width, let height, width > 0, height > 0,
                  !width.multipliedReportingOverflow(by: height).overflow else {
                throw HanlinImageOperationRequest.invalid("positive_nonoverflowing_dimensions_required")
            }
        case .rotate:
            guard degrees != nil else { throw HanlinImageOperationRequest.invalid("degrees_required") }
        case .flip:
            guard horizontal == true || vertical == true else { throw HanlinImageOperationRequest.invalid("flip_axis_required") }
        case .blur:
            guard let radius, radius >= 0 else { throw HanlinImageOperationRequest.invalid("nonnegative_blur_radius_required") }
        case .sepia:
            guard let intensity, (0...1).contains(intensity) else { throw HanlinImageOperationRequest.invalid("sepia_intensity_0_to_1_required") }
        case .colorControls:
            guard saturation != nil || brightness != nil || contrast != nil else { throw HanlinImageOperationRequest.invalid("color_control_required") }
            if let saturation, saturation < 0 { throw HanlinImageOperationRequest.invalid("negative_saturation") }
            if let contrast, contrast < 0 { throw HanlinImageOperationRequest.invalid("negative_contrast") }
        case .perspective, .drawLine:
            guard let points, points.count == (kind == .perspective ? 4 : 2),
                  points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.x >= 0 && $0.y >= 0 }) else {
                throw HanlinImageOperationRequest.invalid("invalid_pixel_points")
            }
        case .composite:
            guard rect != nil, (overlayImageBase64 != nil) != (overlayInputIndex != nil) else {
                throw HanlinImageOperationRequest.invalid("exactly_one_overlay_source_and_rectangle_required")
            }
            if let overlayImageBase64 {
                _ = try inputAdmission.decodeInline(overlayImageBase64, invalidReason: "invalid_overlay_base64")
            }
            if let overlayInputIndex, !(0..<externalOverlayCount).contains(overlayInputIndex) {
                throw HanlinImageOperationRequest.invalid("authorized_overlay_index_out_of_range")
            }
            if let opacity, !(0...1).contains(opacity) { throw HanlinImageOperationRequest.invalid("opacity_0_to_1_required") }
        case .text:
            guard rect != nil, let text, !text.isEmpty else { throw HanlinImageOperationRequest.invalid("text_and_rectangle_required") }
            if let fontName, fontName.isEmpty { throw HanlinImageOperationRequest.invalid("empty_font_name") }
        }
        if let fontSize, fontSize <= 0 { throw HanlinImageOperationRequest.invalid("positive_font_size_required") }
        if let lineWidth, lineWidth <= 0 { throw HanlinImageOperationRequest.invalid("positive_line_width_required") }
    }
}

public struct HanlinAppleImageEncoding: Codable, Sendable {
    public var typeIdentifier: String?
    public var compressionQuality: Double?
    public var colorSpace: HanlinImageColorSpace?
    public var backgroundColor: HanlinAppleImageColor?
    public init(typeIdentifier: String? = nil) { self.typeIdentifier = typeIdentifier }
    func validate() throws {
        if let typeIdentifier, typeIdentifier.isEmpty { throw HanlinImageOperationRequest.invalid("empty_output_type") }
        if let compressionQuality, !compressionQuality.isFinite || !(0...1).contains(compressionQuality) {
            throw HanlinImageOperationRequest.invalid("compression_quality_0_to_1_required")
        }
        try backgroundColor?.validate()
        if let backgroundColor, backgroundColor.alpha != 1 { throw HanlinImageOperationRequest.invalid("opaque_background_required") }
    }
}

/// Only explicit changes are applied to the source ImageIO properties.
/// Output orientation and dimensions are always made consistent with pixels.
public struct HanlinAppleImageMetadataChanges: Codable, Sendable {
    public var preserveSource: Bool?
    public var removeLocation: Bool?
    public var imageDescription: String?
    public var artist: String?
    public var copyright: String?
    public var dateTimeOriginal: String?
    public var userComment: String?
    public var dpi: Double?
    public init() {}
}

public struct HanlinImageOperationRequest: Codable, Sendable {
    public var operation: HanlinImageOperation
    public var imageBase64: String?
    public var imageIndex: Int?
    public var orientation: Int?
    public var edits: [HanlinAppleImageEdit]?
    public var encoding: HanlinAppleImageEncoding?
    public var metadata: HanlinAppleImageMetadataChanges?
    public var maximumPixelCount: Int?
    public var message: String?
    public var correctionLevel: HanlinImageQRCorrectionLevel?
    public var moduleScale: Int?
    public var quietZoneModules: Int?
    public init(operation: HanlinImageOperation, imageBase64: String? = nil) {
        self.operation = operation; self.imageBase64 = imageBase64
    }

    public static func decode(_ json: String, externalImageProvided: Bool = false,
                              externalOverlayCount: Int = 0) throws -> Self {
        try decode(json, externalImageProvided: externalImageProvided,
            externalOverlayCount: externalOverlayCount, inputBudget: .standard)
    }

    public static func decode(_ json: String, externalImageProvided: Bool = false,
                              externalOverlayCount: Int = 0,
                              inputBudget: HanlinAppleImageInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinImageOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        func nested(_ value: Any?, keys: Set<String>) throws {
            if let value {
                guard let dictionary = value as? [String: Any] else { throw invalid("object_required") }
                try validateObject(dictionary, keys: keys)
            }
        }
        let rectKeys: Set<String> = ["x", "y", "width", "height"]
        let colorKeys: Set<String> = ["red", "green", "blue", "alpha"]
        if let edits = object["edits"] as? [[String: Any]] {
            for edit in edits {
                guard let name = edit["kind"] as? String, let kind = HanlinImageEditKind(rawValue: name) else { throw invalid("edit_kind_required") }
                try validateObject(edit, keys: kind.keys)
                try nested(edit["rect"], keys: rectKeys); try nested(edit["color"], keys: colorKeys)
                if let points = edit["points"] as? [[String: Any]] {
                    for point in points { try validateObject(point, keys: ["x", "y"]) }
                }
            }
        }
        try nested(object["encoding"], keys: ["typeIdentifier", "compressionQuality", "colorSpace", "backgroundColor"])
        if let encoding = object["encoding"] as? [String: Any] { try nested(encoding["backgroundColor"], keys: colorKeys) }
        try nested(object["metadata"], keys: ["preserveSource", "removeLocation", "imageDescription", "artist", "copyright", "dateTimeOriginal", "userComment", "dpi"])
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalImageProvided: externalImageProvided,
            externalOverlayCount: externalOverlayCount, inputBudget: inputBudget)
        return request
    }

    public func validate(externalImageProvided: Bool = false, externalOverlayCount: Int = 0) throws {
        try validate(externalImageProvided: externalImageProvided,
            externalOverlayCount: externalOverlayCount, inputBudget: .standard)
    }

    public func validate(externalImageProvided: Bool = false, externalOverlayCount: Int = 0,
                         inputBudget: HanlinAppleImageInputBudget) throws {
        guard externalOverlayCount >= 0 else { throw Self.invalid("unused_or_missing_authorized_overlay") }
        try inputBudget.validateSourceValues(self)
        var admission = try HanlinAppleImageInputAdmission(budget: inputBudget)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        try inputBudget.validateWireByteCount(data.count)
        try Self.validateObject(JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:], keys: operation.requestKeys)
        if operation == .metadata || operation == .render {
            guard externalImageProvided != (imageBase64 != nil) else { throw Self.invalid("exactly_one_image_source_required") }
            if let imageBase64 { _ = try admission.decodeInline(imageBase64, invalidReason: "invalid_image_base64") }
        } else if externalImageProvided { throw Self.invalid("unexpected_image_source") }
        if let imageIndex, imageIndex < 0 { throw Self.invalid("nonnegative_image_index_required") }
        if let orientation, !(1...8).contains(orientation) { throw Self.invalid("exif_orientation_1_to_8_required") }
        if let maximumPixelCount, maximumPixelCount <= 0 { throw Self.invalid("positive_pixel_budget_required") }
        try encoding?.validate()
        if let dpi = metadata?.dpi, !dpi.isFinite || dpi <= 0 { throw Self.invalid("positive_dpi_required") }
        for edit in edits ?? [] {
            try edit.validate(externalOverlayCount: externalOverlayCount, inputAdmission: &admission)
        }
        let used = Set((edits ?? []).compactMap(\.overlayInputIndex))
        guard used.count == externalOverlayCount,
              used.allSatisfy({ (0..<externalOverlayCount).contains($0) }) else {
            throw Self.invalid("unused_or_missing_authorized_overlay")
        }
        if operation == .generateQR {
            guard let message, !message.isEmpty else { throw Self.invalid("qr_message_required") }
            if let moduleScale, moduleScale < 1 { throw Self.invalid("positive_integer_qr_scale_required") }
            if let quietZoneModules, quietZoneModules < 4 { throw Self.invalid("qr_quiet_zone_at_least_four_modules") }
        }
    }
    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("image_" + reason) }
    static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys), !object.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unknown_null_or_inapplicable_field")
        }
    }
}

public struct HanlinAppleImageCapabilities: Codable, Sendable {
    public var readableTypeIdentifiers: [String]
    public var writableTypeIdentifiers: [String]
    public var edits: [HanlinImageEditKind]
    public var nativeFilters: [String]
    public var availablePostScriptFonts: [String]
    public var coordinateSystem: String
}

public struct HanlinAppleImageInfo: Codable, Sendable {
    public var typeIdentifier: String
    public var imageCount: Int
    public var imageIndex: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var orientation: Int
    public var hasAlpha: Bool
    /// Original HanlinValue wire representation: exact integers, binary64, data,
    /// arrays and dictionaries from ImageIO, without a second JSON value model.
    public var properties: HanlinValue
}

public struct HanlinAppleImageArtifact: Codable, Sendable {
    public var typeIdentifier: String
    public var mimeType: String?
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var byteCount: Int
    public var dataBase64: String?
    public var fileURL: String?
    public var colorSpaceName: String?
}

public struct HanlinImageOperationResult: Codable, Sendable {
    public var operation: HanlinImageOperation
    public var capabilities: HanlinAppleImageCapabilities?
    public var input: HanlinAppleImageInfo?
    public var output: HanlinAppleImageArtifact?
    public var outputMetadata: HanlinAppleImageInfo?
    public var warnings: [String] = []
    public init(operation: HanlinImageOperation) { self.operation = operation }
}
