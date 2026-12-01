import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(UIKit) && canImport(PDFKit)
import UIKit
import PDFKit
#endif

@Suite("Apple PDF annotation and form contracts")
struct HanlinApplePDFAnnotationTests {
    @Test(arguments: [
        #"{"operation":"add_annotations","annotations":[]}"#,
        #"{"operation":"add_annotations","annotations":[{"pageNumber":1,"type":"text","properties":{}}]}"#,
        #"{"operation":"add_annotations","annotations":[{"pageNumber":1,"type":"line","properties":{"bounds":{"x":0,"y":0,"width":20,"height":20}}}]}"#,
        #"{"operation":"add_annotations","annotations":[{"pageNumber":1,"type":"ink","properties":{"bounds":{"x":0,"y":0,"width":20,"height":20},"paths":[[{"kind":"line","points":[{"x":1,"y":1}]}]]}}]}"#,
        #"{"operation":"add_annotations","annotations":[{"pageNumber":1,"type":"widget","properties":{"bounds":{"x":0,"y":0,"width":20,"height":20}}}]}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":0},"properties":{"contents":"x"}}]}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":1},"properties":{"contents":null}}]}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":1},"properties":{"contents":"x","clearFields":["contents"]}}]}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":1},"properties":{"color":{"red":2,"green":0,"blue":0}}}]}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":1},"properties":{"unknown":"x"}}]}"#,
        #"{"operation":"remove_annotations","annotationTargets":[{"pageNumber":1,"annotationIndex":1},{"pageNumber":1,"annotationIndex":1}]}"#,
        #"{"operation":"highlight_text","query":"x","markupType":"square"}"#,
        #"{"operation":"fill_form","formUpdates":[{"fieldName":"a","text":"b","buttonValue":"On"}]}"#,
        #"{"operation":"fill_form","formUpdates":[{"fieldName":"a","target":{"pageNumber":1,"annotationIndex":1},"text":"b"}]}"#,
        #"{"operation":"fill_form","formUpdates":[{"fieldName":"a","choiceIndices":[-1]}]}"#,
        #"{"operation":"fill_form","formUpdates":[{"fieldName":"a","choiceIndices":[0,0]}]}"#,
        #"{"operation":"form_fields","includeFormValues":null}"#,
        #"{"operation":"update_annotations","annotationUpdates":[{"target":{"pageNumber":1,"annotationIndex":1},"properties":{}}]}"#
    ])
    func invalidAnnotationInputFailsBeforeDocumentRead(json: String) {
        #expect(throws: (any Error).self) { try HanlinPDFOperationRequest.decode(json, externalInputCount: 1) }
    }

    @Test
    func exactSchemasExposeRealNativeUnitsAndSensitiveFormInput() throws {
        for operation in [HanlinPDFOperation.annotations, .addAnnotations, .updateAnnotations,
                          .removeAnnotations, .highlightText, .formFields, .fillForm] {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "pdf." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(descriptor.limitations.contains { $0.contains("not secure redaction") })
            if operation == .fillForm {
                let updates = try #require(properties["formUpdates"] as? [String: Any])
                #expect(updates["writeOnly"] as? Bool == true)
            }
        }
        let decoded = try HanlinPDFOperationRequest.decode(
            #"{"operation":"add_annotations","annotations":[{"pageNumber":1,"type":"freeText","properties":{"bounds":{"x":-3,"y":2,"width":5000,"height":100},"contents":"שלום Hanlin","color":{"red":0,"green":0,"blue":1}}}]}"#,
            externalInputCount: 1)
        #expect(decoded.annotations?.first?.properties.color?.alpha == 1)
        let types = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(types.contains("HanlinApplePDFAnnotationReference"))
        #expect(types.contains("HanlinApplePDFFormUpdate"))
    }

