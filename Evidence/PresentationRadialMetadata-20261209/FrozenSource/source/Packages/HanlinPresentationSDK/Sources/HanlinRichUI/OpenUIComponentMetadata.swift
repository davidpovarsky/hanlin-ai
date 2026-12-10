import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinPresentationKit

/// An on-demand description of the original bundled renderer. This value does
/// not register a catalog, change persisted profiles, validate wire programs,
/// install an implementation or grant permission to execute an action.
public struct OpenUIComponentMetadata: Encodable, Hashable, Sendable {
    public let schemaVersion: Int
    public let catalog: PresentationReference
    public let sourcePackages: [String: String]
    public let resourceSHA256: [String: String]
    public let definitions: [HanlinComponentDefinition]
    /// These option nodes are rendered through their original parent controls,
    /// not as standalone cards. Context only; the original protocol admits topology.
    public let childOnlyComponentNames: [String]
    /// A missing definition is explicit; a catalog name alone is not a claim
    /// that its metadata or every renderer variant has been reviewed.
    public let unavailableComponentNames: [String]

    public func definition(named typeName: String) -> HanlinComponentDefinition? {
        definitions.first { $0.mapping.typeName == typeName }
    }
}

/// Only immutable bundled descriptions are cached. This is not a form or
/// conversation store. Unknown catalog references cannot grow the cache.
actor OpenUIComponentMetadataBundleCache {
    static let shared = OpenUIComponentMetadataBundleCache()
    private var requests: [PresentationReference: Task<OpenUIComponentMetadata?, any Error>] = [:]

    func metadata(for reference: PresentationReference) async throws -> OpenUIComponentMetadata? {
        guard reference == .init("openui.original", version: 1)
                || reference == .init("hanlin.torah", version: 1) else { return nil }
        if let request = requests[reference] { return try await request.value }
        // Resource reads and SHA-256 of the bundled interpreter must not block
        // the main actor when a native catalogue detail first appears.
        let request = Task.detached(priority: .utility) {
            guard let directory = OpenUICatalogs.resourceDirectory else { throw CocoaError(.fileNoSuchFile) }
            return try OpenUIComponentMetadataSource.load(catalog: reference, resourceDirectory: directory)
        }
        requests[reference] = request
        do { return try await request.value }
        catch {
            requests[reference] = nil
            throw error
        }
    }
}

/// These descriptions follow the original wire property names after binding
/// resolution. Runtime-only currentValue/validationError projections are not a
/// second public schema. The original parser, form store and action planner
/// remain authoritative, including rules, aggregate values and child topology.
enum OpenUIComponentMetadataSource {
    private struct Manifest: Decodable {
        struct Catalog: Decodable {
            let id: String
            let version: Int
            let components: [String]
        }
        let original: Catalog
        let torah: Catalog
        let native: [String]
        let packages: [String: String]
    }

    // Each entry is one authenticated original build, never independent file
    // allowlists. Successors retain the same component schemas and prompts.
    // Older bundled consumers remain valid.
    private static let reviewedResourceTuples: [[String: String]] = [
        [
            "catalog-manifest.json": "96e45bc8bbcef66e46acaf96afc516545001cca4250d5f3d2c06b1ea5ab92b5d",
            "original-prompt.txt": "8cf6090c981376a29530f10cc27c6d53173887bccb2320b384ec8b48841be678",
            "torah-prompt.txt": "f3bfca8a3b749d706860574eafdf5eb967b72d012078d98d33fb71937ba96781",
            "bridge.js": "0648b7da23b307d60a6c8e7d4836af0ca732dd9c37264bc9f7939eafe33ea59f"
        ],
        [
            "catalog-manifest.json": "702df002d69ae1bdae1d2f96df6a49dcfc7ac14bec500d8cba5e4346e7bf5156",
            "original-prompt.txt": "8cf6090c981376a29530f10cc27c6d53173887bccb2320b384ec8b48841be678",
            "torah-prompt.txt": "f3bfca8a3b749d706860574eafdf5eb967b72d012078d98d33fb71937ba96781",
            "bridge.js": "af79240479c3af2d89027f542df77b0a3926dbff78f64613558fd3cff2979073"
        ],
        [
            "catalog-manifest.json": "f06fdf5ce0e873fe092272bd0fd10e97f4638d236b49966c8a326ec863b89b30",
            "original-prompt.txt": "8cf6090c981376a29530f10cc27c6d53173887bccb2320b384ec8b48841be678",
            "torah-prompt.txt": "f3bfca8a3b749d706860574eafdf5eb967b72d012078d98d33fb71937ba96781",
            "bridge.js": "f1bc06127ba28fca8d9800a70635b0edc0716ad62b1f9786849818d3d1cdb4c9"
        ],
        [
            "catalog-manifest.json": "5885a97a3f91d88b9b5047b5662f1108103597885ab10ea9475f6f7b1033940c",
            "original-prompt.txt": "8cf6090c981376a29530f10cc27c6d53173887bccb2320b384ec8b48841be678",
            "torah-prompt.txt": "f3bfca8a3b749d706860574eafdf5eb967b72d012078d98d33fb71937ba96781",
            "bridge.js": "9622f65f3a02e63780fd8bf17758a194d12d1ac33d94cce5005f4fda7f413510"
        ]
    ]

