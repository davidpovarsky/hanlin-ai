#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import A2UICore
import A2UISwiftUI
import HanlinChatUI
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI

extension HanlinRichCatalog {
    /// Installs only these original builders. Admission, graph identity, data
    /// bindings and user action authority remain with HanlinA2UISession/Surface.
    @MainActor
    public static func makeExtension(
        onTrace: HanlinPresentationTraceHandler? = nil
    ) throws -> HanlinA2UICatalogExtension {
        let components = try Kind.allCases.map { kind in
            ComponentImplementation(api: try api(for: kind)) { node in
                switch kind {
                case .dataTable:
                    AnyView(HanlinA2UIDataTable(node: node))
                case .mermaid:
                    AnyView(HanlinA2UICodePreview(node: node, kind: "mermaid", onTrace: onTrace))
                case .diff:
                    AnyView(HanlinA2UICodePreview(node: node, kind: "diff", onTrace: onTrace))
                case .youTubePreview:
                    AnyView(HanlinA2UIYouTubePreview(node: node))
                }
            }
        }
        return try HanlinA2UICatalogExtension(
            reference: reference, catalogID: catalogID, components: components)
    }
}

@MainActor
struct HanlinA2UICodePreview: View {
    let node: Node
    let kind: String
    let onTrace: HanlinPresentationTraceHandler?

    var source: String? { ResolvedDictionary(node.properties).string(for: "source") }

    var body: some View {
        if let source {
            // The original node ID is for local preview diagnostics/accessibility;
            // Surface/Node still own scoped view identity and all action routing.
            ChatCodeFenceView(blockID: "a2ui-\(node.id)", kind: kind, source: source, onTrace: onTrace)
        } else {
            Text("Preview unavailable", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle)
                .foregroundStyle(.secondary)
        }
    }
}
#endif
