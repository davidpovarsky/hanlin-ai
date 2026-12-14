import SwiftUI

struct MCPDiagnosticsView: View {
    @State private var provider = MCPRuntimeProvider.shared

    var body: some View {
        List {
            Section(MCPL10n.string("Node host status")) {
                MCPRuntimeStatusView(snapshot: provider.runtimeSnapshot)
                NavigationLink(MCPL10n.string("View runtime logs")) {
                    MCPServerLogsView(server: nil)
                }
            }
            Section(MCPL10n.string("Servers")) {
                ForEach(provider.servers) { server in
                    NavigationLink(server.displayName) {
                        MCPServerDiagnosticsView(server: server)
                    }
                }
            }
            Section {
                Button(MCPL10n.string("Restart workers")) {
                    Task {
                        for server in provider.servers
                        where provider.statuses[server.id]?.state == .running {
                            await provider.restart(server)
                        }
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
        }
        .navigationTitle(MCPL10n.string("Advanced & Diagnostics"))
        .task { await provider.loadIfNeeded(startHost: false) }
    }
}

struct MCPServerDiagnosticsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isSavingPreload = false
    @State private var preloadFailure: (serverID: UUID, message: String)?
    @State private var operationFailure: (serverID: UUID, message: String)?

    let server: MCPServerDescriptor

    init(server: MCPServerDescriptor) {
        self.server = server
    }

    var body: some View {
        Form {
            Section(MCPL10n.string("Runtime phase")) {
                LabeledContent(MCPL10n.string("Runtime phase"), value: phaseTitle)
                LabeledContent(MCPL10n.string("Generation"), value: "\(status.generation)")
                if let message = status.message {
                    Text(message).font(HanlinTypography.caption).foregroundStyle(.red)
                }
                if let failure = status.failure {
                    LabeledContent(
                        MCPL10n.string("Error code"),
                        value: failure.kind.rawValue
                    )
                }
                if let failure = operationFailure, failure.serverID == server.id,
                   failure.message != status.message {
                    Text(failure.message).font(HanlinTypography.caption).foregroundStyle(.red)
                }
                HStack {
                    Button(MCPL10n.string("Start")) {
                        performOperation { try await provider.startReporting(server) }
                    }
                    .disabled(!canStart)
                    Button(MCPL10n.string("Stop")) {
                        performOperation { try await provider.stopReporting(server) }
                    }
                    .disabled(!canStop)
                    Button(MCPL10n.string("Restart")) {
                        performOperation { try await provider.restartReporting(server) }
                    }
                    .disabled(!canRestart)
                }
                Button(MCPL10n.string("Refresh tools")) {
                    performOperation { try await provider.refreshToolsReporting(server) }
                }
                .disabled(status.state != .running)
                NavigationLink(MCPL10n.string("View tools")) {
                    MCPServerToolsView(server: server)
                }
                NavigationLink(MCPL10n.string("View logs")) {
                    MCPServerLogsView(server: server)
                }
            }
            Section(MCPL10n.string("Package path diagnostics")) {
                LabeledContent(
                    MCPL10n.string("Server ID"),
                    value: pathDiagnostics.serverID.uuidString.lowercased()
                )
                LabeledContent(
                    MCPL10n.string("Package name"),
                    value: pathDiagnostics.packageName
                )
                diagnosticPath(
                    MCPL10n.string("Saved package root"),
                    pathDiagnostics.persistedPackageRoot
                )
                diagnosticPath(
                    MCPL10n.string("Expected package root"),
                    pathDiagnostics.expectedCanonicalPackageRoot
                )
                diagnosticPath(
                    MCPL10n.string("Saved entry point"),
                    pathDiagnostics.persistedEntryPoint
                )
                diagnosticPath(
                    MCPL10n.string("Relative entry point"),
                    pathDiagnostics.derivedRelativeEntryPoint ?? MCPL10n.string("Unavailable")
                )
                LabeledContent(
                    MCPL10n.string("Package directory exists"),
                    value: yesNo(pathDiagnostics.packageDirectoryExists)
                )
                LabeledContent(
                    MCPL10n.string("Entry point exists"),
                    value: yesNo(pathDiagnostics.entryPointExists)
                )
                LabeledContent(
                    MCPL10n.string("Paths remain inside package"),
                    value: yesNo(pathDiagnostics.canonicalEntryPointIsInsideRoot)
                )
            }
            Section {
                if let current = provider.servers.first(where: { $0.id == server.id }),
                   current.remoteConfiguration == nil {
                    Toggle(MCPL10n.string("Preload when the app opens"), isOn: Binding(
                        get: { current.preloadOnLaunch },
                        set: savePreload
                    ))
                    .disabled(isSavingPreload || provider.isPerformingAdministration
                        || provider.persistentLoadState != .loaded)
                    Text(MCPL10n.string("Preloading shortens the first-use wait. It is not required to use the server in a chat."))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                }
                if let preloadFailure, preloadFailure.serverID == server.id {
                    Text(preloadFailure.message).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(server.displayName)
    }

    private func performOperation(_ operation: @escaping @MainActor () async throws -> Void) {
        let selectedServerID = server.id
        operationFailure = nil
        Task { @MainActor in
            do {
                try await operation()
            } catch {
                operationFailure = (selectedServerID, error.localizedDescription)
            }
        }
    }

    private func savePreload(_ value: Bool) {
        guard !isSavingPreload, !provider.isPerformingAdministration,
              provider.persistentLoadState == .loaded else { return }
        let selectedServerID = server.id
        isSavingPreload = true
        preloadFailure = nil
        Task { @MainActor in
            defer { isSavingPreload = false }
            do {
                // Resolve the current row; the navigation descriptor may be stale.
                guard var current = provider.servers.first(where: { $0.id == selectedServerID }) else {
                    throw MCPError.serverNotFound
                }
                guard current.remoteConfiguration == nil else {
                    throw MCPRemoteServerError.installedPackageRequired
                }
                current.preloadOnLaunch = value
                _ = try await provider.updateSettingsReporting(.init(server: current), for: selectedServerID)
            } catch {
                preloadFailure = (selectedServerID, error.localizedDescription)
            }
        }
    }

    private var status: MCPServerStatus {
        provider.statuses[server.id] ?? MCPServerStatus(
            id: server.id,
            state: .stopped,
            toolCount: 0
        )
    }

    private var pathDiagnostics: MCPServerPathDiagnostics {
        MCPServerPathResolver().diagnostics(for: server)
    }

    @ViewBuilder
    private func diagnosticPath(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(HanlinTypography.caption).foregroundStyle(.secondary)
            Text(value).font(HanlinTypography.caption.monospaced()).textSelection(.enabled)
        }
    }

    private func yesNo(_ value: Bool) -> String {
        value ? MCPL10n.string("Yes") : MCPL10n.string("No")
    }

    private var canStart: Bool {
        status.state == .stopped || status.state == .failed
    }

    private var canStop: Bool {
        status.state == .running || status.state == .failed
    }

    private var canRestart: Bool {
        status.state == .running || status.state == .failed
    }

    private var phaseTitle: String {
        switch status.state {
        case .stopped: MCPL10n.string("Stopped")
        case .starting: MCPL10n.string("Starting")
        case .running: MCPL10n.string("Running")
        case .stopping: MCPL10n.string("Stopping")
        case .failed: MCPL10n.string("Failed")
        }
    }
}