    #if canImport(UIKit) && canImport(PDFKit)
    @Test @MainActor
    func nativeAnnotationsPersistGeometryPatchAndSimultaneousRemoval() async throws {
        let source = Self.document()
        let service = HanlinApplePDFService()
        var note = HanlinApplePDFAnnotationProperties()
        note.bounds = .init(x: 40, y: 400, width: 260, height: 60)
        note.contents = "שלום Hanlin"; note.fontSize = 18; note.alignment = .right
        var circle = HanlinApplePDFAnnotationProperties()
        circle.bounds = .init(x: 50, y: 250, width: 100, height: 80)
        circle.color = .init(red: 1, green: 0, blue: 0)
        circle.interiorColor = .init(red: 0, green: 1, blue: 0, alpha: 0.4)
        circle.border = .init(style: .dashed, width: 2, dashPattern: [4, 2])
        var ink = HanlinApplePDFAnnotationProperties()
        ink.bounds = .init(x: 200, y: 250, width: 160, height: 100)
        ink.paths = [[.init(kind: .move, points: [.init(x: 0, y: 0)]),
                      .init(kind: .cubic, points: [.init(x: 20, y: 90), .init(x: 90, y: 10), .init(x: 150, y: 80)])]]
        var link = HanlinApplePDFAnnotationProperties()
        link.bounds = .init(x: 40, y: 180, width: 150, height: 30)
        link.destination = .init(pageNumber: 2, x: 0, y: 792)
        var add = HanlinPDFOperationRequest(operation: .addAnnotations)
        add.annotations = [
            .init(pageNumber: 1, type: .freeText, properties: note, name: "note"),
            .init(pageNumber: 1, type: .circle, properties: circle, name: "circle"),
            .init(pageNumber: 1, type: .ink, properties: ink, name: "ink"),
            .init(pageNumber: 1, type: .link, properties: link, name: "link")
        ]
        let added = try await service.execute(add, inputs: [.data(source)])
        let addedBytes = try Self.bytes(added)
        let read = try await service.execute(.init(operation: .annotations), inputs: [.data(addedBytes)])
        let annotations = try #require(read.annotations)
        #expect(annotations.count == 4)
        let actualCircle = try #require(annotations.first { $0.reference.expectedName == "circle" })
        #expect(actualCircle.properties.bounds == circle.bounds)
        let actualNote = try #require(annotations.first { $0.reference.expectedName == "note" })
        #expect(actualNote.type == "FreeText")
        #expect(actualNote.properties.contents == "שלום Hanlin")
        #expect(actualNote.properties.fontSize == 18)
        #expect(actualNote.properties.alignment == .right)
        #expect(annotations.first { $0.reference.expectedName == "ink" }?.properties.paths?.isEmpty == false)
        #expect(annotations.first { $0.reference.expectedName == "link" }?.properties.destination?.pageNumber == 2)
        var patch = HanlinApplePDFAnnotationProperties()
        patch.contents = "Circle updated"
        var update = HanlinPDFOperationRequest(operation: .updateAnnotations)
        update.annotationUpdates = [.init(target: actualCircle.reference, properties: patch)]
        let updated = try await service.execute(update, inputs: [.data(addedBytes)])
        #expect(updated.annotations?.first?.properties.bounds == circle.bounds)
        #expect(updated.annotations?.first?.properties.contents == "Circle updated")
        let updatedBytes = try Self.bytes(updated)
        let updatedRead = try await service.execute(.init(operation: .annotations), inputs: [.data(updatedBytes)])
        let updatedAnnotations = try #require(updatedRead.annotations)
        var remove = HanlinPDFOperationRequest(operation: .removeAnnotations)
        remove.annotationTargets = updatedAnnotations.filter {
            ["note", "ink"].contains($0.reference.expectedName ?? "")
        }.map(\.reference)
        let removed = try await service.execute(remove, inputs: [.data(updatedBytes)])
        #expect(removed.affectedAnnotations == 2)
        let remaining = try await service.execute(.init(operation: .annotations), inputs: [.data(Self.bytes(removed))])
        #expect(Set(remaining.annotations?.compactMap(\.reference.expectedName) ?? []) == ["circle", "link"])
        let unchanged = try #require(PDFDocument(data: source))
        #expect(unchanged.page(at: 0)?.annotations.isEmpty == true)
        update.annotationUpdates = [.init(target: .init(pageNumber: 1, annotationIndex: 1, expectedName: "stale-name"), properties: patch)]
        do {
            _ = try await service.execute(update, inputs: [.data(addedBytes)])
            Issue.record("A stale native annotation name must not target another object")
        } catch is HanlinAppleDeviceServiceError {}
    }

