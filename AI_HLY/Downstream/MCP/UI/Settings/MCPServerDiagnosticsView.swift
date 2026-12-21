import HanlinPresentationKit
import SwiftUI

struct MCPDiagnosticsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var provider = MCPRuntimeProvider.shared

    var body: some View {
        List {
            Section(MCPL10n.string("Node host status")) {
                MCPRuntimeStatusView(snapshot: provider.runtimeSnapshot)
                NavigationLink {
                    MCPServerLogsView(server: nil)
                } label: {
                    HanlinSettingsRowLabel(
                        title: MCPL10n.string("View runtime logs"),
                        symbol: "doc.text.magnifyingglass",
                        palette: .slate
                    )
                }
            }
            Section(MCPL10n.string("Servers")) {
                ForEach(provider.servers) { server in
                    NavigationLink {
                        MCPServerDiagnosticsView(server: server)
                    } label: {
                        HanlinSettingsRowLabel(
                            title: server.displayName,
                            symbol: server.remoteConfiguration == nil ? "puzzlepiece.extension.fill" : "network",
                            palette: .teal
                        )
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
        .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
        .navigationTitle(MCPL10n.string("Advanced & Diagnostics"))
        .task { await provider.loadIfNeeded(startHost: false) }
    }
}

struct MCPServerDiagnosticsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var provider = MCPRuntimeProvider.shared
    @State private var isSavingPreload = false
    @State private var preloadFailure: (serverID: UUID, message: String)?
    @State private var selectedEntryPoint: String
    @State private var relativeEntryPointText: String
    @State private var argumentsText: String
    @State private var isSavingConfiguration = false
    @State private var configurationError: String?
    @State private var configurationSaved = false

    let server: MCPServerDescriptor

    init(server: MCPServerDescriptor) {
        self.server = server
        _selectedEntryPoint = State(initialValue: server.entryPoint)
        _relativeEntryPointText = State(
            initialValue: server.entryPointRelativePath
                ?? Self.deriveRelativeEntryPoint(server.entryPoint, packageRoot: server.packageRoot)
                ?? ""
        )
        _argumentsText = State(initialValue: server.arguments.joined(separator: " "))
    }

    private var activeServer: MCPServerDescriptor {
        provider.servers.first(where: { $0.id == server.id }) ?? server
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
                HStack(spacing: 10) {
                    Button {
                        Task { await provider.start(activeServer) }
                    } label: {
                        Label(MCPL10n.string("Start"), systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(!canStart)

                    Button {
                        Task { await provider.stop(activeServer) }
                    } label: {
                        Label(MCPL10n.string("Stop"), systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(HanlinBadgePalette.coral.accentColor)
                    .disabled(!canStop)

                    Button {
                        Task { await provider.restart(activeServer) }
                    } label: {
                        Label(MCPL10n.string("Restart"), systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(!canRestart)
                }
                .controlSize(.small)
                .padding(.vertical, 4)

                Button {
                    Task { await provider.refreshTools(activeServer) }
                } label: {
                    HanlinSettingsRowLabel(
                        title: MCPL10n.string("Refresh tools"),
                        symbol: "arrow.triangle.2.circlepath",
                        palette: .azureSky,
                        isDimmed: status.state != .running
                    )
                }
                .buttonStyle(.plain)
                .disabled(status.state != .running)

                NavigationLink {
                    MCPServerToolsView(server: activeServer)
                } label: {
                    HanlinSettingsRowLabel(
                        title: MCPL10n.string("View tools"),
                        symbol: "wrench.and.screwdriver.fill",
                        palette: .teal
                    )
                }
                NavigationLink {
                    MCPServerLogsView(server: activeServer)
                } label: {
                    HanlinSettingsRowLabel(
                        title: MCPL10n.string("View logs"),
                        symbol: "doc.text.magnifyingglass",
                        palette: .slate
                    )
                }
            }

            if activeServer.remoteConfiguration == nil {
                Section(MCPL10n.string("Launch configuration")) {
                    LabeledContent(MCPL10n.string("Package"), value: activeServer.packageName)
                    LabeledContent(MCPL10n.string("Version"), value: activeServer.resolvedVersion)

                    if let options = activeServer.entryPointOptions, options.count > 1 {
                        Picker(MCPL10n.string("Bin"), selection: $selectedEntryPoint) {
                            ForEach(options) { option in
                                Text(option.binName ?? option.entryPoint).tag(option.entryPoint)
                            }
                        }
                        .onChange(of: selectedEntryPoint) { _, entryPoint in
                            relativeEntryPointText = Self.deriveRelativeEntryPoint(
                                entryPoint,
                                packageRoot: activeServer.packageRoot
                            ) ?? relativeEntryPointText
                        }
                    }

                    LabeledContent(MCPL10n.string("Relative entry point")) {
                        TextField("dist/index.js", text: $relativeEntryPointText)
                            .font(HanlinTypography.caption.monospaced())
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    LabeledContent(MCPL10n.string("Arguments")) {
                        TextField(MCPL10n.string("Arguments"), text: $argumentsText)
                            .font(HanlinTypography.caption.monospaced())
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Button {
                        saveLaunchConfiguration()
                    } label: {
                        HStack {
                            Text(MCPL10n.string("Save"))
                            Spacer()
                            if isSavingConfiguration {
                                ProgressView().controlSize(.small)
                            } else if configurationSaved {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .disabled(isSavingConfiguration || provider.isPerformingAdministration)

                    if let configurationError {
                        Text(configurationError)
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section(MCPL10n.string("Compatibility")) {
                    ForEach(activeServer.compatibility.findings) { finding in
                        Label {
                            Text(finding.localizedMessage)
                                .font(HanlinTypography.footnote)
                        } icon: {
                            Image(systemName: compatibilityIcon(for: finding))
                                .foregroundStyle(compatibilityTint(for: finding))
                        }
                    }
                    LabeledContent(
                        MCPL10n.string("Runtime probe"),
                        value: activeServer.compatibility.runtimeProbePassed
                            ? MCPL10n.string("Passed")
                            : MCPL10n.string("Pending")
                    )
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
        .formStyle(.grouped)
        .contentMargins(.horizontal, horizontalSizeClass == .regular ? 72 : 0, for: .scrollContent)
        .navigationTitle(MCPL10n.string("Advanced & Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func saveLaunchConfiguration() {
        guard !isSavingConfiguration, !provider.isPerformingAdministration else { return }
        let selectedServerID = server.id
        isSavingConfiguration = true
        configurationError = nil
        configurationSaved = false
        Task { @MainActor in
            defer { isSavingConfiguration = false }
            do {
                guard var current = provider.servers.first(where: { $0.id == selectedServerID }) else {
                    throw MCPError.serverNotFound
                }
                current.entryPoint = selectedEntryPoint
                if let options = current.entryPointOptions {
                    current.binName = options.first(where: { $0.entryPoint == selectedEntryPoint })?.binName
                }
                let trimmedRelative = relativeEntryPointText.trimmingCharacters(in: .whitespacesAndNewlines)
                current.entryPointRelativePath = trimmedRelative.isEmpty ? nil : trimmedRelative
                current.arguments = argumentsText.split { $0.isWhitespace }.map(String.init)
                _ = try await provider.updateSettingsReporting(.init(server: current), for: selectedServerID)
                configurationSaved = true
            } catch {
                configurationError = error.localizedDescription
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

    private func compatibilityIcon(for finding: MCPCompatibilityFinding) -> String {
        switch finding.severity {
        case .info: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .unsupported: "xmark.octagon.fill"
        }
    }

    private func compatibilityTint(for finding: MCPCompatibilityFinding) -> Color {
        switch finding.severity {
        case .info: .green
        case .warning: .orange
        case .unsupported: .red
        }
    }

    private static func deriveRelativeEntryPoint(_ entryPoint: String, packageRoot: String) -> String? {
        let root = URL(fileURLWithPath: packageRoot, isDirectory: true).standardizedFileURL.path
        let entry = URL(fileURLWithPath: entryPoint).standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        guard entry.hasPrefix(prefix) else { return nil }
        return String(entry.dropFirst(prefix.count))
    }

    private var status: MCPServerStatus {
        provider.statuses[server.id] ?? MCPServerStatus(
            id: server.id,
            state: .stopped,
            toolCount: 0
        )
    }

    private var pathDiagnostics: MCPServerPathDiagnostics {
        MCPServerPathResolver().diagnostics(for: activeServer)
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
