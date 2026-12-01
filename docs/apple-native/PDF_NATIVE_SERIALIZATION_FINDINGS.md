# Native PDF serialization evidence and narrow correction

The original service remains the only PDF business implementation. These findings concern actual Xcode 27 / iOS 27 native diagnostic executions, not a completed application or service acceptance gate.

## Default appearance strings

The retained V8 probe used PDFKit's public font properties and `setValue(_:forAnnotationKey:)` with the documented `.defaultAppearance` string. FreeText and Widget controls with an appearance starting directly with `/Helvetica 18 Tf 0 g` reopened at 12 points, with a missing native appearance string. The raw file contains a PDF name in `/DA`, where the public API requires a string. Controls that differ only by leading PDF whitespace (` /Helvetica 18 Tf 0 g`) reopened at 18 points, and again after a second edit/write. Native string and NSString variants agreed.

The service now prefixes one lexical whitespace only when a touched text annotation's **native-generated** appearance begins with `/`. It does not reconstruct font names, parse appearance programs, alter content text, or modify unrelated annotations. This is applied after annotation edits and after form-value changes. Native tests assert exact font names and fractional sizes after add, content edit and form fill, and independently require a CoreGraphics PDF **string** rather than a PDF name in each `/DA`.

Actual V8 diagnostic evidence:

- Google: `/mnt/development/evidence/hanlin-native-agents-integration-20261201-7dd89/pdf-outline-native-fidelity-v8-ssh.log`
- Retained PDFs: the sibling `pdf-v8-artifacts` directory.
- Probe source SHA-256: `6346577251365df40259dda4330a90a8ee857197a2db2647b068c6ee8b55c71e`.

The new **service regression tests are authored, not yet run**. The V8 controls prove the native serialization behavior and workaround, not the full production path.

## Outline and internal destination work remains open

V6's original PDFKit-created GoTo fixture already serialized an invalid PDF name as the first destination-array element instead of an indirect page reference. The later page-copy output pointed to the first page, not the requested second page. That is a real dictionary error, not merely a lazy PDFKit getter.

V8 generates a valid link with public CoreGraphics destination APIs; its untouched initial PDF resolves to page index 1. After assigning an annotation name and saving through PDFKit, a new invalid `/A /D` entry appears and the native target becomes nil. The page-copy/move strategies still fail annotation fidelity. They have **not** been adopted in production, and the original failing bookmark/destination expectations remain intact.

Further diagnostics must start with a valid, untouched source link and preserve its dictionary identities, metadata, security, forms, text and visual output. A flattened replacement, damaged action, or passing comparison against an already damaged fixture is not an acceptable bookmark implementation.

## Primary API references

- Apple PDFAnnotationKey.defaultAppearance: https://developer.apple.com/documentation/pdfkit/pdfannotationkey/defaultappearance
- Apple PDFAnnotation.setValue: https://developer.apple.com/documentation/pdfkit/pdfannotation/setvalue(_:forannotationkey:)
- Apple CGContext.setDestination: https://developer.apple.com/documentation/coregraphics/cgcontext/setdestination(_:for:)
- Apple CGContext.addDestination: https://developer.apple.com/documentation/coregraphics/cgcontext/adddestination(_:at:)


## Native getter mutation — iOS27 diagnostic V9

The retained pdf-outline-native-fidelity-v9-ssh.log isolates a second SDK behavior:
serializing a CoreGraphics-created internal link preserves its destination after
no read, page enumeration, annotation enumeration, destination access, name
assignment, or native file write. Reading PDFAnnotation.action before the write
creates an invalid effective GoTo action; the original /Dest can still be present,
so checking that raw field alone is insufficient.

The shared annotation descriptor now reads the documented url and destination
properties directly. It never materializes action while preparing mutation
results on a document that will be serialized. The new regression constructs an
actual CoreGraphics named link, invokes the descriptor on the same document that
is saved, and performs two public annotation edits. Its verification reads both
the destination and effective GoTo action only on an independent document that is
never saved. The native regression has been authored; it has not yet run.

This correction does not enable the outline-copy fallback. V10 isolates pass-one
inspection from the document used by pass two and retains all metadata, annotation
identity, links, forms, rendering, security, permissions and catalog checks. V9
still showed fidelity differences, so no full outline acceptance is claimed.
