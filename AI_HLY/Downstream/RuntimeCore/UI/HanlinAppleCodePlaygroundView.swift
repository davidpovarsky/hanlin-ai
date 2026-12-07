import HanlinLocalization
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinScriptDeviceServices

@MainActor
struct HanlinAppleCodePlaygroundView: View {
    @State private var session: HanlinApplePlaygroundSession
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("miniapps.studio.fontName") private var fontName = "Menlo"
    @AppStorage("miniapps.studio.fontSize") private var fontSize = 15.0
    @State private var showsRuns = false
    @State private var showsDiagnostics = false
    @State private var exporting = false
    @State private var importing = false
    @State private var exportDocument: ApplePlaygroundDocument?

    init(descriptor: HanlinAppleCapabilityDescriptor?, scope: ApplePlaygroundScope,
         consumer: ApplePlaygroundConsumer = .typeScript, importedSource: String? = nil) {
        _session = State(initialValue: HanlinApplePlaygroundSession(descriptor: descriptor,
            scope: scope, consumer: consumer, importedSource: importedSource))
    }
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Picker(text("playground.consumer"), selection: Binding(
                    get: { session.consumer }, set: { session.selectConsumer($0) })) {
                    ForEach(ApplePlaygroundConsumer.allCases.filter {
                        session.descriptor != nil || $0 != .native
                    }) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                if let operation = session.descriptor {
                    Text(operation.operationID).font(.caption.monospaced()).textSelection(.enabled)
                    Text(ApplePlaygroundText.localized(operation.summary)).font(.caption).foregroundStyle(.secondary)
                }
                if let snapshot = session.runtimeSnapshot {
                    Text(session.consumer.title + " · " + RuntimeL10n.string(snapshot.state.localizationKey))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if session.consumer == .native {
                    Text(text("playground.parametersHelp")).font(.caption).foregroundStyle(.secondary)
                } else if session.consumer.runtime == nil {
                    Text(text("playground.miniAppSourceHelp")).font(.caption).foregroundStyle(.secondary)
                }
                if session.conflict {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(text("playground.sourceConflict"), systemImage: "exclamationmark.triangle")
                        HStack {
                            Button(text("playground.reloadSource")) { session.reload() }
                            Button(text("playground.saveCopy")) { session.saveCopy() }
                        }
                    }
                    .font(.callout)
                    .padding(10)
                    .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal).padding(.vertical, 8)

            MiniAppsCodeEditor(text: Binding(get: { session.source }, set: { session.updateSource($0) }),
                selection: $session.selection, inspection: session.currentInspection,
                showsSuggestions: session.showsSuggestions,
                fontName: fontName, fontSize: fontSize,
                onApply: { session.apply($0) },
                onDocumentation: { session.selectedCompletion = $0.name })
                .accessibilityIdentifier("hanlin-apple-playground-editor")

            if let inspection = session.currentInspection {
                MiniAppsCodeInspectionView(inspection: inspection)
            }
            HStack {
                if let inspection = session.currentInspection, !inspection.diagnostics.isEmpty {
                    Button(text("playground.diagnostics") + " (\(inspection.diagnostics.count))") { showsDiagnostics = true }
                } else if let error = session.inspectionError {
                    Text(error).lineLimit(2).foregroundStyle(.secondary)
                }
                Spacer()
                if session.isDirty {
                    Image(systemName: "circle.fill").font(.system(size: 6))
                        .accessibilityLabel(text("playground.unsaved"))
                }
                Text(session.document?.path ?? session.consumer.fileName)
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
            }
            .font(.caption).padding(8)
        }
        .navigationTitle(text("playground.codeTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-apple-code-playground")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if session.consumer == .typeScript {
                    Button { session.run(compileOnly: true); showsRuns = true } label: {
                        Image(systemName: "checkmark.circle")
                    }
                    .accessibilityLabel(text("playground.validate"))
                    .disabled(scenePhase != .active || session.workspace == nil || session.conflict)
                }
                Button { session.run(); showsRuns = true } label: {
                    Image(systemName: "play.fill")
                }
                .accessibilityLabel(text("playground.run"))
                .disabled(!session.canRun || scenePhase != .active || session.workspace == nil || session.conflict)
                .accessibilityIdentifier("hanlin-apple-playground-run")
                Menu {
                    Button(text("playground.results"), systemImage: "list.bullet.rectangle") { showsRuns = true }
                    Button(text("playground.saveSource"), systemImage: "square.and.arrow.down") {
                        do { try session.save() } catch { session.error = error.localizedDescription }
                    }
                    Button(text("playground.regenerate"), systemImage: "curlybraces") { session.useGeneratedSnippet() }
                    Button(text("playground.exportSource"), systemImage: "square.and.arrow.up") {
                        exportDocument = .init(text: session.source); exporting = true
                    }
                    Button(text("playground.importSource"), systemImage: "square.and.arrow.down.on.square") { importing = true }
                    Button(text("playground.suggestions"), systemImage: "text.cursor") { session.showsSuggestions = true }
                    NavigationLink(RuntimeL10n.string("Runtime logs")) { RuntimeLogsView() }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(text("playground.editorActions"))
            }
        }
        .task { session.prepare(); await session.refreshRuntime() }
        .task(id: "\(session.version):\(session.selection.location):\(session.selectedCompletion ?? "")") {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            await session.inspect()
        }
        .task(id: session.version) {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if session.workspace != nil && !session.conflict {
                do { try session.save() } catch { session.error = error.localizedDescription }
            }
        }
        .task(id: session.consumer) { await session.refreshRuntime() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { session.preserveDraft() }
        }
        .onDisappear { session.preserveDraft() }
        .sheet(isPresented: $showsRuns) { ApplePlaygroundRunsView(session: session) }
        .sheet(isPresented: $showsDiagnostics) {
            MiniAppsCodeDiagnosticsView(diagnostics: session.currentInspection?.diagnostics ?? [])
        }
        .fileExporter(isPresented: $exporting, document: exportDocument,
                      contentType: UTType(filenameExtension: (session.consumer.fileName as NSString).pathExtension) ?? .plainText,
                      defaultFilename: session.consumer.fileName) { result in
            if case .failure(let error) = result { session.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .sourceCode, .json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                guard let source = String(data: data, encoding: .utf8) else {
                    throw MiniAppsDeveloperWorkspace.Failure.unsupportedText
                }
                session.updateSource(source); try session.save()
            } catch { session.error = error.localizedDescription }
        }
        .alert(text("playground.editorError"), isPresented: Binding(
            get: { session.error != nil }, set: { if !$0 { session.error = nil } })) {
                Button(text("playground.done"), role: .cancel) {}
            } message: { Text(session.error ?? "") }
    }
}

