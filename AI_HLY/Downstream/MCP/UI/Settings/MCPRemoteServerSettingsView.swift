import AuthenticationServices
import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

/// Uses the original provider and registry. Registering a URL supplies no account
/// authority; explicit linking remains unavailable without a trusted host resolver.
struct MCPRemoteServerSettingsView: View {
    private enum AvailabilityMode: String, CaseIterable, Identifiable {
        case off
        case onDemand
        case alwaysOn

        var id: String { rawValue }

        var title: String {
            switch self {
            case .off: MCPL10n.string("Off")
            case .onDemand: MCPL10n.string("On Demand")
            case .alwaysOn: MCPL10n.string("Always On")
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.webAuthenticationSession) private var browser
    @State private var provider = MCPRuntimeProvider.shared
    @State private var savedServer: MCPServerDescriptor?
    @State private var displayName: String
    @State private var endpointText: String
    @State private var globallyEnabled: Bool
    @State private var enabledForNewChats: Bool
    @State private var autoStart: Bool
    @State private var operation: Task<Void, Never>?
    @State private var errorMessage: String?
    @State private var isEditingIcon = false

    init(server: MCPServerDescriptor? = nil) {
        _savedServer = State(initialValue: server)
        _displayName = State(initialValue: server?.displayName ?? "")
        _endpointText = State(initialValue: server?.remoteConfiguration?.endpoint.absoluteString ?? "")
        _globallyEnabled = State(initialValue: server?.isGloballyEnabled ?? true)
        _enabledForNewChats = State(initialValue: server?.isEnabledForNewChats ?? false)
        _autoStart = State(initialValue: server?.autoStart ?? false)
    }

    private var availabilityBinding: Binding<AvailabilityMode> {
        Binding(
            get: {
                if !globallyEnabled { return .off }
                return enabledForNewChats ? .alwaysOn : .onDemand
            },
            set: { mode in
                switch mode {
                case .off:
                    globallyEnabled = false
                    enabledForNewChats = false
                case .onDemand:
                    globallyEnabled = true
                    enabledForNewChats = false
                case .alwaysOn:
                    globallyEnabled = true
                    enabledForNewChats = true
                }
            }
        )
    }

    var body: some View {
        Form {
            Section {
                HanlinSettingsHeroHeader(
                    title: displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? MCPL10n.string("Remote MCP Server")
                        : displayName,
                    subtitle: savedServer.map { statusText(for: $0) }
                        ?? MCPL10n.string("Remote HTTPS MCP server")
                ) {
                    if let server = savedServer {
                        Button { isEditingIcon = true } label: {
                            ZStack(alignment: .bottomTrailing) {
                                HanlinToolIdentityIcon(
                                    key: HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased()),
                                    symbol: "network",
                                    icons: provider.presentationIcons(for: server.id),
                                    size: 52
                                )
                                Image(systemName: "pencil.circle.fill")
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, HanlinBadgePalette.oceanBlue.accentColor)
                                    .offset(x: 4, y: 4)
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        HanlinLivelyIconBadge(symbol: "network", palette: .teal, size: 52)
                    }
                }
            }

            Section {
                TextField(MCPL10n.string("Display name"), text: $displayName)
                    .accessibilityIdentifier("hanlin-mcp-remote-name")

                TextField(MCPL10n.string("Server address"), text: $endpointText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-mcp-remote-endpoint")

                Picker(MCPL10n.string("Availability"), selection: availabilityBinding) {
                    ForEach(AvailabilityMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(MCPL10n.string("Reconnect when the app becomes active"), isOn: $autoStart)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
            } header: {
                Text(MCPL10n.string("Remote HTTPS MCP server"))
            } footer: {
                Text(MCPL10n.string("Enter the complete HTTPS MCP resource address supplied by your service."))
            }
            .disabled(isBusy)

            if let server = savedServer {
                Section {
                    if !provider.isRemoteAccountLinkingAvailable {
                        Label(
                            MCPL10n.string("Account linking is unavailable until the host configures a trusted identity provider."),
                            systemImage: "info.circle.fill"
                        )
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-mcp-remote-linking-unavailable")
                    }
                    if hasUnsavedChanges {
                        Text(MCPL10n.string("Save your changes before connecting."))
                            .font(HanlinTypography.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        perform {
                            try await provider.authorizeRemoteServerReporting(
                                server.id,
                                using: HanlinMCPWebAuthentication.authorizationSession(using: browser)
                            )
                        }
                    } label: {
                        HanlinSettingsRowLabel(
                            title: MCPL10n.string("Sign in and connect"),
                            symbol: "person.badge.key.fill",
                            palette: .oceanBlue
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canConnect || !provider.isRemoteAccountLinkingAvailable)
                    .accessibilityIdentifier("hanlin-mcp-remote-authorize")

                    Button {
                        perform { try await provider.startReporting(server) }
                    } label: {
                        HanlinSettingsRowLabel(
                            title: MCPL10n.string("Reconnect"),
                            symbol: "arrow.clockwise",
                            palette: .teal
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canConnect)

                    Button {
                        perform { try await provider.stopReporting(server) }
                    } label: {
                        HanlinSettingsRowLabel(
                            title: MCPL10n.string("Disconnect"),
                            symbol: "bolt.slash.fill",
                            palette: .slate
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)

                    Button(role: .destructive) {
                        perform { try await provider.revokeRemoteServerReporting(server.id) }
                    } label: {
                        Label(MCPL10n.string("Sign out of this server"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .disabled(isBusy || !provider.isRemoteAccountLinkingAvailable)
                } header: {
                    Text(MCPL10n.string("Connection"))
                } footer: {
                    Text(MCPL10n.string("Connections may stop when iPadOS suspends the app. Reconnect when the app is active."))
                }

                Section {
                    Button(role: .destructive) {
                        perform {
                            try await provider.uninstallReporting(server)
                            dismiss()
                        }
                    } label: {
                        Label(MCPL10n.string("Remove server"), systemImage: "trash")
                    }
                    .disabled(isBusy)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                }
            }
            if operation != nil {
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(MCPL10n.string("Remote MCP Server"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(MCPL10n.string("Save")) { perform { try await save() } }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(isBusy || !hasUnsavedChanges || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("hanlin-mcp-remote-save")
            }
        }
        .sheet(isPresented: $isEditingIcon) {
            if let server = savedServer {
                NavigationStack {
                    ScrollView {
                        HanlinToolIdentityEditor(
                            key: HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased()),
                            symbol: "network",
                            icons: provider.presentationIcons(for: server.id),
                            inlineMode: true
                        )
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                    .background(Color(.systemGroupedBackground))
                    .navigationTitle(MCPL10n.string("Change icon"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                isEditingIcon = false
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
        }
        .task { await provider.loadIfNeeded(startHost: false) }
        .onDisappear { operation?.cancel() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { operation?.cancel() }
        }
    }

    private var isBusy: Bool { operation != nil || provider.isPerformingAdministration }

    private var canConnect: Bool {
        !isBusy && !hasUnsavedChanges && provider.configuration.isEnabled && globallyEnabled
    }

    private var hasUnsavedChanges: Bool {
        guard let server = savedServer else { return true }
        return displayName != server.displayName
            || endpointText != server.remoteConfiguration?.endpoint.absoluteString
            || globallyEnabled != server.isGloballyEnabled
            || enabledForNewChats != server.isEnabledForNewChats
            || autoStart != server.autoStart
    }

    private func configuration() throws -> MCPRemoteServerConfiguration {
        guard let resource = URL(string: endpointText.trimmingCharacters(in: .whitespacesAndNewlines)),
              var origin = URLComponents(url: resource, resolvingAgainstBaseURL: false) else {
            throw MCPRemoteServerError.invalidEndpoint
        }
        origin.path = ""
        origin.query = nil
        origin.fragment = nil
        guard let originURL = origin.url else { throw MCPRemoteServerError.invalidOrigin }
        return try MCPRemoteServerConfiguration(origin: originURL, resource: resource)
    }

    private func save() async throws {
        let configuration = try configuration()
        let result: MCPServerDescriptor
        if let server = savedServer {
            var settings = try MCPRemoteServerSettings(server: server)
            settings.configuration = configuration
            settings.displayName = displayName
            settings.isGloballyEnabled = globallyEnabled
            settings.isEnabledForNewChats = enabledForNewChats
            settings.autoStart = autoStart
            result = try await provider.updateRemoteServerReporting(server.id, settings: settings)
        } else {
            result = try await provider.registerRemoteServerReporting(
                configuration: configuration, displayName: displayName,
                isGloballyEnabled: globallyEnabled,
                isEnabledForNewChats: enabledForNewChats, autoStart: autoStart
            )
        }
        savedServer = result
        displayName = result.displayName
        endpointText = result.remoteConfiguration?.endpoint.absoluteString ?? ""
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        errorMessage = nil
        operation = Task { @MainActor in
            defer { operation = nil }
            do { try await action() }
            catch is CancellationError {}
            catch let error as MCPRemoteServerError { errorMessage = error.localizedDescription }
            catch MCPError.featureDisabled { errorMessage = MCPL10n.string("Enable MCP Servers before connecting.") }
            catch { errorMessage = MCPRemoteServerError.operationFailed.localizedDescription }
        }
    }

    private func statusText(for server: MCPServerDescriptor) -> String {
        guard let status = provider.statuses[server.id] else {
            return MCPL10n.string("Not running")
        }
        switch status.state {
        case .running: return MCPL10n.format("Available now: %d tools", status.toolCount)
        case .starting: return MCPL10n.string("Connecting")
        case .stopping: return MCPL10n.string("Stopping")
        case .failed: return MCPL10n.string("Failed")
        case .stopped: return MCPL10n.string("Not running")
        }
    }
}
