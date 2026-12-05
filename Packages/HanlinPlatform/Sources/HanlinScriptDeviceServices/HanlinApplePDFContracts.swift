import Foundation

public enum HanlinPDFOperation: String, Codable, CaseIterable, Sendable {
    case info
    case extractText = "extract_text"
    case search
    case renderPages = "render_pages"
    case createFromImages = "create_from_images"
    case merge, split
    case reorderPages = "reorder_pages"
    case rotatePages = "rotate_pages"
    case bookmarks
    case setBookmarks = "set_bookmarks"
    case export
    case annotations
    case addAnnotations = "add_annotations"
    case updateAnnotations = "update_annotations"
    case removeAnnotations = "remove_annotations"
    case highlightText = "highlight_text"
    case formFields = "form_fields"
    case fillForm = "fill_form"

    var requestKeys: Set<String> {
        let input: Set<String> = ["operation", "inputsBase64", "passwords"]
        let pages = input.union(["pageNumbers", "pageRange"])
        let rendering: Set<String> = ["dpi", "maximumPixelDimension", "displayBox", "includeAnnotations", "transparentBackground"]
        let output: Set<String> = ["metadata", "outputOwnerPassword", "outputUserPassword", "outputPermissions",
                                  "allowUnencryptedOutput", "burnInAnnotations", "saveTextFromOCR",
                                  "saveImagesAsJPEG", "optimizeImagesForScreen"]
        switch self {
        case .info: return pages.union(["limit", "offset"])
        case .extractText: return pages.union(rendering).union(["limit", "offset", "ocrMode", "ocrLanguages", "ocrRecognitionLevel", "ocrUsesLanguageCorrection"])
        case .search: return pages.union(["query", "caseSensitive", "backwards", "limit", "offset"])
        case .renderPages: return pages.union(rendering).union(["limit", "offset"])
        case .createFromImages:
            return Set(["operation", "inputsBase64", "imagePageSize", "imageRotationDegrees",
                    "upscaleImagesIfSmaller", "imageCompressionQuality"]).union(output)
        case .merge: return input.union(output)
        case .split: return pages.union(output).union(["pageGroups"])
        case .reorderPages: return input.union(output).union(["pageNumbers"])
        case .rotatePages: return pages.union(output).union(["rotationDegrees"])
        case .bookmarks: return input
        case .setBookmarks: return input.union(output).union(["bookmarks"])
        case .export: return input.union(output)
        case .annotations: return pages.union(["annotationTypes", "includeFormValues", "limit", "offset"])
        case .formFields: return pages.union(["fieldNames", "includeFormValues", "limit", "offset"])
        case .addAnnotations: return input.union(output).union(["annotations"])
        case .updateAnnotations: return input.union(output).union(["annotationUpdates"])
        case .removeAnnotations: return input.union(output).union(["annotationTargets"])
        case .highlightText: return pages.union(output).union(["query", "caseSensitive", "backwards", "limit", "markupType", "annotationStyle"])
        case .fillForm: return input.union(output).union(["formUpdates"])
        }
    }

    var acceptsMultipleInputs: Bool { self == .merge || self == .createFromImages }
    var producesDocument: Bool {
        [.createFromImages, .merge, .split, .reorderPages, .rotatePages, .setBookmarks, .export, .addAnnotations, .updateAnnotations, .removeAnnotations, .highlightText, .fillForm].contains(self)
    }
}

public enum HanlinApplePDFBox: String, Codable, CaseIterable, Sendable { case media, crop, bleed, trim, art }
public enum HanlinApplePDFOCRMode: String, Codable, CaseIterable, Sendable { case never, ifNeeded, always }

public struct HanlinApplePDFPageRange: Codable, Hashable, Sendable {
    public var start: Int
    public var end: Int
    public init(start: Int, end: Int) { self.start = start; self.end = end }
}

public struct HanlinApplePDFSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

public struct HanlinApplePDFRect: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct HanlinApplePDFMetadata: Codable, Sendable {
    public var title: String?
    public var author: String?
    public var subject: String?
    public var creator: String?
    public var producer: String?
    public var keywords: [String]?
    public var creationDate: Date?
    public var modificationDate: Date?

    public init(title: String? = nil, author: String? = nil, subject: String? = nil,
                creator: String? = nil, producer: String? = nil, keywords: [String]? = nil,
                creationDate: Date? = nil, modificationDate: Date? = nil) {
        self.title = title; self.author = author; self.subject = subject
        self.creator = creator; self.producer = producer; self.keywords = keywords
        self.creationDate = creationDate; self.modificationDate = modificationDate
    }
}

public struct HanlinApplePDFBookmark: Codable, Sendable {
    public var title: String
    public var pageNumber: Int?
    public var x: Double?
    public var y: Double?
    public var isOpen: Bool
    public var children: [HanlinApplePDFBookmark]

