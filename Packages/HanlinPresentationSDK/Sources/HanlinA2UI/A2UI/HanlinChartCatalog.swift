#if canImport(SwiftUI) && canImport(Charts)
import A2UICore
import A2UIJSON
import A2UISwiftUI
import HanlinPresentationKit
import SwiftUI

/// Explicit admission for the one shared native chart. This extension leaves
/// the published rich/v1, media/v1 and official Basic catalog snapshots intact.
public enum HanlinChartCatalog {
    public static let catalogID = "https://hanlin.ai/a2ui/catalogs/charts/v1"
    public static let reference = PresentationReference("hanlin.a2ui.charts", version: 1)

    public static let modelGuidance = """
    Use DataChart only when https://hanlin.ai/a2ui/catalogs/charts/v1 is installed.
    kind is bar, line, area, horizontalBar, pie or scatter. Supply points with stable id and seriesID, source-supplied seriesLabel and label, and actual numeric value (y for scatter) and x for scatter. Never replace missing data with zero or invent point identities from display labels.
    Points retain their original array positions through local filtering and selection. Update the original component with updateComponents; numeric values and display labels can use original @path bindings. Unknown or nonnumeric bound values remain unavailable, not coerced numbers or encoded JSON.
    selectedId is optional and must be an original @path binding whose current value is a string or null. Initialize it to null for no selection. Without it, chart selection stays local. An optional onSelect uses the original Action schema and requires selectedId; its context may bind to that selected ID. Selecting or clearing explicitly can invoke that declared action through the original host broker. Rendering, data updates, filtering and replay never grant or invoke tool authority.
    Keep the same installed catalog configuration for capabilities, run binding, complete-part validation and replay. Do not advertise this catalog merely because its view exists.
    """

    @MainActor
    public static func makeExtension() throws -> HanlinA2UICatalogExtension {
        let api = try AnyComponentAPI(name: "DataChart", schema: .init(
            instance: schema, remoteSchemas: A2UICommonSchema.allSchemas))
        let implementation = ComponentImplementation(api: api) { node in
            // Original Node identity changes retire the old leaf's mount state;
            // data updates on the same Node retain native chart/filter identity.
            HanlinA2UIDataChart(node: node).id(node.identity)
        }
        return try HanlinA2UICatalogExtension(
            reference: reference, catalogID: catalogID, components: [implementation])
    }

    private static let boundString = """
    {"allOf":[
      {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
      {"anyOf":[
        {"type":"string"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/FunctionCall"}
      ]}
    ]}
    """

    private static let optionalNumber = """
    {"anyOf":[
      {"allOf":[
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
        {"anyOf":[
          {"type":"number"},
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"},
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/FunctionCall"}
        ]}
      ]},
      {"type":"null"}
    ]}
    """

    private static let schema = """
    {
      "type":"object",
      "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
      "properties":{
        "component":{"const":"DataChart"},
        "kind":{"type":"string","enum":["bar","line","area","horizontalBar","pie","scatter"]},
        "points":{"type":"array","items":{
          "type":"object",
          "properties":{
            "id":{"type":"string","minLength":1,"maxLength":128},
            "seriesID":{"type":"string","minLength":1,"maxLength":128},
            "seriesLabel":\(boundString),
            "label":\(boundString),
            "value":\(optionalNumber),
            "x":\(optionalNumber)
          },
          "required":["id","seriesID","seriesLabel","label"],
          "additionalProperties":false
        }},
        "title":\(boundString),
        "height":{"type":"number","exclusiveMinimum":0},
        "isDonut":{"type":"boolean"},
        "selectedId":{"allOf":[
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"}
        ]},
        "onSelect":{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/Action"}
      },
      "required":["component","kind","points"],
      "dependentRequired":{"onSelect":["selectedId"]},
      "unevaluatedProperties":false
    }
    """
}
#endif
