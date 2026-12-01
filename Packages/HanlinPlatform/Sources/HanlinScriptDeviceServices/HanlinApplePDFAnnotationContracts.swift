import Foundation

public enum HanlinApplePDFAnnotationType: String, Codable, CaseIterable, Sendable {
    case text, link, freeText, line, square, circle, highlight, underline, strikeOut, ink, stamp, popup, widget
}

public struct HanlinApplePDFPoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct HanlinApplePDFColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        red = try values.decode(Double.self, forKey: .red)
        green = try values.decode(Double.self, forKey: .green)
        blue = try values.decode(Double.self, forKey: .blue)
        alpha = try values.decodeIfPresent(Double.self, forKey: .alpha) ?? 1
    }
}

public enum HanlinApplePDFBorderStyle: String, Codable, CaseIterable, Sendable {
    case solid, dashed, beveled, inset, underline
}
public struct HanlinApplePDFBorder: Codable, Sendable {
    public var style: HanlinApplePDFBorderStyle
    public var width: Double
    public var dashPattern: [Double]?
    public init(style: HanlinApplePDFBorderStyle = .solid, width: Double = 1, dashPattern: [Double]? = nil) {
        self.style = style; self.width = width; self.dashPattern = dashPattern
    }
}

public enum HanlinApplePDFPathKind: String, Codable, CaseIterable, Sendable { case move, line, quadratic, cubic, close }
public struct HanlinApplePDFPathElement: Codable, Sendable {
    public var kind: HanlinApplePDFPathKind
    /// move/line: end point; quadratic: control, end; cubic: control1, control2, end; close: [].
    public var points: [HanlinApplePDFPoint]
    public init(kind: HanlinApplePDFPathKind, points: [HanlinApplePDFPoint] = []) {
        self.kind = kind; self.points = points
    }
}
public enum HanlinApplePDFTextAlignment: String, Codable, CaseIterable, Sendable { case left, center, right }
public enum HanlinApplePDFLineEnding: String, Codable, CaseIterable, Sendable { case none, square, circle, diamond, openArrow, closedArrow }
public enum HanlinApplePDFNoteIcon: String, Codable, CaseIterable, Sendable { case comment, key, note, help, newParagraph, paragraph, insert }

public struct HanlinApplePDFDestination: Codable, Sendable {
    public var pageNumber: Int
    public var x: Double?
    public var y: Double?
    public init(pageNumber: Int, x: Double? = nil, y: Double? = nil) {
        self.pageNumber = pageNumber; self.x = x; self.y = y
    }
}

/// Positional references apply to the exact immutable input document. A returned
/// native /NM name, when present, is also checked to reject a stale index.
public struct HanlinApplePDFAnnotationReference: Codable, Hashable, Sendable {
    public var pageNumber: Int
    public var annotationIndex: Int
    public var expectedName: String?
    public init(pageNumber: Int, annotationIndex: Int, expectedName: String? = nil) {
        self.pageNumber = pageNumber; self.annotationIndex = annotationIndex; self.expectedName = expectedName
    }
}

public enum HanlinApplePDFWidgetType: String, Codable, CaseIterable, Sendable { case text, checkBox, radioButton, choice, pushButton }
public struct HanlinApplePDFChoice: Codable, Hashable, Sendable {
    public var label: String
    public var value: String
    public init(label: String, value: String) { self.label = label; self.value = value }
}
public struct HanlinApplePDFWidgetDefinition: Codable, Sendable {
    public var type: HanlinApplePDFWidgetType
    public var fieldName: String
    public var accessibleLabel: String?
    public var isReadOnly: Bool?
    public var isRequired: Bool?
    public var isMultiline: Bool?
    public var isPassword: Bool?
    public var maximumLength: Int?
    public var hasComb: Bool?
    public var choices: [HanlinApplePDFChoice]?
    public var isListChoice: Bool?
    public var allowsMultipleSelection: Bool?
    public var isEditableChoice: Bool?
    public var buttonOnValue: String?
    public var allowsToggleToOff: Bool?
    public var radiosInUnison: Bool?
    public var caption: String?
    public var backgroundColor: HanlinApplePDFColor?
    public init(type: HanlinApplePDFWidgetType, fieldName: String) {
        self.type = type; self.fieldName = fieldName
    }
}

