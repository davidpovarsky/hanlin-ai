import SwiftUI

struct MCPDiagnosticsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isRestartingWorkers = false
    @State private var restartTargets: [MCPServerDescriptor] = []
    @State private var restartFailures: [UUID: String] = [:]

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
                Button(MCPL10n.string("Restart workers"), action: restartWorkers)
                    .disabled(restartWorkersBlocked)
                if isRestartingWorkers { ProgressView() }
                ForEach(restartTargets) { target in
                    if let message = restartFailures[target.id] {
                        VStack(alignment: .leading) {
                            Text(target.displayName).font(HanlinTypography.caption)
                            Text(message).foregroundStyle(.red)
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

    private var restartWorkersBlocked: Bool {
        isRestartingWorkers || provider.isPerformingAdministration
            || provider.persistentLoadState != .loaded
    }

    private func restartWorkers() {
        guard !restartWorkersBlocked else { return }
        let selectedServers = provider.servers.filter {
            provider.statuses[$0.id]?.state == .running
        }
        isRestartingWorkers = true
        restartTargets = selectedServers
        restartFailures = [:]
        Task { @MainActor in
            defer { isRestartingWorkers = false }
            for selected in selectedServers {
                do {
                    guard let current = provider.servers.first(where: { $0.id == selected.id }) else {
                        throw MCPError.serverNotFound
                    }
                    guard provider.statuses[current.id]?.state == .running else { continue }
                    try await provider.restartReporting(current)
                } catch {
                    restartFailures[selected.id] = error.localizedDescription
                }
            }
        }
    }
}

struct MCPServerDiagnosticsView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isSavingPreload = false
    @State private var preloadFailure: (serverID: UUID, message: String)?
    @State private var isPerformingRuntimeAction = false
    @State private var runtimeFailure: (serverID: UUID, message: String)?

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
                HStack {
                    Button(MCPL10n.string("Start")) {
                        performRuntimeAction { try await provider.startReporting($0) }
                    }
                    .disabled(!canStart || runtimeControlsBlocked)
                    Button(MCPL10n.string("Stop")) {
                        performRuntimeAction { try await provider.stopReporting($0) }
                    }
                    .disabled(!canStop || runtimeControlsBlocked)
                    Button(MCPL10n.string("Restart")) {
                        performRuntimeAction { try await provider.restartReporting($0) }
                    }
                    .disabled(!canRestart || runtimeControlsBlocked)
                }
                Button(MCPL10n.string("Refresh tools")) {
                    performRuntimeAction { try await provider.refreshToolsReporting($0) }
                }
                .disabled(status.state != .running || runtimeControlsBlocked)
                if isPerformingRuntimeAction { ProgressView() }
                if let runtimeFailure, runtimeFailure.serverID == server.id {
                    Text(runtimeFailure.message).foregroundStyle(.red)
                }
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
                    .disabled(isSavingPreload || isPerformingRuntimeAction || provider.isPerformingAdministration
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

    private var runtimeControlsBlocked: Bool {
        isPerformingRuntimeAction || isSavingPreload
            || provider.isPerformingAdministration || provider.persistentLoadState != .loaded
    }

    private func performRuntimeAction(
        _ action: @escaping @MainActor (MCPServerDescriptor) async throws -> Void
    ) {
        guard !runtimeControlsBlocked else { return }
        let selectedServerID = server.id
        isPerformingRuntimeAction = true
        runtimeFailure = nil
        Task { @MainActor in
            defer { isPerformingRuntimeAction = false }
            do {
                guard let current = provider.servers.first(where: { $0.id == selectedServerID }) else {
                    throw MCPError.serverNotFound
                }
                try await action(current)
            } catch {
                runtimeFailure = (selectedServerID, error.localizedDescription)
            }
        }
    }

    private func savePreload(_ value: Bool) {
        guard !isSavingPreload, !isPerformingRuntimeAction, !provider.isPerformingAdministration,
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
