import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import SwiftUI

struct MCPServerToolsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var tools: [MCPToolDescriptor] = []
    @State private var loading = true
    @State private var resultServerID: UUID?
    @State private var loadError: String?
    @State private var activeLoad: (requestID: UUID, serverID: UUID)?

    let server: MCPServerDescriptor

    var body: some View {
        List {
            if loading || resultServerID != server.id {
                ProgressView()
            } else if let loadError {
                Text(loadError).foregroundStyle(.red)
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
        .task(id: server.id) { await loadTools() }
        .refreshable { await loadTools() }
    }

    @MainActor
    private func loadTools() async {
        let selectedServer = server
        guard activeLoad?.serverID != selectedServer.id else { return }
        let requestID = UUID()
        activeLoad = (requestID, selectedServer.id)
        loading = true
        loadError = nil
        defer {
            if activeLoad?.requestID == requestID {
                activeLoad = nil
                loading = false
            }
        }
        do {
            let loaded = try await provider.toolsReporting(for: selectedServer)
            guard activeLoad?.requestID == requestID else { return }
            tools = loaded
            resultServerID = selectedServer.id
            loadError = nil
        } catch {
            guard activeLoad?.requestID == requestID else { return }
            resultServerID = selectedServer.id
            loadError = error.localizedDescription
        }
    }
}