/// Omitted patch properties stay unchanged. Explicit removal uses clearFields;
/// null is not a second ambiguous spelling for a missing property.
public struct HanlinApplePDFAnnotationProperties: Codable, Sendable {
    public var bounds: HanlinApplePDFRect?
    public var contents: String?
    public var userName: String?
    public var color: HanlinApplePDFColor?
    public var interiorColor: HanlinApplePDFColor?
    public var fontColor: HanlinApplePDFColor?
    public var fontName: String?
    public var fontSize: Double?
    public var alignment: HanlinApplePDFTextAlignment?
    public var border: HanlinApplePDFBorder?
    public var shouldDisplay: Bool?
    public var shouldPrint: Bool?
    public var modificationDate: Date?
    public var startPoint: HanlinApplePDFPoint?
    public var endPoint: HanlinApplePDFPoint?
    public var startLineStyle: HanlinApplePDFLineEnding?
    public var endLineStyle: HanlinApplePDFLineEnding?
    public var icon: HanlinApplePDFNoteIcon?
    public var quadrilateralPoints: [HanlinApplePDFPoint]?
    public var paths: [[HanlinApplePDFPathElement]]?
    public var url: String?
    public var destination: HanlinApplePDFDestination?
    public var stampName: String?
    public var isOpen: Bool?
    public var clearFields: [String]?
    public init() {}
}

public struct HanlinApplePDFAnnotationInput: Codable, Sendable {
    public var pageNumber: Int
    public var type: HanlinApplePDFAnnotationType
    public var name: String?
    public var properties: HanlinApplePDFAnnotationProperties
    public var widget: HanlinApplePDFWidgetDefinition?
    public init(pageNumber: Int, type: HanlinApplePDFAnnotationType,
                properties: HanlinApplePDFAnnotationProperties, name: String? = nil,
                widget: HanlinApplePDFWidgetDefinition? = nil) {
        self.pageNumber = pageNumber; self.type = type; self.properties = properties
        self.name = name; self.widget = widget
    }
}

public struct HanlinApplePDFAnnotationUpdate: Codable, Sendable {
    public var target: HanlinApplePDFAnnotationReference
    public var properties: HanlinApplePDFAnnotationProperties
    public init(target: HanlinApplePDFAnnotationReference, properties: HanlinApplePDFAnnotationProperties) {
        self.target = target; self.properties = properties
    }
}

public struct HanlinApplePDFFormUpdate: Codable, Sendable {
    /// Select a logical field by its actual name or a specific returned annotation.
    public var fieldName: String?
    public var target: HanlinApplePDFAnnotationReference?
    public var text: String?
    /// Native ON export value or "Off"; not an inferred localized label.
    public var buttonValue: String?
    public var choiceValues: [String]?
    /// Zero-based native option indices disambiguate duplicate export values.
    public var choiceIndices: [Int]?
    public init(fieldName: String? = nil, target: HanlinApplePDFAnnotationReference? = nil) {
        self.fieldName = fieldName; self.target = target
    }
}

public struct HanlinApplePDFFormField: Codable, Sendable {
    public var reference: HanlinApplePDFAnnotationReference
    public var fieldName: String?
    public var accessibleLabel: String?
    public var fieldType: String
    public var controlType: String?
    public var bounds: HanlinApplePDFRect
    public var isReadOnly: Bool
    public var isRequired: Bool
    public var isPassword: Bool
    public var isMultiline: Bool?
    public var maximumLength: Int?
    public var hasComb: Bool?
    public var stringValue: String?
    public var selectedValues: [String]?
    public var selectedIndices: [Int]?
    public var choices: [HanlinApplePDFChoice]?
    public var isListChoice: Bool?
    public var allowsMultipleSelection: Bool?
    public var isEditableChoice: Bool?
    public var buttonState: String?
    public var buttonOnValue: String?
    public var allowsToggleToOff: Bool?
    public var radiosInUnison: Bool?
    public var valueRedacted: Bool
}

public struct HanlinApplePDFAnnotationResult: Codable, Sendable {
    public var reference: HanlinApplePDFAnnotationReference
    public var type: String
    public var properties: HanlinApplePDFAnnotationProperties
    public var hasAppearanceStream: Bool
    public var formField: HanlinApplePDFFormField?
}

extension HanlinApplePDFAnnotationProperties {
    static let keys: Set<String> = ["bounds", "contents", "userName", "color", "interiorColor", "fontColor",
        "fontName", "fontSize", "alignment", "border", "shouldDisplay", "shouldPrint", "modificationDate",
        "startPoint", "endPoint", "startLineStyle", "endLineStyle", "icon", "quadrilateralPoints", "paths",
        "url", "destination", "stampName", "isOpen", "clearFields"]
    static let removable: Set<String> = ["contents", "userName", "interiorColor", "fontColor", "border",
        "quadrilateralPoints", "paths", "url", "destination", "stampName", "modificationDate"]

