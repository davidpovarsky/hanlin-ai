import Foundation
#if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
@preconcurrency import Vision
import ImageIO
import CoreGraphics
import CoreML

extension HanlinAppleVisionService {
    /// The native Swift request cooperates with task cancellation. The detached
    /// worker keeps coordinated file/ImageIO preparation off the calling actor;
    /// its lifetime is joined and cancelled by this original service invocation.
    func executeDocument(_ options: HanlinVisionOperationRequest,
                         input: HanlinAppleVisionInput?,
                         inputBudget: HanlinAppleVisionInputBudget) async throws -> HanlinVisionOperationResult {
        #if !os(watchOS)
        let cancellation = HanlinAppleVisionCancellation()
        let work = Task.detached(priority: .userInitiated) {
            try await Self.performDocument(options, input: input, inputBudget: inputBudget, cancellation: cancellation)
        }
        return try await withTaskCancellationHandler {
            do {
                let result = try await work.value
                try Task.checkCancellation()
                try cancellation.check()
                return result
            } catch { throw cancellation.failure(error) }
        } onCancel: {
            cancellation.cancel()
            work.cancel()
        }
        #else
        throw HanlinAppleDeviceServiceError.invalidRequest("vision_document_recognition_unavailable_on_watchOS")
        #endif
    }
}

