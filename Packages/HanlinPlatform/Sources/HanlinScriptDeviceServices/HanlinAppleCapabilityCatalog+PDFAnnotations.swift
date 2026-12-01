import Foundation

extension HanlinAppleCapabilityCatalog {
    static var pdfAnnotationDefinitions: [String: Any] {
        let positive: [String: Any] = ["type": "integer", "minimum": 1]
        let nonnegative: [String: Any] = ["type": "integer", "minimum": 0]
        let strings: [String: Any] = ["type": "array", "items": string]
        let colorComponent: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        func ref(_ name: String) -> [String: Any] { ["$ref": "#/$defs/" + name] }
        func array(_ name: String) -> [String: Any] { ["type": "array", "items": ref(name)] }
        let point = object(["x": number, "y": number], required: ["x", "y"])
        let color = object(["red": colorComponent, "green": colorComponent, "blue": colorComponent,
                            "alpha": colorComponent], required: ["red", "green", "blue"])
        let annotationReference = object(["pageNumber": positive, "annotationIndex": positive,
                                           "expectedName": ["type": "string", "minLength": 1]],
                                          required: ["pageNumber", "annotationIndex"])
        let properties = object([
            "bounds": ref("HanlinApplePDFRect"), "contents": string, "userName": string,
            "color": ref("HanlinApplePDFColor"), "interiorColor": ref("HanlinApplePDFColor"),
            "fontColor": ref("HanlinApplePDFColor"), "fontName": ["type": "string", "minLength": 1],
            "fontSize": ["type": "number", "exclusiveMinimum": 0],
            "alignment": ["type": "string", "enum": HanlinApplePDFTextAlignment.allCases.map(\.rawValue)],
            "border": ref("HanlinApplePDFBorder"),
            "shouldDisplay": boolean, "shouldPrint": boolean, "modificationDate": ["type": "string", "format": "date-time"],
            "startPoint": ref("HanlinApplePDFPoint"), "endPoint": ref("HanlinApplePDFPoint"),
            "startLineStyle": ["type": "string", "enum": HanlinApplePDFLineEnding.allCases.map(\.rawValue)],
            "endLineStyle": ["type": "string", "enum": HanlinApplePDFLineEnding.allCases.map(\.rawValue)],
            "icon": ["type": "string", "enum": HanlinApplePDFNoteIcon.allCases.map(\.rawValue)],
            "quadrilateralPoints": array("HanlinApplePDFPoint"),
            "paths": ["type": "array", "items": array("HanlinApplePDFPathElement")],
            "url": ["type": "string", "format": "uri"], "destination": ref("HanlinApplePDFDestination"),
            "stampName": string, "isOpen": boolean,
            "clearFields": ["type": "array", "minItems": 1, "uniqueItems": true,
                            "items": ["type": "string", "enum": HanlinApplePDFAnnotationProperties.removable.sorted()]]
        ])
        let choice = object(["label": string, "value": string], required: ["label", "value"])
        let widget = object([
            "type": ["type": "string", "enum": HanlinApplePDFWidgetType.allCases.map(\.rawValue)],
            "fieldName": ["type": "string", "minLength": 1], "accessibleLabel": string,
            "isReadOnly": boolean, "isRequired": boolean, "isMultiline": boolean, "isPassword": boolean,
            "maximumLength": nonnegative, "hasComb": boolean, "choices": array("HanlinApplePDFChoice"),
            "isListChoice": boolean, "allowsMultipleSelection": boolean, "isEditableChoice": boolean,
            "buttonOnValue": ["type": "string", "minLength": 1], "allowsToggleToOff": boolean,
            "radiosInUnison": boolean, "caption": string, "backgroundColor": ref("HanlinApplePDFColor")
        ], required: ["type", "fieldName"])
        let formField = object([
            "reference": ref("HanlinApplePDFAnnotationReference"), "fieldName": string,
            "accessibleLabel": string, "fieldType": string, "controlType": string,
            "bounds": ref("HanlinApplePDFRect"), "isReadOnly": boolean, "isRequired": boolean,
            "isPassword": boolean, "isMultiline": boolean, "maximumLength": integer,
            "hasComb": boolean, "stringValue": string, "selectedValues": strings,
            "selectedIndices": ["type": "array", "items": nonnegative], "choices": array("HanlinApplePDFChoice"),
            "isListChoice": boolean, "allowsMultipleSelection": boolean, "isEditableChoice": boolean,
            "buttonState": string, "buttonOnValue": string, "allowsToggleToOff": boolean,
            "radiosInUnison": boolean, "valueRedacted": boolean
        ], required: ["reference", "fieldType", "bounds", "isReadOnly", "isRequired", "isPassword", "valueRedacted"])
        return [
            "HanlinApplePDFPoint": point, "HanlinApplePDFColor": color,
            "HanlinApplePDFBorder": object([
                "style": ["type": "string", "enum": HanlinApplePDFBorderStyle.allCases.map(\.rawValue)],
                "width": ["type": "number", "minimum": 0],
                "dashPattern": ["type": "array", "items": ["type": "number", "minimum": 0]]
            ], required: ["style", "width"]),
            "HanlinApplePDFPathElement": object([
                "kind": ["type": "string", "enum": HanlinApplePDFPathKind.allCases.map(\.rawValue)],
                "points": array("HanlinApplePDFPoint")
            ], required: ["kind", "points"]),
            "HanlinApplePDFDestination": object(["pageNumber": positive, "x": number, "y": number], required: ["pageNumber"]),
            "HanlinApplePDFAnnotationReference": annotationReference,
            "HanlinApplePDFAnnotationProperties": properties,
            "HanlinApplePDFChoice": choice, "HanlinApplePDFWidgetDefinition": widget,
            "HanlinApplePDFAnnotationInput": object([
                "pageNumber": positive, "type": ["type": "string", "enum": HanlinApplePDFAnnotationType.allCases.map(\.rawValue)],
                "name": ["type": "string", "minLength": 1], "properties": ref("HanlinApplePDFAnnotationProperties"),
                "widget": ref("HanlinApplePDFWidgetDefinition")
            ], required: ["pageNumber", "type", "properties"]),
            "HanlinApplePDFAnnotationUpdate": object([
                "target": ref("HanlinApplePDFAnnotationReference"), "properties": ref("HanlinApplePDFAnnotationProperties")
            ], required: ["target", "properties"]),
            "HanlinApplePDFFormUpdate": object([
                "fieldName": ["type": "string", "minLength": 1], "target": ref("HanlinApplePDFAnnotationReference"),
                "text": ["type": "string", "writeOnly": true], "buttonValue": string,
                "choiceValues": ["type": "array", "uniqueItems": true, "items": string],
                "choiceIndices": ["type": "array", "uniqueItems": true, "items": nonnegative]
            ]),
            "HanlinApplePDFFormField": formField,
            "HanlinApplePDFAnnotationResult": object([
                "reference": ref("HanlinApplePDFAnnotationReference"), "type": string,
                "properties": ref("HanlinApplePDFAnnotationProperties"), "hasAppearanceStream": boolean,
                "formField": ref("HanlinApplePDFFormField")
            ], required: ["reference", "type", "properties", "hasAppearanceStream"])
        ]
    }