    func validate() throws {
        func invalid(_ value: String) -> HanlinAppleDeviceServiceError { .invalidRequest(value) }
        if let bounds {
            guard [bounds.x, bounds.y, bounds.width, bounds.height].allSatisfy(\.isFinite),
                  bounds.width > 0, bounds.height > 0 else { throw invalid("finite_positive_pdf_annotation_bounds") }
        }
        for color in [color, interiorColor, fontColor].compactMap({ $0 }) {
            guard [color.red, color.green, color.blue, color.alpha].allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
                throw invalid("pdf_color_components_0_to_1")
            }
        }
        if let fontSize, !fontSize.isFinite || fontSize <= 0 { throw invalid("positive_pdf_font_size") }
        if let fontName, fontName.isEmpty { throw invalid("nonempty_pdf_font_name") }
        if let border {
            guard border.width.isFinite, border.width >= 0,
                  border.dashPattern?.allSatisfy({ $0.isFinite && $0 >= 0 }) != false,
                  border.dashPattern?.isEmpty != false || border.dashPattern?.contains(where: { $0 > 0 }) == true else {
                throw invalid("valid_pdf_border_and_dash_pattern")
            }
        }
        let points = [startPoint, endPoint].compactMap({ $0 }) + (quadrilateralPoints ?? []) +
            (paths ?? []).flatMap { $0.flatMap(\.points) }
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { throw invalid("finite_pdf_annotation_points") }
        if let quadrilateralPoints, quadrilateralPoints.isEmpty || !quadrilateralPoints.count.isMultiple(of: 4) {
            throw invalid("pdf_quadrilaterals_require_groups_of_four")
        }
        if let paths {
            guard !paths.isEmpty else { throw invalid("nonempty_pdf_ink_paths") }
            for path in paths {
                guard path.first?.kind == .move else { throw invalid("pdf_ink_path_must_begin_with_move") }
                for entry in path {
                    let expected: Int
                    switch entry.kind { case .move, .line: expected = 1; case .quadratic: expected = 2; case .cubic: expected = 3; case .close: expected = 0 }
                    guard entry.points.count == expected else { throw invalid("pdf_path_command_point_count") }
                }
            }
        }
        guard url == nil || destination == nil else { throw invalid("pdf_link_requires_one_destination") }
        if let url, URL(string: url)?.scheme?.isEmpty != false { throw invalid("absolute_pdf_link_url_required") }
        if let destination {
            guard destination.pageNumber > 0, destination.x.map(\.isFinite) != false,
                  destination.y.map(\.isFinite) != false else { throw invalid("valid_pdf_link_destination") }
        }
        if let stampName, stampName.isEmpty || !stampName.unicodeScalars.allSatisfy(\.isASCII) {
            throw invalid("native_pdf_stamp_name_requires_ascii")
        }
        if let modificationDate, !modificationDate.timeIntervalSince1970.isFinite { throw invalid("finite_pdf_annotation_date") }
        if let clearFields {
            let fields = Set(clearFields)
            guard !fields.isEmpty, fields.count == clearFields.count, fields.isSubset(of: Self.removable) else {
                throw invalid("known_unique_pdf_annotation_clear_fields")
            }
            let present: [String: Bool] = ["contents": contents != nil, "userName": userName != nil,
                "interiorColor": interiorColor != nil, "fontColor": fontColor != nil, "border": border != nil,
                "quadrilateralPoints": quadrilateralPoints != nil, "paths": paths != nil, "url": url != nil,
                "destination": destination != nil, "stampName": stampName != nil, "modificationDate": modificationDate != nil]
            guard !fields.contains(where: { present[$0] == true }) else { throw invalid("pdf_annotation_set_clear_conflict") }
        }
    }
}

extension HanlinApplePDFAnnotationReference {
    func validate() throws {
        guard pageNumber > 0, annotationIndex > 0, expectedName?.isEmpty != true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("valid_one_based_pdf_annotation_reference")
        }
    }
}

