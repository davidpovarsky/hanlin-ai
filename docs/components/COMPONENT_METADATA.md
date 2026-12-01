# Shared component metadata

HanlinPresentationKit contains immutable metadata describing a semantic component at an exact original protocol/catalog/type. It reuses PresentationReference, PresentationValue, HanlinPlatformContracts.HanlinValueSchema and the existing ComponentCatalogRegistry.

The metadata is descriptive. Constructing, decoding or registering it does not install a renderer or catalog, resolve a binding, update message state, dispatch a tool, authorize an effect or grant a provider additional structured-output capabilities.

## Package and adoption boundary

HanlinPresentationKit requires the existing HanlinPlatformContracts product from HanlinPlatform. The coordinating integration owner adds that canonical target dependency. No new package, pin or HanlinComponentCore target is required. This source unit does not edit the manifest or supply a replacement package/test harness.

The optional native component renderer target remains separate. It must use the original HanlinTypography and HanlinControlMetrics and retain the original runtime and Host authority. Esuiss source/pin, platform availability, licenses and native admission are separately coordinated. Tint does not replace static upstream theme tokens.

This unit leaves the active OpenUI original/torah constructors, A2UI Basic/Media catalogs, model instructions, producer tools, renderer dispatch and generation/state machinery unchanged. It provides no new model-visible registration.

## Public data model

| Type | Responsibility |
| --- | --- |
| HanlinComponentDefinition | Semantic PresentationReference, original mapping, usage, resolved data schema/examples, binding/action/child metadata and renderer requirements |
| HanlinComponentProtocolMapping | Exact catalog PresentationReference, original type name and OpenUI or actual A2UI wire version |
| HanlinComponentBindingDefinition | Original property key, read-only/read-write declaration and optional original form-identity property |
| HanlinComponentActionDefinition | Original action property and descriptive activate/submit/dismiss intent |
| HanlinComponentChildSlotDefinition | Original property key and single/list shape |
| HanlinComponentAccessibilityRequirements | Declared label/value source and Dynamic Type, RTL, Reduce Motion/Transparency obligations |
| HanlinComponentRequirements | Intended deployment/render targets, width/hit-target/scroll obligations and existing Host capability keys |

Every value is Codable, Hashable and Sendable. Public initializers create values; they do not execute validation or runtime effects. validateMetadata() checks a definition, and ComponentCatalogDescriptor.validateComponentDefinitions() checks its catalog context. The catalog decoder, encoder and existing registry registration call the latter.

A semantic reference can be shared by multiple protocol mappings without changing their wire schemas. It is not an instance, surface, message, conversation, data-path or permission identity. A2UI's version string, such as "1.0", is distinct from the integer PresentationReference.version.

The responseContent usage is eligibility metadata. Original Host/catalog/runtime admission is still required. hostOnly marks UI such as composer or activity composites that must remain under Host control. Neither usage can create activity, reveal private reasoning or convert model output into authority.

## Example: original OpenUI Input

This value is a documentation example. Do not append it to a live historical v1 catalog or install it automatically.

```swift
import HanlinPresentationKit

let input = HanlinComponentDefinition(
    reference: .init("hanlin.component.text-input", version: 1),
    mapping: .init(
        format: .openUI,
        catalog: .init("openui.original", version: 1),
        typeName: "Input"
    ),
    usage: .responseContent,
    resolvedPropertySchema: .object(
        properties: [
            "name": .string(minLength: nil, maxLength: nil, pattern: nil),
            "value": .string(minLength: nil, maxLength: nil, pattern: nil)
        ],
        required: [],
        additionalProperties: true
    ),
    exampleProperties: ["name": .string("query"), "value": .string("")],
    bindings: [
        .init(property: "value", access: .readWrite, fieldIdentityProperty: "name")
    ],
    requirements: .init(
        platforms: [.iOS],
        renderTargets: [.swiftui],
        width: .containerWidth,
        accessibility: .init(
            labelSource: .hostProvided,
            valueProperty: "value",
            requiredBehaviors: [.dynamicType, .rightToLeft, .reduceMotion, .reduceTransparency]
        )
    )
)
```

The schema describes a partial projection of resolved JSON data. It deliberately does not reproduce the complete original raw Input schema. Example values are never applied as defaults. Input.name identifies a form field; the original FormControl or Host supplies its accessible label.

The stated platform and accessibility requirements are obligations, not evidence of native conformance or React/macOS parity. Package minimums and actual renderer availability remain authoritative. A native integration can use Double(HanlinControlMetrics.minimumHitTarget) for its declared hit-target requirement rather than replacing the original token system.

## Keep the protocol distinctions

Original A2UI source is pinned at 3ed9601862ecc78027e20ac80ad8b1b98a5d9079. Its Basic v1.0 catalog URI is:

`https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json`

| Semantic component | OpenUI mapping | A2UI Basic mapping |
| --- | --- | --- |
| Text input | Input, original name/value fields; label from FormControl/Host | TextField, original label/value; no synthetic OpenUI name field |
| Button | Button.label and original opaque action expression | Button.child content and original action; explicit accessibility label still takes precedence |
| Card | Card.children list | Card.child single slot |

