import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import SwiftUI
import HanlinPlatformContracts

@MainActor
struct SkillDetailView: View {
    let skillID: HanlinSkillID

    @State private var descriptor: HanlinSkillDescriptor?
    @State private var record: StoredSkillRecord?
    @State private var instructionsText: String?
    @State private var isLoadingInstructions = true
    @State private var instructionLoadID = UUID()
    @State private var loadedStoreRevision: UInt64?
    @State private var persistenceError: SkillStore.PersistenceFailure?
    @State private var isOverride: Bool = false
    @State private var isCustomOrImported: Bool = false
    @State private var resources: [SkillResourceFile] = []

    @State private var showsModelInstructions = false
    @State private var showEditor: Bool = false
    @State private var showDeleteConfirm: Bool = false
    @State private var resourceToDelete: String? = nil
    @State private var previewResource: SkillResourceFile?
    @State private var resourcePreviewLoadID = UUID()
    @State private var resourcePreviewResult: (id: UUID, revision: UInt64, text: String?)?
    @State private var resourceDraftRequest: SkillResourceDraft.Request?
    @State private var resourceDraftError: String?
    @State private var presentedResourceSkillID: String?
    @State private var binaryMetadataResource: SkillResourceFile?
    @State private var resourceImportRequest: SkillResourceImportDraft.Request?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            headerSection
            statusSection
            SkillExecutionPlanSection(skillID: skillID, resources: resources)
            if isCustomOrImported || isOverride {
                summarySection
                instructionsSection
            }
            preferredToolsSection
            if !isCustomOrImported && !isOverride {
                Section {
                    // Keep the native localized disclosure label. A group-level
                    // identifier propagates into both independently readable texts.
                    DisclosureGroup(isExpanded: $showsModelInstructions) {
                        if showsModelInstructions {
                            Text(descriptor?.summary.preferredValue() ?? "")
                                .font(HanlinTypography.subheadline)
                                .accessibilityIdentifier("hanlin-skill-detail-description")
                            instructionBody
                        }
                    } label: {
                        Text(SkillL10n.string("Model instructions"))
                    }
                }
            }
            resourcesSection
            sourceMetadataSection
            actionsSection
        }
        .accessibilityIdentifier("hanlin-skill-detail-list")
        .navigationTitle(descriptor?.composerDisplayTitle ?? String(localized: "Skills", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            presentedResourceSkillID = skillID.rawValue
            loadSkillData()
            persistenceError = SkillStore.shared.persistenceFailure
        }
        .alert(SkillL10n.string("Error"), isPresented: Binding(
            get: { persistenceError != nil },
            set: { if !$0 { persistenceError = nil } }
        )) {
            Button(SkillL10n.string("Reload saved settings")) { reloadSavedSettings() }
            Button(SkillL10n.string("Close"), role: .cancel) { persistenceError = nil }
        } message: {
            Text(SkillL10n.string(persistenceError?.messageKey ?? "Error"))
        }
        .alert(SkillL10n.string("Error"), isPresented: Binding(
            get: { resourceDraftError != nil },
            set: { if !$0 { resourceDraftError = nil } }
        )) {
            Button(SkillL10n.string("Close"), role: .cancel) { resourceDraftError = nil }
        } message: {
            Text(resourceDraftError ?? "")
        }
        .onChange(of: skillID.rawValue) { _, current in
            // Shared State lets a suspended callback from an older View value
            // observe a real rebind before it accepts bytes or saves a draft.
            presentedResourceSkillID = current
            previewResource = nil
            resourcePreviewLoadID = UUID()
            resourcePreviewResult = nil
            resourceImportRequest = nil
            // Presentations and cached metadata belong to the previous Skill.
            // Refresh through the original loader and retire the previous instruction result.
            showEditor = false
            showDeleteConfirm = false
            resourceToDelete = nil
            resourceDraftRequest = nil
            resourceDraftError = nil
            binaryMetadataResource = nil
            loadSkillData()
        }
        .onChange(of: SkillStore.shared.revision) { _, current in
            // Keep the active editor's source inputs stable until it dismisses.
            guard !showEditor, loadedStoreRevision != current else { return }
            loadSkillData()
        }
        .onChange(of: showEditor) { _, isPresented in
            guard !isPresented, loadedStoreRevision != SkillStore.shared.revision else { return }
            loadSkillData()
        }
        .task(id: instructionLoadID) {
            guard let descriptor else {
                isLoadingInstructions = false
                return
            }
            let loadID = instructionLoadID
            let text = await HanlinSkillCatalog.shared.inspectInstalledInstructions(for: descriptor)
            guard !Task.isCancelled, instructionLoadID == loadID else { return }
            instructionsText = text
            isLoadingInstructions = false
        }
        .sheet(isPresented: $showEditor) {
            editorSheet
        }
        .sheet(item: $previewResource, onDismiss: {
            resourcePreviewLoadID = UUID()
            resourcePreviewResult = nil
        }) { res in
            resourcePreviewSheet(res)
        }
        .sheet(item: $resourceDraftRequest) { request in
            SkillResourceEditorView(
                request: request, presentedSkillID: skillID.rawValue,
                load: loadResourceDraft, save: saveResourceDraft,
                onSaved: loadSkillData
            )
            .id(request.id)
        }
        .sheet(item: $binaryMetadataResource) { res in
            binaryMetadataSheet(res)
        }
        .sheet(item: $resourceImportRequest) { request in
            SkillResourceImportView(
                request: request,
                isCurrent: {
                    resourceImportRequest?.id == request.id
                        && presentedResourceSkillID.map { Data($0.utf8) } == Data(request.source.skillID.utf8)
                },
                inspect: inspectResourceImport,
                commit: commitResourceImport,
                onSaved: loadSkillData
            )
            .id(request.id)
        }
        .onDisappear { resourceImportRequest = nil }
        .confirmationDialog(
            SkillL10n.string("Delete Skill"),
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(SkillL10n.string("Delete"), role: .destructive) {
                deleteSkill()
            }
            Button(SkillL10n.string("Cancel"), role: .cancel) {}
        } message: {
            Text(SkillL10n.string("Are you sure you want to delete this skill?"))
        }
        .confirmationDialog(
            Text("Delete Resource", bundle: HanlinLocalization.bundle),
            isPresented: Binding(
                get: { resourceToDelete != nil },
                set: { if !$0 { resourceToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(SkillL10n.string("Delete"), role: .destructive) {
                if let path = resourceToDelete {
                    deleteResource(path)
                    resourceToDelete = nil
                }
            }
            Button(SkillL10n.string("Cancel"), role: .cancel) {
                resourceToDelete = nil
            }
        } message: {
            Text("Are you sure you want to delete this resource?", bundle: HanlinLocalization.bundle)
        }
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(descriptor?.composerDisplayTitle ?? String(localized: "Skills", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.headline)
                            .accessibilityIdentifier("hanlin-skill-detail-title")
                    }

                    Spacer()

                    sourceBadge
                }
                HanlinToolIdentityEditor(key: HanlinToolIdentityKey.skill(skillID.rawValue),
                                         symbol: HanlinComposerCapabilities.skillSymbol(skillID.rawValue))
            }
            .padding(.vertical, 4)
        }
    }

    private var statusSection: some View {
        Section {
            HStack {
                Text(SkillL10n.string("Enabled"))
                Spacer()
                Toggle(hanlin: "", isOn: Binding(
                    get: { SkillStore.shared.isSkillEnabled(id: skillID) },
                    set: { newValue in
                        do {
                            try SkillStore.shared.setSkillEnabledPersisting(id: skillID, enabled: newValue)
                        } catch {
                            persistenceError = SkillStore.shared.persistenceFailure
                        }
                        loadSkillData()
                    }
                ))
                .labelsHidden()
                .accessibilityLabel(SkillL10n.string("Enabled"))
                .accessibilityIdentifier("hanlin-skill-detail-enable-toggle")
            }
        }
    }

    private var summarySection: some View {
        Section(header: Text(SkillL10n.string("Description"))) {
            Text(descriptor?.summary.preferredValue() ?? "")
                .font(HanlinTypography.subheadline)
                .accessibilityIdentifier("hanlin-skill-detail-description")
        }
    }

    private var instructionsSection: some View {
        Section(header: Text(SkillL10n.string("Instructions"))) {
            instructionBody
        }
    }

    @ViewBuilder private var instructionBody: some View {
        if isLoadingInstructions {
            ProgressView()
                .accessibilityIdentifier("hanlin-skill-detail-instructions-loading")
        } else if let instructionsText {
            if instructionsText.isEmpty {
                Text("No instructions provided.", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
            } else {
                Text(instructionsText)
                    .font(HanlinTypography.footnote.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("hanlin-skill-detail-instructions")
            }
        } else {
            Text("Unable to load resource.", bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.footnote)
                .foregroundColor(.secondary)
                .accessibilityIdentifier("hanlin-skill-detail-instructions-unavailable")
        }
    }

    private var preferredToolsSection: some View {
        Section(header: Text(SkillL10n.string("Preferred Tools"))) {
            let tools = descriptor?.preferredToolIDs ?? []
            if tools.isEmpty {
                Text("None specified.", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
            } else {
                SkillPreferredToolRows(names: tools)
            }
        }
    }

    private var resourcesSection: some View {
        Section(header: HStack {
            Text(SkillL10n.string("Resources"))
            Spacer()
            if isCustomOrImported {
                HStack(spacing: 12) {
                    Button {
                        startResourceImport()
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(HanlinTypography.caption)
                    }
                    .accessibilityIdentifier("hanlin-skill-detail-import-resource-button")

                    #if targetEnvironment(simulator) || DEBUG
                    Button {
                        importFixtureResource()
                    } label: {
                        Image(systemName: "doc.badge.plus")
                            .font(HanlinTypography.caption)
                    }
                    .accessibilityIdentifier("hanlin-skill-detail-import-fixture-resource-button")
                    #endif

                    Button {
                        startResourceDraft(path: nil)
                    } label: {
                        Image(systemName: "plus")
                            .font(HanlinTypography.caption)
                    }
                    .accessibilityIdentifier("hanlin-skill-detail-add-resource-button")
                }
            }
        }) {
            if resources.isEmpty {
                Text(SkillL10n.string("No resources"))
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
            } else {
                ForEach(resources) { res in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(res.relativePath)
                                .font(HanlinTypography.subheadline.monospaced())
                            Text(ByteCountFormatter.string(fromByteCount: res.byteCount, countStyle: .file))
                                .font(HanlinTypography.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if !res.isBinary {
                            Button(hanlin: "View") {
                                resourcePreviewLoadID = UUID()
                                resourcePreviewResult = nil
                                previewResource = res
                            }
                            .buttonStyle(.bordered)
                            .font(HanlinTypography.caption)
                            .accessibilityIdentifier("hanlin-skill-detail-view-resource-\(res.relativePath)")

                            if isCustomOrImported {
                                Button(hanlin: "Edit") {
                                    startEditingResource(res)
                                }
                                .buttonStyle(.bordered)
                                .font(HanlinTypography.caption)
                                .accessibilityIdentifier("hanlin-skill-detail-edit-resource-\(res.relativePath)")
                            }
                        } else {
                            Button {
                                binaryMetadataResource = res
                            } label: {
                                Text("Binary", bundle: HanlinLocalization.bundle)
                                    .font(HanlinTypography.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.1))
                                    .cornerRadius(4)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("hanlin-skill-detail-binary-resource-\(res.relativePath)")
                        }

                        if isCustomOrImported {
                            Button(role: .destructive) {
                                resourceToDelete = res.relativePath
                            } label: {
                                Image(systemName: "trash")
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("hanlin-skill-detail-delete-resource-\(res.relativePath)")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var sourceMetadataSection: some View {
        if let rec = record, (rec.originURL != nil || rec.sha256 != nil) {
            Section(header: Text("Package Origin & Integrity", bundle: HanlinLocalization.bundle)) {
                if let origin = rec.originURL {
                    LabeledContent(hanlin: "Origin URL", value: origin)
                        .accessibilityIdentifier("hanlin-skill-detail-origin-url")
                }
                if let sha = rec.sha256 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SHA-256", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.caption)
                            .foregroundColor(.secondary)
                        Text(sha)
                            .font(HanlinTypography.caption2.monospaced())
                            .foregroundColor(.primary)
                    }
                    .accessibilityIdentifier("hanlin-skill-detail-sha256")
                }
                LabeledContent(hanlin: "Installed", value: rec.installedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent(hanlin: "Updated", value: rec.updatedAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private var actionsSection: some View {
        Section {
            if isCustomOrImported {
                Button {
                    showEditor = true
                } label: {
                    Label(SkillL10n.string("Edit Skill"), systemImage: "pencil")
                }
                .accessibilityIdentifier("hanlin-skill-detail-edit-button")

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label(SkillL10n.string("Delete Skill"), systemImage: "trash")
                }
                .accessibilityIdentifier("hanlin-skill-detail-delete-button")

            } else if isOverride {
                Button {
                    showEditor = true
                } label: {
                    Label(SkillL10n.string("Edit Override"), systemImage: "pencil")
                }
                .accessibilityIdentifier("hanlin-skill-detail-edit-button")

                Button(role: .destructive) {
                    resetOverride()
                } label: {
                    Label(SkillL10n.string("Reset to Default"), systemImage: "arrow.uturn.backward")
                }
                .accessibilityIdentifier("hanlin-skill-detail-reset-button")

            } else {
                Button {
                    showEditor = true
                } label: {
                    Label(SkillL10n.string("Customize (Override)"), systemImage: "slider.horizontal.3")
                }
                .accessibilityIdentifier("hanlin-skill-detail-override-button")
            }
        }
    }

    private var sourceBadge: some View {
        let text: String
        let color: Color
        if isOverride {
            text = SkillL10n.string("Overrides")
            color = .orange
        } else if let rec = record {
            switch rec.sourceKind {
            case .custom:
                text = SkillL10n.string("Custom")
                color = .purple
            case .imported:
                text = String(localized: "Imported", table: "SkillSourceLabels", bundle: HanlinLocalization.bundle)
                color = .blue
            case .builtin:
                text = SkillL10n.string("System")
                color = .secondary
            case .appPackage:
                text = "Package"
                color = .teal
            }
        } else {
            text = SkillL10n.string("System")
            color = .secondary
        }

        return Text(text)
            .font(HanlinTypography.caption2)
            .bold()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .foregroundColor(color)
            .cornerRadius(6)
    }

    @ViewBuilder
    private var editorSheet: some View {
        if let rec = record, !isOverride {
            SkillEditorView(mode: .editCustom(rec)) {
                loadSkillData()
            }
        } else if let desc = descriptor {
            SkillEditorView(mode: .editOverride(baseSkill: desc, existingOverride: record)) {
                loadSkillData()
            }
        }
    }

    private func resourcePreviewSheet(_ res: SkillResourceFile) -> some View {
        let loadID = resourcePreviewLoadID
        let revision = SkillStore.shared.revision
        return NavigationStack {
            ScrollView {
                if let result = resourcePreviewResult,
                   result.id == loadID, result.revision == revision,
                   isCurrentResourcePreview(res, loadID: loadID, revision: revision) {
                    if let text = result.text {
                        Text(text)
                            .font(HanlinTypography.caption.monospaced())
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("Unable to load resource.", bundle: HanlinLocalization.bundle)
                            .foregroundColor(.secondary)
                            .padding()
                    }
                } else {
                    ProgressView()
                        .padding()
                }
            }
            .navigationTitle(res.relativePath)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(SkillL10n.string("Close")) {
                        previewResource = nil
                    }
                }
            }
        }
        .task(id: revision) {
            await loadResourcePreview(res, loadID: loadID, revision: revision)
        }
        .id(loadID)
    }

    private func isCurrentResourcePreview(_ res: SkillResourceFile, loadID: UUID,
                                          revision: UInt64) -> Bool {
        resourcePreviewLoadID == loadID
            && SkillStore.shared.revision == revision
            && previewResource?.relativePath.utf8.elementsEqual(res.relativePath.utf8) == true
            && presentedResourceSkillID?.utf8.elementsEqual(skillID.rawValue.utf8) == true
    }

    private func loadResourcePreview(_ res: SkillResourceFile, loadID: UUID,
                                     revision: UInt64) async {
        guard !Task.isCancelled,
              isCurrentResourcePreview(res, loadID: loadID, revision: revision) else { return }
        resourcePreviewResult = nil
        do {
            let source = try resourceSourceIdentity()
            guard let authorizedURL = SkillStore.shared.safeResourceURL(
                for: skillID, relativePath: res.relativePath
            ) else { throw SkillResourceDraft.Failure.unavailableSource }
            let url = authorizedURL.standardizedFileURL.resolvingSymlinksInPath()
            let original = try FileManager.default.attributesOfItem(atPath: url.path)
            guard original[.type] as? FileAttributeType == .typeRegular else {
                throw SkillResourceDraft.Failure.unavailableSource
            }

            // Match the original UTF-8 reader, using the editor's existing
            // detached-read/cancellation pattern. Cancellation retires the
            // result; it does not abort Foundation's in-progress file read.
            let worker = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                let text = try String(contentsOf: url, encoding: .utf8)
                try Task.checkCancellation()
                return text
            }
            let text = try await withTaskCancellationHandler {
                let value = try await worker.value
                try Task.checkCancellation()
                return value
            } onCancel: {
                worker.cancel()
            }

            guard !Task.isCancelled,
                  isCurrentResourcePreview(res, loadID: loadID, revision: revision) else { return }
            try SkillResourceDraft.requireSource(source, current: resourceSourceIdentity())
            guard let currentURL = SkillStore.shared.safeResourceURL(
                for: skillID, relativePath: res.relativePath
            ) else { throw SkillResourceDraft.Failure.changedSource }
            let resolved = currentURL.standardizedFileURL.resolvingSymlinksInPath()
            guard resolved.absoluteString.utf8.elementsEqual(url.absoluteString.utf8) else {
                throw SkillResourceDraft.Failure.changedSource
            }
            let current = try FileManager.default.attributesOfItem(atPath: resolved.path)
            guard current[.type] as? FileAttributeType == .typeRegular else {
                throw SkillResourceDraft.Failure.changedSource
            }
            let identityKeys: [FileAttributeKey] = [
                .systemNumber, .systemFileNumber, .size, .modificationDate
            ]
            guard identityKeys.allSatisfy({ key in
                guard let old = original[key] as? NSObject, let new = current[key] as? NSObject else { return false }
                return old.isEqual(new)
            }) else { throw SkillResourceDraft.Failure.changedSource }
            resourcePreviewResult = (loadID, revision, text)
        } catch {
            guard !Task.isCancelled,
                  isCurrentResourcePreview(res, loadID: loadID, revision: revision) else { return }
            resourcePreviewResult = (loadID, revision, nil)
        }
    }

    private func binaryMetadataSheet(_ res: SkillResourceFile) -> some View {
        NavigationStack {
            List {
                Section(header: Text("Binary Resource Info", bundle: HanlinLocalization.bundle)) {
                    LabeledContent(hanlin: "Relative Path", value: res.relativePath)
                    LabeledContent(hanlin: "File Size", value: ByteCountFormatter.string(fromByteCount: res.byteCount, countStyle: .file))
                    LabeledContent(hanlin: "Bytes", value: "\(res.byteCount)")
                    LabeledContent(hanlin: "MIME Type", value: res.mimeType)
                }
            }
            .navigationTitle(res.relativePath)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(hanlin: "Close") {
                        binaryMetadataResource = nil
                    }
                }
            }
        }
    }

    private func startEditingResource(_ res: SkillResourceFile) {
        startResourceDraft(path: res.relativePath)
    }

    private func startResourceDraft(path: String?) {
        do {
            let source = try resourceSourceIdentity()
            let normalized: String?
            if let path {
                guard let clean = SkillStore.normalizeRelativePath(path) else {
                    throw SkillResourceDraft.Failure.invalidPath
                }
                normalized = clean
            } else { normalized = nil }
            resourceDraftRequest = .init(source: source, path: normalized)
        } catch {
            resourceDraftError = SkillResourceEditingText.message(error)
        }
    }

    private func resourceSourceIdentity() throws -> SkillResourceDraft.SourceIdentity {
        let store = SkillStore.shared
        guard let presentedResourceSkillID,
              presentedResourceSkillID.utf8.elementsEqual(skillID.rawValue.utf8),
              let directory = store.directoryURL(for: skillID),
              let document = store.markdownDocument(for: skillID),
              document.name.utf8.elementsEqual(skillID.rawValue.utf8) else {
            throw SkillResourceDraft.Failure.unavailableSource
        }
        return .init(skillID: skillID.rawValue,
                     directory: directory.standardizedFileURL.resolvingSymlinksInPath(),
                     isOverride: store.hasOverride(for: skillID),
                     document: document.originalSource)
    }

    private func resourceTarget(for request: SkillResourceDraft.Request, path: String) throws
        -> (target: SkillResourceDraft.Target, safeURL: URL?) {
        let source = try resourceSourceIdentity()
        try SkillResourceDraft.requireSource(request.source, current: source)
        guard let clean = SkillStore.normalizeRelativePath(path) else {
            throw SkillResourceDraft.Failure.invalidPath
        }
        let candidate = source.directory.appendingPathComponent(clean)
        let exists: Bool
        do {
            // Attribute lookup also notices dangling links and directories.
            // A failed/unreadable lookup is never an absent editable resource.
            _ = try FileManager.default.attributesOfItem(atPath: candidate.path)
            exists = true
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            exists = false
        } catch { throw SkillResourceDraft.Failure.unavailableSource }
        let safeURL = SkillStore.shared.safeResourceURL(for: skillID, relativePath: clean)
        guard !exists || safeURL != nil else { throw SkillResourceDraft.Failure.unavailableSource }
        let metadata = try SkillResourceDraft.isPackageMetadata(
            normalizedPath: clean, safeURL: safeURL, directory: source.directory
        )
        return (.init(source: source, path: clean, exists: exists, isMetadata: metadata), safeURL)
    }

    private func loadResourceDraft(_ request: SkillResourceDraft.Request) async throws -> SkillResourceDraft.Loaded {
        guard let path = request.path else { throw SkillResourceDraft.Failure.invalidPath }
        let resolved = try resourceTarget(for: request, path: path)
        guard !resolved.target.isMetadata else { throw SkillResourceDraft.Failure.packageMetadata }
        guard resolved.target.exists, let url = resolved.safeURL else {
            throw SkillResourceDraft.Failure.unavailableSource
        }
        let loaded = try await SkillResourceDraft.readAuthorizedText(
            request: request, path: resolved.target.path,
            url: url.standardizedFileURL.resolvingSymlinksInPath()
        )
        try Task.checkCancellation()
        let current = try resourceTarget(for: request, path: path)
        guard current.target.exists, !current.target.isMetadata else {
            throw SkillResourceDraft.Failure.changedSource
        }
        try SkillResourceDraft.requireLoaded(loaded, for: request)
        return loaded
    }

    private func saveResourceDraft(_ request: SkillResourceDraft.Request,
                                   loaded: SkillResourceDraft.Loaded?, path: String, content: String) throws {
        let resolved = try resourceTarget(for: request, path: path)
        let currentBytes: Data?
        if request.path != nil {
            guard let url = resolved.safeURL, resolved.target.exists else {
                throw SkillResourceDraft.Failure.unavailableSource
            }
            currentBytes = try Data(contentsOf: url)
        } else { currentBytes = nil }
        try SkillResourceDraft.requireSave(
            request: request, loaded: loaded, target: resolved.target, currentBytes: currentBytes
        )
        // Same-process comparison and the original Store transaction are in one
        // synchronous turn. The Store retains its own cross-process authority.
        try SkillStore.shared.addOrUpdateTextResource(
            for: skillID, relativePath: resolved.target.path, content: content
        )
    }

    private func importFixtureResource() {
        let fixturePath = "references/fixture.txt"
        let fixtureContent = "Deterministic fixture resource content for UI acceptance."
        do {
            try SkillStore.shared.addOrUpdateTextResource(for: skillID, relativePath: fixturePath, content: fixtureContent)
            loadSkillData()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure ?? .init(kind: .write, detail: error.localizedDescription)
        }
    }

    private func startResourceImport() {
        guard isCustomOrImported else { return }
        do {
            resourceImportRequest = .init(source: try resourceSourceIdentity(), path: nil)
        } catch {
            resourceDraftError = SkillResourceImportText.message(error)
        }
    }

    private func requireCurrentResourceImport(_ request: SkillResourceImportDraft.Request) throws {
        guard resourceImportRequest?.id == request.id,
              let presentedResourceSkillID,
              presentedResourceSkillID.utf8.elementsEqual(request.source.skillID.utf8) else {
            throw SkillResourceDraft.Failure.changedSource
        }
        try SkillResourceDraft.requireSource(request.source, current: resourceSourceIdentity())
    }

    private func inspectResourceImport(_ request: SkillResourceImportDraft.Request,
                                       selection: SkillResourceImportDraft.Selection,
                                       path: String) async throws -> SkillResourceImportDraft.Review {
        try requireCurrentResourceImport(request)
        let resolved = try resourceTarget(for: request, path: path)
        let review = try await SkillResourceImportDraft.inspect(
            request: request, selection: selection, enteredPath: path,
            target: resolved.target, safeURL: resolved.safeURL
        )
        try Task.checkCancellation()
        try requireCurrentResourceImport(request)
        let current = try resourceTarget(for: request, path: review.normalizedPath)
        try SkillResourceImportDraft.requireTarget(request: request, target: current.target)
        guard current.target.path.utf8.elementsEqual(review.normalizedPath.utf8),
              current.target.exists == review.replacesExisting else {
            throw SkillResourceImportDraft.Failure.changedDestination
        }
        return review
    }

    private func commitResourceImport(_ request: SkillResourceImportDraft.Request,
                                      selection: SkillResourceImportDraft.Selection,
                                      review: SkillResourceImportDraft.Review) throws {
        try requireCurrentResourceImport(request)
        let current = try resourceTarget(for: request, path: review.normalizedPath)
        try SkillResourceImportDraft.requireCommit(
            review, request: request, selection: selection,
            target: current.target, safeURL: current.safeURL
        )
        // Fresh exact source/target/selected bytes and the original Store copy
        // share one synchronous turn. The original Store owns publication/CAS.
        try SkillStore.shared.addResourceFile(
            for: skillID, relativePath: current.target.path, sourceFileURL: selection.payloadURL
        )
    }

    private func deleteResource(_ relativePath: String) {
        do {
            try SkillStore.shared.deleteResource(for: skillID, relativePath: relativePath)
            loadSkillData()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure ?? .init(kind: .write, detail: error.localizedDescription)
        }
    }

    private func loadSkillData() {
        // An older sheet callback must not reload its former Skill after a rebind.
        guard let presentedResourceSkillID,
              presentedResourceSkillID.utf8.elementsEqual(skillID.rawValue.utf8) else { return }
        let store = SkillStore.shared
        isOverride = store.hasOverride(for: skillID)

        let allRecords = store.allStoredRecords()
        record = allRecords.first(where: { $0.descriptor.id == skillID })
        isCustomOrImported = (record != nil && !record!.isOverride)

        let catalog = HanlinSkillCatalog.shared
        // Inspection uses installed metadata; execution and instruction/resource
        // authority remain with the original catalog and runtime services.
        descriptor = catalog.allInstalledSkills().first { $0.id == skillID } ?? record?.descriptor

        resources = store.listResources(for: skillID)
        instructionsText = nil
        isLoadingInstructions = true
        instructionLoadID = UUID()
        loadedStoreRevision = store.revision
    }

    private func reloadSavedSettings() {
        do {
            try SkillStore.shared.retryStateRecovery()
            persistenceError = nil
            loadSkillData()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure
        }
    }

    private func resetOverride() {
        do {
            try SkillStore.shared.resetOverridePersisting(skillID: skillID)
            loadSkillData()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure
        }
    }

    private func deleteSkill() {
        do {
            try SkillStore.shared.deleteCustomSkillPersisting(skillID: skillID)
            dismiss()
        } catch {
            persistenceError = SkillStore.shared.persistenceFailure
        }
    }
}