    static var pdfAnnotationRequestProperties: [String: Any] {
        func array(_ name: String) -> [String: Any] {
            ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/" + name]]
        }
        return [
            "annotationTypes": ["type": "array", "minItems": 1, "items": ["type": "string", "minLength": 1],
                                "description": "Filter actual native annotation type strings returned by pdf.annotations, such as Highlight or Widget."],
            "includeFormValues": ["type": "boolean", "default": true,
                                  "description": "Include current nonpassword form values. Native password field values are always redacted from metadata."],
            "fieldNames": ["type": "array", "minItems": 1, "items": ["type": "string", "minLength": 1]],
            "annotations": array("HanlinApplePDFAnnotationInput"),
            "annotationUpdates": array("HanlinApplePDFAnnotationUpdate"),
            "annotationTargets": array("HanlinApplePDFAnnotationReference"),
            "markupType": ["type": "string", "enum": ["highlight", "underline", "strikeOut"], "default": "highlight"],
            "annotationStyle": ["$ref": "#/$defs/HanlinApplePDFAnnotationProperties"],
            "formUpdates": ["type": "array", "minItems": 1, "writeOnly": true,
                            "items": ["$ref": "#/$defs/HanlinApplePDFFormUpdate"],
                            "description": "Exactly one actual fieldName or returned target, and exactly one text/buttonValue/choiceValues/choiceIndices value per update. Host traces must redact values."]
        ]
    }
}