    @Test @MainActor
    func nativeTextMarkupUsesSelectionGeometryAndPreservesUnderlyingText() async throws {
        var request = HanlinPDFOperationRequest(operation: .highlightText)
        request.query = "HANLIN"; request.limit = 1; request.markupType = .underline
        let service = HanlinApplePDFService()
        let result = try await service.execute(request, inputs: [.data(Self.document())])
        #expect(result.matchedTextOccurrences == 1)
        #expect(result.hasMore == true)
        let annotation = try #require(result.annotations?.first)
        #expect(annotation.properties.quadrilateralPoints?.count == 4)
        #expect((annotation.properties.bounds?.width ?? 0) > 0)
        let output = try #require(PDFDocument(data: Self.bytes(result)))
        #expect(output.page(at: 0)?.string?.contains("HANLIN") == true)
        #expect(annotation.type == "Underline")
        let persisted = try #require(output.page(at: 0)?.annotations.first { $0.type == "Underline" })
        #expect(persisted.value(forAnnotationKey: .subtype) as? String == PDFAnnotationSubtype.underline.rawValue)
        #expect(persisted.quadrilateralPoints?.count == 4)
        let reopened = try await service.execute(.init(operation: .annotations), inputs: [.data(Self.bytes(result))])
        #expect(reopened.annotations?.first?.properties.quadrilateralPoints == annotation.properties.quadrilateralPoints)
    }

