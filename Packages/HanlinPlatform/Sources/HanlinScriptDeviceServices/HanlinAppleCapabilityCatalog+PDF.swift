import Foundation

extension HanlinAppleCapabilityCatalog {
    static var pdfOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let positiveInteger: [String: Any] = ["type": "integer", "minimum": 1]
        let timestamp: [String: Any] = ["type": "string", "format": "date-time"]
        let metadata = object([
            "title": string, "author": string, "subject": string, "creator": string, "producer": string,
            "keywords": strings, "creationDate": timestamp, "modificationDate": timestamp
        ])
        let artifact = object([
            "fileName": string, "mimeType": string, "dataBase64": string, "byteCount": integer,
            "pageCount": integer, "isEncrypted": boolean, "pixelWidth": integer, "pixelHeight": integer
        ], required: ["fileName", "mimeType", "dataBase64", "byteCount"])
        let box = object(["x": number, "y": number, "width": number, "height": number],
                         required: ["x", "y", "width", "height"])
        let bookmarkProperties: [String: Any] = [
            "title": string, "pageNumber": positiveInteger, "x": number, "y": number, "isOpen": boolean,
            "children": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFBookmark"]]
        ]
        var definitions: [String: Any] = [
            "HanlinApplePDFMetadata": metadata,
            "HanlinApplePDFRect": box,
            "HanlinApplePDFArtifact": artifact,
            "HanlinApplePDFBookmark": object(bookmarkProperties, required: ["title", "isOpen", "children"]),
            "HanlinApplePDFDocumentInfo": object([
                "pageCount": integer, "isEncrypted": boolean, "isLocked": boolean, "version": string,
                "permissionsStatus": string, "permissions": ["type": "object", "additionalProperties": boolean],
                "metadata": ["$ref": "#/$defs/HanlinApplePDFMetadata"]
            ], required: ["isEncrypted", "isLocked", "version", "permissionsStatus", "permissions", "metadata"]),
            "HanlinApplePDFPageResult": object([
                "pageNumber": positiveInteger, "label": string, "rotationDegrees": integer,
                "bounds": ["type": "object", "additionalProperties": ["$ref": "#/$defs/HanlinApplePDFRect"]],
                "text": string, "textSource": ["type": "string", "enum": ["textLayer", "ocr", "none"]],
                "ocrObservations": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionObservation"]],
                "image": ["$ref": "#/$defs/HanlinApplePDFArtifact"]
            ], required: ["pageNumber", "rotationDegrees", "bounds"]),
            "HanlinApplePDFSearchLocation": object([
                "pageNumber": positiveInteger, "bounds": ["$ref": "#/$defs/HanlinApplePDFRect"]
            ], required: ["pageNumber", "bounds"]),
            "HanlinApplePDFSearchMatch": object([
                "text": string, "locations": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFSearchLocation"]]
            ], required: ["text", "locations"])
        ]
        definitions.merge(pdfAnnotationDefinitions) { current, _ in current }
        // OCR uses the same public Vision DTO; schema/type generation must not
        // fork or hand-maintain a second observation model.
        if let vision = visionOperations.first,
           let schema = try? JSONSerialization.jsonObject(with: Data(vision.responseSchemaJSON.utf8)) as? [String: Any],
           let shared = schema["$defs"] as? [String: Any] {
            definitions.merge(shared) { current, _ in current }
        }
        var response = object([
            "operation": string,
            "inputDocuments": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFDocumentInfo"]],
            "pages": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFPageResult"]],
            "matches": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFSearchMatch"]],
            "bookmarks": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFBookmark"]],
            "artifacts": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFArtifact"]],
            "text": string, "totalSelectedPages": integer, "hasMore": boolean, "warnings": strings,
            "annotations": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFAnnotationResult"]],
            "formFields": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFFormField"]],
            "totalAnnotations": integer, "affectedAnnotations": integer, "matchedTextOccurrences": integer
        ], required: ["operation", "inputDocuments", "pages", "matches", "bookmarks", "artifacts", "warnings"])
        response["$defs"] = reachableDefinitions(in: response, definitions: definitions)
        let password: [String: Any] = ["type": "string", "format": "password", "writeOnly": true]
        var properties: [String: Any] = [
            "inputsBase64": ["type": "array", "minItems": 1,
                             "items": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
                             "description": "One PDF for single-document operations; ordered PDFs for merge or encoded images for create_from_images. SDK callers may instead pass authorized ResourceInput values."],
            "passwords": ["type": "array", "writeOnly": true,
                          "items": ["anyOf": [password, ["type": "null"]]],
                          "description": "Optional input-order passwords. Array length must match input count; null means no password for that input."],
            "pageNumbers": ["type": "array", "minItems": 1, "uniqueItems": true, "items": positiveInteger],
            "pageRange": object(["start": positiveInteger, "end": positiveInteger], required: ["start", "end"]),
            "pageGroups": ["type": "array", "minItems": 1,
                           "items": ["type": "array", "minItems": 1, "uniqueItems": true, "items": positiveInteger]],
            "limit": positiveInteger, "offset": ["type": "integer", "minimum": 0],
            "query": ["type": "string", "minLength": 1], "caseSensitive": ["type": "boolean", "default": false],
            "backwards": ["type": "boolean", "default": false],
            "ocrMode": ["type": "string", "enum": HanlinApplePDFOCRMode.allCases.map(\.rawValue), "default": "ifNeeded"],
            "ocrLanguages": ["type": "array", "minItems": 1, "items": ["type": "string", "minLength": 1]],
            "ocrRecognitionLevel": ["type": "string", "enum": HanlinAppleVisionRecognitionLevel.allCases.map(\.rawValue)],
            "ocrUsesLanguageCorrection": boolean,
            "dpi": ["type": "number", "exclusiveMinimum": 0, "default": 150],
            "maximumPixelDimension": positiveInteger,
            "displayBox": ["type": "string", "enum": HanlinApplePDFBox.allCases.map(\.rawValue), "default": "crop"],
            "includeAnnotations": ["type": "boolean", "default": true],
            "transparentBackground": ["type": "boolean", "default": false],
            "rotationDegrees": ["type": "integer", "multipleOf": 90,
                                "description": "Relative rotation added to the selected pages; native multiples of 90 degrees."],
            "imagePageSize": object(["width": ["type": "number", "exclusiveMinimum": 0],
                                     "height": ["type": "number", "exclusiveMinimum": 0]], required: ["width", "height"]),
            "imageRotationDegrees": ["type": "integer", "multipleOf": 90],
            "upscaleImagesIfSmaller": boolean, "imageCompressionQuality": ["type": "number", "minimum": 0, "maximum": 1],
            "metadata": metadata,
            "bookmarks": ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFBookmarkInput"]],
            "outputOwnerPassword": password, "outputUserPassword": password,
            "outputPermissions": ["type": "integer", "minimum": 0, "maximum": 255,
                                  "description": "The installed PDFKit's eight PDFAccessPermissions bits; requires outputOwnerPassword."],
            "allowUnencryptedOutput": ["type": "boolean", "default": false,
                                       "description": "Explicitly permits a new unencrypted artifact from encrypted input if native export drops encryption."],
            "burnInAnnotations": boolean, "saveTextFromOCR": boolean,
            "saveImagesAsJPEG": boolean, "optimizeImagesForScreen": boolean
        ]
        properties.merge(pdfAnnotationRequestProperties) { current, _ in current }
        let specs: [(HanlinPDFOperation, String, String, [String])] = [
            (.info, "Inspect PDF security, metadata and page boxes", "בדיקת מטא־דאטה, הרשאות ועמודי PDF", []),
            (.extractText, "Extract page text and actually OCR scanned pages", "חילוץ טקסט ו־OCR אמיתי לעמודים סרוקים", []),
            (.search, "Search the native PDF text layer with match geometry", "חיפוש בשכבת טקסט עם מיקומי תוצאות", ["query"]),
            (.renderPages, "Render PDF pages to native PNG artifacts", "המרת עמודי PDF לתמונות", []),
            (.createFromImages, "Create a PDF from ordered images", "יצירת PDF מתמונות מסודרות", []),
            (.merge, "Merge PDF pages and outline destinations", "מיזוג מסמכי PDF וסימניות", []),
            (.split, "Split selected page groups into new PDFs", "פיצול קבוצות עמודים למסמכים חדשים", []),
            (.reorderPages, "Reorder every document page explicitly", "שינוי סדר כל עמודי המסמך", ["pageNumbers"]),
            (.rotatePages, "Rotate selected pages by native quarter turns", "סיבוב עמודים בזוויות נתמכות", ["rotationDegrees"]),
            (.bookmarks, "Read the native hierarchical outline", "קריאת עץ סימניות מקורי", []),
            (.setBookmarks, "Replace the native outline with validated destinations", "עריכת סימניות ויעדי עמודים", ["bookmarks"]),
            (.export, "Export PDF with native metadata, encryption and image options", "ייצוא PDF עם מטא־דאטה והצפנה", []),
            (.annotations, "Inspect native annotations, geometry and form metadata", "קריאת הערות, מיקומים ושדות טופס מקוריים", []),
            (.addAnnotations, "Add native notes, text, shapes, ink, links and form widgets", "הוספת הערות, דיו, קישורים ושדות טופס", ["annotations"]),
            (.updateAnnotations, "Patch selected native annotations and preserve omitted fields", "עריכת הערות נבחרות תוך שימור יתר השדות", ["annotationUpdates"]),
            (.removeAnnotations, "Remove exactly the returned annotation references", "הסרת הערות לפי המזהים המדויקים שהוחזרו", ["annotationTargets"]),
            (.highlightText, "Mark native text matches with per-line selection geometry", "סימון מופעי טקסט לפי מיקום השורות המקורי", ["query"]),
            (.formFields, "Inspect actual form field names, types, constraints and values", "קריאת שמות, סוגים, מגבלות וערכי שדות טופס", []),
            (.fillForm, "Fill text, choice, checkbox and radio fields with native validation", "מילוי טקסט, בחירות, תיבות סימון וכפתורי רדיו", ["formUpdates"])
        ]
        return specs.map { operation, english, hebrew, required in
            var requestProperties = properties.filter { operation.requestKeys.contains($0.key) }
            requestProperties["operation"] = ["type": "string", "const": operation.rawValue]
            if !operation.acceptsMultipleInputs, var inputSchema = requestProperties["inputsBase64"] as? [String: Any] {
                inputSchema["maxItems"] = 1; requestProperties["inputsBase64"] = inputSchema
            }
            var requestSchema = object(requestProperties, required: ["operation", "inputsBase64"] + required)
            if requestProperties["outputOwnerPassword"] != nil {
                requestSchema["dependentRequired"] = [
                    "outputUserPassword": ["outputOwnerPassword"],
                    "outputPermissions": ["outputOwnerPassword"]
                ]
            }
            var requestDefinitions = definitions
            if operation == .setBookmarks {
                var bookmarkInput = bookmarkProperties
                bookmarkInput["children"] = ["type": "array", "items": ["$ref": "#/$defs/HanlinApplePDFBookmarkInput"]]
                requestDefinitions["HanlinApplePDFBookmarkInput"] = object(bookmarkInput, required: ["title"])
            }
            requestSchema["$defs"] = reachableDefinitions(in: requestSchema, definitions: requestDefinitions)
            var record = descriptor(operationID: "pdf." + operation.rawValue, family: "pdf", framework: "PDFKit",
                english: english, hebrew: hebrew, request: requestSchema, response: response,
                swiftSymbol: "HanlinApplePDFService.execute(_: HanlinPDFOperationRequest, inputs: [HanlinAppleResourceInput], progress: (@Sendable (HanlinApplePDFProgress) -> Void)?) async throws -> HanlinPDFOperationResult",
                sourceFile: "HanlinApplePDFService.swift", sideEffect: operation.producesDocument ? "transform" : "read",
                limitations: [
                    "Page numbers and inclusive page ranges are one-based. PDF geometry is in native page-space points with a bottom-left origin; OCR observations separately use the documented Vision top-left normalized coordinates.",
                    "Input URLs are authorized by the host. Immutable coordinated file snapshots stay on disk for native lazy parsing; temporary snapshots are removed after completion/failure.",
                    "Every mutation produces a new PDF artifact; the native service never overwrites the source or invents an external PDF app URL.",
                    "Locked info can report security state without a password; pageCount is omitted while locked. Other operations require successful native unlock and the applicable PDF permissions.",
                    "Passwords are write-only sensitive inputs and must be redacted by existing host activity/trace handling; they are not returned.",
                    "If native export would remove input encryption, callers must explicitly allow an unencrypted artifact or supply output encryption. The actual output encryption state is verified.",
                    "extract_text performs shared native Vision OCR when requested or when the page lacks text. search uses the existing PDF text layer; native saveTextFromOCR can create a searchable export.",
                    "Native PDFKit page copies may lose links outside the output document. Split bookmark headings survive when their destination page was omitted.",
                    "Output paging and raster dimensions are caller-controlled; no arbitrary page count or text-length ceiling is imposed. Native file, parser and memory errors remain visible.",
                    "PDF rendering and serialization are synchronous native stages; cancellation is observed between pages/stages and during delegated Vision OCR.",
                    "Annotation references use one-based pageNumber and annotationIndex for the exact input document; native names are checked when supplied. After editing, use references from the returned new document.",
                    "Annotation bounds use page-space points. Line, ink and quadrilateral coordinates are relative to annotation bounds, bottom-left origin; quad points use native Z order: upper-left, upper-right, lower-left, lower-right.",
                    "Native form read-only flags, field maximum lengths, radio export values and choice options are respected. Choice indices are zero-based native option indices. Password field values are omitted from metadata; formUpdates are sensitive write-only inputs.",
                    "Annotations and flattened appearances are not secure redaction. Signature fields may be inspected, but cryptographic signing and XFA execution are not implemented. Links and form actions are never executed by this service."
                ])
            record.frameworks = operation == .extractText ? ["PDFKit", "Vision", "ImageIO"] : ["PDFKit", "ImageIO"]
            record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            record.presentation = [
                "activity": "document processing; page progress; cancellation",
                "result": "page text; native PDF preview; page images; bookmarks; artifacts",
                "composer": "authorized documents; page selection; operation options; sensitive password entry",
                "open": "Existing host PDF/Quick Look preview or document share/export.",
                "sensitiveParameters": "passwords; outputOwnerPassword; outputUserPassword; formUpdates"
            ]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/pdfkit/pdfdocument",
                "https://developer.apple.com/documentation/pdfkit/pdfpage",
                "https://developer.apple.com/documentation/pdfkit/pdfdocumentwriteoption",
                "https://developer.apple.com/documentation/pdfkit/pdfannotation",
                "https://developer.apple.com/documentation/pdfkit/adding-widgets-to-a-pdf-document"
            ]
            if operation == .extractText {
                record.examples = [.init(consumer: "swift", language: "swift", code:
                    "var request = HanlinPDFOperationRequest(operation: .extractText)\nrequest.pageRange = .init(start: 1, end: 3)\nrequest.ocrMode = .ifNeeded\nlet result = try await HanlinApplePDFService().execute(request, inputs: [.fileURL(authorizedDocumentURL)])",
                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            }
            return record
        }
    }
}