    public init(title: String, pageNumber: Int? = nil, x: Double? = nil, y: Double? = nil,
                isOpen: Bool = false, children: [HanlinApplePDFBookmark] = []) {
        self.title = title; self.pageNumber = pageNumber; self.x = x; self.y = y
        self.isOpen = isOpen; self.children = children
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        title = try values.decode(String.self, forKey: .title)
        pageNumber = try values.decodeIfPresent(Int.self, forKey: .pageNumber)
        x = try values.decodeIfPresent(Double.self, forKey: .x)
        y = try values.decodeIfPresent(Double.self, forKey: .y)
        isOpen = try values.decodeIfPresent(Bool.self, forKey: .isOpen) ?? false
        children = try values.decodeIfPresent([HanlinApplePDFBookmark].self, forKey: .children) ?? []
    }
}

public struct HanlinPDFOperationRequest: Codable, Sendable {
    public var operation: HanlinPDFOperation
    public var inputsBase64: [String]?
    public var passwords: [String?]?
    public var pageNumbers: [Int]?
    public var pageRange: HanlinApplePDFPageRange?
    public var pageGroups: [[Int]]?
    public var limit: Int?
    public var offset: Int?
    public var query: String?
    public var caseSensitive: Bool?
    public var backwards: Bool?
    public var ocrMode: HanlinApplePDFOCRMode?
    public var ocrLanguages: [String]?
    public var ocrRecognitionLevel: HanlinAppleVisionRecognitionLevel?
    public var ocrUsesLanguageCorrection: Bool?
    public var dpi: Double?
    public var maximumPixelDimension: Int?
    public var displayBox: HanlinApplePDFBox?
    public var includeAnnotations: Bool?
    public var transparentBackground: Bool?
    public var rotationDegrees: Int?
    public var imagePageSize: HanlinApplePDFSize?
    public var imageRotationDegrees: Int?
    public var upscaleImagesIfSmaller: Bool?
    public var imageCompressionQuality: Double?
    public var metadata: HanlinApplePDFMetadata?
    public var bookmarks: [HanlinApplePDFBookmark]?
    public var outputOwnerPassword: String?
    public var outputUserPassword: String?
    public var outputPermissions: Int?
    public var allowUnencryptedOutput: Bool?
    public var burnInAnnotations: Bool?
    public var saveTextFromOCR: Bool?
    public var saveImagesAsJPEG: Bool?
    public var optimizeImagesForScreen: Bool?
    public var annotationTypes: [String]?
    public var includeFormValues: Bool?
    public var fieldNames: [String]?
    public var annotations: [HanlinApplePDFAnnotationInput]?
    public var annotationUpdates: [HanlinApplePDFAnnotationUpdate]?
    public var annotationTargets: [HanlinApplePDFAnnotationReference]?
    public var markupType: HanlinApplePDFAnnotationType?
    public var annotationStyle: HanlinApplePDFAnnotationProperties?
    public var formUpdates: [HanlinApplePDFFormUpdate]?

    public init(operation: HanlinPDFOperation, inputsBase64: [String]? = nil) {
        self.operation = operation; self.inputsBase64 = inputsBase64
    }

    public static func decode(_ json: String, externalInputCount: Int = 0) throws -> Self {
        try decode(json, externalInputCount: externalInputCount, inputBudget: .standard)
    }

    public static func decode(_ json: String, externalInputCount: Int = 0,
                              inputBudget: HanlinApplePDFInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let request = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try validateObject(data, keys: request.operation.requestKeys)
        try request.validate(externalInputCount: externalInputCount, inputBudget: inputBudget)
        return request
    }

    public func validate(externalInputCount: Int = 0) throws {
        try validate(externalInputCount: externalInputCount, inputBudget: .standard)
    }