    @Test @MainActor
    func nativeFormsRoundTripTextChoicesRadioAndPasswordRedaction() async throws {
        let service = HanlinApplePDFService()
        func input(_ type: HanlinApplePDFWidgetType, name: String, y: Double,
                   configure: (inout HanlinApplePDFWidgetDefinition) -> Void = { _ in }) -> HanlinApplePDFAnnotationInput {
            var widget = HanlinApplePDFWidgetDefinition(type: type, fieldName: name)
            configure(&widget)
            var properties = HanlinApplePDFAnnotationProperties()
            properties.bounds = .init(x: 50, y: y, width: 240, height: 30)
            properties.fontSize = 14
            return .init(pageNumber: 1, type: .widget, properties: properties, widget: widget)
        }
        var add = HanlinPDFOperationRequest(operation: .addAnnotations)
        add.annotations = [
            input(.text, name: "name", y: 600) { $0.maximumLength = 12; $0.accessibleLabel = "שם" },
            input(.checkBox, name: "agree", y: 550) { $0.buttonOnValue = "accepted" },
            input(.radioButton, name: "priority", y: 500) { $0.buttonOnValue = "low"; $0.allowsToggleToOff = true },
            input(.radioButton, name: "priority", y: 450) { $0.buttonOnValue = "high"; $0.allowsToggleToOff = true },
            input(.choice, name: "choices", y: 350) {
                $0.isListChoice = true; $0.allowsMultipleSelection = true
                $0.choices = [.init(label: "Apple", value: "A"), .init(label: "Banana", value: "B"), .init(label: "Orange", value: "O")]
            },
            input(.text, name: "secret", y: 300) { $0.isPassword = true },
            input(.text, name: "locked", y: 250) { $0.isReadOnly = true }
        ]
        let created = try await service.execute(add, inputs: [.data(Self.document())])
        let inputBytes = try Self.bytes(created)
        var name = HanlinApplePDFFormUpdate(fieldName: "name"); name.text = "Hanlin"
        var checkbox = HanlinApplePDFFormUpdate(fieldName: "agree"); checkbox.buttonValue = "accepted"
        var radio = HanlinApplePDFFormUpdate(fieldName: "priority"); radio.buttonValue = "high"
        var choices = HanlinApplePDFFormUpdate(fieldName: "choices"); choices.choiceIndices = [2, 0]
        var secret = HanlinApplePDFFormUpdate(fieldName: "secret"); secret.text = "hidden-value"
        var fill = HanlinPDFOperationRequest(operation: .fillForm)
        fill.formUpdates = [name, checkbox, radio, choices, secret]
        let filled = try await service.execute(fill, inputs: [.data(inputBytes)])
        let filledBytes = try Self.bytes(filled)
        let provider = try #require(CGDataProvider(data: filledBytes as CFData))
        let raw = try #require(CGPDFDocument(provider))
        let dict = try #require(raw.page(at: 1)?.dictionary)
        var annots: CGPDFArrayRef?
        try #require(CGPDFDictionaryGetArray(dict, "Annots", &annots))
        let all = try #require(annots)
        var stored: [String] = []
        for index in 0..<CGPDFArrayGetCount(all) {
            var item: CGPDFDictionaryRef?, fieldName: CGPDFStringRef?, values: CGPDFArrayRef?
            guard CGPDFArrayGetDictionary(all, index, &item), let item,
                  CGPDFDictionaryGetString(item, "T", &fieldName), let fieldName,
                  (CGPDFStringCopyTextString(fieldName) as String?) == "choices",
                  CGPDFDictionaryGetArray(item, "V", &values), let values else { continue }
            stored = (0..<CGPDFArrayGetCount(values)).compactMap { i in
                var element: CGPDFStringRef?
                guard CGPDFArrayGetString(values, i, &element), let element else { return nil }
                return CGPDFStringCopyTextString(element) as String?
            }
        }
        #expect(stored == ["A", "O"])
        let read = try await service.execute(.init(operation: .formFields), inputs: [.data(filledBytes)])
        let fields = try #require(read.formFields)
        #expect(fields.first { $0.fieldName == "name" }?.stringValue == "Hanlin")
        #expect(fields.first { $0.fieldName == "agree" }?.buttonState == "on")
        #expect(fields.filter { $0.fieldName == "priority" && $0.buttonState == "on" }.count == 1)
        #expect(fields.first { $0.fieldName == "priority" && $0.buttonOnValue == "high" }?.buttonState == "on")
        #expect(fields.first { $0.fieldName == "choices" }?.selectedValues == ["A", "O"])
        let actualSecret = try #require(fields.first { $0.fieldName == "secret" })
        #expect(actualSecret.isPassword && actualSecret.valueRedacted)
        #expect(actualSecret.stringValue == nil)
        let native = try #require(PDFDocument(data: filledBytes))
        #expect(native.page(at: 0)?.annotations.first { $0.fieldName == "secret" }?.widgetStringValue == "hidden-value")
        // Edit the same PDF a second time, including an existing multi-valued
        // choice and a radio selection in the opposite direction.
        radio.buttonValue = "low"
        choices.choiceIndices = [1, 2]
        fill.formUpdates = [radio, choices]
        let refilled = try await service.execute(fill, inputs: [.data(filledBytes)])
        let secondRead = try await service.execute(.init(operation: .formFields), inputs: [.data(Self.bytes(refilled))])
        #expect(secondRead.formFields?.first { $0.fieldName == "choices" }?.selectedValues == ["B", "O"])
        #expect(secondRead.formFields?.first { $0.fieldName == "priority" && $0.buttonOnValue == "low" }?.buttonState == "on")
        #expect(secondRead.formFields?.first { $0.fieldName == "priority" && $0.buttonOnValue == "high" }?.buttonState == "off")
        #expect(secondRead.formFields?.first { $0.fieldName == "secret" }?.valueRedacted == true)
        var tooLong = HanlinApplePDFFormUpdate(fieldName: "name"); tooLong.text = String(repeating: "x", count: 13)
        fill.formUpdates = [tooLong]
        do {
            _ = try await service.execute(fill, inputs: [.data(filledBytes)])
            Issue.record("The actual native field maximum must be enforced")
        } catch is HanlinAppleDeviceServiceError {}
        var locked = HanlinApplePDFFormUpdate(fieldName: "locked"); locked.text = "not allowed"
        fill.formUpdates = [locked]
        do {
            _ = try await service.execute(fill, inputs: [.data(filledBytes)])
            Issue.record("Native read-only fields must not be filled")
        } catch HanlinApplePDFError.permissionDenied("formFieldReadOnly") {}
        let original = try #require(PDFDocument(data: inputBytes))
        #expect(original.page(at: 0)?.annotations.first { $0.fieldName == "name" }?.widgetStringValue != "Hanlin")
    }

