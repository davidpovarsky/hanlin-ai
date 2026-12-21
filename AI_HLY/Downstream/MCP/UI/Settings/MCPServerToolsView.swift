import HanlinChatUI
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

struct MCPServerToolsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var tools: [MCPToolDescriptor] = []
    @State private var loading = true
    @State private var resultServerID: UUID?
    @State private var loadError: String?
    @State private var activeLoad: (requestID: UUID, serverID: UUID)?
    @State private var editingTool: MCPToolDescriptor?

    let server: MCPServerDescriptor

    var body: some View {
        List {
            if loading || resultServerID != server.id {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            } else if let loadError {
                Label(loadError, systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
            } else if tools.isEmpty {
                HanlinEmptyStateView(
                    title: MCPL10n.string("No tools"),
                    symbol: "wrench.and.screwdriver.fill",
                    palette: .teal
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } else {
                Section {
                    ForEach(tools) { tool in
                        Button {
                            editingTool = tool
                        } label: {
                            HStack(spacing: 12) {
                                HanlinToolIdentityIcon(
                                    key: HanlinToolIdentityKey.mcpTool(server.id.uuidString.lowercased(), tool.originalName),
                                    symbol: tool.executionPresentation?.resolvedSystemImage ?? "wrench.and.screwdriver.fill",
                                    icons: tool.presentationIcons ?? provider.presentationIcons(for: server.id),
                                    size: 32
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tool.title ?? tool.originalName.replacingOccurrences(of: "_", with: " ").capitalized)
                                        .font(HanlinTypography.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(tool.originalName)
                                        .font(HanlinTypography.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "paintbrush.fill")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(MCPL10n.string("Tools"))
        .sheet(item: $editingTool) { tool in
            NavigationStack {
                ScrollView {
                    HanlinToolIdentityEditor(
                        key: HanlinToolIdentityKey.mcpTool(server.id.uuidString.lowercased(), tool.originalName),
                        symbol: tool.executionPresentation?.resolvedSystemImage ?? "wrench.and.screwdriver.fill",
                        icons: tool.presentationIcons ?? provider.presentationIcons(for: server.id),
                        inlineMode: true
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(tool.title ?? tool.originalName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            editingTool = nil
                        } label: {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    }
                }
            }
            .presentationDetents([.large])
        }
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
