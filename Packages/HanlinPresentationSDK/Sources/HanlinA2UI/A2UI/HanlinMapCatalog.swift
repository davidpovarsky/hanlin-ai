#if canImport(SwiftUI) && canImport(MapKit)
import A2UICore
import A2UIJSON
import A2UISwiftUI
import HanlinPresentationKit
import SwiftUI

/// Explicit admission for the original shared MapKit view. Published Rich,
/// Charts, Media and Basic catalog snapshots keep their exact prior meaning.
public enum HanlinMapCatalog {
    public static let catalogID = "https://hanlin.ai/a2ui/catalogs/maps/v1"
    public static let reference = PresentationReference("hanlin.a2ui.maps", version: 1)

    // Match the original shared chart geometry range; never bound the source data.
    static let supportedHeight = 120.0...640.0
    static let defaultHeight = 240.0

    public static let modelGuidance = """
    Use Map only when https://hanlin.ai/a2ui/catalogs/maps/v1 is installed. Supply actual source points with stable id, name, numeric latitude and longitude. An id identifies one displayed source occurrence; it is not a provider identifier or permission to act.
    Optional routes use stable id and may include actual name, distance in meters, expectedTravelTime in seconds, and the complete ordered geometry array of latitude/longitude vertices. Omit geometry or use null when the source has no route geometry. Do not connect endpoints, truncate a route, invent coordinates, replace missing measurements with zero, or infer provider identity from labels.
    Optional height defaults to 240 and must be within 120 through 640 points. This bounds only view geometry, never the source points or complete route geometry.
    Source names and numeric fields can use original @path bindings. Unresolved or wrongly typed required values remain unavailable instead of being coerced to strings, JSON or numbers. Every point and route preserves its original array position.
    selectedId is optional and must be an original @path binding whose current value is string or null. Initialize it to null for no selection. Native map selection and source reconciliation update only this local value; they never invoke an action or request location, search, directions, links or a tool. Use an explicit original Button with an approved Action to act on the selected ID through the existing host broker. Without selectedId, native selection stays local.
    When mixing the Map with original Basic Column, Button or Text, give each component its exact installed @catalogId. Components in the same Surface then use the original shared data model; do not invent a cross-surface store or action route.
    Keep the same host-approved installed configuration for capabilities, run binding, complete-part validation, tools and replay. The existence of a Map view does not activate this catalog for an old profile or saved run.
    """

    @MainActor
    public static func makeExtension() throws -> HanlinA2UICatalogExtension {
        let api = try AnyComponentAPI(name: "Map", schema: .init(
            instance: schema, remoteSchemas: A2UICommonSchema.allSchemas))
        let implementation = ComponentImplementation(api: api) { node in
            HanlinA2UIMap(node: node).id(node.identity)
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

    private static let boundNumber = """
    {"allOf":[
      {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
      {"anyOf":[
        {"type":"number"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/FunctionCall"}
      ]}
    ]}
    """

    private static let coordinate = """
    {
      "type":"object",
      "properties":{"latitude":\(boundNumber),"longitude":\(boundNumber)},
      "required":["latitude","longitude"],
      "additionalProperties":false
    }
    """

    private static let schema = """
    {
      "type":"object",
      "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
      "properties":{
        "component":{"const":"Map"},
        "points":{"type":"array","items":{
          "type":"object",
          "properties":{
            "id":{"type":"string","minLength":1,"maxLength":128},
            "name":\(boundString),
            "latitude":\(boundNumber),
            "longitude":\(boundNumber)
          },
          "required":["id","name","latitude","longitude"],
          "additionalProperties":false
        }},
        "routes":{"type":"array","items":{
          "type":"object",
          "properties":{
            "id":{"type":"string","minLength":1,"maxLength":128},
            "name":{"anyOf":[\(boundString),{"type":"null"}]},
            "distance":{"anyOf":[\(boundNumber),{"type":"null"}]},
            "expectedTravelTime":{"anyOf":[\(boundNumber),{"type":"null"}]},
            "geometry":{"type":["array","null"],"minItems":2,"items":\(coordinate)}
          },
          "required":["id"],
          "additionalProperties":false
        }},
        "height":{"type":"number","minimum":\(supportedHeight.lowerBound),"maximum":\(supportedHeight.upperBound)},
        "imageStyle":{"type":"boolean"},
        "selectedId":{"allOf":[
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"}
        ]}
      },
      "required":["component","points"],
      "unevaluatedProperties":false
    }
    """
}
#endif
