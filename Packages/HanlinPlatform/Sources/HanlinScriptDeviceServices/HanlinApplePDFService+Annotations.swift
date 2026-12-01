import Foundation
#if canImport(PDFKit) && canImport(ImageIO)
@preconcurrency import PDFKit
import CoreGraphics
#if canImport(UIKit)
import UIKit
private typealias HanlinPDFColor = UIColor
private typealias HanlinPDFFont = UIFont
private typealias HanlinPDFBezierPath = UIBezierPath
#elseif canImport(AppKit)
import AppKit
private typealias HanlinPDFColor = NSColor
private typealias HanlinPDFFont = NSFont
private typealias HanlinPDFBezierPath = NSBezierPath
#endif

extension HanlinApplePDFService {
    static func annotationResults(_ document: PDFDocument, pages: [Int], types: [String]? = nil,
                                  includeFormValues: Bool = true) throws -> [HanlinApplePDFAnnotationResult] {
        var results: [HanlinApplePDFAnnotationResult] = []
        for number in pages {
            try Task.checkCancellation()
            let page = try self.page(number, in: document)
            for (index, annotation) in page.annotations.enumerated() {
                if let types, !types.contains(annotation.type ?? "") { continue }
                results.append(try annotationResult(annotation, reference: reference(annotation, page: number, index: index),
                                                    document: document, includeFormValues: includeFormValues))
            }
        }
        return results
    }

    static func formFields(_ document: PDFDocument, pages: [Int], names: [String]? = nil,
                           includeValues: Bool = true) throws -> [HanlinApplePDFFormField] {
        var fields: [HanlinApplePDFFormField] = []
        for number in pages {
            try Task.checkCancellation()
            for (index, annotation) in try page(number, in: document).annotations.enumerated() {
                guard annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName else { continue }
                if let names, !names.contains(annotation.fieldName ?? "") { continue }
                fields.append(formField(annotation, reference: reference(annotation, page: number, index: index),
                                        includeValues: includeValues))
            }
        }
        return fields
    }

    static func addAnnotations(_ entries: [HanlinApplePDFAnnotationInput], to document: PDFDocument) throws -> [HanlinApplePDFAnnotationResult] {
        var names = Set<String>()
        for index in 0..<document.pageCount {
            for annotation in try page(index + 1, in: document).annotations {
                if let name = annotation.value(forAnnotationKey: .name) as? String { names.insert(name) }
            }
        }
        var added: [(PDFAnnotation, Int)] = []
        for entry in entries {
            try Task.checkCancellation()
            try require(entry.type == .widget ? document.allowsDocumentChanges : document.allowsCommenting,
                        entry.type == .widget ? "documentChanges" : "commenting")
            let page = try page(entry.pageNumber, in: document)
            let name = entry.name ?? UUID().uuidString
            guard names.insert(name).inserted else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_annotation_name_already_exists") }
            let annotation = PDFAnnotation(bounds: cgRect(entry.properties.bounds!), forType: subtype(entry.type), withProperties: nil)
            guard annotation.setValue(name, forAnnotationKey: .name) else { throw HanlinApplePDFError.outputEncodingFailed }
            if let widget = entry.widget { try configureWidget(widget, annotation: annotation) }
            try apply(entry.properties, to: annotation, document: document)
            if [.highlight, .underline, .strikeOut].contains(entry.type), entry.properties.quadrilateralPoints == nil {
                setDefaultQuadrilateral(annotation)
            }
            page.addAnnotation(annotation)
            added.append((annotation, entry.pageNumber))
        }
        return try added.map { annotation, number in
            guard let index = annotation.page?.annotations.firstIndex(where: { $0 === annotation }) else {
                throw HanlinApplePDFError.outputEncodingFailed
            }
            return try annotationResult(annotation, reference: reference(annotation, page: number, index: index), document: document)
        }
    }

    static func updateAnnotations(_ entries: [HanlinApplePDFAnnotationUpdate], in document: PDFDocument) throws -> [HanlinApplePDFAnnotationResult] {
        let targets = try entries.map { try resolve($0.target, in: document) }
        guard Set(targets.map(ObjectIdentifier.init)).count == targets.count else {
            throw HanlinAppleDeviceServiceError.invalidRequest("duplicate_pdf_annotation_target")
        }
        for (entry, annotation) in zip(entries, targets) {
            try Task.checkCancellation()
            try require(annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName ? document.allowsDocumentChanges : document.allowsCommenting,
                        annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName ? "documentChanges" : "commenting")
            try apply(entry.properties, to: annotation, document: document)
        }
        return try zip(entries, targets).map { entry, annotation in
            var result = try annotationResult(annotation, reference: reference(annotation, page: entry.target.pageNumber,
                index: entry.target.annotationIndex - 1), document: document)
            if let size = entry.properties.fontSize { result.properties.fontSize = size }
            return result
        }
    }

