import Foundation

extension HanlinAppleCapabilityCatalog {
    static var visionDocumentDefinitions: [String: Any] {
        let region: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionDocumentRegion"]
        let text: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionDocumentText"]
        let container: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionDocumentContainer"]
        let strings: [String: Any] = ["type": "array", "items": string]
        return [
            "HanlinAppleVisionDocumentRegion": object([
                "bounds": ["$ref": "#/$defs/HanlinAppleVisionRect"],
                "points": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionPoint"]]
            ], required: ["bounds", "points"]),
            "HanlinAppleVisionDocumentLine": object([
                "id": ["type": "string", "format": "uuid"], "text": string, "confidence": number,
                "region": region,
                "candidates": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionTextCandidate"]],
                "recognitionLanguages": strings, "isTitle": boolean, "shouldWrapToNextLine": boolean,
                "direction": ["type": "string", "enum": ["leftToRight", "rightToLeft", "topToBottom", "unknown"]]
            ], required: ["id", "text", "confidence", "region", "candidates", "recognitionLanguages", "isTitle"]),
            "HanlinAppleVisionDocumentText": object([
                "text": string, "region": region, "layoutRegion": region,
                "lines": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocumentLine"]],
                "alignment": ["type": "string", "enum": ["center", "leading", "trailing", "unknown"]]
            ], required: ["text", "region", "lines"]),
            "HanlinAppleVisionDocumentCell": object([
                "rowStart": ["type": "integer", "minimum": 0], "rowEnd": ["type": "integer", "minimum": 0],
                "columnStart": ["type": "integer", "minimum": 0], "columnEnd": ["type": "integer", "minimum": 0],
                "content": container
            ], required: ["rowStart", "rowEnd", "columnStart", "columnEnd", "content"]),
            "HanlinAppleVisionDocumentTable": object([
                "region": region, "rowCount": integer, "columnCount": integer,
                "rows": ["type": "array", "items": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocumentCell"]]]
            ], required: ["region", "rowCount", "columnCount", "rows"]),
            "HanlinAppleVisionDocumentListItem": object([
                "marker": ["type": "string", "enum": ["bullet", "hyphen", "lowercaseLatin", "uppercaseLatin",
                    "decimal", "decorativeDecimal", "compositeDecimal", "unknown"]],
                "markerText": string, "text": string, "content": container
            ], required: ["markerText", "text", "content"]),
            "HanlinAppleVisionDocumentList": object([
                "region": region, "items": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocumentListItem"]]
            ], required: ["region", "items"]),
            "HanlinAppleVisionDocumentContainer": object([
                "region": region, "text": text, "title": text,
                "paragraphs": ["type": "array", "items": text],
                "tables": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocumentTable"]],
                "lists": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocumentList"]],
                "barcodes": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionObservation"]]
            ], required: ["region", "text", "paragraphs", "tables", "lists", "barcodes"]),
            "HanlinAppleVisionDocument": object([
                "id": ["type": "string", "format": "uuid"], "confidence": number, "content": container
            ], required: ["id", "confidence", "content"])
        ]
    }
}
