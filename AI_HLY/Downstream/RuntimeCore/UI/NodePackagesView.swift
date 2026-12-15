import Observation
import SwiftUI

@MainActor
@Observable
private final class NodePackagesModel {
    var packageName = ""
    var version = ""
    var installed: [NodePackageDetails] = []
    var installedLoadFailed = false
    var preview: NodePackageDetails?
    var probeOutput: String?
    var message: String?
    var isBusy = false
    private var operation: Task<Void, Never>?

    @ObservationIgnored private var refreshID = UUID()

    func reload() async {
        guard !isBusy else { return }
        message = nil
        do { try await refreshInstalled() }
        catch is CancellationError { return }
        catch { message = error.localizedDescription }
    }

    private func refreshInstalled() async throws {
        let id = UUID()
        refreshID = id
        do {
            let packages = try await AppRuntimeCore.shared.nodePackages.installed()
            guard refreshID == id, !Task.isCancelled else { throw CancellationError() }
            installed = packages
            installedLoadFailed = false
        } catch {
            guard refreshID == id, !Task.isCancelled, !(error is CancellationError) else {
                throw CancellationError()
            }
            installedLoadFailed = true
            throw error
        }
    }

    func inspect() {
        run {
            let item = try await AppRuntimeCore.shared.nodePackages.preview(name: self.packageName, version: self.version.nilIfEmpty)
            try Task.checkCancellation()
            self.preview = item
        }
    }
    func install() {
        run {
            let item = try await AppRuntimeCore.shared.nodePackages.install(name: self.packageName, version: self.version.nilIfEmpty)
            try Task.checkCancellation()
            self.preview = item
            try await self.refreshInstalled()
        }
    }
    func update(_ item: NodePackageDetails) { packageName = item.name; version = ""; install() }
    func uninstall(_ item: NodePackageDetails) {
        run {
            try await AppRuntimeCore.shared.nodePackages.uninstall(name: item.name)
            try Task.checkCancellation()
            try await self.refreshInstalled()
        }
    }
    func probe(_ item: NodePackageDetails) {
        run {
            let result = try await AppRuntimeCore.shared.nodePackages.probe(item)
            try Task.checkCancellation()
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
        refreshID = UUID()
        isBusy = true
        message = nil
        operation = Task {
            guard !Task.isCancelled else { return }
            defer { if !Task.isCancelled { self.isBusy = false } }
            do {
                try await body()
                guard !Task.isCancelled else { return }
                if markCompleted { self.message = RuntimeL10n.string("Completed") }
            }
            catch is CancellationError { if !Task.isCancelled { self.message = RuntimeL10n.string("Cancelled") } }
            catch { if !Task.isCancelled { self.message = error.localizedDescription } }
        }
    }
}

struct NodePackagesView: View {
    @State private var model = NodePackagesModel()

    var body: some View {
        List {
            Section(RuntimeL10n.string("npm package")) {
                TextField(RuntimeL10n.string("Package name"), text: $model.packageName)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-package-name-field")
                TextField(RuntimeL10n.string("Version or tag (optional)"), text: $model.version)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-npm-version-field")
                HStack(spacing: 16) {
                    Button(RuntimeL10n.string("Preview")) { model.inspect() }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("hanlin-npm-preview-button")
                    Button(RuntimeL10n.string("Install")) { model.install() }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("hanlin-npm-install-button")
                    if model.isBusy {
                        Button(RuntimeL10n.string("Cancel"), role: .cancel) { model.cancel() }
                            .buttonStyle(.borderless)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(model.packageName.isEmpty && !model.isBusy)
                if model.isBusy {
                    ProgressView(RuntimeL10n.string("Resolving and verifying package"))
                        .accessibilityIdentifier("hanlin-npm-progress")
                }
                if let message = model.message {
                    Text(message)
                        .font(HanlinTypography.caption)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-npm-message")
                }
            }

            if let item = model.preview { NodePackageDetailsView(item: item) }

            Section(RuntimeL10n.string("Installed global packages")) {
                if model.installed.isEmpty && !model.installedLoadFailed {
                    ContentUnavailableView(RuntimeL10n.string("No global Node packages"), systemImage: "shippingbox")
                        .accessibilityIdentifier("hanlin-npm-empty-state")
                }
                ForEach(model.installed) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        NavigationLink { List { NodePackageDetailsView(item: item) }.navigationTitle(item.name) } label: {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.version).font(HanlinTypography.caption).foregroundStyle(.secondary)
                            }
                        }
                        Button(RuntimeL10n.string("Import Probe")) { model.probe(item) }
                            .buttonStyle(.borderless)
                    }
                    .accessibilityIdentifier("hanlin-npm-installed-item-\(item.name)")
                    .swipeActions {
                        Button(RuntimeL10n.string("Uninstall"), role: .destructive) { model.uninstall(item) }
                        Button(RuntimeL10n.string("Update")) { model.update(item) }.tint(.blue)
                    }
                }
                if let probeOutput = model.probeOutput { Text(probeOutput).font(HanlinTypography.caption.monospaced()).textSelection(.enabled) }
            }

            Section { Text(RuntimeL10n.string("Packages are installed transactionally. Supported setup scripts run automatically.")) .font(HanlinTypography.caption).foregroundStyle(.secondary) }
        }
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
                if !lifecycle.actions.isEmpty { Text(RuntimeL10n.string("Supported setup scripts run automatically.")) .font(HanlinTypography.caption).foregroundStyle(.secondary) }
            }
            ForEach(item.findings ?? []) { finding in
                Label(finding.message, systemImage: finding.severity == "unsupported" ? "xmark.octagon" : "exclamationmark.triangle")
                    .font(HanlinTypography.caption)
            }
        }
        .accessibilityIdentifier("hanlin-npm-preview-section")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