    public func validate(externalInputCount: Int = 0, inputBudget: HanlinApplePDFInputBudget) throws {
        try inputBudget.validate()
        let supplied: [String: Bool] = [
            "inputsBase64": inputsBase64 != nil, "passwords": passwords != nil,
            "pageNumbers": pageNumbers != nil, "pageRange": pageRange != nil, "pageGroups": pageGroups != nil,
            "limit": limit != nil, "offset": offset != nil, "query": query != nil,
            "caseSensitive": caseSensitive != nil, "backwards": backwards != nil,
            "ocrMode": ocrMode != nil, "ocrLanguages": ocrLanguages != nil,
            "ocrRecognitionLevel": ocrRecognitionLevel != nil, "ocrUsesLanguageCorrection": ocrUsesLanguageCorrection != nil,
            "dpi": dpi != nil, "maximumPixelDimension": maximumPixelDimension != nil, "displayBox": displayBox != nil,
            "includeAnnotations": includeAnnotations != nil, "transparentBackground": transparentBackground != nil,
            "rotationDegrees": rotationDegrees != nil, "imagePageSize": imagePageSize != nil,
            "imageRotationDegrees": imageRotationDegrees != nil, "upscaleImagesIfSmaller": upscaleImagesIfSmaller != nil,
            "imageCompressionQuality": imageCompressionQuality != nil, "metadata": metadata != nil,
            "bookmarks": bookmarks != nil, "outputOwnerPassword": outputOwnerPassword != nil,
            "outputUserPassword": outputUserPassword != nil, "outputPermissions": outputPermissions != nil,
            "allowUnencryptedOutput": allowUnencryptedOutput != nil, "burnInAnnotations": burnInAnnotations != nil,
            "saveTextFromOCR": saveTextFromOCR != nil, "saveImagesAsJPEG": saveImagesAsJPEG != nil,
            "optimizeImagesForScreen": optimizeImagesForScreen != nil,
            "annotationTypes": annotationTypes != nil, "includeFormValues": includeFormValues != nil,
            "fieldNames": fieldNames != nil, "annotations": annotations != nil,
            "annotationUpdates": annotationUpdates != nil, "annotationTargets": annotationTargets != nil,
            "markupType": markupType != nil, "annotationStyle": annotationStyle != nil, "formUpdates": formUpdates != nil
        ]
        guard Set(supplied.filter(\.value).map(\.key)).isSubset(of: operation.requestKeys),
              externalInputCount >= 0, (externalInputCount > 0) != (inputsBase64 != nil) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_or_ambiguous_pdf_input")
        }
        let count = inputsBase64?.count ?? externalInputCount
        guard count > 0, operation.acceptsMultipleInputs || count == 1,
              inputsBase64?.allSatisfy({ !$0.isEmpty }) != false else {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_input_count")
        }
        try inputBudget.validateInputCount(count)
        if let inputsBase64 { try inputBudget.validateInlineSourceValues(inputsBase64) }
        if let passwords, passwords.count != count { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_password_input_count") }
        guard pageNumbers == nil || pageRange == nil else { throw HanlinAppleDeviceServiceError.invalidRequest("ambiguous_pdf_page_selection") }
        if let pageNumbers {
            guard !pageNumbers.isEmpty, pageNumbers.allSatisfy({ $0 >= 1 }), Set(pageNumbers).count == pageNumbers.count else {
                throw HanlinAppleDeviceServiceError.invalidRequest("positive_unique_pdf_page_numbers")
            }
        }
        if let pageRange, pageRange.start < 1 || pageRange.end < pageRange.start {
            throw HanlinAppleDeviceServiceError.invalidRequest("ordered_one_based_pdf_page_range")
        }
        if let pageGroups {
            guard pageNumbers == nil, pageRange == nil, !pageGroups.isEmpty,
                  pageGroups.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0 > 0 }) && Set($0).count == $0.count }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("valid_pdf_page_groups")
            }
        }
        if let limit, limit < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_pdf_limit") }
        if let offset, offset < 0 { throw HanlinAppleDeviceServiceError.invalidRequest("nonnegative_pdf_offset") }
        if operation == .search && (query?.isEmpty != false) { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_search_query_required") }
        if operation == .reorderPages && pageNumbers == nil { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_page_order_required") }
        if operation == .rotatePages && rotationDegrees == nil { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_rotation_required") }
        if operation == .setBookmarks && bookmarks == nil { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_bookmarks_required") }
        for value in [rotationDegrees, imageRotationDegrees].compactMap({ $0 }) {
            guard value.isMultiple(of: 90) else { throw HanlinAppleDeviceServiceError.invalidRequest("native_pdf_rotation_multiple_of_90") }
        }
        if let dpi, !dpi.isFinite || dpi <= 0 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_finite_pdf_dpi") }
        if let maximumPixelDimension, maximumPixelDimension < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_pdf_pixel_dimension") }
        if let imagePageSize {
            guard imagePageSize.width.isFinite, imagePageSize.height.isFinite,
                  imagePageSize.width > 0, imagePageSize.height > 0 else {
                throw HanlinAppleDeviceServiceError.invalidRequest("positive_finite_pdf_page_size")
            }
        }
        if let quality = imageCompressionQuality, !quality.isFinite || !(0...1).contains(quality) {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_image_quality_0_to_1")
        }
        if let ocrLanguages, ocrLanguages.isEmpty || ocrLanguages.contains(where: { $0.isEmpty }) {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_ocr_languages")
        }
        if let outputOwnerPassword, outputOwnerPassword.isEmpty { throw HanlinAppleDeviceServiceError.invalidRequest("empty_pdf_owner_password") }
        if let outputUserPassword, outputUserPassword.isEmpty { throw HanlinAppleDeviceServiceError.invalidRequest("empty_pdf_user_password") }
        if outputUserPassword != nil || outputPermissions != nil {
            guard outputOwnerPassword != nil else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_output_owner_password_required") }
        }
        if let outputPermissions, !(0...255).contains(outputPermissions) {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_pdf_permission_bits")
        }
        for date in [metadata?.creationDate, metadata?.modificationDate].compactMap({ $0 }) {
            guard date.timeIntervalSince1970.isFinite else { throw HanlinAppleDeviceServiceError.invalidRequest("finite_pdf_metadata_date") }
        }
        try validateAnnotationFields()
        var pending = bookmarks ?? []
        while let bookmark = pending.popLast() {
            guard bookmark.pageNumber.map({ $0 > 0 }) != false,
                  bookmark.x.map(\.isFinite) != false, bookmark.y.map(\.isFinite) != false,
                  bookmark.pageNumber != nil || (bookmark.x == nil && bookmark.y == nil) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("valid_pdf_bookmark_destination")
            }
            pending.append(contentsOf: bookmark.children)
        }
    }

    private static func validateObject(_ data: Data, keys: Set<String>) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(root.keys).isSubset(of: keys), !root.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_null_or_invalid_pdf_field")
        }
        func object(_ value: Any, keys: Set<String>) throws -> [String: Any] {
            guard let object = value as? [String: Any], Set(object.keys).isSubset(of: keys),
                  !object.values.contains(where: { $0 is NSNull }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("invalid_nested_pdf_field")
            }
            return object
        }
        if let value = root["pageRange"] { _ = try object(value, keys: ["start", "end"]) }
        if let value = root["imagePageSize"] { _ = try object(value, keys: ["width", "height"]) }
        if let value = root["metadata"] {
            _ = try object(value, keys: ["title", "author", "subject", "creator", "producer", "keywords", "creationDate", "modificationDate"])
        }
        try validateAnnotationJSON(root)
        var pending = root["bookmarks"] as? [Any] ?? []
        while let value = pending.popLast() {
            let item = try object(value, keys: ["title", "pageNumber", "x", "y", "isOpen", "children"])
            if let children = item["children"] as? [Any] { pending.append(contentsOf: children) }
        }
    }
}