    @Test(arguments: ["Helvetica", "TimesNewRomanPSMT"]) @MainActor
    func nativeDefaultAppearanceRemainsPDFStringAcrossEdits(fontName: String) async throws {
        let service = HanlinApplePDFService()
        var note = HanlinApplePDFAnnotationProperties()
        note.bounds = .init(x: 30, y: 500, width: 250, height: 40)
        note.contents = "Native appearance"; note.fontName = fontName; note.fontSize = 17.75
        var field = note
        field.bounds = .init(x: 30, y: 400, width: 250, height: 40)
        field.contents = nil; field.fontSize = 21.25
        let widget = HanlinApplePDFWidgetDefinition(type: .text, fieldName: "appearance-field")
        var add = HanlinPDFOperationRequest(operation: .addAnnotations)
        add.annotations = [
            .init(pageNumber: 1, type: .freeText, properties: note, name: "appearance-note"),
            .init(pageNumber: 1, type: .widget, properties: field, name: "appearance-widget", widget: widget)
        ]
        let result = try await service.execute(add, inputs: [.data(Self.document())])
        let initialBytes = try Self.bytes(result)
        try await Self.requireAppearanceStrings(initialBytes, fontName: fontName, expectedSizes: [17.75, 21.25])
        let read = try await service.execute(.init(operation: .annotations), inputs: [.data(initialBytes)])
        let reference = try #require(read.annotations?.first { $0.reference.expectedName == "appearance-note" }?.reference)
        var properties = HanlinApplePDFAnnotationProperties()
        properties.contents = "Edited content, same font"
        var update = HanlinPDFOperationRequest(operation: .updateAnnotations)
        update.annotationUpdates = [.init(target: reference, properties: properties)]
        let updated = try await service.execute(update, inputs: [.data(initialBytes)])
        let updatedBytes = try Self.bytes(updated)
        try await Self.requireAppearanceStrings(updatedBytes, fontName: fontName, expectedSizes: [17.75, 21.25])
        var form = HanlinApplePDFFormUpdate(fieldName: "appearance-field")
        form.text = "Filled value"
        var fill = HanlinPDFOperationRequest(operation: .fillForm); fill.formUpdates = [form]
        let filled = try await service.execute(fill, inputs: [.data(updatedBytes)])
        let filledBytes = try Self.bytes(filled)
        try await Self.requireAppearanceStrings(filledBytes, fontName: fontName, expectedSizes: [17.75, 21.25])
    }


    @Test @MainActor
    func nativeInternalLinkSurvivesInspectionAndUnrelatedAnnotationEdit() async throws {
        let source = Self.internalLinkDocument()
        try Self.requireInternalLinkTarget(source)
        let document = try #require(PDFDocument(data: source))
        let values = try HanlinApplePDFService.annotationResults(document, pages: [1, 2])
        #expect(values.count == 1)
        #expect(values.first?.properties.destination?.pageNumber == 2)
        // The same native document is serialized after reading our descriptor.
        // Reading PDFAnnotation.action here used to install a malformed GoTo
        // action on iOS27, even though the underlying /Dest stayed intact.
        let inspectedBytes = try #require(document.dataRepresentation())
        try Self.requireInternalLinkTarget(inspectedBytes)

        let service = HanlinApplePDFService()
        let read = try await service.execute(.init(operation: .annotations), inputs: [.data(source)])
        let reference = try #require(read.annotations?.first?.reference)
        var properties = HanlinApplePDFAnnotationProperties()
        properties.contents = "Preserve internal navigation"
        var update = HanlinPDFOperationRequest(operation: .updateAnnotations)
        update.annotationUpdates = [.init(target: reference, properties: properties)]
        let result = try await service.execute(update, inputs: [.data(source)])
        #expect(result.annotations?.first?.properties.destination?.pageNumber == 2)
        let updatedBytes = try Self.bytes(result)
        try Self.requireInternalLinkTarget(updatedBytes)
        // A second edit must preserve the same destination as well.
        let reopened = try await service.execute(.init(operation: .annotations), inputs: [.data(updatedBytes)])
        let nextReference = try #require(reopened.annotations?.first?.reference)
        properties.contents = "Second edit, same destination"
        update.annotationUpdates = [.init(target: nextReference, properties: properties)]
        let secondResult = try await service.execute(update, inputs: [.data(updatedBytes)])
        let secondBytes = try Self.bytes(secondResult)
        try Self.requireInternalLinkTarget(secondBytes)
        try Self.requireInternalLinkTarget(source)
    }

