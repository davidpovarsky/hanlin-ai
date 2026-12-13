import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import SwiftUI

struct MCPServerToolsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var tools: [MCPToolDescriptor] = []
    @State private var loading = true

    let server: MCPServerDescriptor

    var body: some View {
        List {
            if loading {
                ProgressView()
            } else if tools.isEmpty {
                ContentUnavailableView(
                    MCPL10n.string("No tools"),
                    systemImage: "wrench.and.screwdriver"
                )
            } else {
                ForEach(tools) { tool in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tool.title ?? tool.originalName.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HanlinTypography.headline)
                        HanlinToolIdentityEditor(
                            key: HanlinToolIdentityKey.mcpTool(server.id.uuidString.lowercased(), tool.originalName),
                            symbol: tool.executionPresentation?.resolvedSystemImage ?? "wrench.and.screwdriver",
                            icons: tool.presentationIcons ?? provider.presentationIcons(for: server.id))
                    }
                }
            }
        }
        .navigationTitle(MCPL10n.string("Tools"))
        .task { await loadTools() }
        .refreshable { await loadTools() }
    }

    private func loadTools() async {
        loading = true
        tools = await provider.tools(for: server)
        loading = false
    }
}