public struct HanlinApplePDFDocumentInfo: Codable, Sendable {
    public let pageCount: Int?
    public let isEncrypted: Bool
    public let isLocked: Bool
    public let version: String
    public let permissionsStatus: String
    public let permissions: [String: Bool]
    public let metadata: HanlinApplePDFMetadata
}

public struct HanlinApplePDFArtifact: Codable, Sendable {
    public let fileName: String
    public let mimeType: String
    public let dataBase64: String
    public let byteCount: Int
    public let pageCount: Int?
    public let isEncrypted: Bool?
    public let pixelWidth: Int?
    public let pixelHeight: Int?
}

public struct HanlinApplePDFPageResult: Codable, Sendable {
    public let pageNumber: Int
    public let label: String?
    public let rotationDegrees: Int
    public let bounds: [String: HanlinApplePDFRect]
    public var text: String?
    public var textSource: String?
    public var ocrObservations: [HanlinAppleVisionObservation]?
    public var image: HanlinApplePDFArtifact?
}

public struct HanlinApplePDFSearchLocation: Codable, Sendable {
    public let pageNumber: Int
    public let bounds: HanlinApplePDFRect
}

public struct HanlinApplePDFSearchMatch: Codable, Sendable {
    public let text: String
    public let locations: [HanlinApplePDFSearchLocation]
}

public struct HanlinPDFOperationResult: Codable, Sendable {
    public let operation: HanlinPDFOperation
    public var inputDocuments: [HanlinApplePDFDocumentInfo] = []
    public var pages: [HanlinApplePDFPageResult] = []
    public var matches: [HanlinApplePDFSearchMatch] = []
    public var bookmarks: [HanlinApplePDFBookmark] = []
    public var artifacts: [HanlinApplePDFArtifact] = []
    public var text: String?
    public var totalSelectedPages: Int?
    public var hasMore: Bool?
    public var warnings: [String] = []
    public var annotations: [HanlinApplePDFAnnotationResult]?
    public var formFields: [HanlinApplePDFFormField]?
    public var totalAnnotations: Int?
    public var affectedAnnotations: Int?
    public var matchedTextOccurrences: Int?
}

public enum HanlinApplePDFError: Error, Equatable, Sendable {
    case invalidDocument(Int)
    case passwordRequired(Int)
    case invalidPassword(Int)
    case permissionDenied(String)
    case pageOutOfRange(Int)
    case malformedOutline
    case outputEncodingFailed
    case explicitEncryptionChoiceRequired
}

public struct HanlinApplePDFProgress: Sendable {
    public let operation: HanlinPDFOperation
    public let stage: String
    public let completed: Int
    public let total: Int
    public let pageNumber: Int?
}
