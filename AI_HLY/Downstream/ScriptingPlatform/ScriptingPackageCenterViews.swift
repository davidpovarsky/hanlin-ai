import HanlinPresentationKit
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinScriptStore
import HanlinScriptUI
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let hanlinScriptingPackage = UTType(importedAs: "com.hanlin.scripting-package")

    // Both products declare this canonical UTI for .scripting,
    // .hanlinNativeScript and .hanlinExpo. ZIP remains supported by the
    // same validating package pipeline; arbitrary documents are not admitted.
    static let hanlinMiniAppPackageTypes: [UTType] = [.hanlinScriptingPackage, .zip]
}

struct ScriptingPackageImportView: View {
    let platform: HanlinScriptingPlatform
    var initialImportURL: URL? = nil
    var existingImportAttemptID: UUID? = nil
    var onInstalled: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var showsImporter = false
    @State private var diagnosticsSelection: MiniAppImportDiagnosticsSelection?
    @State private var importPresentationID = UUID()
    @State private var didImportInitialURL = false
    @State private var ownedImportAttemptID: UUID?
    @State private var selectionTask: Task<Void, Never>?
    @State private var isPreparingImport = false
    @State private var isInstallingOwnImport = false
    @State private var installedPackageID: HanlinInstalledPackageID?
    @State private var installationFailure: String?

    init(platform: HanlinScriptingPlatform, initialImportURL: URL? = nil,
         existingImportAttemptID: UUID? = nil, onInstalled: (() -> Void)? = nil) {
        self.platform = platform
        self.initialImportURL = initialImportURL
        self.existingImportAttemptID = existingImportAttemptID
        self.onInstalled = onInstalled
        _ownedImportAttemptID = State(initialValue: existingImportAttemptID)
    }

