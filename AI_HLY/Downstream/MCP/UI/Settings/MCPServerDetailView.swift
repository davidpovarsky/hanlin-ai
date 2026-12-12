import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import SwiftUI

struct MCPServerDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var provider = MCPRuntimeProvider.shared
    @State private var draft: MCPServerDescriptor
    @State private var environment: [MCPEnvironmentDraft]
    @State private var replacingPackage = false
    @State private var replacementError: String?
    @State private var isUninstalling = false
    @State private var uninstallError: String?
    @State private var isSaving = false
    @State private var saveError: String?

    init(server: MCPServerDescriptor) {
        _draft = State(initialValue: server)
        _environment = State(initialValue: server.environment.map {
            MCPEnvironmentDraft(name: $0.name, value: $0.value ?? "", isSecret: $0.isSecret)
        })
    }

    var body: some View {
        Form {
            if requiresRepair {
                Section(MCPL10n.string("Installation repair")) {
                    Text(MCPL10n.string(
                        "This server installation is incomplete or uses an outdated path. Repair it by reinstalling the same version."
                    ))
                    Button(MCPL10n.string("Repair / Reinstall")) {
                        replacePackage(latestCompatible: false)
                    }
                    .disabled(replacingPackage || provider.isPerformingAdministration)
                    NavigationLink(MCPL10n.string("View diagnostics")) {
                        MCPServerDiagnosticsView(server: draft)
                    }
                }
            }
            Section(MCPL10n.string("Server")) {
                HanlinToolIdentityEditor(key: HanlinToolIdentityKey.mcp(draft.id.uuidString.lowercased()),
                                         symbol: "server.rack", icons: provider.presentationIcons(for: draft.id))
                TextField(MCPL10n.string("Display name"), text: $draft.displayName)
                LabeledContent(MCPL10n.string("Package"), value: draft.packageName)
                LabeledContent(MCPL10n.string("Version"), value: draft.resolvedVersion)
                if let options = draft.entryPointOptions, options.count > 1 {
                    Picker(MCPL10n.string("Bin"), selection: $draft.entryPoint) {
                        ForEach(options) { option in
                            Text(option.binName ?? option.entryPoint).tag(option.entryPoint)
                        }
                    }
                    .onChange(of: draft.entryPoint) { _, entryPoint in
                        draft.binName = options.first(where: { $0.entryPoint == entryPoint })?.binName
                        draft.entryPointRelativePath = relativeEntryPoint(
                            entryPoint,
                            packageRoot: draft.packageRoot
                        )
                    }
                }
                TextField(
                    MCPL10n.string("Relative entry point"),
                    text: Binding(
                        get: {
                            draft.entryPointRelativePath
                                ?? relativeEntryPoint(
                                    draft.entryPoint,
                                    packageRoot: draft.packageRoot
                                )
                                ?? ""
                        },
                        set: { draft.entryPointRelativePath = $0 }
                    )
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                TextField(
                    MCPL10n.string("Arguments"),
                    text: Binding(
                        get: { draft.arguments.joined(separator: " ") },
                        set: { draft.arguments = $0.split { $0.isWhitespace }.map(String.init) }
                    )
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                Toggle(MCPL10n.string("Enabled globally"), isOn: $draft.isGloballyEnabled)
                Toggle(MCPL10n.string("Enabled for new chats"), isOn: $draft.isEnabledForNewChats)
                NavigationLink(MCPL10n.string("Environment")) {
                    MCPServerEnvironmentView(variables: $environment)
                }
            }
            Section {
                NavigationLink(MCPL10n.string("Advanced & Diagnostics")) {
                    MCPServerDiagnosticsView(server: draft)
                }
            }
            Section(MCPL10n.string("Package management")) {
                Button(MCPL10n.string("Update")) { replacePackage(latestCompatible: true) }
                    .disabled(replacingPackage || provider.isPerformingAdministration)
                Button(MCPL10n.string("Repair / Reinstall")) {
                    replacePackage(latestCompatible: false)
                }
                    .disabled(replacingPackage || provider.isPerformingAdministration)
                if replacingPackage { MCPInstallProgressView(state: provider.installState) }
                if case .failed = provider.installState {
                    EmptyView()
                } else if let error = provider.lastError, error != saveError,
                          error != replacementError, error != uninstallError {
                    Text(error).foregroundStyle(.red)
                }
                if let replacementError {
                    Text(replacementError).foregroundStyle(.red)
                }
            }
            Section(MCPL10n.string("Compatibility")) {
                ForEach(draft.compatibility.findings) { finding in
                    Label(finding.localizedMessage, systemImage: finding.severity == .unsupported ? "xmark.octagon" : "exclamationmark.triangle")
                }
                LabeledContent(MCPL10n.string("Runtime probe"), value: draft.compatibility.runtimeProbePassed ? MCPL10n.string("Passed") : MCPL10n.string("Pending"))
            }
            Section {
                Button(MCPL10n.string("Uninstall"), role: .destructive, action: uninstall)
                    .disabled(replacingPackage || provider.isPerformingAdministration)
                if let uninstallError {
                    Text(uninstallError).foregroundStyle(.red)
                }
                if isUninstalling { ProgressView() }
            }
            if let saveError {
                Section { Text(saveError).foregroundStyle(.red) }
            }
            if isSaving { ProgressView() }
        }
        .disabled(isSaving || isUninstalling)
        .navigationTitle(draft.displayName)
        .toolbar {
            Button(MCPL10n.string("Save"), action: save)
                .disabled(isSaving || replacingPackage || isUninstalling || provider.isPerformingAdministration)
        }
    }

    private func save() {
        guard !isSaving, !replacingPackage, !isUninstalling, !provider.isPerformingAdministration else { return }
        let capturedServer = draft
        let capturedEnvironment = environment
        isSaving = true
        saveError = nil
        Task { @MainActor in
            defer { isSaving = false }
            do {
                _ = try await provider.updateSettingsReporting(
                    MCPServerSettings(server: capturedServer), for: capturedServer.id
                )
                // Keep the original environment preimage; the settings result may
                // include another editor's changes that this form has not observed.
                let committed = try await provider.updateEnvironmentReporting(
                    capturedEnvironment, for: capturedServer
                )
                draft = committed
                environment = committed.environment.map {
                    MCPEnvironmentDraft(name: $0.name, value: $0.value ?? "", isSecret: $0.isSecret)
                }
            } catch {
                // Settings may already be committed. Preserve the pending form
                // and original environment preimage without an automatic retry.
                saveError = error.localizedDescription
            }
        }
    }

    private func replacePackage(latestCompatible: Bool) {
        guard !replacingPackage, !isSaving, !isUninstalling, !provider.isPerformingAdministration else { return }
        let capturedServer = draft
        replacingPackage = true
        replacementError = nil
        Task { @MainActor in
            defer { replacingPackage = false }
            do {
                _ = try await provider.replacePackageReporting(
                    capturedServer, latestCompatible: latestCompatible
                )
                dismiss()
            } catch {
                replacementError = error.localizedDescription
            }
        }
    }

    private func uninstall() {
        guard !isUninstalling, !isSaving, !replacingPackage, !provider.isPerformingAdministration else { return }
        let capturedServer = draft
        isUninstalling = true
        uninstallError = nil
        Task { @MainActor in
            defer { isUninstalling = false }
            do {
                try await provider.uninstallReporting(capturedServer)
                dismiss()
            } catch {
                uninstallError = error.localizedDescription
            }
        }
    }

    private var requiresRepair: Bool {
        switch provider.statuses[draft.id]?.failure?.kind {
        case .packageInstallationMissing, .packagePathInvalid, .entryPointInvalid,
             .entryPointMissing, .registryMigrationFailed:
            true
        default:
            false
        }
    }

    private func relativeEntryPoint(_ entryPoint: String, packageRoot: String) -> String? {
        let root = URL(fileURLWithPath: packageRoot, isDirectory: true)
            .standardizedFileURL.path
        let entry = URL(fileURLWithPath: entryPoint).standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        guard entry.hasPrefix(prefix) else { return nil }
        return String(entry.dropFirst(prefix.count))
    }
}