    @Test @MainActor
    func bookmarkEditsPreserveSourceObjectsAcrossRevisionsAndEncryption() async throws {
        let original = try #require(PDFDocument(data: Self.internalLinkDocument()))
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        original.documentAttributes = [PDFDocumentAttribute.titleAttribute: "Source title",
                                       PDFDocumentAttribute.creationDateAttribute: date]
        let first = try #require(original.page(at: 0))
        let field = PDFAnnotation(bounds: CGRect(x: 40, y: 550, width: 180, height: 30),
                                  forType: .widget, withProperties: nil)
        field.widgetFieldType = .text
        field.fieldName = "existing-field"
        field.widgetStringValue = "existing value"
        #expect(field.setValue("existing-annotation", forAnnotationKey: .name))
        first.addAnnotation(field)
        let bytes = try #require(original.dataRepresentation())
        let service = HanlinApplePDFService()
        var set = HanlinPDFOperationRequest(operation: .setBookmarks)
        set.bookmarks = [.init(title: "ראשון", pageNumber: 2, x: 7, y: 31)]
        let revised = try Self.bytes(try await service.execute(set, inputs: [.data(bytes)]))
        #expect(revised.starts(with: bytes))
        try Self.requireInternalLinkTarget(revised)
        let pdf = try #require(PDFDocument(data: revised))
        #expect(pdf.outlineRoot?.child(at: 0)?.label == "ראשון")
        #expect(pdf.outlineRoot?.child(at: 0)?.destination?.point == CGPoint(x: 7, y: 31))
        let widget = try #require(pdf.page(at: 0)?.annotations.first { $0.fieldName == "existing-field" })
        #expect(widget.value(forAnnotationKey: .name) as? String == "existing-annotation")
        #expect(widget.widgetStringValue == "existing value")
        #expect(pdf.documentAttributes?[PDFDocumentAttribute.creationDateAttribute] as? Date == date)
        set.bookmarks = []
        let cleared = try Self.bytes(try await service.execute(set, inputs: [.data(revised)]))
        #expect(cleared.starts(with: revised))
        #expect(PDFDocument(data: cleared)?.outlineRoot == nil)
        try Self.requireInternalLinkTarget(cleared)

        set.bookmarks = [.init(title: "Secured", pageNumber: 2)]
        set.outputOwnerPassword = "fixture-owner"
        set.outputUserPassword = "fixture-reader"
        set.outputPermissions = 255
        let protected = try Self.bytes(try await service.execute(set, inputs: [.data(bytes)]))
        let secured = try #require(PDFDocument(data: protected))
        #expect(secured.isLocked && secured.isEncrypted)
        try #require(secured.unlock(withPassword: "fixture-reader"))
        let target = try #require(secured.outlineRoot?.child(at: 0)?.destination?.page)
        #expect(secured.index(for: target) == 1)
        #expect(secured.page(at: 0)?.annotations.first { $0.fieldName == "existing-field" }?.widgetStringValue == "existing value")
    }