    static func removeAnnotations(_ targets: [HanlinApplePDFAnnotationReference], from document: PDFDocument) throws -> Int {
        let annotations = try targets.map { try resolve($0, in: document) }
        guard Set(annotations.map(ObjectIdentifier.init)).count == annotations.count else {
            throw HanlinAppleDeviceServiceError.invalidRequest("duplicate_pdf_annotation_target")
        }
        for annotation in annotations {
            try require(annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName ? document.allowsDocumentChanges : document.allowsCommenting,
                        annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName ? "documentChanges" : "commenting")
        }
        for annotation in annotations { try Task.checkCancellation(); annotation.page?.removeAnnotation(annotation) }
        return annotations.count
    }

    static func highlightText(_ request: HanlinPDFOperationRequest, document: PDFDocument,
                              pages: [Int]) throws -> (annotations: [HanlinApplePDFAnnotationResult], matches: Int, hasMore: Bool) {
        try require(document.allowsCopying, "contentCopying")
        try require(document.allowsCommenting, "commenting")
        let selected = Set(pages)
        var flags: NSString.CompareOptions = request.caseSensitive == true ? [] : [.caseInsensitive]
        if request.backwards == true { flags.insert(.backwards) }
        var previous: PDFSelection?
        var entries: [HanlinApplePDFAnnotationInput] = []
        var matches = 0
        var hasMore = false
        while let selection = document.findString(request.query!, fromSelection: previous, withOptions: flags) {
            try Task.checkCancellation()
            previous = selection
            let lines = selection.selectionsByLine()
            var matched: [HanlinApplePDFAnnotationInput] = []
            for line in lines {
                for page in line.pages {
                    let number = document.index(for: page) + 1
                    guard selected.contains(number) else { continue }
                    let bounds = line.bounds(for: page)
                    guard !bounds.isNull, !bounds.isEmpty else { continue }
                    var style = request.annotationStyle ?? .init()
                    style.bounds = rect(bounds)
                    if style.color == nil { style.color = .init(red: 1, green: 0.85, blue: 0.1, alpha: 0.45) }
                    matched.append(.init(pageNumber: number, type: request.markupType ?? .highlight, properties: style))
                }
            }
            guard !matched.isEmpty else { continue }
            if let limit = request.limit, matches == limit { hasMore = true; break }
            entries.append(contentsOf: matched); matches += 1
        }
        return (try addAnnotations(entries, to: document), matches, hasMore)
    }