extension HanlinApplePDFWidgetDefinition {
    static let keys: Set<String> = ["type", "fieldName", "accessibleLabel", "isReadOnly", "isRequired",
        "isMultiline", "isPassword", "maximumLength", "hasComb", "choices", "isListChoice",
        "allowsMultipleSelection", "isEditableChoice", "buttonOnValue", "allowsToggleToOff",
        "radiosInUnison", "caption", "backgroundColor"]
    func validate() throws {
        func invalid(_ value: String) -> HanlinAppleDeviceServiceError { .invalidRequest(value) }
        guard !fieldName.isEmpty else { throw invalid("pdf_form_field_name_required") }
        if let maximumLength, maximumLength < 0 { throw invalid("native_pdf_maximum_length_nonnegative") }
        if hasComb == true && ((maximumLength ?? 0) <= 0 || isMultiline == true || isPassword == true) {
            throw invalid("pdf_comb_requires_maximum_length_and_single_nonpassword_line")
        }
        let textProperties = isMultiline != nil || isPassword != nil || maximumLength != nil || hasComb != nil
        let choiceProperties = choices != nil || isListChoice != nil || allowsMultipleSelection != nil || isEditableChoice != nil
        let buttonProperties = buttonOnValue != nil || allowsToggleToOff != nil || radiosInUnison != nil || caption != nil
        guard !textProperties || type == .text, !choiceProperties || type == .choice,
              !buttonProperties || [.checkBox, .radioButton, .pushButton].contains(type) else {
            throw invalid("pdf_widget_property_for_wrong_field_type")
        }
        if type == .choice {
            guard choices?.isEmpty == false else { throw invalid("pdf_choice_options_required") }
            if allowsMultipleSelection == true && isListChoice != true { throw invalid("pdf_multiselect_requires_list_choice") }
            if isEditableChoice == true && isListChoice == true { throw invalid("pdf_editable_choice_requires_combo") }
        }
        if let buttonOnValue, buttonOnValue.isEmpty || buttonOnValue == "Off" { throw invalid("pdf_button_on_value_required") }
        if let backgroundColor {
            var properties = HanlinApplePDFAnnotationProperties(); properties.color = backgroundColor
            try properties.validate()
        }
    }
}

extension HanlinPDFOperationRequest {
    func validateAnnotationFields() throws {
        if let annotationTypes, annotationTypes.isEmpty || annotationTypes.contains(where: \.isEmpty) {
            throw HanlinAppleDeviceServiceError.invalidRequest("nonempty_pdf_annotation_types")
        }
        if let fieldNames, fieldNames.isEmpty || fieldNames.contains(where: \.isEmpty) {
            throw HanlinAppleDeviceServiceError.invalidRequest("nonempty_pdf_field_names")
        }
        if operation == .addAnnotations {
            guard let annotations, !annotations.isEmpty else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_annotations_required") }
            var names = Set<String>()
            for input in annotations {
                guard input.pageNumber > 0, input.properties.bounds != nil, input.properties.clearFields == nil else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_new_annotation_requires_page_and_bounds")
                }
                if let name = input.name, name.isEmpty || !names.insert(name).inserted {
                    throw HanlinAppleDeviceServiceError.invalidRequest("unique_nonempty_pdf_annotation_name")
                }
                try input.properties.validate()
                guard (input.type == .widget) == (input.widget != nil) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_widget_definition_for_widget_only")
                }
                try input.widget?.validate()
                if input.type == .line && (input.properties.startPoint == nil || input.properties.endPoint == nil) {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_line_requires_endpoints")
                }
                if input.type == .ink && input.properties.paths?.isEmpty != false {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_ink_requires_paths")
                }
            }
        }
        if operation == .updateAnnotations {
            guard let annotationUpdates, !annotationUpdates.isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("pdf_annotation_updates_required")
            }
            var references = Set<HanlinApplePDFAnnotationReference>()
            for update in annotationUpdates {
                try update.target.validate(); try update.properties.validate()
                let patch = try JSONSerialization.jsonObject(with: JSONEncoder().encode(update.properties)) as? [String: Any]
                guard patch?.isEmpty == false else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_annotation_patch_is_empty") }
                guard references.insert(update.target).inserted else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("duplicate_pdf_annotation_target")
                }
            }
        }
        if operation == .removeAnnotations {
            guard let annotationTargets, !annotationTargets.isEmpty, Set(annotationTargets).count == annotationTargets.count else {
                throw HanlinAppleDeviceServiceError.invalidRequest("unique_pdf_annotation_targets_required")
            }
            try annotationTargets.forEach { try $0.validate() }
        }
        if operation == .highlightText {
            guard query?.isEmpty == false else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_highlight_query_required") }
            guard markupType.map({ [.highlight, .underline, .strikeOut].contains($0) }) != false else {
                throw HanlinAppleDeviceServiceError.invalidRequest("pdf_text_markup_type")
            }
            if let annotationStyle {
                try annotationStyle.validate()
                guard annotationStyle.bounds == nil, annotationStyle.paths == nil, annotationStyle.clearFields == nil,
                      annotationStyle.url == nil, annotationStyle.destination == nil, annotationStyle.quadrilateralPoints == nil else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("pdf_highlight_uses_native_selection_geometry")
                }
            }
        }
        if operation == .fillForm {
            guard let formUpdates, !formUpdates.isEmpty else { throw HanlinAppleDeviceServiceError.invalidRequest("pdf_form_updates_required") }
            for update in formUpdates {
                guard (update.fieldName != nil) != (update.target != nil), update.fieldName?.isEmpty != true,
                      [update.text != nil, update.buttonValue != nil, update.choiceValues != nil, update.choiceIndices != nil].filter({ $0 }).count == 1 else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("one_pdf_form_target_and_value_required")
                }
                try update.target?.validate()
                if let indices = update.choiceIndices, indices.contains(where: { $0 < 0 }) || Set(indices).count != indices.count {
                    throw HanlinAppleDeviceServiceError.invalidRequest("unique_zero_based_pdf_choice_indices")
                }
                if let values = update.choiceValues, Set(values).count != values.count {
                    throw HanlinAppleDeviceServiceError.invalidRequest("unique_pdf_choice_values")
                }
            }
        }
    }
}