    /// The manifest, selected catalog's prompt and interpreter must come from
    /// the same reviewed build. Incomplete or mixed receipts are unavailable.
    static func isReviewedResourceTuple(_ hashes: [String: String]) -> Bool {
        guard hashes.count == 3, hashes["catalog-manifest.json"] != nil,
              hashes["bridge.js"] != nil,
              hashes["original-prompt.txt"] != nil || hashes["torah-prompt.txt"] != nil else {
            return false
        }
        return reviewedResourceTuples.contains { tuple in
            hashes.allSatisfy { tuple[$0.key] == $0.value }
        }
    }

    static func load(
        catalog reference: PresentationReference, resourceDirectory: URL
    ) throws -> OpenUIComponentMetadata? {
        let manifestData = try Data(contentsOf: resourceDirectory.appending(path: "catalog-manifest.json"))
        let manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        let catalog: Manifest.Catalog
        let prompt: String
        if reference == .init(manifest.original.id, version: manifest.original.version) {
            catalog = manifest.original
            prompt = "original-prompt.txt"
        } else if reference == .init(manifest.torah.id, version: manifest.torah.version) {
            catalog = manifest.torah
            prompt = "torah-prompt.txt"
        } else {
            return nil
        }

        // A future asset or catalog version needs its own reviewed mapping.
        // Never attach these descriptions to a different bundled interpreter.
        var hashes = ["catalog-manifest.json": digest(manifestData)]
        for resource in [prompt, "bridge.js"] {
            hashes[resource] = digest(try Data(contentsOf: resourceDirectory.appending(path: resource)))
        }
        guard isReviewedResourceTuple(hashes) else { return nil }

        let available = Set(catalog.components).intersection(manifest.native)
        let definitions = definitions(catalog: reference).filter { available.contains($0.mapping.typeName) }
        for definition in definitions { try definition.validateMetadata() }
        return .init(
            schemaVersion: 1, catalog: reference,
            sourcePackages: manifest.packages, resourceSHA256: hashes,
            definitions: definitions,
            childOnlyComponentNames: ["CheckBoxItem", "Col", "RadioItem", "SelectItem", "Series", "SwitchItem", "TabItem"]
                .filter { name in definitions.contains { $0.mapping.typeName == name } }.sorted(),
            unavailableComponentNames: catalog.components.filter { name in
                !definitions.contains { $0.mapping.typeName == name }
            }.sorted()
        )
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static let string: HanlinValueSchema = .string(minLength: nil, maxLength: nil, pattern: nil)
    private static let number: HanlinValueSchema = .number(minimum: nil, maximum: nil)
    private static let rules: HanlinValueSchema = .object(
        properties: [
            "required": .boolean, "email": .boolean, "url": .boolean, "numeric": .boolean,
            "min": number, "max": number, "minLength": number, "maxLength": number,
            "pattern": string
        ], required: [], additionalProperties: false
    )

    private static func optional(_ schema: HanlinValueSchema) -> HanlinValueSchema {
        .oneOf([schema, .null])
    }

    private static func values(_ strings: [String]) -> HanlinValueSchema {
        .enumeration(strings.map(HanlinValue.string))
    }

    private static func array(_ schema: HanlinValueSchema) -> HanlinValueSchema {
        .array(items: schema, minItems: nil, maxItems: nil)
    }

    private static func definitions(catalog: PresentationReference) -> [HanlinComponentDefinition] {
        let fieldBinding = HanlinComponentBindingDefinition(
            property: "value", access: .readWrite, fieldIdentityProperty: "name"
        )
        let textValue = optional(string)
        let numericValues = optional(array(number))
        // HanlinValueSchema can describe the aggregate object shape, but does
        // not have typed additionalProperties. The original Boolean-group
        // schema still owns each declared key's Boolean value and defaults.
        let aggregate = optional(HanlinValueSchema.object(
            properties: [:], required: [], additionalProperties: true
        ))
        let commonField: [String: HanlinValueSchema] = [
            "name": string, "rules": optional(rules), "value": textValue
        ]

        func fieldProperties(_ extras: [String: HanlinValueSchema]) -> [String: HanlinValueSchema] {
            commonField.merging(extras) { _, new in new }
        }

        func definition(
            _ name: String, semanticID: String,
            properties: [String: HanlinValueSchema],
            required: Set<String> = [],
            examples: [String: PresentationValue] = [:],
            bindings: [HanlinComponentBindingDefinition] = [],
            actions: [HanlinComponentActionDefinition] = [],
            children: [HanlinComponentChildSlotDefinition] = [],
            label: HanlinComponentAccessibilityRequirements.LabelSource = .hostProvided,
            value: String? = nil, interactive: Bool = false
        ) -> HanlinComponentDefinition {
            .init(
                reference: .init(semanticID, version: 1),
                mapping: .init(format: .openUI, catalog: catalog, typeName: name),
                usage: .responseContent,
                resolvedPropertySchema: .object(
                    properties: properties, required: required, additionalProperties: false
                ),
                exampleProperties: examples, bindings: bindings, actions: actions, childSlots: children,
                requirements: .init(
                    platforms: [.iOS, .macOS], renderTargets: [.swiftui, .react],
                    width: .containerWidth,
                    minimumHitTargetPoints: interactive ? 44 : nil,
                    accessibility: .init(
                        labelSource: label, valueProperty: value,
                        requiredBehaviors: [.dynamicType, .rightToLeft, .reduceMotion, .reduceTransparency]
                    )
                )
            )
        }

        return [
            // Original 0.18.9 radial data uses two arrays, without child nodes.
            // Legend and data visibility remain local to the renderer.
            definition("RadialChart", semanticID: "hanlin.component.radial-chart",
                properties: ["labels": array(string), "values": array(number)],
                required: ["labels", "values"],
                examples: ["labels": .array([.string("First"), .string("Second"), .string("Third")]),
                    "values": .array([.number(25), .number(50), .number(0)])],
                interactive: true),
            // Original 0.18.9 chart data uses a child-only Series list.
            // Legend choices and data fallback remain local to the renderer.
            definition("RadarChart", semanticID: "hanlin.component.radar-chart",
                properties: ["labels": array(string)], required: ["labels"],
                examples: ["labels": .array([.string("First"), .string("Second"), .string("Third")])],
                children: [.init(property: "series", cardinality: .list)],
                interactive: true),
            definition("Series", semanticID: "hanlin.component.chart-series",
                properties: ["category": string, "values": array(number)],
                required: ["category", "values"],
                examples: ["category": .string("Example"),
                    "values": .array([.number(10), .number(0), .number(5)])],
                label: .property("category")),
            // Original react-ui 0.18.9 owns column topology and cell contents.
            // Paging/search/sort are renderer-local; Col.type is a display hint.
            definition("Table", semanticID: "hanlin.component.table",
                properties: [:], children: [.init(property: "columns", cardinality: .list)],
                interactive: true),
            definition("Col", semanticID: "hanlin.component.table-column",
                properties: ["label": string, "data": .any,
                    "type": optional(values(["string", "number", "action"]))],
                required: ["label", "data"],
                examples: ["label": .string("Example"),
                    "data": .array([.string("First"), .string("Second")])],
                label: .property("label")),
            // Original react-ui 0.18.9 owns the item/content schemas and
            // selection lifecycle. A TabItem value is identity, not a $binding.
            definition("Tabs", semanticID: "hanlin.component.tabs",
                properties: [:], children: [.init(property: "items", cardinality: .list)],
                interactive: true),
            definition("TabItem", semanticID: "hanlin.component.tab-item",
                properties: ["value": string, "trigger": string], required: ["value", "trigger"],
                examples: ["value": .string("first"), "trigger": .string("First")],
                children: [.init(property: "content", cardinality: .list)],
                label: .property("trigger")),
            definition("Input", semanticID: "hanlin.component.text-input",
                properties: fieldProperties([
                    "placeholder": optional(string),
                    "type": optional(values(["text", "email", "password", "number", "url"]))
                ]), required: ["name"], examples: ["name": .string("query"), "value": .string("")],
                bindings: [fieldBinding], value: "value", interactive: true),
            definition("TextArea", semanticID: "hanlin.component.text-area",
                properties: fieldProperties(["placeholder": optional(string), "rows": optional(number)]),
                required: ["name"], examples: ["name": .string("notes"), "rows": .number(3)],
                bindings: [fieldBinding], value: "value", interactive: true),
            definition("Select", semanticID: "hanlin.component.select",
                properties: fieldProperties([
                    "placeholder": optional(string),
                    "size": optional(values(["small", "medium", "large"]))
                ]), required: ["name"], examples: ["name": .string("choice")],
                bindings: [fieldBinding], children: [.init(property: "items", cardinality: .list)],
                label: .property("name"), value: "value", interactive: true),
            definition("SelectItem", semanticID: "hanlin.component.select-item",
                properties: ["value": string, "label": string], required: ["value", "label"],
                examples: ["value": .string("first"), "label": .string("First")],
                label: .property("label")),
            definition("Slider", semanticID: "hanlin.component.slider",
                properties: fieldProperties([
                    "variant": values(["continuous", "discrete"]), "min": number, "max": number,
                    "step": optional(number), "defaultValue": numericValues,
                    "label": optional(string), "value": numericValues
                ]), required: ["name", "variant", "min", "max"],
                examples: ["name": .string("level"), "variant": .string("discrete"),
                    "min": .number(0), "max": .number(100), "step": .number(10),
                    "label": .string("Value"), "value": .array([.number(40)])],
                bindings: [fieldBinding], value: "value", interactive: true),
            definition("Button", semanticID: "hanlin.component.button",
                properties: [
                    "label": string, "variant": optional(values(["primary", "secondary", "tertiary"])),
                    "type": optional(values(["normal", "destructive"])),
                    "size": optional(values(["extra-small", "small", "medium", "large"]))
                ], required: ["label"], examples: ["label": .string("Continue")],
                actions: [.init(property: "action", intent: .activate)],
                label: .property("label"), interactive: true),
            definition("Buttons", semanticID: "hanlin.component.buttons",
                properties: ["direction": optional(values(["row", "column"]))],
                children: [.init(property: "buttons", cardinality: .list)], label: .notApplicable),
            definition("Form", semanticID: "hanlin.component.form",
                properties: ["name": string], required: ["name"],
                examples: ["name": .string("example")],
                children: [.init(property: "buttons", cardinality: .single),
                    .init(property: "fields", cardinality: .list)]),
            definition("FormControl", semanticID: "hanlin.component.form-control",
                properties: ["label": string, "hint": optional(string)], required: ["label"],
                examples: ["label": .string("Name")],
                children: [.init(property: "input", cardinality: .single)], label: .property("label")),
            definition("Label", semanticID: "hanlin.component.label",
                properties: ["text": string], required: ["text"],
                examples: ["text": .string("Name")], label: .property("text")),
            definition("CheckBoxGroup", semanticID: "hanlin.component.checkbox-group",
                properties: fieldProperties(["value": aggregate]), required: ["name"],
                examples: ["name": .string("choices"), "value": .object(["first": .bool(true)])],
                bindings: [fieldBinding], children: [.init(property: "items", cardinality: .list)],
                value: "value", interactive: true),
            definition("CheckBoxItem", semanticID: "hanlin.component.checkbox-item",
                properties: ["label": string, "description": string, "name": string,
                    "defaultChecked": optional(.boolean)],
                required: ["label", "description", "name"],
                examples: ["label": .string("First"), "description": .string("Example"),
                    "name": .string("first"), "defaultChecked": .bool(true)],
                label: .property("label")),
            definition("SwitchGroup", semanticID: "hanlin.component.switch-group",
                properties: ["name": string, "variant": optional(values(["clear", "card", "sunk"])),
                    "value": aggregate], required: ["name"], examples: ["name": .string("switches")],
                bindings: [fieldBinding], children: [.init(property: "items", cardinality: .list)],
                value: "value", interactive: true),
            definition("SwitchItem", semanticID: "hanlin.component.switch-item",
                properties: ["label": optional(string), "description": optional(string),
                    "name": string, "defaultChecked": optional(.boolean)],
                required: ["name"], examples: ["name": .string("first"), "label": .string("First")],
                label: .property("name")),
            definition("RadioGroup", semanticID: "hanlin.component.radio-group",
                properties: fieldProperties(["defaultValue": optional(string)]), required: ["name"],
                examples: ["name": .string("choice")],
                bindings: [fieldBinding], children: [.init(property: "items", cardinality: .list)],
                label: .property("name"), value: "value", interactive: true),
            definition("RadioItem", semanticID: "hanlin.component.radio-item",
                properties: ["label": string, "description": string, "value": string],
                required: ["label", "description", "value"],
                examples: ["label": .string("First"), "description": .string("Example"),
                    "value": .string("first")], label: .property("label"))
        ]
    }
}