    private var displayedAttemptID: UUID? { ownedImportAttemptID }
    private var isCurrentAttempt: Bool {
        guard let displayedAttemptID else { return false }
        return platform.currentImportAttemptID == displayedAttemptID
    }
    private var currentPreview: HanlinImportPreview? { isCurrentAttempt ? platform.preview : nil }
    private var currentFailure: String? {
        if let installationFailure { return installationFailure }
        if isCurrentAttempt, case let .failed(message) = platform.activity { return message }
        return nil
    }
    private var stagedDocumentPackages: [URL] {
        guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let contents = try? FileManager.default.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: nil) else {
            return []
        }
        let supported = Set(["scripting", "hanlinnativescript", "hanlinexpo", "zip"])
        return contents.filter { supported.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var body: some View {
        List {
            if installedPackageID != nil {
                Section {
                    Label(hanlin: "Package installed.", systemImage: "checkmark.circle")
                        .accessibilityIdentifier("hanlin-import-installed")
                }
            } else if displayedAttemptID != nil && !isCurrentAttempt
                        && !isPreparingImport && !isInstallingOwnImport {
                Section {
                    Text("This import is no longer active. Choose the package again.", bundle: HanlinLocalization.bundle)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-import-replaced")
                }
            }
            if let message = currentFailure {
                Section {
                    Label(hanlin: "This package could not be imported.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("hanlin-import-error-message")
                    DisclosureGroup {
                        Text(message).textSelection(.enabled)
                    } label: {
                        Text("Details", bundle: HanlinLocalization.bundle)
                    }
                } header: {
                    Text("Import Error", bundle: HanlinLocalization.bundle)
                        .accessibilityIdentifier("hanlin-import-error")
                }
            }

            if isCurrentAttempt, !platform.importDiagnostics.isEmpty, let attemptID = displayedAttemptID {
                Section {
                    Button {
                        diagnosticsSelection = .init(id: attemptID)
                    } label: {
                        Label(hanlin: "Review package diagnostics", systemImage: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier("hanlin-import-diagnostics-open")
                }
            }
            if let preview = currentPreview, let attemptID = displayedAttemptID {
                Section {
                    Button(hanlin: "Install") {
                        install(attemptID)
                    }
                    .accessibilityIdentifier("hanlin-package-install")
                    .disabled(!platform.canInstallPreview || isInstallingOwnImport
                        || platform.isInstallingImport(attemptID))
                    Button(hanlin: "Discard", role: .destructive) {
                        guard !isInstallingOwnImport, displayedAttemptID == attemptID else { return }
                        platform.discardPreview(expectedAttemptID: attemptID)
                        ownedImportAttemptID = nil
                        installationFailure = nil
                        diagnosticsSelection = nil
                    }
                    .disabled(isInstallingOwnImport || platform.isInstallingImport(attemptID))
                }
                ScriptingImportPreviewSections(preview: preview, platform: platform)
            } else {
                Section {
                    Button {
                        showsImporter = true
                    } label: {
                        Label(hanlin: "Import Script Package", systemImage: "doc.badge.plus")
                    }
                    .disabled(isInstallingOwnImport)
                    .accessibilityIdentifier("hanlin-file-importer")
                    Text("Choose a MiniApp package to review before installing.", bundle: HanlinLocalization.bundle)
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                }
                let stagedFiles = stagedDocumentPackages
                if !stagedFiles.isEmpty {
                    Section(hanlin: "Shared Packages") {
                        ForEach(stagedFiles, id: \.self) { fileURL in
                            Button {
                                print("HANLIN_IMPORT_PACKAGE_TAPPED url=\(fileURL.lastPathComponent)")
                                selectPackage(fileURL)
                            } label: {
                                HStack {
                                    Label(fileURL.deletingPathExtension().lastPathComponent, systemImage: "shippingbox")
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .disabled(isInstallingOwnImport)
                            .accessibilityIdentifier(fileURL.deletingPathExtension().lastPathComponent)
                            .accessibilityLabel(fileURL.deletingPathExtension().lastPathComponent)
                        }
                    }
                }
            }
        }
        // Keep presentation ownership outside the list's changing identity.
        // A window never adopts another window's global preview or result.
        .id(currentPreview == nil ? "browse" : "preview")
        .onAppear { platform.setImportPresentation(importPresentationID, visible: true) }
        .onDisappear {
            selectionTask?.cancel()
            platform.setImportPresentation(importPresentationID, visible: false)
        }
        .task {
            guard let initialImportURL, !didImportInitialURL else { return }
            didImportInitialURL = true
            selectPackage(initialImportURL)
        }
        .onChange(of: existingImportAttemptID) {
            selectionTask?.cancel()
            ownedImportAttemptID = existingImportAttemptID
            isPreparingImport = false
            installedPackageID = nil
            installationFailure = nil
            diagnosticsSelection = nil
        }
        .onChange(of: platform.importAttemptID) {
            if !isCurrentAttempt { diagnosticsSelection = nil }
        }
        .onChange(of: platform.activity, initial: true) {
            guard isCurrentAttempt, let attemptID = displayedAttemptID else {
                diagnosticsSelection = nil
                return
            }
            if platform.activity == .idle { diagnosticsSelection = nil }
            else if platform.activity != .importing && platform.activity != .installing,
                    platform.importDiagnostics.contains(where: { $0.category == "error" }) {
                diagnosticsSelection = .init(id: attemptID)
            }
        }
        .sheet(item: $diagnosticsSelection) { selection in
            NavigationStack {
                MiniAppImportDiagnosticsView(platform: platform, expectedAttemptID: selection.id)
            }
        }
        .accessibilityIdentifier("hanlin-package-import-list")
        .navigationTitle(Text("Import Package", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isPreparingImport || isInstallingOwnImport {
                ProgressView {
                    Text(isPreparingImport ? "Inspecting…" : "Installing…", bundle: HanlinLocalization.bundle)
                }
            }
        }
        .hanlinPackageFileImporter(isPresented: $showsImporter, platform: platform) { url in
            selectPackage(url)
        } onFailure: { attemptID in
            selectionTask?.cancel()
            ownedImportAttemptID = attemptID
            isPreparingImport = false
            installedPackageID = nil
            installationFailure = nil
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(hanlin: "Done") { dismiss() }
                    .accessibilityIdentifier("hanlin-package-import-done")
            }
        }
    }

    private func selectPackage(_ url: URL) {
        guard !isInstallingOwnImport else { return }
        selectionTask?.cancel()
        let attemptID = UUID()
        ownedImportAttemptID = attemptID
        installedPackageID = nil
        installationFailure = nil
        diagnosticsSelection = nil
        isPreparingImport = true
        selectionTask = Task {
            _ = await platform.importPackage(from: url, attemptID: attemptID)
            guard ownedImportAttemptID == attemptID else { return }
            isPreparingImport = false
            selectionTask = nil
        }
    }

    private func install(_ attemptID: UUID) {
        guard !isInstallingOwnImport, displayedAttemptID == attemptID else { return }
        isInstallingOwnImport = true
        installationFailure = nil
        Task {
            let result = await platform.installPreview(expectedAttemptID: attemptID)
            isInstallingOwnImport = false
            guard displayedAttemptID == attemptID else { return }
            switch result {
            case .installed(let packageID):
                installedPackageID = packageID
                onInstalled?()
            case .rejected(let message):
                installationFailure = message
            }
        }
    }
}

/// The same system picker and cancellation behavior are used by the catalog
/// and the original import screen. All selected files still enter the single
/// security-scoped staging, validation and installation pipeline.
extension View {
    @MainActor
    func hanlinPackageFileImporter(
        isPresented: Binding<Bool>,
        platform: HanlinScriptingPlatform,
        onSelection: @escaping @MainActor (URL) -> Void,
        onFailure: (@MainActor (UUID) -> Void)? = nil
    ) -> some View {
        fileImporter(
            isPresented: isPresented,
            allowedContentTypes: UTType.hanlinMiniAppPackageTypes,
            allowsMultipleSelection: false
        ) { result in
            Task { @MainActor in
                switch result {
                case let .success(urls):
                    if let url = urls.first { onSelection(url) }
                case let .failure(error):
                    let failure = error as NSError
                    guard failure.domain != NSCocoaErrorDomain
                        || failure.code != CocoaError.userCancelled.rawValue else { return }
                    let attemptID = platform.reportImportFailure(error)
                    onFailure?(attemptID)
                }
            }
        }
    }
}

private struct ScriptingImportPreviewSections: View {
    let preview: HanlinImportPreview
    let platform: HanlinScriptingPlatform

    var body: some View {
        Section(hanlin: "Package") {
            LabeledContent(hanlin: "Name", value: preview.manifest?.name ?? preview.source.originalFileName)
            if let version = preview.manifest?.version { LabeledContent(hanlin: "Version", value: version) }
            LabeledContent(hanlin: "Trust", value: preview.source.trust.rawValue)
            LabeledContent(hanlin: "SHA-256", value: String(preview.source.contentSHA256.prefix(16)) + "…")
        }
        if !capabilities.isEmpty {
            Section(hanlin: "Capabilities") {
                ForEach(capabilities, id: \.self) { capability in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(capability.rawValue)
                        if let request = preview.requestedCapabilities.first(where: { $0.capabilityID == capability }),
                           !request.purpose.isEmpty {
                            Text(request.purpose)
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        Section(hanlin: "Entry Points") {
            ForEach(preview.entrypoints, id: \.id) { entrypoint in
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent(entrypoint.kind.rawValue, value: entrypoint.sourcePath)
                    LabeledContent(hanlin: "Runtime", value: entrypoint.runtimeProfile.rawValue)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                    Text(runtimeReason(entrypoint.runtimeProfile))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        if !preview.findings.isEmpty {
            Section(hanlin: "Compatibility") {
                ForEach(Array(preview.findings.enumerated()), id: \.offset) { _, finding in
                    Label(
                        finding.message,
                        systemImage: finding.severity == .error ? "xmark.octagon" : "info.circle"
                    )
                    .foregroundStyle(finding.severity == .error ? Color.red : Color.secondary)
                }
            }
        }
    }

    private var capabilities: [HanlinCapabilityID] {
        Set(preview.requestedCapabilities.map(\.capabilityID)
            + (preview.manifest?.declaredCapabilities ?? []))
            .sorted { $0.rawValue < $1.rawValue }
    }

    private func runtimeReason(_ profile: HanlinRuntimeProfile) -> String {
        switch profile {
        case .scriptingJSC:
            return String(localized: "Original Scripting JavaScript and TypeScript use the compatibility runtime.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        case .hanlinQuickJS:
            return String(localized: "Hanlin manifest selected constrained JavaScript.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        case .hanlinNode:
            return String(localized: "Hanlin manifest selected a trusted Node worker.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        case .hanlinPython:
            return String(localized: "Python entrypoint requires trusted local execution.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        case .hanlinNativeScript:
            return String(localized: "NativeScript provides original native iOS APIs and Core UI.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        case .hanlinExpo:
            return String(localized: "Expo renders React Native and original Expo UI components.",
                table: "MiniAppRuntimeDescriptions", bundle: HanlinLocalization.bundle)
        }
    }
}

struct ScriptingInstalledPackageDetailView: View {
    let packageID: HanlinInstalledPackageID
    let platform: HanlinScriptingPlatform
    @Environment(\.dismiss) private var dismiss
    @State private var widgetInstances: [HanlinWidgetInstance] = []
    @State private var sourceInstanceID = ""
    @State private var newInstanceName = ""
    @State private var widgetInstanceError: String?
    @State private var storageDiagnostic: HanlinWidgetStorageDiagnostic?
    @State private var isRetryingPublication = false
    @State private var didAttemptAutoRepublish = false
    @State private var showsWidgetStatus = false
    @State private var widgetStatusText = ""
    @State private var isUninstalling = false
    @State private var uninstallWasNotAcknowledged = false
    @State private var isChangingVersion = false
    @State private var unacknowledgedVersionChangePackageID: HanlinInstalledPackageID?
    @State private var isChangingEnabledState = false
    @State private var unacknowledgedEnabledStatePackageID: HanlinInstalledPackageID?

    var body: some View {
        Group {
            if let package {
                installedPackageList(package)
            } else {
                ContentUnavailableView(hanlin: "Package Not Installed", systemImage: "shippingbox")
            }
        }
        .navigationTitle(package?.manifest?.name ?? "Script Package")
        .safeAreaInset(edge: .bottom) {
            if uninstallWasNotAcknowledged {
                Label(String(localized:
                    "Uninstall did not finish. The package may already have been removed. Check its current state before trying again.",
                    table: "MiniAppPackageLifecycle", bundle: HanlinLocalization.bundle),
                    systemImage: "exclamationmark.triangle")
                    .font(HanlinTypography.footnote)
                    .foregroundStyle(.red)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background)
                    .accessibilityIdentifier("hanlin-package-uninstall-error")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if unacknowledgedVersionChangePackageID == packageID {
                Label(String(localized:
                    "The version change did not finish. The package may already use the selected version. Check its current state before trying again.",
                    table: "MiniAppPackageLifecycle", bundle: HanlinLocalization.bundle),
                    systemImage: "exclamationmark.triangle")
                    .font(HanlinTypography.footnote)
                    .foregroundStyle(.red)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background)
                    .accessibilityIdentifier("hanlin-package-version-change-error")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if unacknowledgedEnabledStatePackageID == packageID {
                Label(String(localized:
                    "The enabled state change did not finish. The package's state may already have changed. Check its current state before trying again.",
                    table: "MiniAppPackageLifecycle", bundle: HanlinLocalization.bundle),
                    systemImage: "exclamationmark.triangle")
                    .font(HanlinTypography.footnote)
                    .foregroundStyle(.red)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background)
                    .accessibilityIdentifier("hanlin-package-enabled-state-error")
            }
        }
        .task(id: packageID) {
            loadWidgetInstances()
            if let package,
               package.enabled,
               hasNativeWidget(package),
               widgetInstances.isEmpty,
               !didAttemptAutoRepublish {
                didAttemptAutoRepublish = true
                _ = await platform.republishWidgets(for: packageID)
                loadWidgetInstances()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if let package, hasNativeWidget(package) {
                    Button {
                        let report = platform.storageConsistencyReport()?.redactedReportString ?? ""
                        let diagnostic = (storageDiagnostic ?? platform.widgetPublicationDiagnostic(for: packageID))?.redactedReportString ?? ""
                        widgetStatusText = [report, diagnostic].filter { !$0.isEmpty }.joined(separator: "\n\n")
                        showsWidgetStatus = true
                    } label: {
                        Label(String(localized: "Widget status", bundle: HanlinLocalization.bundle), systemImage: "waveform.path.ecg")
                    }
                    .accessibilityIdentifier("hanlin-widget-status")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(hanlin: "Done") {
                    dismiss()
                }
                .accessibilityIdentifier("hanlin-package-details-done")
            }
        }
        .alert(String(localized: "Widget status", bundle: HanlinLocalization.bundle), isPresented: $showsWidgetStatus) {
            Button(String(localized: "Copy Diagnostic", bundle: HanlinLocalization.bundle)) { UIPasteboard.general.string = widgetStatusText }
                .accessibilityIdentifier("hanlin-widget-status-copy")
            Button(String(localized: "Done", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(widgetStatusText)
        }
    }

    private var package: HanlinStoredPackageSnapshot? {
        platform.installedPackages.first { $0.record.installedPackageID == packageID }
    }

    private func hasNativeWidget(_ package: HanlinStoredPackageSnapshot) -> Bool {
        package.entrypoints.contains { $0.kind == .widget && $0.widgetEngine != nil && $0.widgetEngine != .legacy }
    }

    private func installedPackageList(_ package: HanlinStoredPackageSnapshot) -> some View {
        List {
            Section(hanlin: "Package") {
                LabeledContent(hanlin: "Name", value: package.manifest?.name ?? package.record.packageID.rawValue)
                LabeledContent(hanlin: "Version", value: package.record.version.rawValue)
                LabeledContent(hanlin: "Generation", value: String(package.record.activeGeneration))
                Toggle(hanlin: "Enabled", isOn: enabledBinding(for: package))
                    .disabled(isChangingEnabledState || isChangingVersion)
            }
            if HanlinMiniAppSystemEntrypoints.isAvailableForCurrentProduct {
                HanlinMiniAppCaptureSection(package: package, platform: platform)
            }
            Section(hanlin: "Entry Points") {
                ForEach(package.entrypoints, id: \.id) { entrypoint in
                    VStack(alignment: .leading) {
                        LabeledContent(entrypoint.kind.rawValue, value: entrypoint.sourcePath)
                        LabeledContent(hanlin: "Runtime", value: entrypoint.runtimeProfile.rawValue)
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if package.enabled, hasNativeWidget(package) {
                Section(hanlin: "Widget instances") {
                    ForEach(widgetInstances, id: \.entityID) { instance in
                        LabeledContent(instance.displayName, value: instance.engine.rawValue)
                        if instance.engine == .scriptwidget {
                            NavigationLink {
                                platform.scriptWidgetServicesView(for: instance.entityID)
                            } label: {
                                Label(hanlin: "Services and Data", systemImage: "slider.horizontal.3")
                            }
                            .accessibilityIdentifier("hanlin-widget-services-\(instance.entityID)")
                            MiniAppScriptWidgetActivityControls(platform: platform, entityID: instance.entityID)
                        }
                    }
                    Picker(hanlin: "Copy from", selection: $sourceInstanceID) {
                        ForEach(widgetInstances, id: \.entityID) { instance in
                            Text(instance.displayName).tag(instance.entityID)
                        }
                    }
                    TextField(hanlin: "Instance name", text: $newInstanceName)
                        .accessibilityIdentifier("hanlin-widget-instance-name")
                    Button(hanlin: "Create independent instance") {
                        do {
                            try platform.createWidgetInstance(from: sourceInstanceID, name: newInstanceName)
                            newInstanceName = ""
                            loadWidgetInstances()
                        } catch {
                            storageDiagnostic = HanlinScriptingPlatform.makePublicationDiagnostic(
                                for: packageID,
                                phase: .packageDetailsLoadInstances,
                                error: error,
                                storeDiagnostic: HanlinScriptExtensionStore.latestDiagnostic
                            )
                        }
                    }
                    .disabled(sourceInstanceID.isEmpty || newInstanceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("hanlin-widget-create-instance")
                    Text("Choose these names in the Home Screen widget configuration. Two placements selecting the same instance share state; separate instances keep independent state.", bundle: HanlinLocalization.bundle)
                        .font(HanlinTypography.caption).foregroundStyle(.secondary)

                    if let diag = storageDiagnostic ?? platform.widgetPublicationDiagnostic(for: packageID) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(diag.userFacingHeadline)
                                .font(HanlinTypography.subheadline.weight(.semibold))
                                .foregroundStyle(.red)
                                .accessibilityIdentifier("hanlin-widget-storage-error-headline")
                            Text("Diagnostic ID: \(diag.correlationID) • \(diag.phase.rawValue) (\(diag.decisionPoint.rawValue))", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("hanlin-widget-storage-diagnostic-id")
                            Text(diag.summary)
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 12) {
                                Button {
                                    guard !isRetryingPublication else { return }
                                    isRetryingPublication = true
                                    Task {
                                        defer { isRetryingPublication = false }
                                        _ = await platform.republishWidgets(for: packageID)
                                        loadWidgetInstances()
                                    }
                                } label: {
                                    Label(hanlin: "Retry Widget Publication", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(isRetryingPublication)
                                .accessibilityIdentifier("hanlin-widget-republish-retry")

                                Button {
                                    let report = platform.storageConsistencyReport()?.redactedReportString ?? diag.redactedReportString
                                    UIPasteboard.general.string = report
                                } label: {
                                    Label(hanlin: "Copy Diagnostic", systemImage: "doc.on.doc")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .accessibilityIdentifier("hanlin-widget-copy-diagnostic")
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    if let widgetInstanceError {
                        Text(widgetInstanceError)
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            if package.availableGenerations.count > 1 {
                Section(hanlin: "Versions") {
                    ForEach(package.availableGenerations.reversed(), id: \.self) { generation in
                        Button {
                            guard !isChangingVersion && !isChangingEnabledState else { return }
                            isChangingVersion = true
                            unacknowledgedVersionChangePackageID = nil
                            let selectedPackageID = packageID
                            Task { @MainActor in
                                defer { isChangingVersion = false }
                                if !(await platform.rollbackWithAcknowledgement(selectedPackageID, to: generation)) {
                                    unacknowledgedVersionChangePackageID = selectedPackageID
                                }
                            }
                        } label: {
                            HStack {
                                Text("Generation \(generation)", bundle: HanlinLocalization.bundle)
                                Spacer()
                                if generation == package.record.activeGeneration {
                                    Label(hanlin: "Active", systemImage: "checkmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(generation == package.record.activeGeneration || isChangingVersion || isChangingEnabledState)
                    }
                }
            }
            Section {
                Button(hanlin: "Uninstall", role: .destructive) {
                    guard !isUninstalling else { return }
                    isUninstalling = true
                    uninstallWasNotAcknowledged = false
                    Task {
                        defer { isUninstalling = false }
                        if await platform.uninstallWithAcknowledgement(packageID) {
                            dismiss()
                        } else {
                            uninstallWasNotAcknowledged = true
                        }
                    }
                }
                .disabled(isUninstalling)
                .accessibilityIdentifier("hanlin-package-uninstall")
            }
        }
    }

    private func enabledBinding(for package: HanlinStoredPackageSnapshot) -> Binding<Bool> {
        Binding(
            get: { package.enabled },
            set: { value in
                guard !isChangingEnabledState && !isChangingVersion else { return }
                isChangingEnabledState = true
                unacknowledgedEnabledStatePackageID = nil
                let selectedPackageID = packageID
                Task { @MainActor in
                    defer { isChangingEnabledState = false }
                    if !(await platform.setEnabledWithAcknowledgement(value, for: selectedPackageID)) {
                        unacknowledgedEnabledStatePackageID = selectedPackageID
                    }
                }
            }
        )
    }

    private func loadWidgetInstances() {
        do {
            widgetInstances = try platform.widgetInstances(for: packageID).filter { $0.engine != .legacy }
            if !widgetInstances.contains(where: { $0.entityID == sourceInstanceID }) {
                sourceInstanceID = widgetInstances.first(where: \.isDefault)?.entityID ?? widgetInstances.first?.entityID ?? ""
            }
            widgetInstanceError = nil
            storageDiagnostic = platform.widgetPublicationDiagnostic(for: packageID)
        } catch {
            widgetInstances = []
            sourceInstanceID = ""
            widgetInstanceError = nil
            storageDiagnostic = HanlinScriptingPlatform.makePublicationDiagnostic(
                for: packageID,
                phase: .packageDetailsLoadInstances,
                error: error,
                storeDiagnostic: HanlinScriptExtensionStore.latestDiagnostic
            )
        }
    }
}

private struct MiniAppScriptWidgetActivityControls: View {
    let platform: HanlinScriptingPlatform
    let entityID: String
    @State private var isRunning = false
    @State private var status: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { run(starting: true) } label: {
                    Label(hanlin: "Start Live Activity", systemImage: "waveform.path")
                }
                .accessibilityIdentifier("hanlin-widget-live-activity-start-" + entityID)
                Spacer()
                Menu {
                    Button(hanlin: "End Live Activities") { run(starting: false) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel(Text("Live Activities", bundle: HanlinLocalization.bundle))
                }
                .accessibilityIdentifier("hanlin-widget-live-activity-menu-" + entityID)
            }
            .buttonStyle(.borderless)
            .disabled(isRunning)
            if isRunning { ProgressView() }
            if let status { Text(status).font(HanlinTypography.footnote).foregroundStyle(.secondary) }
            if let failure { Text(failure).font(HanlinTypography.footnote).foregroundStyle(.red) }
        }
    }

    private func run(starting: Bool) {
        guard !isRunning else { return }
        isRunning = true
        failure = nil
        status = nil
        Task {
            defer { isRunning = false }
            do {
                if starting {
                    try await platform.startScriptWidgetLiveActivity(for: entityID)
                    status = String(localized: "Live Activity started.", bundle: HanlinLocalization.bundle)
                } else {
                    try await platform.endScriptWidgetLiveActivities(for: entityID)
                    status = String(localized: "Live Activities ended.", bundle: HanlinLocalization.bundle)
                }
            } catch { failure = error.localizedDescription }
        }
    }
}

struct ScriptingApplicationContainerView: View {
    let platform: HanlinScriptingPlatform
    let ownsApplicationLifetime: Bool
    private let onClose: (@MainActor () -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var didClose = false

    init(platform: HanlinScriptingPlatform, ownsApplicationLifetime: Bool = true,
         onClose: (@MainActor () -> Void)? = nil) {
        self.platform = platform
        self.ownsApplicationLifetime = ownsApplicationLifetime
        self.onClose = onClose
    }

    var body: some View {
        Group {
            if let controller = platform.activeNativeScriptController {
                nativeApplication(controller)
            } else if let controller = platform.activeExpoController {
                nativeApplication(controller)
            } else {
                NavigationStack {
                    Group {
                        if let model = platform.activeApplicationModel {
                            HanlinScriptUIView(model: model)
                        } else {
                            ContentUnavailableView(hanlin: "Script App Unavailable", systemImage: "exclamationmark.triangle")
                        }
                    }
                    .toolbar {
                        if ownsApplicationLifetime {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(hanlin: "Close", action: close)
                                    .accessibilityIdentifier("hanlin-script-app-close")
                            }
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("hanlin-script-app-presentation")
        .sheet(item: Binding(
            get: { platform.systemUIPresentation },
            set: { value in if value == nil { platform.cancelSystemUI() } }
        )) { presentation in
            HanlinScriptingSystemUIPresentationView(presentation: presentation) { result in
                platform.completeSystemUI(id: presentation.id, result: result)
            }
            .interactiveDismissDisabled()
        }
        .onDisappear {
            // An external invocation supplies its own close/return controls and
            // owns the runtime across this container's nested presentations.
            if ownsApplicationLifetime { closeRuntimeOnce() }
        }
    }

    // Native Expo and NativeScript own their original navigation hierarchy.
    // Do not wrap a native NavigationStack in a second host NavigationStack.
    // Expand only the container safe area; the native view controller's own
    // safeAreaLayoutGuide remains authoritative for text, controls and keyboard.
    private func nativeApplication(_ controller: UIViewController) -> some View {
        HanlinHostedViewController(controller: controller)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.container, edges: [.top, .bottom])
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(.container))
            .accessibilityIdentifier("hanlin-native-app-content")
            .overlay(alignment: .bottomTrailing) {
                if ownsApplicationLifetime {
                    // A compact independent close control takes no layout space
                    // and does not consume an additional navigation/safe-area bar.
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(12)
                    .accessibilityLabel(Text("Close", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-script-app-close")
                }
            }
    }

    private func closeRuntimeOnce() {
        guard !didClose else { return }
        didClose = true
        if let onClose { onClose() }
        else { platform.dismissActiveApplication() }
    }

    private func close() {
        closeRuntimeOnce()
        dismiss()
    }
}

private struct HanlinHostedViewController: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