#if !os(watchOS)
extension HanlinAppleVisionService {
    private static func performDocument(_ options: HanlinVisionOperationRequest,
                                        input: HanlinAppleVisionInput?, inputBudget: HanlinAppleVisionInputBudget,
                                        cancellation: HanlinAppleVisionCancellation) async throws -> HanlinVisionOperationResult {
        try Task.checkCancellation()
        try cancellation.check()
        // This installed API exposes revision1. An explicit future/unknown
        // integer must not silently select a different native revision.
        if let revision = options.revision, revision != 1 {
            throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_document_revision")
        }
        guard RecognizeDocumentsRequest.supportedRevisions.contains(.revision1) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_document_revision_unavailable")
        }
        var request = RecognizeDocumentsRequest(.revision1)
        var result = HanlinVisionOperationResult(operation: options.operation)
        result.requestRevision = 1
        let supportedLanguages = request.supportedRecognitionLanguages
        result.supportedLanguages = supportedLanguages.map(\.maximalIdentifier)
        let supportedSymbologies = request.supportedBarcodeSymbologies
        result.supportedSymbologies = try supportedSymbologies.map(documentSymbologyName)
        if options.operation == .documentCapabilities {
            try cancellation.check()
            return result
        }
        if let names = options.recognitionLanguages {
            // Canonicalize explicit locales while retaining the existing base-
            // language alias rule. Unsupported explicit regions remain errors.
            let normalized = names.map {
                $0.contains("-") || $0.contains("_") ? Locale.Language(identifier: $0).maximalIdentifier : $0
            }
            let selected = try resolveLanguages(normalized, supported: supportedLanguages.map(\.maximalIdentifier))
            request.textRecognitionOptions.recognitionLanguages = selected.compactMap { id in
                supportedLanguages.first { $0.maximalIdentifier == id }
            }
        }
        if let value = options.automaticallyDetectsLanguage { request.textRecognitionOptions.automaticallyDetectLanguage = value }
        if let value = options.usesLanguageCorrection { request.textRecognitionOptions.useLanguageCorrection = value }
        if let value = options.customWords { request.textRecognitionOptions.customWords = value }
        if let value = options.minimumTextHeight { request.textRecognitionOptions.minimumTextHeightFraction = Float(value) }
        if let value = options.topCandidates { request.textRecognitionOptions.maximumCandidateCount = value }
        result.effectiveLanguages = request.textRecognitionOptions.recognitionLanguages.map(\.maximalIdentifier)
        if let names = options.symbologies {
            request.barcodeDetectionOptions.symbologies = try names.map { name in
                guard let value = try supportedSymbologies.first(where: { try documentSymbologyName($0) == name }) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_document_symbology:\(name)")
                }
                return value
            }
            request.barcodeDetectionOptions.enabled = true
        }
        if let value = options.coalesceCompositeSymbologies { request.barcodeDetectionOptions.coalesceCompositeSymbologies = value }
        if let region = options.region {
            request.regionOfInterest = .init(x: region.x, y: 1 - region.y - region.height,
                                             width: region.width, height: region.height)
        }
        #if targetEnvironment(simulator)
        // Reuse the established native capability-based simulator policy.
        // This chooses only a CPU advertised for this exact request/stage.
        var selectedStages: [String] = []
        for (stage, devices) in request.supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                request.setComputeDevice(cpu, for: stage)
                selectedStages.append(String(describing: stage))
            }
        }
        if !selectedStages.isEmpty {
            result.warnings.append("Simulator document analysis uses native advertised CPU stages: " + selectedStages.sorted().joined(separator: ", "))
        }
        #endif
        var admission = try HanlinAppleVisionInputAdmission(budget: inputBudget)
        let prepared = try prepare(input: input, base64: options.imageBase64, orientation: options.orientation,
                                   maximumDimension: options.maximumImageDimension, admission: &admission,
                                   cancellation: cancellation)
        defer { prepared.resource.cleanup() }
        result.image = prepared.info
        try Task.checkCancellation()
        let observations: [DocumentObservation]
        if let image = prepared.downsampledImage {
            observations = try await request.perform(on: image, orientation: prepared.orientation)
        } else {
            switch prepared.resource.input {
            case .data(let data): observations = try await request.perform(on: data, orientation: prepared.orientation)
            case .fileURL(let url): observations = try await request.perform(on: url, orientation: prepared.orientation)
            }
        }
        try Task.checkCancellation()
        try cancellation.check()
        let eligible = observations.filter { Double($0.confidence) >= (options.minimumConfidence ?? 0) }
        result.totalObservations = eligible.count
        let selected = options.limit.map { Array(eligible.prefix($0)) } ?? eligible
        result.truncated = selected.count < eligible.count
        let documents = try selected.map { value in
            try cancellation.check()
            return HanlinAppleVisionDocument(id: value.uuid, confidence: Double(value.confidence),
                content: try documentContainer(value.document, options: options, cancellation: cancellation))
        }
        result.documents = documents
        result.text = documents.map { $0.content.text.text }.joined(separator: "\n")
        result.observations = documents.map { value in
            var summary = HanlinAppleVisionObservation(id: value.id, kind: "document", confidence: value.confidence)
            summary.text = value.content.text.text
            summary.bounds = value.content.region.bounds
            return summary
        }
        try cancellation.check()
        return result
    }

    static func documentRegion(_ value: NormalizedRegion,
                               within region: HanlinAppleVisionRect? = nil) -> HanlinAppleVisionDocumentRegion {
        // Native document geometry is relative to the oriented request ROI.
        // Expand every nested region before converting the bottom-left origin;
        // otherwise table cells, text and barcodes use incompatible coordinates.
        let toFullImage = region.map {
            CGAffineTransform(a: $0.width, b: 0, c: 0, d: $0.height, tx: $0.x, ty: 1 - $0.y - $0.height)
        } ?? .identity
        return .init(bounds: rect(value.boundingBox.cgRect.applying(toFullImage)),
                     points: value.points.map { point($0.cgPoint.applying(toFullImage)) })
    }

    private static func documentTextRegion(_ lines: [HanlinAppleVisionDocumentLine],
                                           layout: HanlinAppleVisionDocumentRegion) -> HanlinAppleVisionDocumentRegion {
        guard let first = lines.first else { return layout }
        if lines.count == 1 { return first.region }
        // A native Text boundingRegion can be the containing table cell. The
        // text selection region is the union of its actual native line bounds;
        // keep the original layout region separately, without inventing glyphs.
        let bounds = lines.reduce(CGRect.null) { accumulated, line in
            let b = line.region.bounds
            return accumulated.union(CGRect(x: b.x, y: b.y, width: b.width, height: b.height))
        }
        return .init(bounds: .init(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bounds.height),
            points: [.init(x: bounds.minX, y: bounds.minY), .init(x: bounds.maxX, y: bounds.minY),
                     .init(x: bounds.maxX, y: bounds.maxY), .init(x: bounds.minX, y: bounds.maxY)])
    }

    private static func documentText(_ value: DocumentObservation.Container.Text,
                                     options: HanlinVisionOperationRequest,
                                     cancellation: HanlinAppleVisionCancellation) throws -> HanlinAppleVisionDocumentText {
        try cancellation.check()
        let lines = try value.lines.map { line in
            try cancellation.check()
            let candidates = line.topCandidates(options.topCandidates ?? 1).map {
                HanlinAppleVisionTextCandidate(text: $0.string, confidence: Double($0.confidence))
            }
            return HanlinAppleVisionDocumentLine(id: line.uuid, text: line.transcript,
                confidence: Double(line.confidence),
                region: documentRegion(line.boundingRegion, within: options.region), candidates: candidates,
                recognitionLanguages: line.recognitionLanguages.map(\.maximalIdentifier),
                isTitle: line.isTitle, shouldWrapToNextLine: line.shouldWrapToNextLine,
                direction: line.textDirection.map {
                    switch $0 {
                    case .leftToRight: "leftToRight"
                    case .rightToLeft: "rightToLeft"
                    case .topToBottom: "topToBottom"
                    @unknown default: "unknown"
                    }
                })
        }
        let layout = documentRegion(value.boundingRegion, within: options.region)
        return .init(text: value.transcript, region: documentTextRegion(lines, layout: layout), layoutRegion: layout,
            lines: lines, alignment: value.textAlignment.map {
                switch $0 {
                case .center: "center"
                case .leading: "leading"
                case .trailing: "trailing"
                @unknown default: "unknown"
                }
            })
    }

    private static func documentContainer(_ value: DocumentObservation.Container,
                                          options: HanlinVisionOperationRequest,
                                          cancellation: HanlinAppleVisionCancellation) throws -> HanlinAppleVisionDocumentContainer {
        try cancellation.check()
        let tables = try value.tables.map { table in
            HanlinAppleVisionDocumentTable(region: documentRegion(table.boundingRegion, within: options.region),
                rowCount: table.rows.count, columnCount: table.columns.count,
                rows: try table.rows.map { row in
                    try row.map { cell in
                        HanlinAppleVisionDocumentCell(rowStart: cell.rowRange.lowerBound, rowEnd: cell.rowRange.upperBound,
                            columnStart: cell.columnRange.lowerBound, columnEnd: cell.columnRange.upperBound,
                            content: try documentContainer(cell.content, options: options, cancellation: cancellation))
                    }
                })
        }
        let lists = try value.lists.map { list in
            HanlinAppleVisionDocumentList(region: documentRegion(list.boundingRegion, within: options.region),
                items: try list.items.map { item in
                    HanlinAppleVisionDocumentListItem(marker: item.markerType.map {
                        switch $0 {
                        case .bullet: "bullet"
                        case .hyphen: "hyphen"
                        case .lowercaseLatin: "lowercaseLatin"
                        case .uppercaseLatin: "uppercaseLatin"
                        case .decimal: "decimal"
                        case .decorativeDecimal: "decorativeDecimal"
                        case .compositeDecimal: "compositeDecimal"
                        @unknown default: "unknown"
                        }
                    }, markerText: item.markerString, text: item.itemString,
                    content: try documentContainer(item.content, options: options, cancellation: cancellation))
                })
        }
        let barcodes = try value.barcodes.map { barcode in
            var row = HanlinAppleVisionObservation(id: barcode.uuid, kind: "barcode", confidence: Double(barcode.confidence))
            row.bounds = documentRegion(barcode.boundingRegion, within: options.region).bounds
            row.text = barcode.payloadString
            row.payloadBase64 = barcode.payloadData?.base64EncodedString()
            row.supplementalText = barcode.supplementalPayloadString
            row.supplementalPayloadBase64 = barcode.supplementalPayloadData?.base64EncodedString()
            row.isGS1DataCarrier = barcode.isGS1DataCarrier
            row.isColorInverted = barcode.isColorInverted
            row.symbology = try documentSymbologyName(barcode.symbology)
            return row
        }
        return .init(region: documentRegion(value.boundingRegion, within: options.region),
            text: try documentText(value.text, options: options, cancellation: cancellation),
            title: try value.title.map { try documentText($0, options: options, cancellation: cancellation) },
            paragraphs: try value.paragraphs.map { try documentText($0, options: options, cancellation: cancellation) },
            tables: tables, lists: lists, barcodes: barcodes)
    }

    /// Stable Swift Vision identifiers; discover them through document_capabilities.
    /// They intentionally do not borrow the separate Objective-C barcode API names.
    static func documentSymbologyName(_ value: BarcodeSymbology) throws -> String {
        switch value {
        case .aztec: "aztec"
        case .code39: "code39"
        case .code39Checksum: "code39Checksum"
        case .code39FullASCII: "code39FullASCII"
        case .code39FullASCIIChecksum: "code39FullASCIIChecksum"
        case .code93: "code93"
        case .code93i: "code93i"
        case .code128: "code128"
        case .dataMatrix: "dataMatrix"
        case .ean8: "ean8"
        case .ean13: "ean13"
        case .i2of5: "i2of5"
        case .i2of5Checksum: "i2of5Checksum"
        case .itf14: "itf14"
        case .pdf417: "pdf417"
        case .qr: "qr"
        case .upce: "upce"
        case .codabar: "codabar"
        case .gs1DataBar: "gs1DataBar"
        case .gs1DataBarExpanded: "gs1DataBarExpanded"
        case .gs1DataBarLimited: "gs1DataBarLimited"
        case .microPDF417: "microPDF417"
        case .microQR: "microQR"
        case .msiPlessey: "msiPlessey"
        @unknown default:
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_vision_document_symbology")
        }
    }
}
#endif
#endif
