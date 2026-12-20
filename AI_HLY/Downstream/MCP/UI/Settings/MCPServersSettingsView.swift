import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

struct MCPServersSettingsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isChangingEnabledState = false
    @State private var enabledStateError: String?

    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(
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
                )) {
                    Label {
                        Text(MCPL10n.string("Enable MCP Servers"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "puzzlepiece.extension.fill",
                            topColor: Color(red: 0.13, green: 0.72, blue: 0.74),
                            bottomColor: Color(red: 0.09, green: 0.44, blue: 0.66)
                        )
                    }
                }
                .disabled(isChangingEnabledState || provider.isPerformingAdministration
                    || provider.persistentLoadState != .loaded)
            }

            Section {
                NavigationLink {
                    MCPServerInstallView()
                } label: {
                    Label {
                        Text(MCPL10n.string("Add MCP Server"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "plus",
                            topColor: Color(red: 0.24, green: 0.64, blue: 0.99),
                            bottomColor: Color(red: 0.10, green: 0.42, blue: 0.88)
                        )
                    }
                }
                .accessibilityIdentifier("hanlin-mcp-add-server-link")

                NavigationLink {
                    MCPRemoteServerSettingsView()
                } label: {
                    Label {
                        Text(MCPL10n.string("Add Remote MCP Server"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "cloud.fill",
                            topColor: Color(red: 0.44, green: 0.45, blue: 0.96),
                            bottomColor: Color(red: 0.28, green: 0.26, blue: 0.78)
                        )
                    }
                }
                .accessibilityIdentifier("hanlin-mcp-add-remote-server-link")
            }

            Section(MCPL10n.string("Servers")) {
                if provider.servers.isEmpty {
                    ContentUnavailableView {
                        VStack(spacing: 12) {
                            MCPLivelySettingsIcon(
                                symbol: "puzzlepiece.extension.fill",
                                topColor: Color(red: 0.13, green: 0.72, blue: 0.74),
                                bottomColor: Color(red: 0.09, green: 0.44, blue: 0.66),
                                size: 46
                            )
                            Text(MCPL10n.string("No MCP servers configured"))
                        }
                    } description: {
                        Text(MCPL10n.string("Add a trusted HTTPS MCP service or install a JavaScript MCP package."))
                    }
                    .accessibilityIdentifier("hanlin-mcp-empty-state")
                }

                ForEach(provider.servers) { server in
                    NavigationLink {
                        if server.remoteConfiguration != nil {
                            MCPRemoteServerSettingsView(server: server)
                        } else {
                            MCPServerDetailView(server: server)
                        }
                    } label: {
                        serverRow(server)
                    }
                }
            }

            Section {
                NavigationLink {
                    MCPDiagnosticsView()
                } label: {
                    Label {
                        Text(MCPL10n.string("Advanced & Diagnostics"))
                    } icon: {
                        MCPLivelySettingsIcon(
                            symbol: "wrench.and.screwdriver.fill",
                            topColor: Color(red: 0.45, green: 0.52, blue: 0.63),
                            bottomColor: Color(red: 0.25, green: 0.31, blue: 0.42)
                        )
                    }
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
        .listStyle(.insetGrouped)
        .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
        .navigationTitle(MCPL10n.string("MCP Servers"))
        .task { await provider.loadIfNeeded(startHost: false) }
    }

    @ViewBuilder
    private func serverRow(_ server: MCPServerDescriptor) -> some View {
        let mode = MCPServerActivationMode(
            isGloballyEnabled: server.isGloballyEnabled,
            isEnabledForNewChats: server.isEnabledForNewChats
        )
        HStack(spacing: 12) {
            MCPServerAppIcon(
                server: server,
                presentationIcons: provider.presentationIcons(for: server.id),
                size: 40
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(friendlyTitle(for: server))
                    .font(HanlinTypography.body.weight(.medium))
                    .lineLimit(1)
                Text(rowSubtitle(for: server))
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(mode.shortBadgeTitle)
                .font(HanlinTypography.caption2.weight(.semibold))
                .foregroundStyle(mode.tint)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(mode.tint.opacity(0.13), in: Capsule())
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func friendlyTitle(for server: MCPServerDescriptor) -> String {
        let trimmed = server.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed != server.packageName {
            return trimmed
        }
        let base = server.packageName.split(separator: "/").last.map(String.init) ?? server.packageName
        let stripped = base
            .replacingOccurrences(of: "server-", with: "")
            .replacingOccurrences(of: "mcp-", with: "")
        let words = stripped.split(whereSeparator: { $0 == "-" || $0 == "_" }).map {
            $0.prefix(1).uppercased() + $0.dropFirst()
        }
        return words.isEmpty ? server.displayName : words.joined(separator: " ")
    }

    private func rowSubtitle(for server: MCPServerDescriptor) -> String {
        if let remote = server.remoteConfiguration {
            return remote.endpoint.host ?? remote.endpoint.absoluteString
        }
        if let status = provider.statuses[server.id] {
            switch status.state {
            case .running:
                return status.toolCount > 0
                    ? MCPL10n.format("Active · %d tools", status.toolCount)
                    : MCPL10n.string("Running")
            case .starting:
                return MCPL10n.string("Connecting")
            case .failed:
                return status.failure?.kind == .packageInstallationMissing
                    || status.failure?.kind == .packagePathInvalid
                    || status.failure?.kind == .entryPointInvalid
                    || status.failure?.kind == .entryPointMissing
                    || status.failure?.kind == .registryMigrationFailed
                    ? MCPL10n.string("Repair needed")
                    : MCPL10n.string("Failed")
            case .stopping, .stopped:
                break
            }
        }
        if server.cachedToolCount > 0 {
            return MCPL10n.format("%d cached tools", server.cachedToolCount)
        }
        return "v\(server.resolvedVersion)"
    }
}
