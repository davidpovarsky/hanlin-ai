# Shared PDF annotations and forms

This increment extends the same `HanlinApplePDFService.execute` entry point, authorized input snapshot, immutable output artifact and canonical catalog. Seven operations bring the PDF family to 19 operations:

| Operation | Native behavior |
| --- | --- |
| pdf.annotations | Inspect annotations, native geometry/style and optional form metadata |
| pdf.add_annotations | Add notes, free text, lines, shapes, markup, ink, links, stamps, popups and form widgets |
| pdf.update_annotations | Patch exact referenced annotations; omitted fields stay unchanged |
| pdf.remove_annotations | Resolve all references before removal so earlier removals cannot shift later targets |
| pdf.highlight_text | Search native text and add highlight/underline/strikeout using per-line selection bounds |
| pdf.form_fields | Read actual names, types, options, constraints, radio states and nonpassword values |
| pdf.fill_form | Fill text, checkboxes, radio groups and single/multiple choices using native values |

## Public contracts

The request adds typed `annotations`, `annotationUpdates`, `annotationTargets`, `annotationTypes`, `annotationStyle`, `markupType`, `fieldNames`, `includeFormValues` and `formUpdates` fields. Only fields applicable to the selected operation are accepted. Unknown or explicit-null nested fields fail before document access; patch removal is explicit through `clearFields`. Empty patches are rejected.

Annotation references use one-based page numbers and annotation indices for the exact input document. A native annotation name is returned and checked when present. These are document-relative references, not globally durable IDs; callers must use the new artifact and its returned/current references after editing.

Bounds use native PDF page-space points. Ink path elements, line endpoints and quadrilateral points use annotation-local points with a bottom-left origin. Quadrilaterals use the SDK's Z order. Ink supports move, line, quadratic, cubic and close commands. Native serialization may approximate ink curves according to PDFKit's representation; the service returns the actual reopened geometry.

Fonts resolve through installed native fonts, colors use RGBA, and all native border styles and line endings are represented. Native custom stamp appearance streams are not generated; stamp names use supported PDFKit behavior. Link destinations can refer to a document page or an absolute URL. The service creates/inspects links and never executes them.

## Native form behavior

New form widgets are created through `pdf.add_annotations` with a typed widget definition. Supported creation types are text, checkbox, radio button, choice and push button. Native flags cover read-only/required/password/multiline/comb, actual maximum length, editable combo versus list choices, multiple selection and radio behavior.

Filling selects exactly one actual field name or one returned annotation reference. A named logical field updates its native widgets together. A radio target resolves its logical group so exclusive states remain consistent. Duplicate or overlapping batch updates fail. Field maximum lengths and read-only flags are respected without adding product quotas.

Choices use actual native export values or zero-based option indices. Indices disambiguate options with duplicate export values and are serialized in ascending native order. Multiple selection is accepted only when the native field supports it. Public `PDFAnnotationKey.widgetFieldFlags`, `widgetValue` and the standard choice-index key are used; no JavaScript, XFA engine or second form registry is introduced.

Passwords in PDF security settings and form-update values are sensitive inputs for existing host redaction. Native password-form values are omitted from returned metadata while actual fill is verified through the resulting PDF in the native fixture. The artifact retains the requested form data; callers choose document encryption through the existing export settings.

Annotation flattening uses the existing `pdf.export` `burnInAnnotations` option. Annotation/flattened appearances are not secure redaction. Digital signature fields can be inspected, but cryptographic signing/verification is not implemented here.

## Source and integration

- Business implementation: `HanlinApplePDFService+Annotations.swift`.
- Shared request/result DTOs and strict nested validation: `HanlinApplePDFAnnotationContracts.swift`.
- Schemas: `HanlinAppleCapabilityCatalog+PDFAnnotations.swift`, merged into the original PDF catalog.
- The same system broker and built-in PDF tool consume this family. Root owns native UI cards, profile scope, artifact persistence and engine adapters.

## Native acceptance fixtures

`HanlinApplePDFAnnotationTests` contains actual UIKit/PDFKit fixtures:

1. Annotation creation, serialized geometry, Hebrew free text, ink, internal links, patch preservation, stale-reference rejection, simultaneous removals and unchanged original source.
2. Text-layer markup with actual native selection geometry and unchanged searchable text.
3. Real native form creation and serialized fill of text, checkbox, exclusive radio group, multiple-choice list and password field; actual password value in the PDF with metadata redaction; native read-only/length constraints.
4. Strict invalid request cases and exact catalog keys/types.

These tests are authored and awaiting integration-owner native execution. Source validation is not an execution receipt.

## Primary references

- Installed Xcode 27 `PDFAnnotation.h`, `PDFAnnotationUtilities.h`, `PDFBorder.h`, PDFSelection and NSBezierPath declarations.
- https://developer.apple.com/documentation/pdfkit/pdfannotation
- https://developer.apple.com/documentation/pdfkit/adding-widgets-to-a-pdf-document
- https://developer.apple.com/documentation/pdfkit/pdfannotationkey/widgetfieldflags
- ISO 32000-1:2008 tables 221/230/231, as referenced by Apple's public field-flags documentation: https://opensource.adobe.com/dc-acrobat-sdk-docs/standards/pdfstandards/pdf/PDF32000_2008.pdf
