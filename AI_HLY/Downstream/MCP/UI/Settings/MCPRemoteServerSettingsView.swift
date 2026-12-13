import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import AuthenticationServices
import HanlinLocalization
import SwiftUI

/// Uses the original provider and registry. Registering a URL supplies no account
/// authority; explicit linking remains unavailable without a trusted host resolver.
struct MCPRemoteServerSettingsView: View {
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

    init(server: MCPServerDescriptor? = nil) {
        _savedServer = State(initialValue: server)
        _displayName = State(initialValue: server?.displayName ?? "")
        _endpointText = State(initialValue: server?.remoteConfiguration?.endpoint.absoluteString ?? "")
        _globallyEnabled = State(initialValue: server?.isGloballyEnabled ?? true)
        _enabledForNewChats = State(initialValue: server?.isEnabledForNewChats ?? false)
        _autoStart = State(initialValue: server?.autoStart ?? false)
    }

    var body: some View {
        Form {
            Section(MCPL10n.string("Remote HTTPS MCP server")) {
                if let server = savedServer {
                    HanlinToolIdentityEditor(key: HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased()),
                                             symbol: "network", icons: provider.presentationIcons(for: server.id))
                }
                TextField(MCPL10n.string("Display name"), text: $displayName)
                    .accessibilityIdentifier("hanlin-mcp-remote-name")
                TextField(MCPL10n.string("Server address"), text: $endpointText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-mcp-remote-endpoint")
                Toggle(MCPL10n.string("Enabled globally"), isOn: $globallyEnabled)
                Toggle(MCPL10n.string("Enabled for new chats"), isOn: $enabledForNewChats)
                Toggle(MCPL10n.string("Reconnect when the app becomes active"), isOn: $autoStart)
                Text(MCPL10n.string("Enter the complete HTTPS MCP resource address supplied by your service."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .disabled(isBusy)

            if let server = savedServer {
                Section(MCPL10n.string("Connection")) {
                    LabeledContent(MCPL10n.string("Status"), value: statusText(for: server))
                    if !provider.isRemoteAccountLinkingAvailable {
                        Text(MCPL10n.string("Account linking is unavailable until the host configures a trusted identity provider."))
                            .accessibilityIdentifier("hanlin-mcp-remote-linking-unavailable")
                    }
                    if hasUnsavedChanges {
                        Text(MCPL10n.string("Save your changes before connecting."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(MCPL10n.string("Sign in and connect")) {
                        perform {
                            try await provider.authorizeRemoteServerReporting(
                                server.id,
                                using: HanlinMCPWebAuthentication.authorizationSession(using: browser)
                            )
                        }
                    }
                    .disabled(!canConnect || !provider.isRemoteAccountLinkingAvailable)
                    .accessibilityIdentifier("hanlin-mcp-remote-authorize")
                    Button(MCPL10n.string("Reconnect")) {
                        perform { try await provider.startReporting(server) }
                    }
                    .disabled(!canConnect)
                    Button(MCPL10n.string("Disconnect")) {
                        perform { try await provider.stopReporting(server) }
                    }
                    .disabled(isBusy)
                    Button(MCPL10n.string("Sign out of this server"), role: .destructive) {
                        perform { try await provider.revokeRemoteServerReporting(server.id) }
                    }
                    .disabled(isBusy || !provider.isRemoteAccountLinkingAvailable)
                }
                Section {
                    Text(MCPL10n.string("Connections may stop when iPadOS suspends the app. Reconnect when the app is active."))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(MCPL10n.string("Remove server"), role: .destructive) {
                        perform {
                            try await provider.uninstallReporting(server)
                            dismiss()
                        }
                    }
                    .disabled(isBusy)
                }
            }

            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
            if operation != nil { ProgressView() }
        }
        .navigationTitle(MCPL10n.string("Remote MCP Server"))
        .toolbar {
            Button(MCPL10n.string("Save")) { perform { try await save() } }
                .disabled(isBusy || !hasUnsavedChanges || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("hanlin-mcp-remote-save")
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
        // Only derive routing origin; no identity-provider URL or account is
        // inferred from this untrusted user-entered address.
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
