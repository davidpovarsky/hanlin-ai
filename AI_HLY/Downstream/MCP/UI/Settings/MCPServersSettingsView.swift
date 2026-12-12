import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import SwiftUI

struct MCPServersSettingsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isChangingEnabledState = false
    @State private var enabledStateError: String?

    var body: some View {
        List {
            Section {
                Toggle(MCPL10n.string("Enable MCP Servers"), isOn: Binding(
                    get: { provider.configuration.isEnabled },
                    set: { value in
                        guard !isChangingEnabledState, !provider.isPerformingAdministration,
                              provider.persistentLoadState == .loaded else { return }
                        isChangingEnabledState = true
                        enabledStateError = nil
                        Task { @MainActor in
                            defer { isChangingEnabledState = false }
                            do { try await provider.setEnabledReporting(value) }
                            catch { enabledStateError = error.localizedDescription }
                        }
                    }
                ))
                .disabled(isChangingEnabledState || provider.isPerformingAdministration
                    || provider.persistentLoadState != .loaded)
            }
            Section {
                NavigationLink {
                    MCPServerInstallView()
                } label: {
                    Label(MCPL10n.string("Add MCP Server"), systemImage: "plus.circle")
                }
                .accessibilityIdentifier("hanlin-mcp-add-server-link")
                NavigationLink {
                    MCPRemoteServerSettingsView()
                } label: {
                    Label(MCPL10n.string("Add Remote MCP Server"), systemImage: "network")
                }
                .accessibilityIdentifier("hanlin-mcp-add-remote-server-link")
            }
            Section(MCPL10n.string("Servers")) {
                if provider.servers.isEmpty, provider.persistentLoadState == .loaded {
                    ContentUnavailableView(
                        MCPL10n.string("No MCP servers configured"),
                        systemImage: "server.rack",
                        description: Text(MCPL10n.string("Add a trusted HTTPS MCP service or install a JavaScript MCP package."))
                    )
                    .accessibilityIdentifier("hanlin-mcp-empty-state")
                } else if provider.servers.isEmpty,
                          provider.persistentLoadState == .notLoaded || provider.persistentLoadState == .loading {
                    ProgressView()
                }
                ForEach(provider.servers) { server in
                    NavigationLink {
                        if server.remoteConfiguration != nil {
                            MCPRemoteServerSettingsView(server: server)
                        } else {
                            MCPServerDetailView(server: server)
                        }
                    } label: {
                        HStack {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased()),
                                                   symbol: server.remoteConfiguration == nil ? "server.rack" : "network",
                                                   icons: provider.presentationIcons(for: server.id))
                            VStack(alignment: .leading) {
                                Text(server.displayName)
                                if let remote = server.remoteConfiguration {
                                    Text(remote.endpoint.absoluteString)
                                        .font(HanlinTypography.caption).foregroundStyle(.secondary)
                                } else {
                                Text("\(server.packageName) @ \(server.resolvedVersion)", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption).foregroundStyle(.secondary)
                                }
                                Text(statusText(for: server))
                                    .font(HanlinTypography.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(MCPL10n.string(server.remoteConfiguration == nil ? "Installed" : "Remote HTTPS"))
                                    .font(HanlinTypography.caption)
                                Text(server.isGloballyEnabled ? MCPL10n.string("Enabled in app") : MCPL10n.string("Disabled"))
                                    .font(HanlinTypography.caption2)
                                Text(server.isEnabledForNewChats ? MCPL10n.string("Included by default in new chats") : MCPL10n.string("Not included by default"))
                                    .font(HanlinTypography.caption2)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Section {
                NavigationLink(MCPL10n.string("Advanced & Diagnostics")) {
                    MCPDiagnosticsView()
                }
            }
            if case .failed = provider.persistentLoadState {
                Section {
                    Button(MCPL10n.string("Retry loading server registry")) {
                        Task { await provider.retryPersistentLoad() }
                    }
                }
            }
            if let error = enabledStateError { Section { Text(error).foregroundStyle(.red) } }
            if let error = provider.lastError, error != enabledStateError {
                Section { Text(error).foregroundStyle(.red) }
            }
        }
        .navigationTitle(MCPL10n.string("MCP Servers"))
        .task { await provider.loadIfNeeded(startHost: false) }
    }

    private func statusText(for server: MCPServerDescriptor) -> String {
        guard let status = provider.statuses[server.id] else {
            return server.cachedToolCount > 0
                ? MCPL10n.format("%d cached tools", server.cachedToolCount)
                : MCPL10n.string("Not running")
        }
        switch status.state {
        case .running:
            return MCPL10n.format("Available now: %d tools", status.toolCount)
        case .starting:
            return MCPL10n.string("Connecting")
        case .stopping:
            return MCPL10n.string("Stopping")
        case .failed:
            return status.failure?.kind == .packageInstallationMissing
                || status.failure?.kind == .packagePathInvalid
                || status.failure?.kind == .entryPointInvalid
                || status.failure?.kind == .entryPointMissing
                || status.failure?.kind == .registryMigrationFailed
                ? MCPL10n.string("Installation requires repair")
                : MCPL10n.string("Failed")
        case .stopped:
            return server.cachedToolCount > 0
                ? MCPL10n.format("%d cached tools", server.cachedToolCount)
                : MCPL10n.string("Not running")
        }
    }
}
