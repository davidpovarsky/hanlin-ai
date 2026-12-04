import Foundation
#if canImport(PDFKit) && canImport(ImageIO)
@preconcurrency import PDFKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
private typealias HanlinPDFPlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
private typealias HanlinPDFPlatformImage = NSImage
#endif

/// Each operation owns its PDFDocument instances. No native document is shared
/// with UI, another request or a second dispatcher. Outputs are new artifacts;
/// writing them to an authorized destination belongs to the existing host service.
public actor HanlinApplePDFService {
    public init() {}

    public func execute(_ request: HanlinPDFOperationRequest,
                        inputs: [HanlinAppleResourceInput] = [],
                        progress: (@Sendable (HanlinApplePDFProgress) -> Void)? = nil) async throws -> HanlinPDFOperationResult {
        try await execute(request, inputs: inputs, progress: progress, inputBudget: .standard)
    }

    public func execute(_ request: HanlinPDFOperationRequest,
                        inputs: [HanlinAppleResourceInput] = [],
                        progress: (@Sendable (HanlinApplePDFProgress) -> Void)? = nil,
                        inputBudget: HanlinApplePDFInputBudget) async throws -> HanlinPDFOperationResult {
        try Task.checkCancellation()
        try request.validate(externalInputCount: inputs.count, inputBudget: inputBudget)
        var admission = try HanlinApplePDFInputAdmission(budget: inputBudget)
        let inputCount = request.inputsBase64?.count ?? inputs.count
        var snapshots: [HanlinAppleResourceSnapshot] = []
        defer { snapshots.forEach { $0.cleanup() } }
        for index in 0..<inputCount {
            try Task.checkCancellation()
            let maximum = try admission.maximumNextReadByteCount()
            progress?(.init(operation: request.operation, stage: "readingInputs", completed: index, total: inputCount, pageNumber: nil))
            try Task.checkCancellation()
            // Decode one admitted inline payload at a time; never allocate a
            // second complete array of Base64-decoded input documents.
            let input: HanlinAppleResourceInput
            if let encoded = request.inputsBase64 {
                input = .data(try admission.inlineData(encoded[index]))
            } else { input = inputs[index] }
            let snapshot = try HanlinAppleResourceAccess.snapshot(input, maximumByteCount: maximum,
                checkCancellation: Task.checkCancellation)
            snapshots.append(snapshot)
            try Task.checkCancellation()
            let byteCount: Int
            switch snapshot.input {
            case .data(let data): byteCount = data.count
            case .fileURL(let url):
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size >= 0 else {
                    throw HanlinApplePDFInputBudget.invalid("snapshot_size_unavailable")
                }
                byteCount = size
            }
            try admission.recordByteCount(byteCount)
            progress?(.init(operation: request.operation, stage: "readingInputs", completed: index + 1, total: inputCount, pageNumber: nil))
            try Task.checkCancellation()
        }
        var result = HanlinPDFOperationResult(operation: request.operation)
        if request.operation == .createFromImages {
            let document = try Self.createFromImages(snapshots, request: request, progress: progress)
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "images.pdf", request: request, sourceEncrypted: false)]
            progress?(.init(operation: request.operation, stage: "complete", completed: 1, total: 1, pageNumber: nil))
            try Task.checkCancellation()
            return result
        }
        let documents = try snapshots.enumerated().map { index, snapshot in
            try Self.open(snapshot.input, index: index, password: request.passwords?[index] ?? nil,
                          allowLocked: request.operation == .info)
        }
        result.inputDocuments = documents.map(Self.info)
        guard let document = documents.first else { throw HanlinApplePDFError.invalidDocument(0) }
        if document.isLocked {
            result.warnings = ["The document is locked. Page count and page contents are unavailable until the correct password is supplied."]
            return result
        }
        if request.operation.producesDocument,
           request.metadata != nil || request.burnInAnnotations == true || request.saveTextFromOCR == true ||
            request.saveImagesAsJPEG == true || request.optimizeImagesForScreen == true {
            for source in documents { try Self.require(source.allowsDocumentChanges, "documentChanges") }
        }
        let selected = try Self.selectedPages(request, count: document.pageCount)
        result.totalSelectedPages = selected.count
        let offset = min(request.offset ?? 0, selected.count)
        let count = min(request.limit ?? (selected.count - offset), selected.count - offset)
        let paged = Array(selected.dropFirst(offset).prefix(count))
        switch request.operation {
        case .info:
            result.pages = try paged.map { try Self.pageResult(Self.page($0, in: document), number: $0) }
            result.hasMore = offset + count < selected.count
        case .extractText:
            try Self.require(document.allowsCopying, "contentCopying")
            for (index, number) in paged.enumerated() {
                try Task.checkCancellation()
                progress?(.init(operation: request.operation, stage: "processingPages", completed: index, total: paged.count, pageNumber: number))
                let page = try Self.page(number, in: document)
                var row = Self.pageResult(page, number: number)
                let embedded = page.string ?? ""
                let mode = request.ocrMode ?? .ifNeeded
                if mode == .always || (mode == .ifNeeded && embedded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    let raster = try Self.render(page, number: number, request: request)
                    var vision = HanlinVisionOperationRequest(operation: .recognizeText)
                    vision.recognitionLanguages = request.ocrLanguages
                    vision.recognitionLevel = request.ocrRecognitionLevel
                    vision.usesLanguageCorrection = request.ocrUsesLanguageCorrection
                    let recognized = try await HanlinAppleVisionService().execute(vision, input: .data(raster.data))
                    row.text = recognized.text ?? ""; row.textSource = "ocr"
                    row.ocrObservations = recognized.observations
                } else {
                    row.text = embedded; row.textSource = embedded.isEmpty ? "none" : "textLayer"
                }
                result.pages.append(row)
                progress?(.init(operation: request.operation, stage: "processingPages", completed: index + 1, total: paged.count, pageNumber: number))
            }
            result.text = result.pages.compactMap(\.text).joined(separator: "\n\n")
            result.hasMore = offset + count < selected.count
        case .search:
            try Self.require(document.allowsCopying, "contentCopying")
            let query = request.query!
            var flags: NSString.CompareOptions = request.caseSensitive == true ? [] : [.caseInsensitive]
            if request.backwards == true { flags.insert(.backwards) }
            let allowed = Set(selected)
            var previous: PDFSelection?
            var remainingOffset = request.offset ?? 0
            while let match = document.findString(query, fromSelection: previous, withOptions: flags) {
                try Task.checkCancellation()
                previous = match
                let locations = match.pages.compactMap { page -> HanlinApplePDFSearchLocation? in
                    let index = document.index(for: page)
                    guard index < document.pageCount, allowed.contains(index + 1) else { return nil }
                    return .init(pageNumber: index + 1, bounds: Self.rect(match.bounds(for: page)))
                }
                guard !locations.isEmpty else { continue }
                // Count only native selections that intersect the selected pages.
                // Decrementing avoids overflow for a caller-supplied Int.max offset.
                if remainingOffset > 0 { remainingOffset -= 1; continue }
                if let limit = request.limit, result.matches.count == limit { result.hasMore = true; break }
                result.matches.append(.init(text: match.string ?? "", locations: locations))
            }
            if result.hasMore == nil { result.hasMore = false }
            if selected.contains(where: { (try? Self.page($0, in: document).numberOfCharacters) == 0 }) {
                result.warnings.append("Text search uses the PDF text layer. Scan-only pages can be recognized with pdf.extract_text or exported with saveTextFromOCR before searching.")
            }
        case .renderPages:
            try Self.require(document.allowsCopying, "contentCopying")
            for (index, number) in paged.enumerated() {
                try Task.checkCancellation()
                progress?(.init(operation: request.operation, stage: "renderingPages", completed: index, total: paged.count, pageNumber: number))
                let page = try Self.page(number, in: document)
                var row = Self.pageResult(page, number: number)
                let image = try Self.render(page, number: number, request: request)
                row.image = .init(fileName: "page-\(number).png", mimeType: "image/png",
                    dataBase64: image.data.base64EncodedString(), byteCount: image.data.count,
                    pageCount: nil, isEncrypted: nil, pixelWidth: image.width, pixelHeight: image.height)
                result.pages.append(row)
                progress?(.init(operation: request.operation, stage: "renderingPages", completed: index + 1, total: paged.count, pageNumber: number))
            }
            result.hasMore = offset + count < selected.count
        case .merge:
            for source in documents { try Self.require(source.allowsDocumentAssembly, "documentAssembly") }
            let merged = PDFDocument()
            var pageMap: [ObjectIdentifier: PDFPage] = [:]
            for source in documents {
                for index in 0..<source.pageCount {
                    try Task.checkCancellation()
                    let original = try Self.page(index + 1, in: source)
                    guard let copied = original.copy() as? PDFPage else { throw HanlinApplePDFError.outputEncodingFailed }
                    merged.insert(copied, at: merged.pageCount)
                    pageMap[ObjectIdentifier(original)] = copied
                }
            }
            merged.documentAttributes = document.documentAttributes
            let outlineRoot = PDFOutline()
            for source in documents {
                try Self.cloneOutlines(source.outlineRoot, into: outlineRoot, pageMap: pageMap)
            }
            if outlineRoot.numberOfChildren > 0 { merged.outlineRoot = outlineRoot }
            Self.applyMetadata(request.metadata, to: merged)
            result.artifacts = [try Self.artifact(merged, name: "merged.pdf", request: request,
                                                sourceEncrypted: documents.contains(where: \.isEncrypted))]
        case .split:
            try Self.require(document.allowsDocumentAssembly, "documentAssembly")
            let groups = request.pageGroups ?? selected.map { [$0] }
            for (index, group) in groups.enumerated() {
                try Task.checkCancellation()
                let split = PDFDocument()
                split.documentAttributes = document.documentAttributes
                var pageMap: [ObjectIdentifier: PDFPage] = [:]
                for number in group {
                    let original = try Self.page(number, in: document)
                    guard let copied = original.copy() as? PDFPage else { throw HanlinApplePDFError.outputEncodingFailed }
                    split.insert(copied, at: split.pageCount)
                    pageMap[ObjectIdentifier(original)] = copied
                }
                let outline = PDFOutline()
                try Self.cloneOutlines(document.outlineRoot, into: outline, pageMap: pageMap)
                if outline.numberOfChildren > 0 { split.outlineRoot = outline }
                Self.applyMetadata(request.metadata, to: split)
                result.artifacts.append(try Self.artifact(split, name: "split-\(index + 1).pdf",
                    request: request, sourceEncrypted: document.isEncrypted))
            }
            result.warnings.append("Bookmarks targeting pages omitted from a split retain their headings without a destination. PDF page copies can lose links to pages outside the output document.")
        case .reorderPages:
            try Self.require(document.allowsDocumentAssembly, "documentAssembly")
            guard document.pageCount > 0, selected.count == document.pageCount, Set(selected) == Set(1...document.pageCount) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("pdf_reorder_requires_complete_page_permutation")
            }
            let pages = try selected.map { try Self.page($0, in: document) }
            for index in (0..<document.pageCount).reversed() { document.removePage(at: index) }
            for page in pages { document.insert(page, at: document.pageCount) }
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "reordered.pdf", request: request, sourceEncrypted: document.isEncrypted)]
        case .rotatePages:
            try Self.require(document.allowsDocumentAssembly, "documentAssembly")
            let change = request.rotationDegrees! % 360
            for number in selected {
                try Task.checkCancellation()
                let page = try Self.page(number, in: document)
                page.rotation = ((page.rotation % 360) + change + 360) % 360
            }
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "rotated.pdf", request: request, sourceEncrypted: document.isEncrypted)]
        case .bookmarks:
            result.bookmarks = try Self.readBookmarks(document)
        case .setBookmarks:
            try Self.require(document.allowsDocumentChanges, "documentChanges")
            for entry in request.bookmarks! { try Self.validatePages(entry, document: document) }
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "bookmarked.pdf", request: request, sourceEncrypted: document.isEncrypted,
                original: snapshots.first?.input)]
        case .export:
            if request.metadata != nil || request.burnInAnnotations == true || request.saveTextFromOCR == true ||
                request.saveImagesAsJPEG == true || request.optimizeImagesForScreen == true {
                try Self.require(document.allowsDocumentChanges, "documentChanges")
            }
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "export.pdf", request: request, sourceEncrypted: document.isEncrypted)]
        case .annotations:
            let values = try Self.annotationResults(document, pages: selected, types: request.annotationTypes,
                                                    includeFormValues: request.includeFormValues ?? true)
            let offset = min(request.offset ?? 0, values.count)
            result.annotations = Array(values.dropFirst(offset).prefix(request.limit ?? values.count))
            result.totalAnnotations = values.count
            result.hasMore = offset + (result.annotations?.count ?? 0) < values.count
        case .formFields:
            let values = try Self.formFields(document, pages: selected, names: request.fieldNames,
                                            includeValues: request.includeFormValues ?? true)
            let offset = min(request.offset ?? 0, values.count)
            result.formFields = Array(values.dropFirst(offset).prefix(request.limit ?? values.count))
            result.totalAnnotations = values.count
            result.hasMore = offset + (result.formFields?.count ?? 0) < values.count
        case .addAnnotations:
            result.annotations = try Self.addAnnotations(request.annotations!, to: document)
            result.affectedAnnotations = result.annotations?.count
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "annotated.pdf", request: request, sourceEncrypted: document.isEncrypted,
                links: zip(result.annotations ?? [], request.annotations!).compactMap { row, input in
                    input.properties.destination.map { (row.reference, $0) }
                }, fields: (result.annotations ?? []).compactMap(\.formField))]
        case .updateAnnotations:
            result.annotations = try Self.updateAnnotations(request.annotationUpdates!, in: document)
            result.affectedAnnotations = result.annotations?.count
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "annotations-updated.pdf", request: request, sourceEncrypted: document.isEncrypted,
                links: zip(result.annotations ?? [], request.annotationUpdates!).compactMap { row, input in
                    input.properties.destination.map { (row.reference, $0) }
                })]
        case .removeAnnotations:
            result.affectedAnnotations = try Self.removeAnnotations(request.annotationTargets!, from: document)
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "annotations-removed.pdf", request: request, sourceEncrypted: document.isEncrypted)]
        case .highlightText:
            let highlighted = try Self.highlightText(request, document: document, pages: selected)
            result.annotations = highlighted.annotations
            result.affectedAnnotations = highlighted.annotations.count
            result.matchedTextOccurrences = highlighted.matches
            result.hasMore = highlighted.hasMore
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "highlighted.pdf", request: request, sourceEncrypted: document.isEncrypted)]
            result.warnings.append("Text markup annotates the native text layer; it does not redact or remove underlying content.")
        case .fillForm:
            result.formFields = try Self.fillForm(request.formUpdates!, in: document)
            result.affectedAnnotations = result.formFields?.count
            Self.applyMetadata(request.metadata, to: document)
            result.artifacts = [try Self.artifact(document, name: "form-filled.pdf", request: request, sourceEncrypted: document.isEncrypted,
                fields: result.formFields ?? [])]
        case .createFromImages:
            preconditionFailure("Image creation returns before PDF input parsing")
        }
        try Task.checkCancellation()
        progress?(.init(operation: request.operation, stage: "complete", completed: 1, total: 1, pageNumber: nil))
        try Task.checkCancellation()
        return result
    }

    private static func open(_ input: HanlinAppleResourceInput, index: Int, password: String?,
                             allowLocked: Bool) throws -> PDFDocument {
        let document: PDFDocument?
        switch input {
        case .data(let data): document = PDFDocument(data: data)
        case .fileURL(let url): document = PDFDocument(url: url)
        }
        guard let document else { throw HanlinApplePDFError.invalidDocument(index + 1) }
        if let password {
            let wasLocked = document.isLocked
            let unlocked = document.unlock(withPassword: password)
            if wasLocked && !unlocked { throw HanlinApplePDFError.invalidPassword(index + 1) }
        }
        if document.isLocked && !allowLocked { throw HanlinApplePDFError.passwordRequired(index + 1) }
        return document
    }

    static func require(_ allowed: Bool, _ permission: String) throws {
        guard allowed else { throw HanlinApplePDFError.permissionDenied(permission) }
    }

    static func selectedPages(_ request: HanlinPDFOperationRequest, count: Int) throws -> [Int] {
        guard count >= 0 else { throw HanlinApplePDFError.invalidDocument(0) }
        if let numbers = request.pageNumbers {
            for number in numbers where number < 1 || number > count { throw HanlinApplePDFError.pageOutOfRange(number) }
            return numbers
        }
        if let range = request.pageRange {
            guard range.end <= count else { throw HanlinApplePDFError.pageOutOfRange(range.end) }
            return Array(range.start...range.end)
        }
        return count == 0 ? [] : Array(1...count)
    }

    static func page(_ number: Int, in document: PDFDocument) throws -> PDFPage {
        guard number >= 1, number <= document.pageCount, let page = document.page(at: number - 1) else {
            throw HanlinApplePDFError.pageOutOfRange(number)
        }
        return page
    }

    private static func nativeBox(_ box: HanlinApplePDFBox) -> PDFDisplayBox {
        switch box { case .media: .mediaBox; case .crop: .cropBox; case .bleed: .bleedBox; case .trim: .trimBox; case .art: .artBox }
    }

    static func rect(_ value: CGRect) -> HanlinApplePDFRect {
        .init(x: value.minX, y: value.minY, width: value.width, height: value.height)
    }

    private static func pageResult(_ page: PDFPage, number: Int) -> HanlinApplePDFPageResult {
        .init(pageNumber: number, label: page.label, rotationDegrees: page.rotation,
              bounds: Dictionary(uniqueKeysWithValues: HanlinApplePDFBox.allCases.map { ($0.rawValue, rect(page.bounds(for: nativeBox($0)))) }))
    }

    private static func info(_ document: PDFDocument) -> HanlinApplePDFDocumentInfo {
        let status: String
        switch document.permissionsStatus {
        case .none: status = "none"
        case .user: status = "user"
        case .owner: status = "owner"
        @unknown default: status = "unknown"
        }
        let attributes = document.documentAttributes ?? [:]
        func value<T>(_ key: PDFDocumentAttribute) -> T? {
            (attributes[key] ?? attributes[key.rawValue]) as? T
        }
        let metadata = HanlinApplePDFMetadata(
            title: value(.titleAttribute), author: value(.authorAttribute), subject: value(.subjectAttribute),
            creator: value(.creatorAttribute), producer: value(.producerAttribute),
            keywords: value(.keywordsAttribute), creationDate: value(.creationDateAttribute),
            modificationDate: value(.modificationDateAttribute))
        return .init(pageCount: document.isLocked ? nil : document.pageCount, isEncrypted: document.isEncrypted,
            isLocked: document.isLocked, version: "\(document.majorVersion).\(document.minorVersion)",
            permissionsStatus: status, permissions: [
                "printing": document.allowsPrinting, "contentCopying": document.allowsCopying,
                "documentChanges": document.allowsDocumentChanges, "documentAssembly": document.allowsDocumentAssembly,
                "contentAccessibility": document.allowsContentAccessibility, "commenting": document.allowsCommenting,
                "formFieldEntry": document.allowsFormFieldEntry
            ], metadata: metadata)
    }

    private static func applyMetadata(_ metadata: HanlinApplePDFMetadata?, to document: PDFDocument) {
        guard let metadata else { return }
        var values = document.documentAttributes ?? [:]
        let entries: [(PDFDocumentAttribute, Any?)] = [
            (.titleAttribute, metadata.title), (.authorAttribute, metadata.author),
            (.subjectAttribute, metadata.subject), (.creatorAttribute, metadata.creator),
            (.producerAttribute, metadata.producer), (.keywordsAttribute, metadata.keywords),
            (.creationDateAttribute, metadata.creationDate), (.modificationDateAttribute, metadata.modificationDate)
        ]
        for (key, value) in entries { if let value { values[key] = value } }
        document.documentAttributes = values
    }

    private static func createFromImages(_ inputs: [HanlinAppleResourceSnapshot],
                                         request: HanlinPDFOperationRequest,
                                         progress: (@Sendable (HanlinApplePDFProgress) -> Void)?) throws -> PDFDocument {
        let document = PDFDocument()
        for (index, input) in inputs.enumerated() {
            try Task.checkCancellation()
            let image: HanlinPDFPlatformImage?
            switch input.input {
            case .data(let data): image = HanlinPDFPlatformImage(data: data)
            case .fileURL(let url):
                #if canImport(UIKit)
                image = UIImage(contentsOfFile: url.path)
                #else
                image = NSImage(contentsOf: url)
                #endif
            }
            guard let image else { throw HanlinAppleDeviceServiceError.invalidRequest("invalid_pdf_source_image") }
            var options: [PDFPage.ImageInitializationOption: Any] = [:]
            if let size = request.imagePageSize {
                let box = CGRect(x: 0, y: 0, width: size.width, height: size.height)
                #if canImport(UIKit)
                options[.mediaBox] = NSValue(cgRect: box)
                #else
                options[.mediaBox] = NSValue(rect: box)
                #endif
            }
            if let value = request.imageRotationDegrees { options[.rotation] = value % 360 }
            if let value = request.upscaleImagesIfSmaller { options[.upscaleIfSmaller] = value }
            if let value = request.imageCompressionQuality { options[.compressionQuality] = value }
            guard let page = PDFPage(image: image, options: options) else { throw HanlinApplePDFError.outputEncodingFailed }
            document.insert(page, at: document.pageCount)
            progress?(.init(operation: request.operation, stage: "creatingPages", completed: index + 1, total: inputs.count, pageNumber: index + 1))
        }
        return document
    }

    private static func render(_ page: PDFPage, number: Int, request: HanlinPDFOperationRequest) throws -> (data: Data, width: Int, height: Int) {
        let box = nativeBox(request.displayBox ?? .crop)
        let bounds = page.bounds(for: box)
        let rotated = abs(page.rotation % 180) == 90
        let width = rotated ? bounds.height : bounds.width
        let height = rotated ? bounds.width : bounds.height
        guard width.isFinite, height.isFinite, width > 0, height > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_pdf_page_bounds")
        }
        var scale = (request.dpi ?? 150) / 72
        if let maximum = request.maximumPixelDimension {
            scale = min(scale, Double(maximum) / max(width, height))
        }
        let pixelWidth = ceil(width * scale); let pixelHeight = ceil(height * scale)
        guard pixelWidth.isFinite, pixelHeight.isFinite, pixelWidth >= 1, pixelHeight >= 1,
              pixelWidth < Double(Int.max), pixelHeight < Double(Int.max) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unrepresentable_pdf_raster_size")
        }
        let w = Int(pixelWidth), h = Int(pixelHeight)
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_raster_allocation_failed")
        }
        if request.transparentBackground != true {
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: Double(w), height: Double(h)))
        }
        context.scaleBy(x: scale, y: scale)
        let previous = page.displaysAnnotations
        page.displaysAnnotations = request.includeAnnotations ?? true
        defer { page.displaysAnnotations = previous }
        page.draw(with: box, to: context)
        try Task.checkCancellation()
        guard let image = context.makeImage() else { throw HanlinApplePDFError.outputEncodingFailed }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            throw HanlinApplePDFError.outputEncodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw HanlinApplePDFError.outputEncodingFailed }
        return (data as Data, w, h)
    }

    private static func artifact(_ document: PDFDocument, name: String,
                                 request: HanlinPDFOperationRequest, sourceEncrypted: Bool,
                                 original: HanlinAppleResourceInput? = nil,
                                 links: [(HanlinApplePDFAnnotationReference, HanlinApplePDFDestination)] = [],
                                 fields: [HanlinApplePDFFormField] = []) throws -> HanlinApplePDFArtifact {
        try Task.checkCancellation()
        var options: [PDFDocumentWriteOption: Any] = [:]
        if let value = request.outputOwnerPassword { options[.ownerPasswordOption] = value }
        if let value = request.outputUserPassword { options[.userPasswordOption] = value }
        if let value = request.outputPermissions { options[.accessPermissionsOption] = NSNumber(value: value) }
        if let value = request.burnInAnnotations { options[.burnInAnnotationsOption] = value }
        if let value = request.saveTextFromOCR { options[.saveTextFromOCROption] = value }
        if let value = request.saveImagesAsJPEG { options[.saveImagesAsJPEGOption] = value }
        if let value = request.optimizeImagesForScreen { options[.optimizeImagesForScreenOption] = value }
        let data: Data
        let writeLinks = request.burnInAnnotations == true ? [] : links
        let writeButtons = request.burnInAnnotations == true ? [] : fields.filter { $0.controlType == "checkBox" || $0.controlType == "radioButton" }
        let multiSelections = request.burnInAnnotations == true ? [] : fields.filter { ($0.selectedValues?.count ?? 0) > 1 }
        if request.operation == .setBookmarks || !writeLinks.isEmpty || !writeButtons.isEmpty || !multiSelections.isEmpty {
            if sourceEncrypted && request.outputOwnerPassword == nil && request.allowUnencryptedOutput != true {
                throw HanlinApplePDFError.explicitEncryptionChoiceRequired
            }
            let security = options.filter { [.ownerPasswordOption, .userPasswordOption, .accessPermissionsOption].contains($0.key) }
            let transformations = options.filter { security[$0.key] == nil }
            var writer: HanlinPDFNavigationWriter?
            if let original, !sourceEncrypted, transformations.isEmpty, request.metadata == nil {
                let bytes: Data
                switch original {
                case .data(let input): bytes = input
                case .fileURL(let url): bytes = try Data(contentsOf: url, options: .mappedIfSafe)
                }
                do { writer = try HanlinPDFNavigationWriter(bytes, pageCount: document.pageCount) }
                catch HanlinApplePDFError.outputEncodingFailed { /* Normalize unsupported xref encodings with PDFKit. */ }
            }
            if writer == nil {
                guard let normalized = document.dataRepresentation(options: transformations) else { throw HanlinApplePDFError.outputEncodingFailed }
                writer = try HanlinPDFNavigationWriter(normalized, pageCount: document.pageCount)
            }
            guard var navigation = writer else { throw HanlinApplePDFError.outputEncodingFailed }
            if let bookmarks = request.bookmarks { try navigation.setBookmarks(bookmarks, document: document) }
            for (target, destination) in writeLinks { try navigation.setLink(target, to: destination, document: document) }
            // Sibling radio widgets can share their parent's V. Store the selected
            // export value last, after the individual off-state appearances.
            for group in [writeButtons.filter { $0.buttonState != "on" }, writeButtons.filter { $0.buttonState == "on" }] {
                for field in group { try navigation.setButton(field, creating: request.operation == .addAnnotations) }
            }
            for field in multiSelections { try navigation.setMultipleSelection(field) }
            let updated = try navigation.finish()
            if security.isEmpty { data = updated }
            else {
                guard let secured = PDFDocument(data: updated)?.dataRepresentation(options: security) else { throw HanlinApplePDFError.outputEncodingFailed }
                data = secured
            }
        } else {
            guard let encoded = document.dataRepresentation(options: options) else { throw HanlinApplePDFError.outputEncodingFailed }
            data = encoded
        }
        guard let verification = PDFDocument(data: data) else { throw HanlinApplePDFError.outputEncodingFailed }
        try Task.checkCancellation()
        if request.outputOwnerPassword != nil && !verification.isEncrypted {
            throw HanlinApplePDFError.outputEncodingFailed
        }
        if sourceEncrypted && !verification.isEncrypted && request.allowUnencryptedOutput != true {
            throw HanlinApplePDFError.explicitEncryptionChoiceRequired
        }
        return .init(fileName: name, mimeType: "application/pdf", dataBase64: data.base64EncodedString(),
                     byteCount: data.count, pageCount: document.pageCount, isEncrypted: verification.isEncrypted,
                     pixelWidth: nil, pixelHeight: nil)
    }

    private static func readBookmarks(_ document: PDFDocument) throws -> [HanlinApplePDFBookmark] {
        guard let root = document.outlineRoot else { return [] }
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        var nodes: [ObjectIdentifier: HanlinApplePDFBookmark] = [:]
        var children: [ObjectIdentifier: [PDFOutline]] = [:]
        func childNodes(_ node: PDFOutline) -> [PDFOutline] {
            (0..<node.numberOfChildren).compactMap { node.child(at: $0) }
        }
        let roots = childNodes(root)
        var stack = roots.reversed().map { ($0, false) }
        while let (node, leaving) = stack.popLast() {
            try Task.checkCancellation()
            let id = ObjectIdentifier(node)
            if leaving {
                let destination = node.destination
                let pageNumber = (destination?.page).flatMap { page -> Int? in
                    let index = document.index(for: page)
                    return index < document.pageCount ? index + 1 : nil
                }
                nodes[id] = .init(title: node.label ?? "", pageNumber: pageNumber,
                    x: pageNumber == nil ? nil : destination.map { Double($0.point.x) },
                    y: pageNumber == nil ? nil : destination.map { Double($0.point.y) },
                    isOpen: node.isOpen, children: (children[id] ?? []).compactMap { nodes[ObjectIdentifier($0)] })
            } else {
                guard seen.insert(id).inserted else { throw HanlinApplePDFError.malformedOutline }
                let nested = childNodes(node); children[id] = nested
                stack.append((node, true))
                stack.append(contentsOf: nested.reversed().map { ($0, false) })
            }
        }
        return roots.compactMap { nodes[ObjectIdentifier($0)] }
    }

    private static func validatePages(_ entry: HanlinApplePDFBookmark, document: PDFDocument) throws {
        var pending = [entry]
        while let next = pending.popLast() {
            try Task.checkCancellation()
            if let number = next.pageNumber { _ = try page(number, in: document) }
            pending.append(contentsOf: next.children)
        }
    }

    private static func cloneOutlines(_ root: PDFOutline?, into destination: PDFOutline,
                                      pageMap: [ObjectIdentifier: PDFPage]) throws {
        guard let root else { return }
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        var openStates: [(PDFOutline, Bool)] = []
        var pending: [(PDFOutline, PDFOutline)] = (0..<root.numberOfChildren).reversed()
            .compactMap { root.child(at: $0).map { ($0, destination) } }
        while let (original, parent) = pending.popLast() {
            try Task.checkCancellation()
            guard seen.insert(ObjectIdentifier(original)).inserted else { throw HanlinApplePDFError.malformedOutline }
            let node = PDFOutline(); node.label = original.label
            parent.insertChild(node, at: parent.numberOfChildren)
            openStates.append((node, original.isOpen))
            if let oldDestination = original.destination, let oldPage = oldDestination.page,
               let newPage = pageMap[ObjectIdentifier(oldPage)] {
                node.destination = PDFDestination(page: newPage, at: oldDestination.point)
                node.destination?.zoom = oldDestination.zoom
            } else if original.destination == nil { node.action = original.action }
            pending.append(contentsOf: (0..<original.numberOfChildren).reversed().compactMap {
                original.child(at: $0).map { ($0, node) }
            })
        }
        for (node, isOpen) in openStates.reversed() { node.isOpen = isOpen }
    }
}
#endif
