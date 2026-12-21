import HanlinPresentationKit
import Observation
import SwiftUI

@MainActor
@Observable
private final class NodePackagesModel {
    var packageName = ""
    var version = ""
    var installed: [NodePackageDetails] = []
    var preview: NodePackageDetails?
    var probeOutput: String?
    var message: String?
    var isBusy = false
    private var operation: Task<Void, Never>?

    func reload() async {
        do { installed = try await AppRuntimeCore.shared.nodePackages.installed() }
        catch { message = error.localizedDescription }
    }

    func inspect() { run { self.preview = try await AppRuntimeCore.shared.nodePackages.preview(name: self.packageName, version: self.version.nilIfEmpty) } }
    func install() {
        run {
            self.preview = try await AppRuntimeCore.shared.nodePackages.install(name: self.packageName, version: self.version.nilIfEmpty)
            await self.reload()
        }
    }
    func update(_ item: NodePackageDetails) { packageName = item.name; version = ""; install() }
    func uninstall(_ item: NodePackageDetails) { run { try await AppRuntimeCore.shared.nodePackages.uninstall(name: item.name); await self.reload() } }
    func probe(_ item: NodePackageDetails) {
        run {
            let result = try await AppRuntimeCore.shared.nodePackages.probe(item)
            self.probeOutput = result.stdout + result.stderr
            if result.wasCancelled { throw CancellationError() }
            if result.didTimeOut { throw RuntimeCoreError.executionTimedOut }
            guard result.exitCode == 0 else {
                throw RuntimeCoreError.runtimeFailure(RuntimeL10n.string("Failed"))
            }
        }
    }
    func cancel() { operation?.cancel(); operation = nil; isBusy = false; message = RuntimeL10n.string("Cancelled") }

    private func run(markCompleted: Bool = true, _ body: @escaping @MainActor () async throws -> Void) {
        operation?.cancel()
        isBusy = true
        message = nil
        operation = Task {
            defer { self.isBusy = false }
            do {
                try await body()
                if markCompleted { self.message = RuntimeL10n.string("Completed") }
            }
            catch is CancellationError { self.message = RuntimeL10n.string("Cancelled") }
            catch { self.message = error.localizedDescription }
        }
    }
}

struct NodePackagesView: View {
    @State private var model = NodePackagesModel()

    private var hasPackageInput: Bool {
        !model.packageName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        List {
            Section {
                TextField(RuntimeL10n.string("Package name"), text: $model.packageName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-package-name-field")

                TextField(RuntimeL10n.string("Version or tag (optional)"), text: $model.version)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-version-field")

                HStack(spacing: 10) {
                    Button {
                        model.install()
                    } label: {
                        Label(RuntimeL10n.string("Install"), systemImage: "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(!hasPackageInput || model.isBusy)
                    .accessibilityIdentifier("hanlin-npm-install-button")

                    Button {
                        model.inspect()
                    } label: {
                        Label(RuntimeL10n.string("Preview"), systemImage: "doc.text.magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .disabled(!hasPackageInput || model.isBusy)
                    .accessibilityIdentifier("hanlin-npm-preview-button")

                    if model.isBusy {
                        Button(RuntimeL10n.string("Cancel"), role: .cancel) { model.cancel() }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)

                if model.isBusy {
                    ProgressView(RuntimeL10n.string("Resolving and verifying package"))
                        .accessibilityIdentifier("hanlin-npm-progress")
                }

                if let message = model.message {
                    Text(message)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-npm-message")
                }
            } header: {
                Text(RuntimeL10n.string("npm package"))
            } footer: {
                Text(RuntimeL10n.string("Packages are installed transactionally. Supported setup scripts run automatically."))
            }

            if let item = model.preview { NodePackageDetailsView(item: item) }

            Section(RuntimeL10n.string("Installed global packages")) {
                if model.installed.isEmpty {
                    HanlinEmptyStateView(
                        title: RuntimeL10n.string("No global Node packages"),
                        symbol: "shippingbox.fill",
                        palette: .emerald
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("hanlin-npm-empty-state")
                }

                ForEach(model.installed) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        NavigationLink {
                            List { NodePackageDetailsView(item: item) }
                                .listStyle(.insetGrouped)
                                .hanlinReadableSettingsLayout()
                                .navigationTitle(item.name)
                        } label: {
                            HStack(spacing: 12) {
                                HanlinLivelyIconBadge(symbol: "shippingbox.fill", palette: .emerald, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(HanlinTypography.body.weight(.medium))
                                    Text(item.version)
                                        .font(HanlinTypography.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Button {
                            model.probe(item)
                        } label: {
                            Label(RuntimeL10n.string("Import Probe"), systemImage: "checkmark.seal")
                                .font(HanlinTypography.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    }
                    .padding(.vertical, 2)
                    .accessibilityIdentifier("hanlin-npm-installed-item-\(item.name)")
                    .swipeActions {
                        Button(RuntimeL10n.string("Uninstall"), role: .destructive) { model.uninstall(item) }
                        Button(RuntimeL10n.string("Update")) { model.update(item) }.tint(.blue)
                    }
                }

                if let probeOutput = model.probeOutput {
                    Text(probeOutput)
                        .font(HanlinTypography.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(RuntimeL10n.string("Node Packages"))
        .task { await model.reload() }
        .refreshable { await model.reload() }
    }
}

private struct NodePackageDetailsView: View {
    let item: NodePackageDetails

    var body: some View {
        Section(RuntimeL10n.string("Package details")) {
            LabeledContent(RuntimeL10n.string("Package"), value: item.name)
            LabeledContent(RuntimeL10n.string("Version"), value: item.version)
            if let summary = item.summary { Text(summary) }
            LabeledContent(RuntimeL10n.string("Node requirement"), value: item.nodeRequirement ?? RuntimeL10n.string("Not specified"))
            LabeledContent(RuntimeL10n.string("Storage"), value: item.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? RuntimeL10n.string("Calculated after installation"))
            if let integrity = item.integrity { LabeledContent(RuntimeL10n.string("Integrity"), value: integrity).lineLimit(2).textSelection(.enabled) }
            if !item.dependencies.isEmpty { LabeledContent(RuntimeL10n.string("Dependencies"), value: item.dependencies.joined(separator: ", ")) }
            if let lifecycle = item.lifecycle {
                LabeledContent(RuntimeL10n.string("Lifecycle scripts"), value: lifecycle.actions.isEmpty ? RuntimeL10n.string("None") : RuntimeL10n.format("%d planned actions", lifecycle.actions.count))
                if !lifecycle.actions.isEmpty {
                    Text(RuntimeL10n.string("Supported setup scripts run automatically."))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(item.findings ?? []) { finding in
                Label(finding.message, systemImage: finding.severity == "unsupported" ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(HanlinTypography.caption)
                    .foregroundStyle(finding.severity == "unsupported" ? .red : .orange)
            }
        }
        .accessibilityIdentifier("hanlin-npm-preview-section")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