extension HanlinPDFOperationRequest {
    static func validateAnnotationJSON(_ root: [String: Any]) throws {
        func object(_ raw: Any, keys: Set<String>) throws -> [String: Any] {
            guard let value = raw as? [String: Any], Set(value.keys).isSubset(of: keys),
                  !value.values.contains(where: { $0 is NSNull }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_null_or_invalid_pdf_annotation_field")
            }
            return value
        }
        func color(_ raw: Any) throws { _ = try object(raw, keys: ["red", "green", "blue", "alpha"]) }
        func point(_ raw: Any) throws { _ = try object(raw, keys: ["x", "y"]) }
        func reference(_ raw: Any) throws { _ = try object(raw, keys: ["pageNumber", "annotationIndex", "expectedName"]) }
        func properties(_ raw: Any) throws {
            let value = try object(raw, keys: HanlinApplePDFAnnotationProperties.keys)
            if let bounds = value["bounds"] { _ = try object(bounds, keys: ["x", "y", "width", "height"]) }
            for key in ["color", "interiorColor", "fontColor"] { if let raw = value[key] { try color(raw) } }
            if let border = value["border"] { _ = try object(border, keys: ["style", "width", "dashPattern"]) }
            for key in ["startPoint", "endPoint"] { if let raw = value[key] { try point(raw) } }
            for raw in value["quadrilateralPoints"] as? [Any] ?? [] { try point(raw) }
            for path in value["paths"] as? [[Any]] ?? [] {
                for raw in path {
                    let entry = try object(raw, keys: ["kind", "points"])
                    for pointRaw in entry["points"] as? [Any] ?? [] { try point(pointRaw) }
                }
            }
            if let destination = value["destination"] { _ = try object(destination, keys: ["pageNumber", "x", "y"]) }
        }
        for raw in root["annotations"] as? [Any] ?? [] {
            let value = try object(raw, keys: ["pageNumber", "type", "name", "properties", "widget"])
            if let raw = value["properties"] { try properties(raw) }
            if let raw = value["widget"] {
                let widget = try object(raw, keys: HanlinApplePDFWidgetDefinition.keys)
                if let raw = widget["backgroundColor"] { try color(raw) }
                for raw in widget["choices"] as? [Any] ?? [] { _ = try object(raw, keys: ["label", "value"]) }
            }
        }
        for raw in root["annotationUpdates"] as? [Any] ?? [] {
            let value = try object(raw, keys: ["target", "properties"])
            if let raw = value["target"] { try reference(raw) }
            if let raw = value["properties"] { try properties(raw) }
        }
        for raw in root["annotationTargets"] as? [Any] ?? [] { try reference(raw) }
        for raw in root["formUpdates"] as? [Any] ?? [] {
            let value = try object(raw, keys: ["fieldName", "target", "text", "buttonValue", "choiceValues", "choiceIndices"])
            if let raw = value["target"] { try reference(raw) }
        }
        if let raw = root["annotationStyle"] { try properties(raw) }
    }
}