For a Basic TextField, use format .a2UI(version: "1.0"), the actual Basic URI, typeName "TextField", the original value binding and label property. Do not infer raw schema requiredness from the SwiftUI renderer's fallback values.

OpenUI native edits/actions continue through OpenUINativeActions.setValue/performAction. The evaluator, original schema, input generation/edit sequence/ack, commit barrier and state owner remain intact. The custom native hook is a leaf hook; child-slot metadata does not add a recursive child renderer. Strict localPreview keeps its existing trusted boundary.

A2UI adapters continue through Node.dataBinding(for:), child(for:), children(for:) and action(for:userActivation:). Keep the original path-versus-literal identity and @MainActor setter; a literal must not be made writable. A real user gesture supplies activation, and original disabled/validation/Host policy still applies. Do not use the deprecated action(for:) overload for a new adapter.

At the bound original source, unprefixed BasicCatalogComponents entries alias V09 APIs. The actual v1.0 schema authority is BasicCatalog.makeCatalog(version: .v10) and its explicit v10 APIs. Metadata cannot replace those schemas.

## Validation responsibilities

HanlinValueSchema.validateDefinition() checks its own shape and bounds. Its encoding is Hanlin's value-schema format; it is not JSON Schema and does not validate OpenUI Lang or A2UI wire payloads.

The existing HanlinJSONSchemaDocument carries an original JSON Schema document and verifies its root/dialect/hash container. It does not evaluate arbitrary props. No second schema interpreter or speculative duplicate schema document is added here.

Metadata validation checks:

- Nonblank semantic/catalog/type references, positive metadata reference versions and a nonblank declared A2UI wire version.
- An object-shaped resolved data schema using the original schema-definition validation.
- Unique binding/action/child keys and valid declared-property references for bindings and optional field identities.
- Actions and child slots are mutually disjoint and both are disjoint from data properties. Bindings necessarily point into data properties.
- Accessibility label/value references identify declared properties or slots.
- Explicit nonempty platform/target requirements, finite positive optional hit-target dimension and nonblank existing capability names.
- Example keys follow the data projection's additional-properties rule, and values can be encoded by the existing PresentationValue encoder.
- Each catalog mapping names its exact containing catalog/version, appears in componentNames, stays within declared render targets and is unique within the descriptor.

No property value is interpreted against the descriptive schema. In particular, metadata does not validate data-path access, invoke an action, run a regular expression, traverse a component graph or normalize an unknown name into a different type/version. Actual protocol validation, media policy, IDs, topology, limits, state lifetime and execution permissions stay with the original engines.

The original A2UI Session/Ingress/Surface currently admit the original Basic and Media catalogs. A new semantic descriptor cannot extend that set. Any future catalog requires coherent original implementation/schema/producer/profile/Host integration before model advertisement. requiredHostCapabilities contains existing capability keys and never expands ProfileResolver's Host/profile intersection.

## Historical Codable and registry behavior

ComponentCatalogDescriptor adds a trailing defaulted componentDefinitions argument. Explicit Codable implementation preserves old storage:

- Missing componentDefinitions decodes as [].
- Present null, a non-array value or malformed definitions are rejected.
- Empty componentDefinitions is omitted on encode.
- The original fields keep their original decoding and value semantics.
- Empty metadata adds no new semantic restrictions to historical references/names.
- Metadata participates in Hashable/equality. Exact duplicate registration remains valid; a different descriptor at the same reference is rejected by the original duplicateRegistration path.

A default initializer argument alone would not make old JSON decodable; do not revert the explicit decoder to synthesized behavior without preserving these rules.

Do not enrich historical snapshots or mutate active v1 constructors. Publish later metadata-bearing catalog definitions through a coordinated immutable version, preserving existing snapshots. A semantic meaning/binding/action change needs a new semantic version and coordination of any affected protocol catalog. A v2 registration does not upgrade a stored v1 message.

## Acceptance

HanlinComponentDefinitionTests uses normal import HanlinPresentationKit. Literal pre-metadata descriptor and nested profile fixtures are bound to the original PresentationScopeTests.host() values at source 5d313cd7fc64945125ab684bf24a61a76d0db36b. They are not generated by the candidate encoder.

The focused tests exercise real decoding/encoding, original registry conflict behavior, v1/v2 preservation, original schema-definition error propagation, metadata cross-references, capability intersection, typed example values and actual protocol field/slot distinctions. The original eight PresentationScopeTests bodies and assertions remain unchanged.

Source preparation and a syntax-only check do not establish module compilation, test execution, native rendering or task completion. The canonical target edge/shared API coordination and PRO-03's admitted original test run are prerequisites for acceptance. Native component adoption additionally requires actual iPhone/iPad, EN/HE RTL, keyboard/scroll, accessibility, motion, performance and physical-device evidence as applicable.
