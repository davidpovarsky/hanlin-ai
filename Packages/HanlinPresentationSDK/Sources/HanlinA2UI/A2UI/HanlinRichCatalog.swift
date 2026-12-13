#if canImport(SwiftUI)
import A2UICore
import A2UIJSON
import HanlinPresentationKit

/// Versioned schemas for the original shared table, code previews and media components.
/// A host installs their matching original builders with makeExtension(); the
/// existing capability serializer publishes only that installed configuration.
public enum HanlinRichCatalog {
    public static let catalogID = "https://hanlin.ai/a2ui/catalogs/rich/v1"
    public static let reference = PresentationReference("hanlin.a2ui.rich", version: 1)

    public static let modelGuidance = """
    Use these types only when https://hanlin.ai/a2ui/catalogs/rich/v1 is installed.
    DataTable has columns with stable id and title, and rows with stable id and cells in column order.
    Each cell contains either value (a visible string, number, boolean or null, optionally bound with @path), or child (an existing component ID). Do not put hidden data or action arguments into visible scalar cells.
    Column titles and cell values can bind to the original data model; update rows with the original updateComponents message. Search, sort and pagination are local UI operations, not tool calls.
    Mermaid and Diff each take source, a literal string or an original @path binding. They use the same offline preview and source controls as Markdown code fences. Supply actual Mermaid syntax or unified diff; never HTML or executable page scripts.
    YouTubePreview has an HTTPS YouTube url and optional source-supplied posterUrl and caption. Each is a literal string or original @path binding, at most 2048 UTF-8 bytes after resolving. Do not invent preview URLs or captions; omit missing metadata. Loading a poster or player is a local user choice, not authorization to run a tool.
    Preserve original component IDs and explicit @catalogId when mixing catalogs. Nested cell controls retain their original bindings and approved action handling.
    """

    enum Kind: String, CaseIterable, Sendable {
        case dataTable = "DataTable"
        case mermaid = "Mermaid"
        case diff = "Diff"
        case youTubePreview = "YouTubePreview"
    }

    static func api(for kind: Kind) throws -> AnyComponentAPI {
        let schema: String
        switch kind {
        case .dataTable: schema = dataTableSchema
        case .mermaid, .diff: schema = codeSchema(component: kind.rawValue)
        case .youTubePreview: schema = youTubePreviewSchema
        }
        return try AnyComponentAPI(name: kind.rawValue, schema: .init(
            instance: schema, remoteSchemas: A2UICommonSchema.allSchemas))
    }

    // Preserve the actual bound JSON type through the original resolver.
    // DynamicString deliberately stringifies composites; titles and source
    // must remain strings rather than exposing an encoded object payload.
    private static let boundStringSchema = """
    {"allOf":[
      {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
      {"anyOf":[
        {"type":"string"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"},
        {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/FunctionCall"}
      ]}
    ]}
    """

    private static let dataTableSchema = """
    {
      "type":"object",
      "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
      "properties":{
        "component":{"const":"DataTable"},
        "columns":{"type":"array","minItems":1,"maxItems":64,"items":{
          "type":"object",
          "properties":{
            "id":{"type":"string","minLength":1,"maxLength":128},
            "title":\(boundStringSchema)
          },
          "required":["id","title"],
          "additionalProperties":false
        }},
        "rows":{"type":"array","maxItems":10000,"items":{
          "type":"object",
          "properties":{
            "id":{"type":"string","minLength":1,"maxLength":128},
            "cells":{"type":"array","maxItems":64,"items":{
              "type":"object",
              "properties":{
                "value":{"anyOf":[
                  {"allOf":[
                    {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
                    {"anyOf":[
                      {"type":["string","number","boolean"]},
                      {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"},
                      {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/FunctionCall"}
                    ]}
                  ]},
                  {"type":"null"}
                ]},
                "child":{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/Child"}
              },
              "oneOf":[{"required":["value"]},{"required":["child"]}],
              "additionalProperties":false
            }}
          },
          "required":["id","cells"],
          "additionalProperties":false
        }},
        "pageSize":{"type":"integer","minimum":1,"maximum":100,"default":20}
      },
      "required":["component","columns","rows"],
      "unevaluatedProperties":false
    }
    """


    // Only source metadata has the media length cap. Code previews and table
    // titles retain the original ingress/content budgets.
    private static let sourceStringSchema = """
    {"allOf":[\(boundStringSchema),{"maxLength":2048}]}
    """

    private static let youTubePreviewSchema = """
    {
      "type":"object",
      "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
      "properties":{
        "component":{"const":"YouTubePreview"},
        "url":\(sourceStringSchema),
        "posterUrl":\(sourceStringSchema),
        "caption":\(sourceStringSchema)
      },
      "required":["component","url"],
      "unevaluatedProperties":false
    }
    """

    private static func codeSchema(component: String) -> String {
        """
        {
          "type":"object",
          "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
          "properties":{
            "component":{"const":"\(component)"},
            "source":\(boundStringSchema)
          },
          "required":["component","source"],
          "unevaluatedProperties":false
        }
        """
    }
}
#endif
