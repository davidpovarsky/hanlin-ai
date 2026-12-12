import SwiftUI

struct MCPServerInstallView: View {
    @State private var provider = MCPRuntimeProvider.shared
    @State private var packageInput = ""
    @State private var spec: MCPPackageSpec?
    @State private var preview: MCPPackageManifestPreview?
    @State private var selectedEntryPoint = ""
    @State private var errorMessage: String?
    @State private var importing = false
    @State private var working = false

    var body: some View {
        Form {
            Section(MCPL10n.string("Package source")) {
                TextField(MCPL10n.string("Package name or .tgz URL"), text: $packageInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-mcp-package-input")
                HStack {
                    Button(MCPL10n.string("Preview"), action: loadPreview)
                        .disabled(packageInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || working || provider.isPerformingAdministration)
                        .accessibilityIdentifier("hanlin-mcp-preview-button")
                    Button(MCPL10n.string("Import .tgz file")) { importing = true }
                        .disabled(working || provider.isPerformingAdministration)
                }
            }

            Section {
                Label(
                    MCPL10n.string("This package contains executable JavaScript and will run inside Hanlin's application sandbox. Install only packages you trust."),
                    systemImage: "exclamationmark.shield"
                )
                .font(HanlinTypography.callout)
            }

            if let preview {
                Section(MCPL10n.string("Preview")) {
                    LabeledContent(MCPL10n.string("Package"), value: preview.packageName)
                    LabeledContent(MCPL10n.string("Version"), value: preview.version)
                    if let summary = preview.summary { Text(summary) }
                    LabeledContent(MCPL10n.string("Node requirement"), value: preview.nodeRequirement ?? MCPL10n.string("Not specified"))
                    LabeledContent(MCPL10n.string("Dependencies"), value: "\(preview.dependencyCount)")
                    if preview.entryPoints.count > 1 {
                        Picker(MCPL10n.string("Entry point"), selection: $selectedEntryPoint) {
                            ForEach(preview.entryPoints, id: \.self) { entryPoint in
                                Text(entryPoint).tag(entryPoint)
                            }
                        }
                    } else if let entryPoint = preview.entryPoints.first {
                        LabeledContent(MCPL10n.string("Entry point"), value: entryPoint)
                    }
                    ForEach(preview.compatibility.findings) { finding in
                        Label(finding.localizedMessage, systemImage: findingIcon(finding.severity))
                            .foregroundStyle(findingColor(finding.severity))
                    }
                    Button(MCPL10n.string("Install"), action: install)
                        .buttonStyle(.borderedProminent)
                        .disabled(preview.compatibility.verdict == .unsupported || working || spec == nil
                            || provider.isPerformingAdministration)
                        .accessibilityIdentifier("hanlin-mcp-install-button")
                }
            }

            Section {
                MCPInstallProgressView(state: provider.installState)
                if case .installing = provider.installState {
                    Button(MCPL10n.string("Cancel"), role: .cancel) {
                        Task { await provider.cancelInstall() }
                    }
                }
            }
            if let errorMessage {
                if case .failed(_, let message, let rollbackMessage) = provider.installState,
                   errorMessage == [message, rollbackMessage].compactMap({ $0 }).joined(separator: "\n") {
                    // Keep the request error; the matching progress card already shows it.
                    EmptyView()
                } else {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("hanlin-mcp-error-message")
                    }
                }
            }
        }
        .navigationTitle(MCPL10n.string("Add MCP Server"))
        .fileImporter(isPresented: $importing, allowedContentTypes: [.mcpTGZ, .gzip]) { result in
            switch result {
            case .success(let url): loadLocalPreview(url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
    }

    private func loadPreview() {
        guard !working, !provider.isPerformingAdministration else { return }
        let input = packageInput
        working = true
        errorMessage = nil
        Task { @MainActor in
            defer { working = false }
            do {
                let parsed = try MCPPackageSpec(input)
                let loadedPreview = try await provider.preview(spec: parsed)
                // Publish the package and its preview together after this request succeeds.
                spec = parsed
                preview = loadedPreview
                selectedEntryPoint = loadedPreview.entryPoints.first ?? ""
                errorMessage = nil
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func loadLocalPreview(_ url: URL) {
        guard !working, !provider.isPerformingAdministration else { return }
        working = true
        errorMessage = nil
        Task { @MainActor in
            defer { working = false }
            do {
                let parsed = try MCPPackageSpec(localArchive: url)
                let loadedPreview = try await provider.preview(spec: parsed)
                spec = parsed
                preview = loadedPreview
                selectedEntryPoint = loadedPreview.entryPoints.first ?? ""
                packageInput = url.lastPathComponent
                errorMessage = nil
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func install() {
        guard !working, !provider.isPerformingAdministration,
              let spec, let preview, preview.compatibility.verdict != .unsupported else { return }
        // Install the displayed preview's package and selection, not later source-field edits.
        let entryPointOverride = preview.entryPoints.count == 1 ? nil : selectedEntryPoint
        working = true
        errorMessage = nil
        Task { @MainActor in
            defer { working = false }
            do {
                _ = try await provider.installReporting(spec: spec, entryPointOverride: entryPointOverride)
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func findingIcon(_ severity: MCPCompatibilityFinding.Severity) -> String {
        switch severity {
        case .info: "checkmark.shield"
        case .warning: "exclamationmark.triangle"
        case .unsupported: "xmark.octagon"
        }
    }

    private func findingColor(_ severity: MCPCompatibilityFinding.Severity) -> Color {
        switch severity {
        case .info: .blue
        case .warning: .orange
        case .unsupported: .red
        }
    }
}