    static func fillForm(_ updates: [HanlinApplePDFFormUpdate], in document: PDFDocument) throws -> [HanlinApplePDFFormField] {
        try require(document.allowsFormFieldEntry, "formFieldEntry")
        let all: [(PDFAnnotation, Int, Int)] = try (0..<document.pageCount).flatMap { index in
            try page(index + 1, in: document).annotations.enumerated().compactMap { offset, annotation in
                annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName ? (annotation, index + 1, offset) : nil
            }
        }
        var touched = Set<ObjectIdentifier>()
        var changed: [(PDFAnnotation, Int, Int)] = []
        var buttonStates: [ObjectIdentifier: String] = [:]
        var choices: [ObjectIdentifier: (indices: [Int], values: [String])] = [:]
        for update in updates {
            try Task.checkCancellation()
            let targets: [(PDFAnnotation, Int, Int)]
            if let name = update.fieldName {
                targets = all.filter { $0.0.fieldName == name }
            } else if let target = update.target {
                let annotation = try resolve(target, in: document)
                guard annotation.type == PDFAnnotationSubtype.widget.hanlinTypeName else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_target_is_not_form_field")
                }
                if annotation.widgetFieldType == .button, annotation.widgetControlType == .radioButtonControl,
                   let name = annotation.fieldName {
                    targets = all.filter { $0.0.fieldName == name && $0.0.widgetFieldType == .button }
                } else { targets = [(annotation, target.pageNumber, target.annotationIndex - 1)] }
            } else { targets = [] }
            guard !targets.isEmpty else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_form_field_not_found") }
            guard targets.allSatisfy({ !$0.0.isReadOnly }) else { throw HanlinApplePDFError.permissionDenied("formFieldReadOnly") }
            for (annotation, _, _) in targets {
                guard touched.insert(ObjectIdentifier(annotation)).inserted else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("duplicate_or_overlapping_pdf_form_update")
                }
            }
            if let text = update.text {
                guard targets.allSatisfy({ $0.0.widgetFieldType == .text }) else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_text_value_requires_text_field") }
                for (annotation, _, _) in targets {
                    guard annotation.maximumLength == 0 || text.count <= annotation.maximumLength else {
                        throw HanlinAppleDeviceServiceError.invalidRequest("pdf_text_exceeds_native_field_maximum")
                    }
                    annotation.widgetStringValue = text
                }
            } else if let value = update.buttonValue {
                guard targets.allSatisfy({ $0.0.widgetFieldType == .button && $0.0.widgetControlType != .pushButtonControl }),
                      value == "Off" || targets.contains(where: { $0.0.buttonWidgetStateString == value }) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_button_requires_actual_export_value")
                }
                if value == "Off", targets.contains(where: {
                    $0.0.widgetControlType == .radioButtonControl && !$0.0.allowsToggleToOff && $0.0.buttonWidgetState == .onState
                }) { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_radio_group_cannot_toggle_off") }
                for (annotation, _, _) in targets {
                    // Keep the original native state appearance streams available to the writer.
                    buttonStates[ObjectIdentifier(annotation)] = annotation.buttonWidgetStateString == value ? "on" : "off"
                }
            } else {
                guard targets.allSatisfy({ $0.0.widgetFieldType == .choice }) else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_choice_value_requires_choice_field") }
                for (annotation, _, _) in targets {
                    choices[ObjectIdentifier(annotation)] = try applyChoice(update, annotation: annotation)
                }
            }
            for (annotation, _, index) in targets where annotation.widgetFieldType != .button {
                try preserveNativeDefaultAppearanceString(annotation, size: appearanceSize(storedAppearance(annotation, index: index)))
            }
            changed.append(contentsOf: targets)
        }
        return changed.map { annotation, page, index in
            var field = formField(annotation, reference: reference(annotation, page: page, index: index))
            if let state = buttonStates[ObjectIdentifier(annotation)] { field.buttonState = state }
            if let selection = choices[ObjectIdentifier(annotation)] {
                field.selectedIndices = selection.indices
                field.selectedValues = selection.values
                field.stringValue = selection.values.count == 1 ? selection.values[0] : nil
            }
            return field
        }
    }

    private static func applyChoice(_ update: HanlinApplePDFFormUpdate, annotation: PDFAnnotation) throws -> (indices: [Int], values: [String]) {
        let choices = nativeChoices(annotation)
        let flags = fieldFlags(annotation)
        let multiple = flags & (1 << 21) != 0 // ISO 32000-1 table 230: bit 22.
        let editable = !annotation.isListChoice && flags & (1 << 18) != 0
        let indices: [Int]
        let values: [String]
        if let chosen = update.choiceIndices {
            guard chosen.allSatisfy({ choices.indices.contains($0) }) else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_choice_index_out_of_range") }
            indices = chosen.sorted(); values = indices.map { choices[$0].value }
        } else {
            values = update.choiceValues ?? []
            var resolved: [Int] = []
            for value in values {
                let matches = choices.indices.filter { choices[$0].value == value }
                guard matches.count <= 1 else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_duplicate_export_value_requires_choice_indices") }
                if let index = matches.first { resolved.append(index) }
                else if !editable { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_choice_value_not_in_options") }
            }
            indices = resolved.sorted()
        }
        guard multiple || values.count <= 1 else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_field_does_not_allow_multiple_selection") }
        let indexKey = PDFAnnotationKey(rawValue: "/I")
        if let first = values.first {
            // PDFKit's appearance renderer expects a scalar widgetStringValue. A
            // multi-select /V array is installed in the encoded PDF after rendering.
            annotation.widgetStringValue = first
            if !indices.isEmpty {
                guard annotation.setValue(indices.map(NSNumber.init(value:)), forAnnotationKey: indexKey) else {
                    throw HanlinApplePDFError.outputEncodingFailed
                }
            } else { annotation.removeValue(forAnnotationKey: indexKey) }
        } else {
            annotation.removeValue(forAnnotationKey: .widgetValue)
            annotation.removeValue(forAnnotationKey: indexKey)
        }
        return (indices, values)
    }

    private static func reference(_ annotation: PDFAnnotation, page: Int, index: Int) -> HanlinApplePDFAnnotationReference {
        .init(pageNumber: page, annotationIndex: index + 1,
              expectedName: (annotation.value(forAnnotationKey: .name) as? String).flatMap { $0.isEmpty ? nil : $0 })
    }

    private static func resolve(_ target: HanlinApplePDFAnnotationReference, in document: PDFDocument) throws -> PDFAnnotation {
        let annotations = try page(target.pageNumber, in: document).annotations
        guard target.annotationIndex > 0, target.annotationIndex <= annotations.count else {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_annotation_reference_out_of_range")
        }
        let annotation = annotations[target.annotationIndex - 1]
        if let expected = target.expectedName,
           annotation.value(forAnnotationKey: .name) as? String != expected {
            throw HanlinAppleDeviceServiceError.invalidRequest("stale_pdf_annotation_reference")
        }
        return annotation
    }

    private static func subtype(_ type: HanlinApplePDFAnnotationType) -> PDFAnnotationSubtype {
        switch type {
        case .text: .text; case .link: .link; case .freeText: .freeText; case .line: .line
        case .square: .square; case .circle: .circle; case .highlight: .highlight; case .underline: .underline
        case .strikeOut: .strikeOut; case .ink: .ink; case .stamp: .stamp; case .popup: .popup; case .widget: .widget
        }
    }

    private static func cgRect(_ value: HanlinApplePDFRect) -> CGRect {
        CGRect(x: value.x, y: value.y, width: value.width, height: value.height)
    }
    private static func point(_ value: HanlinApplePDFPoint) -> CGPoint { CGPoint(x: value.x, y: value.y) }
    private static func point(_ value: CGPoint) -> HanlinApplePDFPoint { .init(x: value.x, y: value.y) }
    private static func nativeColor(_ color: HanlinApplePDFColor) -> HanlinPDFColor {
        #if canImport(UIKit)
        UIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        #else
        NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        #endif
    }
    private static func color(_ color: HanlinPDFColor?) -> HanlinApplePDFColor? {
        guard let color else { return nil }
        #if canImport(UIKit)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return .init(red: r, green: g, blue: b, alpha: a)
        #else
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return .init(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent, alpha: rgb.alphaComponent)
        #endif
    }
    private static func nativePointValue(_ point: HanlinApplePDFPoint) -> NSValue {
        #if canImport(UIKit)
        NSValue(cgPoint: self.point(point))
        #else
        NSValue(point: self.point(point))
        #endif
    }
    private static func pointValue(_ value: NSValue) -> HanlinApplePDFPoint {
        #if canImport(UIKit)
        point(value.cgPointValue)
        #else
        point(value.pointValue)
        #endif
    }

    // PDFKit's synthesized DA and font getter round fractional sizes on iOS 27.
    // Read the actual PDF string for an existing annotation, retaining its color operators.
    private static func storedDictionary(_ annotation: PDFAnnotation, index knownIndex: Int? = nil) -> CGPDFDictionaryRef? {
        guard let page = annotation.page, let dictionary = page.pageRef?.dictionary,
              let index = knownIndex ?? page.annotations.firstIndex(where: { $0 === annotation }) else { return nil }
        var list: CGPDFArrayRef?
        var item: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetArray(dictionary, "Annots", &list), let list,
              index < CGPDFArrayGetCount(list), CGPDFArrayGetDictionary(list, index, &item) else { return nil }
        return item
    }

    private static func storedAppearance(_ annotation: PDFAnnotation, index: Int? = nil) -> String? {
        var string: CGPDFStringRef?
        guard let item = storedDictionary(annotation, index: index),
              CGPDFDictionaryGetString(item, "DA", &string), let string,
              let value = CGPDFStringCopyTextString(string) else { return nil }
        return value as String
    }

    // PDFKit's scalar getter cannot represent a multi-select value. Resolve the
    // standard field dictionary, including inherited /V on a parent field.
    private static func storedChoiceValues(_ annotation: PDFAnnotation, index: Int) -> [String]? {
        var item = storedDictionary(annotation, index: index)
        var seen = Set<CGPDFDictionaryRef>()
        while let field = item, seen.insert(field).inserted {
            var values: CGPDFArrayRef?
            if CGPDFDictionaryGetArray(field, "V", &values), let values {
                return (0..<CGPDFArrayGetCount(values)).compactMap { i in
                    var value: CGPDFStringRef?
                    guard CGPDFArrayGetString(values, i, &value), let value,
                          let text = CGPDFStringCopyTextString(value) else { return nil }
                    return text as String
                }
            }
            var local: CGPDFObjectRef?
            if CGPDFDictionaryGetObject(field, "V", &local) { return nil }
            var parent: CGPDFDictionaryRef?
            guard CGPDFDictionaryGetDictionary(field, "Parent", &parent) else { return nil }
            item = parent
        }
        return nil
    }

    private static func fontSizeRange(in appearance: String) -> Range<String.Index>? {
        // Only the font-size operand of a PDFKit-generated leading font selection.
        guard let prefix = appearance.range(of: #"^\s*/[^\s/]+\s+[-+]?(?:\d+(?:\.\d*)?|\.\d+)\s+Tf\b"#,
                                            options: .regularExpression) else { return nil }
        return appearance.range(of: #"[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?=\s+Tf\b)"#,
                                options: .regularExpression, range: prefix)
    }

    private static func appearanceSize(_ appearance: String?) -> Double? {
        guard let appearance, let range = fontSizeRange(in: appearance) else { return nil }
        return Double(appearance[range])
    }

    private static func preserveNativeDefaultAppearanceString(_ annotation: PDFAnnotation, size: Double?) throws {
        guard [PDFAnnotationSubtype.freeText.hanlinTypeName, PDFAnnotationSubtype.widget.hanlinTypeName,
               PDFAnnotationSubtype.popup.hanlinTypeName].contains(annotation.type ?? ""),
              var appearance = annotation.value(forAnnotationKey: .defaultAppearance) as? String else { return }
        if let size, let range = fontSizeRange(in: appearance) {
            let literal = NSDecimalNumber(value: size).stringValue
            appearance.replaceSubrange(range, with: literal)
        }
        if appearance.hasPrefix("/") { appearance.insert(" ", at: appearance.startIndex) }
        guard annotation.setValue(appearance, forAnnotationKey: .defaultAppearance) else {
            throw HanlinApplePDFError.outputEncodingFailed
        }
    }

    private static func apply(_ properties: HanlinApplePDFAnnotationProperties, to annotation: PDFAnnotation,
                              document: PDFDocument) throws {
        try properties.validate()
        let size = properties.fontSize ?? appearanceSize(storedAppearance(annotation))
        let type = annotation.type ?? ""
        let textTypes = [PDFAnnotationSubtype.freeText.hanlinTypeName, PDFAnnotationSubtype.popup.hanlinTypeName, PDFAnnotationSubtype.widget.hanlinTypeName]
        if properties.fontName != nil || properties.fontSize != nil || properties.fontColor != nil || properties.alignment != nil {
            guard textTypes.contains(type) else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_font_properties_require_text_annotation") }
        }
        if properties.startPoint != nil || properties.endPoint != nil || properties.startLineStyle != nil || properties.endLineStyle != nil {
            guard type == PDFAnnotationSubtype.line.hanlinTypeName else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_line_properties_require_line_annotation") }
        }
        if properties.interiorColor != nil, ![PDFAnnotationSubtype.square.hanlinTypeName, PDFAnnotationSubtype.circle.hanlinTypeName, PDFAnnotationSubtype.line.hanlinTypeName].contains(type) {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_fill_color_requires_shape_annotation")
        }
        if properties.paths != nil, type != PDFAnnotationSubtype.ink.hanlinTypeName { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_paths_require_ink_annotation") }
        if properties.quadrilateralPoints != nil, ![PDFAnnotationSubtype.highlight.hanlinTypeName, PDFAnnotationSubtype.underline.hanlinTypeName, PDFAnnotationSubtype.strikeOut.hanlinTypeName].contains(type) {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_quadrilaterals_require_markup_annotation")
        }
        if properties.url != nil || properties.destination != nil {
            guard type == PDFAnnotationSubtype.link.hanlinTypeName || (type == PDFAnnotationSubtype.widget.hanlinTypeName && annotation.widgetControlType == .pushButtonControl) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("pdf_destination_requires_link_or_push_button")
            }
        }
        if properties.stampName != nil, type != PDFAnnotationSubtype.stamp.hanlinTypeName { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_stamp_name_requires_stamp_annotation") }
        if properties.icon != nil, type != PDFAnnotationSubtype.text.hanlinTypeName { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_icon_requires_text_note") }
        if properties.isOpen != nil, ![PDFAnnotationSubtype.text.hanlinTypeName, PDFAnnotationSubtype.popup.hanlinTypeName].contains(type) {
            throw HanlinAppleDeviceServiceError.invalidRequest("pdf_open_state_requires_note_or_popup")
        }
        for field in properties.clearFields ?? [] {
            switch field {
            case "contents": annotation.contents = nil
            case "userName": annotation.userName = nil
            case "interiorColor": annotation.interiorColor = nil
            case "fontColor": annotation.fontColor = nil
            case "border": annotation.border = nil
            case "quadrilateralPoints": annotation.quadrilateralPoints = nil
            case "paths": for path in annotation.paths ?? [] { annotation.remove(path) }
            case "url", "destination": annotation.action = nil; annotation.url = nil; annotation.destination = nil
            case "stampName": annotation.stampName = nil
            case "modificationDate": annotation.modificationDate = nil
            default: break // validated known removable fields above
            }
        }
        if let value = properties.bounds { annotation.bounds = cgRect(value) }
        if let value = properties.contents { annotation.contents = value }
        if let value = properties.userName { annotation.userName = value }
        if let value = properties.color { annotation.color = nativeColor(value) }
        if let value = properties.interiorColor { annotation.interiorColor = nativeColor(value) }
        if let value = properties.fontColor { annotation.fontColor = nativeColor(value) }
        if properties.fontName != nil || properties.fontSize != nil {
            let size = properties.fontSize ?? annotation.font?.pointSize ?? 12
            if let name = properties.fontName {
                guard let font = HanlinPDFFont(name: name, size: size) else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_font_unavailable") }
                annotation.font = font
            } else if let font = annotation.font {
                annotation.font = HanlinPDFFont(name: font.fontName, size: size)
            } else { annotation.font = HanlinPDFFont.systemFont(ofSize: size) }
        }
        if let value = properties.alignment {
            switch value { case .left: annotation.alignment = .left; case .center: annotation.alignment = .center; case .right: annotation.alignment = .right }
        }
        if let value = properties.border {
            let border = PDFBorder(); border.lineWidth = value.width
            switch value.style {
            case .solid: border.style = .solid; case .dashed: border.style = .dashed
            case .beveled: border.style = .beveled; case .inset: border.style = .inset; case .underline: border.style = .underline
            }
            border.dashPattern = value.dashPattern?.map(NSNumber.init(value:))
            annotation.border = border
        }
        if let value = properties.shouldDisplay { annotation.shouldDisplay = value }
        if let value = properties.shouldPrint { annotation.shouldPrint = value }
        if let value = properties.modificationDate { annotation.modificationDate = value }
        if let value = properties.startPoint { annotation.startPoint = point(value) }
        if let value = properties.endPoint { annotation.endPoint = point(value) }
        if let value = properties.startLineStyle { annotation.startLineStyle = nativeLineEnding(value) }
        if let value = properties.endLineStyle { annotation.endLineStyle = nativeLineEnding(value) }
        if let value = properties.icon {
            let values: [HanlinApplePDFNoteIcon: PDFTextAnnotationIconType] = [.comment: .comment, .key: .key, .note: .note, .help: .help, .newParagraph: .newParagraph, .paragraph: .paragraph, .insert: .insert]
            annotation.iconType = values[value]!
        }
        if let value = properties.quadrilateralPoints { annotation.quadrilateralPoints = value.map(nativePointValue) }
        if let values = properties.paths {
            for old in annotation.paths ?? [] { annotation.remove(old) }
            for elements in values { annotation.add(nativePath(elements)) }
        }
        if let value = properties.url {
            annotation.destination = nil; annotation.action = PDFActionURL(url: URL(string: value)!)
        }
        if let value = properties.destination {
            let page = try page(value.pageNumber, in: document)
            let bounds = page.bounds(for: .cropBox)
            annotation.url = nil
            annotation.action = nil
            annotation.destination = PDFDestination(page: page, at: CGPoint(x: value.x ?? bounds.minX, y: value.y ?? bounds.maxY))
        }
        if let value = properties.stampName { annotation.stampName = value }
        if let value = properties.isOpen { annotation.isOpen = value }
        try preserveNativeDefaultAppearanceString(annotation, size: size)
    }

    private static func nativeLineEnding(_ value: HanlinApplePDFLineEnding) -> PDFLineStyle {
        switch value { case .none: .none; case .square: .square; case .circle: .circle; case .diamond: .diamond; case .openArrow: .openArrow; case .closedArrow: .closedArrow }
    }
    private static func lineEnding(_ value: PDFLineStyle) -> HanlinApplePDFLineEnding? {
        switch value { case .none: HanlinApplePDFLineEnding.none; case .square: .square; case .circle: .circle; case .diamond: .diamond; case .openArrow: .openArrow; case .closedArrow: .closedArrow; @unknown default: nil }
    }
    private static func setDefaultQuadrilateral(_ annotation: PDFAnnotation) {
        let w = annotation.bounds.width, h = annotation.bounds.height
        annotation.quadrilateralPoints = [
            HanlinApplePDFPoint(x: 0, y: h), .init(x: w, y: h), .init(x: 0, y: 0), .init(x: w, y: 0)
        ].map(nativePointValue)
    }
    private static func nativePath(_ elements: [HanlinApplePDFPathElement]) -> HanlinPDFBezierPath {
        let path = CGMutablePath()
        for entry in elements {
            switch entry.kind {
            case .move: path.move(to: point(entry.points[0]))
            case .line: path.addLine(to: point(entry.points[0]))
            case .quadratic: path.addQuadCurve(to: point(entry.points[1]), control: point(entry.points[0]))
            case .cubic: path.addCurve(to: point(entry.points[2]), control1: point(entry.points[0]), control2: point(entry.points[1]))
            case .close: path.closeSubpath()
            }
        }
        return HanlinPDFBezierPath(cgPath: path)
    }
    private static func pathElements(_ native: HanlinPDFBezierPath) -> [HanlinApplePDFPathElement] {
        var result: [HanlinApplePDFPathElement] = []
        native.cgPath.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint: result.append(.init(kind: .move, points: [point(element.points[0])]))
            case .addLineToPoint: result.append(.init(kind: .line, points: [point(element.points[0])]))
            case .addQuadCurveToPoint: result.append(.init(kind: .quadratic, points: [point(element.points[0]), point(element.points[1])]))
            case .addCurveToPoint: result.append(.init(kind: .cubic, points: [point(element.points[0]), point(element.points[1]), point(element.points[2])]))
            case .closeSubpath: result.append(.init(kind: .close))
            @unknown default: break
            }
        }
        return result
    }

    private static func configureWidget(_ value: HanlinApplePDFWidgetDefinition, annotation: PDFAnnotation) throws {
        try value.validate()
        switch value.type {
        case .text: annotation.widgetFieldType = .text
        case .choice: annotation.widgetFieldType = .choice
        case .checkBox: annotation.widgetFieldType = .button; annotation.widgetControlType = .checkBoxControl
        case .radioButton: annotation.widgetFieldType = .button; annotation.widgetControlType = .radioButtonControl
        case .pushButton: annotation.widgetFieldType = .button; annotation.widgetControlType = .pushButtonControl
        }
        // Configuring the control type installs a default field name on iOS.
        annotation.fieldName = value.fieldName
        if let label = value.accessibleLabel {
            guard annotation.setValue(label, forAnnotationKey: .widgetTextLabelUI) else { throw HanlinApplePDFError.outputEncodingFailed }
        }
        if let readOnly = value.isReadOnly { annotation.isReadOnly = readOnly }
        if let value = value.isMultiline { annotation.isMultiline = value }
        if let value = value.maximumLength { annotation.maximumLength = value }
        if let value = value.hasComb { annotation.hasComb = value }
        if let value = value.isListChoice { annotation.isListChoice = value }
        if let choices = value.choices {
            annotation.choices = choices.map(\.label); annotation.values = choices.map(\.value)
        }
        if let name = value.buttonOnValue { annotation.buttonWidgetStateString = name }
        else if value.type == .checkBox || value.type == .radioButton { annotation.buttonWidgetStateString = "Yes" }
        if value.type == .checkBox || value.type == .radioButton { annotation.buttonWidgetState = .offState }
        if let value = value.allowsToggleToOff { annotation.allowsToggleToOff = value }
        if let value = value.radiosInUnison { annotation.radiosInUnison = value }
        if let value = value.caption { annotation.caption = value }
        if let value = value.backgroundColor { annotation.backgroundColor = nativeColor(value) }
        var flags = fieldFlags(annotation)
        for (requested, bit) in [(value.isRequired, 1), (value.isPassword, 13), (value.allowsMultipleSelection, 21), (value.isEditableChoice, 18)] {
            if let requested { flags = requested ? (flags | (1 << bit)) : (flags & ~(1 << bit)) }
        }
        guard annotation.setValue(NSNumber(value: flags), forAnnotationKey: .widgetFieldFlags) else { throw HanlinApplePDFError.outputEncodingFailed }
    }

    private static func fieldFlags(_ annotation: PDFAnnotation) -> Int {
        (annotation.value(forAnnotationKey: .widgetFieldFlags) as? NSNumber)?.intValue ?? 0
    }
    private static func nativeChoices(_ annotation: PDFAnnotation) -> [HanlinApplePDFChoice] {
        let labels = annotation.choices ?? []
        let values = annotation.values ?? []
        return labels.enumerated().map { index, label in .init(label: label, value: values.indices.contains(index) ? values[index] : label) }
    }

    private static func formField(_ annotation: PDFAnnotation, reference: HanlinApplePDFAnnotationReference,
                                  includeValues: Bool = true) -> HanlinApplePDFFormField {
        let flags = fieldFlags(annotation)
        let password = annotation.widgetFieldType == .text && annotation.isPasswordField
        let include = includeValues && !password
        var result = HanlinApplePDFFormField(reference: reference, fieldName: annotation.fieldName,
            accessibleLabel: annotation.value(forAnnotationKey: .widgetTextLabelUI) as? String,
            fieldType: annotation.widgetFieldType.rawValue, controlType: nil, bounds: rect(annotation.bounds),
            isReadOnly: annotation.isReadOnly, isRequired: flags & (1 << 1) != 0, isPassword: password,
            valueRedacted: !include)
        if annotation.widgetFieldType == .text {
            result.isMultiline = annotation.isMultiline; result.maximumLength = annotation.maximumLength
            result.hasComb = annotation.hasComb; result.stringValue = include ? annotation.widgetStringValue : nil
        } else if annotation.widgetFieldType == .choice {
            result.choices = nativeChoices(annotation); result.isListChoice = annotation.isListChoice
            result.allowsMultipleSelection = flags & (1 << 21) != 0
            result.isEditableChoice = !annotation.isListChoice && flags & (1 << 18) != 0
            if include {
                if let values = storedChoiceValues(annotation, index: reference.annotationIndex - 1) ?? (annotation.value(forAnnotationKey: .widgetValue) as? [String]) {
                    result.selectedValues = values
                } else {
                    result.stringValue = annotation.widgetStringValue
                    result.selectedValues = result.stringValue.map { [$0] } ?? []
                }
                result.selectedIndices = (annotation.value(forAnnotationKey: PDFAnnotationKey(rawValue: "/I")) as? [NSNumber])?.map(\.intValue)
            }
        } else if annotation.widgetFieldType == .button {
            switch annotation.widgetControlType {
            case .checkBoxControl: result.controlType = "checkBox"
            case .radioButtonControl: result.controlType = "radioButton"
            case .pushButtonControl: result.controlType = "pushButton"
            case .unknownControl: result.controlType = "unknown"
            @unknown default: result.controlType = "unknown"
            }
            result.buttonOnValue = annotation.buttonWidgetStateString
            result.allowsToggleToOff = annotation.allowsToggleToOff; result.radiosInUnison = annotation.radiosInUnison
            if include {
                switch annotation.buttonWidgetState {
                case .onState: result.buttonState = "on"
                case .offState: result.buttonState = "off"
                case .mixedState: result.buttonState = "mixed"
                @unknown default: result.buttonState = "unknown"
                }
            }
        }
        return result
    }

    private static func annotationResult(_ annotation: PDFAnnotation, reference: HanlinApplePDFAnnotationReference,
                                         document: PDFDocument, includeFormValues: Bool = true) throws -> HanlinApplePDFAnnotationResult {
        var value = HanlinApplePDFAnnotationProperties()
        let type = annotation.type ?? "unknown"
        value.bounds = rect(annotation.bounds); value.contents = annotation.contents; value.userName = annotation.userName
        value.color = color(annotation.color); value.modificationDate = annotation.modificationDate
        value.shouldDisplay = annotation.shouldDisplay; value.shouldPrint = annotation.shouldPrint
        if let border = annotation.border {
            let style: HanlinApplePDFBorderStyle
            switch border.style {
            case .solid: style = .solid; case .dashed: style = .dashed; case .beveled: style = .beveled
            case .inset: style = .inset; case .underline: style = .underline; @unknown default: style = .solid
            }
            value.border = .init(style: style, width: border.lineWidth, dashPattern: (border.dashPattern as? [NSNumber])?.map(\.doubleValue))
        }
        if [PDFAnnotationSubtype.square.hanlinTypeName, PDFAnnotationSubtype.circle.hanlinTypeName, PDFAnnotationSubtype.line.hanlinTypeName].contains(type) {
            value.interiorColor = color(annotation.interiorColor)
        }
        if [PDFAnnotationSubtype.freeText.hanlinTypeName, PDFAnnotationSubtype.popup.hanlinTypeName, PDFAnnotationSubtype.widget.hanlinTypeName].contains(type) {
            value.fontName = annotation.font?.fontName
            value.fontSize = appearanceSize(storedAppearance(annotation, index: reference.annotationIndex - 1)) ?? annotation.font.map { Double($0.pointSize) }
            value.fontColor = color(annotation.fontColor)
            switch annotation.alignment { case .left: value.alignment = .left; case .center: value.alignment = .center; case .right: value.alignment = .right; default: break }
        }
        if type == PDFAnnotationSubtype.line.hanlinTypeName {
            value.startPoint = point(annotation.startPoint); value.endPoint = point(annotation.endPoint)
            value.startLineStyle = lineEnding(annotation.startLineStyle); value.endLineStyle = lineEnding(annotation.endLineStyle)
        }
        if [PDFAnnotationSubtype.highlight.hanlinTypeName, PDFAnnotationSubtype.underline.hanlinTypeName, PDFAnnotationSubtype.strikeOut.hanlinTypeName].contains(type) {
            value.quadrilateralPoints = annotation.quadrilateralPoints?.map(pointValue)
        }
        if type == PDFAnnotationSubtype.ink.hanlinTypeName { value.paths = annotation.paths?.map(pathElements) }
        if type == PDFAnnotationSubtype.stamp.hanlinTypeName { value.stampName = annotation.stampName }
        if type == PDFAnnotationSubtype.text.hanlinTypeName || type == PDFAnnotationSubtype.popup.hanlinTypeName { value.isOpen = annotation.isOpen }
        // On iOS27, merely materializing PDFAnnotation.action can install an
        // invalid GoTo action when this same document is subsequently saved.
        // The public convenience properties expose the values we need without
        // that mutation (verified by the retained native V9 getter controls).
        if let url = annotation.url { value.url = url.absoluteString }
        if let destination = annotation.destination, let page = destination.page {
            let index = document.index(for: page)
            if index < document.pageCount { value.destination = .init(pageNumber: index + 1, x: destination.point.x, y: destination.point.y) }
        }
        let field = type == PDFAnnotationSubtype.widget.hanlinTypeName ? formField(annotation, reference: reference, includeValues: includeFormValues) : nil
        return .init(reference: reference, type: type, properties: value, hasAppearanceStream: annotation.hasAppearanceStream, formField: field)
    }
}

private extension PDFAnnotationSubtype {
    /// PDFAnnotation.type uses a name such as "FreeText". The public subtype
    /// constant represents the PDF name token "/FreeText" instead. Compare like
    /// representations without changing the native name exposed in our results.
    var hanlinTypeName: String {
        rawValue.hasPrefix("/") ? String(rawValue.dropFirst()) : rawValue
    }
}
#endif