@MainActor
private struct ApplePlaygroundRunsView: View {
    @Bindable var session: HanlinApplePlaygroundSession
    @Environment(\.dismiss) private var dismiss
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    ApplePlaygroundSavedRunsView(scope: session.scope)
                } label: { Label(text("playground.savedRuns"), systemImage: "clock.arrow.circlepath") }
                if session.runs.isEmpty {
                    ContentUnavailableView(text("playground.noRuns"), systemImage: "play.circle")
                }
                ForEach(session.runs) { run in
                    Section {
                        LabeledContent(text("playground.status"), value: text("playground.state." + run.state.rawValue))
                        LabeledContent(text("playground.consumer"), value: run.consumer.title)
                        LabeledContent(text("playground.started"), value: run.startedAt.formatted())
                        if let completed = run.completedAt {
                            LabeledContent(text("playground.finished"), value: completed.formatted())
                        }
                        if !run.state.terminal {
                            Button(text("playground.cancel"), role: .destructive) { session.cancel(run) }
                                .disabled(run.state == .cancellationRequested)
                        }
                        if let failure = run.failure {
                            Text(failure).foregroundStyle(.red).textSelection(.enabled)
                        }
                        if let failure = run.retentionFailure {
                            Text(text("playground.receiptNotSaved") + "\n" + failure)
                                .foregroundStyle(.orange).textSelection(.enabled)
                        }
                        if let result = run.runtimeResult {
                            LabeledContent(text("playground.executionID"), value: result.executionID.uuidString)
                            LabeledContent(text("playground.durationMS"), value: result.durationMilliseconds.formatted())
                            if let code = result.exitCode { LabeledContent(text("playground.exitCode"), value: code.formatted()) }
                            if !result.stdout.isEmpty {
                                ApplePlaygroundCodeDisclosure(title: "stdout", code: result.stdout)
                            }
                            if !result.stderr.isEmpty {
                                ApplePlaygroundCodeDisclosure(title: "stderr", code: result.stderr)
                            }
                            if result.outputWasTruncated {
                                Text(text("playground.outputPreview")).font(.footnote).foregroundStyle(.secondary)
                            }
                            if let files = result.outputFiles {
                                ForEach(files.keys.sorted(), id: \.self) { key in
                                    if let file = files[key] {
                                        ShareLink(item: URL(fileURLWithPath: file.path)) {
                                            Label(text("playground.exportOutput") + " · " + key, systemImage: "square.and.arrow.up")
                                        }
                                    }
                                }
                            }
                        }
                        if !run.output.isEmpty {
                            ApplePlaygroundCodeDisclosure(title: text("playground.completeReceipt"), code: run.output)
                        }
                        if let file = session.resultFile(run) {
                            ShareLink(item: file) {
                                Label(text("playground.exportReceipt"), systemImage: "square.and.arrow.up")
                            }
                        }
                        Text(run.sourceSHA256).font(.caption2.monospaced()).textSelection(.enabled)
                    } header: { Text(run.operationID ?? text("playground.freeCode")) }
                }
            }
            .navigationTitle(text("playground.results"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(text("playground.done")) { dismiss() } } }
            .accessibilityIdentifier("hanlin-apple-playground-runs")
        }
    }
}