    @MainActor
    private static func internalLinkDocument() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            ("LINK TO SECOND PAGE" as NSString).draw(at: CGPoint(x: 40, y: 40),
                withAttributes: [.font: UIFont.systemFont(ofSize: 20)])
            context.cgContext.setDestination("HanlinRegressionTarget" as CFString,
                for: CGRect(x: 40, y: 320, width: 220, height: 35))
            context.beginPage()
            ("SECOND PAGE" as NSString).draw(at: CGPoint(x: 40, y: 40),
                withAttributes: [.font: UIFont.systemFont(ofSize: 20)])
            context.cgContext.addDestination("HanlinRegressionTarget" as CFString,
                at: CGPoint(x: 22, y: 733))
        }
    }

    @MainActor
    private static func requireInternalLinkTarget(_ data: Data) throws {
        let document = try #require(PDFDocument(data: data))
        let first = try #require(document.page(at: 0))
        let second = try #require(document.page(at: 1))
        let annotation = try #require(first.annotations.first { $0.type == "Link" })
        let destination = try #require(annotation.destination)
        #expect(destination.page === second)
        #expect(destination.point == CGPoint(x: 22, y: 733))
        // This independent verification document is never written. Inspecting
        // the effective action here also rejects a malformed /A overriding /Dest.
        let action = try #require(annotation.action as? PDFActionGoTo)
        let target = try #require(action.destination.page)
        #expect(document.index(for: target) == 1)
        #expect(action.destination.point == CGPoint(x: 22, y: 733))
    }

    @MainActor
    private static func requireAppearanceStrings(_ data: Data, fontName: String, expectedSizes: [CGFloat]) async throws {
        let document = try #require(PDFDocument(data: data))
        let page = try #require(document.page(at: 0))
        #expect(page.annotations.count == expectedSizes.count)
        let inspected = try await HanlinApplePDFService().execute(.init(operation: .annotations), inputs: [.data(data)])
        #expect(inspected.annotations?.compactMap { $0.properties.fontSize } == expectedSizes.map { Double($0) })
        for (annotation, expectedSize) in zip(page.annotations, expectedSizes) {
            #expect(annotation.font?.fontName == fontName)
            // iOS 27 synthesizes an integer-sized UIFont for a fractional stored Tf operand.
            if ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27 {
                #expect(annotation.font?.pointSize == expectedSize.rounded())
            } else {
                #expect(annotation.font?.pointSize == expectedSize)
            }
        }
        let provider = try #require(CGDataProvider(data: data as CFData))
        let raw = try #require(CGPDFDocument(provider))
        let rawPage = try #require(raw.page(at: 1))
        let dictionary = try #require(rawPage.dictionary)
        var annotations: CGPDFArrayRef?
        #expect(CGPDFDictionaryGetArray(dictionary, "Annots", &annotations))
        let values = try #require(annotations)
        #expect(CGPDFArrayGetCount(values) == expectedSizes.count)
        for index in 0..<CGPDFArrayGetCount(values) {
            var annotation: CGPDFDictionaryRef?
            #expect(CGPDFArrayGetDictionary(values, index, &annotation))
            let value = try #require(annotation)
            var appearance: CGPDFStringRef?
            #expect(CGPDFDictionaryGetString(value, "DA", &appearance))
            let string = try #require(appearance)
            let text = try #require(CGPDFStringCopyTextString(string))
            let tokens = (text as String).split(whereSeparator: { $0.isWhitespace })
            let tf = try #require(tokens.firstIndex(of: "Tf"))
            try #require(tf >= 2)
            #expect(tokens[tf - 2] == "/" + fontName)
            #expect(Double(tokens[tf - 1]) == Double(expectedSizes[index]))
            var name: UnsafePointer<CChar>?
            #expect(!CGPDFDictionaryGetName(value, "DA", &name))
        }
    }

    @MainActor
    private static func document() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            for title in ["HANLIN FIRST PAGE", "HANLIN SECOND PAGE"] {
                context.beginPage()
                (title as NSString).draw(at: CGPoint(x: 40, y: 30),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 24), .foregroundColor: UIColor.black])
            }
        }
    }
    private static func bytes(_ result: HanlinPDFOperationResult) throws -> Data {
        let artifact = try #require(result.artifacts.first)
        return try #require(Data(base64Encoded: artifact.dataBase64))
    }
    #endif
}
