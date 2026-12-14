import A2UICore
import A2UIJSON
import A2UISwiftUI
import HanlinA2UI
import HanlinPresentationKit
import SwiftUI

/// Optional native installation through the original A2UI catalog configuration.
/// The same component supplies its original validator schema and SwiftUI builder.
@MainActor
public enum HanlinTaskWorkspaceCatalog {
    public typealias WorkspaceResolver = @MainActor (String) -> HanlinTaskWorkspaceSource?

    public static let catalogID = "https://hanlin.ai/a2ui/catalogs/task-workspace/v1"
    public static let reference = PresentationReference("hanlin.a2ui.task-workspace", version: 1)

    public static let modelGuidance = """
    Use TaskWorkspace only when https://hanlin.ai/a2ui/catalogs/task-workspace/v1 is explicitly installed by this host.
    workspaceID must be an exact identifier supplied by the host for an authorized existing workspace. Do not invent task records, identifiers, callbacks, tool permissions or another task store.
    presentation must be an original @path binding initialized to graph, board, timeline, network or table. The original picker writes that same value; model updates to that path select the existing native view. A presentation change is not a task operation.
    Task records, display preferences and domain operations come from the host's original TaskVisualizationKit source. Domain changes are handled only by its scoped async action handler and are complete only when that handler acknowledges the actual commit. An A2UI event dispatch is not a commit acknowledgment.
    The host installs the same immutable configuration for capability serialization, input validation and native rendering. Unknown workspace IDs or invalid bound values are unavailable. History and sealed/closed sessions cannot perform actions.
    This optional native workspace owns scrolling and requires a suitably sized host surface. Installation does not advertise React, JavaScript, Shortcuts Snippet or Share Extension support.
    """

    public static func makeExtension(
        resolveWorkspace: @escaping WorkspaceResolver
    ) throws -> HanlinA2UICatalogExtension {
        let api = try AnyComponentAPI(name: "TaskWorkspace", schema: .init(
            instance: schema, remoteSchemas: A2UICommonSchema.allSchemas))
        let implementation = ComponentImplementation(api: api) { node in
            HanlinA2UITaskWorkspaceView(node: node, resolveWorkspace: resolveWorkspace)
                .id(node.identity)
        }
        return try HanlinA2UICatalogExtension(
            reference: reference, catalogID: catalogID, components: [implementation])
    }

    private static let schema = """
    {
      "type":"object",
      "allOf":[{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/ComponentCommon"}],
      "properties":{
        "component":{"const":"TaskWorkspace"},
        "workspaceID":{"type":"string","minLength":1,"maxLength":128},
        "presentation":{"allOf":[
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicValue"},
          {"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DataBinding"}
        ]}
      },
      "required":["component","workspaceID","presentation"],
      "unevaluatedProperties":false
    }
    """
}
