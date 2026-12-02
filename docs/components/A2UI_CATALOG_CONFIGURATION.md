# A2UI catalog configuration candidate

This additive source candidate starts at Hanlin commit
`5d313cd7fc64945125ab684bf24a61a76d0db36b` and uses the already pinned original
A2UI revision `3ed9601862ecc78027e20ac80ad8b1b98a5d9079`.

**No production custom catalog is registered or advertised by this change.**
Shared producer preparation and the exact package/test graph remain coordinated
with PRO-02 and PRO-03. Source syntax checks are not native compilation or runtime
acceptance.

## Installed implementations, one immutable configuration

`HanlinA2UICatalogExtension` accepts an exact
`PresentationReference`, an opaque versioned wire catalog ID, and original
`ComponentImplementation` values. The same values produce the original
processor's schemas and the native `Surface` builders. There is no independent
model-authored schema input, arbitrary `AnyCatalog` input, executable function
parameter, theme, factory, listener, replacement renderer, or additional registry.

Catalog IDs and references must be nonempty exact identifiers; versions must be
positive. Basic and Hanlin Media catalog IDs are reserved. Duplicate catalog IDs,
exact references, and component types are rejected before upstream dictionary
construction. Custom types cannot shadow either standard catalog or another
extension. The original renderer's exact reserved `Placeholder` type is also
rejected. No prefix-based exclusion or catalog URL fetching is performed.

Original A2UI `Catalog` adds its renderer-only `@index` function to a v1
catalog. That is the only function in custom catalogs constructed here. Erasure
preserves those exact original schemas/functions. Basic and Media keep their
original functions and deliberate component overlap. Catalog registration conveys
no Host, tool, RPC, navigation, or interaction permission.

The validated configuration enters the original:

- ingress framing and catalog admission;
- `HanlinA2UISession` processor and complete-graph validation;
- retired-surface `HanlinA2UIFrameLifetime` policy;
- result owner/store, including replacement generations;
- native `HanlinA2UIResultView` and upstream `Surface`;
- complete-batch scratch validation and public consumer binding.

There is still one original processor per result and one original transient result
store per consumer. No persisted schema or conversation ownership changes.

## Default and source compatibility

The original `inspect(_:)`, Session initializer, result registration methods,
public consumer initializers, and `validateCompleteParts(_:)` remain actual
declarations, including named function references. They forward to `.standard`;
new overloads require the configuration argument.

`.standard` preserves Basic v1 and Hanlin Media schema admission. Native iOS
continues to use the original gated Basic and Media implementations. Other
platforms continue to use the original Basic renderer only; this change does not
claim new non-iOS Media support. The original locale, layout direction, Dynamic
Type and accessibility environment flow through the existing views.

The portable Foundation-only ingress API remains available without SwiftUI.
The typed configuration overload is compiled only where its original SwiftUI
component implementation type is available.

## Binding and historical ownership

The public application consumer adds:

```swift
public func bindCatalogs(
    _ catalogs: HanlinA2UICatalogConfiguration, forRun runID: UUID
) throws
```

Call it once before the first live or replayed structured part in that original
run. Binding is host preparation only; it creates no content, model run, Host
operation or interaction. Bound but unused runs consume the existing bounded run
reservation. The first legacy structured part, including a text part, freezes
`.standard`. A later or repeated binding fails instead of broadening admission.
Successful producer completion can precede buffered delivery; binding is still
allowed before that delivery when the run has not been retired.

Replacement of an existing tool result carries its immutable configuration to the
successor generation. It does not add a replacement API that changes catalogs.
Original generation, surface membership, run completion, replay sealing, cancel,
invalidation, bounds and finite diagnostic rules remain in force.

A host must resolve historical catalogs from the exact original run's pinned
profile snapshot and installed versioned implementation mapping. Bind that
snapshot before replay. The consumer never looks up a current picker/default or
infers installed implementations from `record.model` or wire catalog IDs.
Unknown or unavailable historical mappings must fail closed at the owner boundary.
This candidate does not implement that app-owned mapping or producer preparation.

## Capability and complete-response APIs

```swift
@MainActor
public func rendererCapabilitiesJSON(
    includeInlineCatalogs: Bool = false
) throws -> Data

@MainActor
public static func validateCompleteParts(
    _ parts: [HanlinChatStructuredPart],
    catalogs: HanlinA2UICatalogConfiguration
) throws
```

Capability JSON comes from the original `MessageProcessor.getRendererCapabilities`
using a disposable original Session. It creates no payload surface, native Host,
listener, network load, tool invocation or global advertisement. Both successful
return and failure close the processor.

Complete-response validation uses the same configuration in the existing framing,
scratch processor, topology and disposal path. Unsupported catalogs are rejected;
there is no retry under a broader/default configuration. Pass a closure capturing
the same frozen configuration to the original native structured-response callback.
The existing standard callback remains source-compatible.

PRO-02 separately owns prepared run/profile binding, original prompt/model guidance
and the authenticated per-call `present_a2ui` validator injection. PRO-03 owns
package/project membership, dependency pins, coherent source publication and native
runner admission. These APIs do not make that producer work complete.

## Focused acceptance

The original validator and public-consumer tests are retained. The existing private
public-consumer fixture gains only optional literal frames; its no-argument path
still loads the same `A2UIFixtures/form.jsonl` bytes and uses the same original
engine, Host, Session, transport and persistence.

New cases exercise actual constructors, the original processor and native builder
lookup, two-way native text-field binding, exact installed schemas/capability JSON,
standard isolation, original ingress/lifetime bounds, replacement configuration,
scratch disposal/no-listener policy, and public live/replay and run-binding limits.
The custom fixture schema is a test-only original `ComponentImplementation`;
it is never registered with production model instructions.

**Native/typecheck: NOT_RUN in this source unit.** The focused native request must
include the original affected tests and new catalog cases in the actual app test
target. Calling original `Surface.render` and a native control's binding in a
test is not a claim of a mounted screen, screenshot, physical keyboard, Hebrew
layout, Dynamic Type or device acceptance. Those runtime claims require the
original native graph and concrete execution evidence.
