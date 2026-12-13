import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinScriptDeviceServices

/// Browses source files already retained in the original RuntimeCore workspaces.
/// Opening one creates a new editor under the current UI owner; it never resumes
/// a historical run or derives authority from file contents.
struct ApplePlaygroundSavedSource: Identifiable, Sendable {
    let url: URL
    let relativePath: String
    let workspaceName: String
    let modifiedAt: Date?
    var id: String { url.path }
    var consumer: ApplePlaygroundConsumer? {
        if relativePath.contains("example-expo") { return .expo }
        if relativePath.contains("example-nativescript") { return .nativeScript }
        if relativePath.contains("main-jsc") { return .javaScriptCore }
        switch url.pathExtension.lowercased() {
        case "ts", "tsx": return .typeScript
        case "js", "mjs": return .node
        case "py": return .python
        case "swift": return .swift
        default: return nil
        }
    }

    static func list(in root: URL) throws -> [Self] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        let outer = try MiniAppsDeveloperWorkspace(root: root)
        var sources: [Self] = []
        for entry in try outer.entries() where entry.isDirectory && entry.name.hasPrefix("developer-playground-") {
            try Task.checkCancellation()
            let workspace = try MiniAppsDeveloperWorkspace(root: outer.url(for: entry.path))
            var files = try workspace.entries().filter { !$0.isDirectory }
            let recovered = try workspace.url(for: "RecoveredDrafts")
            if fm.fileExists(atPath: recovered.path) { files += try workspace.sourceFiles(in: "RecoveredDrafts") }
            for file in files where ["ts", "tsx", "js", "mjs", "py", "swift", "json"].contains((file.path as NSString).pathExtension.lowercased()) {
                let url = try workspace.url(for: file.path)
                let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                sources.append(.init(url: url, relativePath: file.path, workspaceName: entry.name, modifiedAt: date))
            }
        }
        return sources.sorted { ($0.modifiedAt ?? .distantPast) > ($1.modifiedAt ?? .distantPast) }
    }

    func read() throws -> String {
        let workspace = try MiniAppsDeveloperWorkspace(root: url.deletingLastPathComponent())
        return try workspace.read(url.lastPathComponent).text
    }
}

@MainActor
struct ApplePlaygroundSavedSourcesView: View {
    let scope: ApplePlaygroundScope
    @State private var files: [ApplePlaygroundSavedSource] = []
    @State private var error: String?
    @State private var isLoading = false
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        List {
            NavigationLink {
                ApplePlaygroundSavedRunsView(scope: scope)
            } label: { Label(text("playground.savedRuns"), systemImage: "clock.arrow.circlepath") }
            if isLoading { ProgressView() }
            if let error { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            if files.isEmpty && !isLoading {
                ContentUnavailableView(text("playground.noSavedSources"), systemImage: "doc.text")
            }
            ForEach(files) { file in
                NavigationLink {
                    ApplePlaygroundSavedSourceView(file: file, scope: scope)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(file.relativePath, systemImage: "doc.text")
                        if let date = file.modifiedAt { Text(date.formatted()).font(.caption).foregroundStyle(.secondary) }
                        Text(file.workspaceName).font(.caption2).lineLimit(1).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(text("playground.savedSources"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        let root = RuntimeFileLayout.default.clients.appending(path: RuntimeFileLayout.Client.executions.rawValue)
        do {
            let worker = Task.detached(priority: .userInitiated) { try ApplePlaygroundSavedSource.list(in: root) }
            let found = try await withTaskCancellationHandler {
                let result = try await worker.value
                try Task.checkCancellation()
                return result
            } onCancel: { worker.cancel() }
            try Task.checkCancellation()
            files = found; error = nil
        } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
struct ApplePlaygroundSavedRunsView: View {
    let scope: ApplePlaygroundScope
    @State private var runs: [ApplePlaygroundSavedRun] = []
    @State private var error: String?
    @State private var isLoading = false
    @State private var loadID = UUID()
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        List {
            if isLoading { ProgressView() }
            if let error { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            if runs.isEmpty && !isLoading && error == nil {
                ContentUnavailableView(text("playground.noSavedRuns"), systemImage: "clock.arrow.circlepath")
            }
            ForEach(runs) { run in
                NavigationLink {
                    ApplePlaygroundSavedRunView(run: run, scope: scope)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(run.receipt?.operationID ?? text("playground.freeCode"))
                        if let receipt = run.receipt {
                            Text(text("playground.state." + receipt.state.rawValue))
                                .font(.caption).foregroundStyle(.secondary)
                            Text(receipt.startedAt.formatted()).font(.caption).foregroundStyle(.secondary)
                        } else if let failure = run.failure {
                            Text(failure).font(.caption).foregroundStyle(.orange)
                        }
                        Text(run.directory).font(.caption2.monospaced()).lineLimit(1)
                        Text(run.workspaceName).font(.caption2).lineLimit(1).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(text("playground.savedRuns"))
        .accessibilityIdentifier("hanlin-apple-playground-saved-runs")
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let request = UUID()
        loadID = request; isLoading = true
        defer { if loadID == request { isLoading = false } }
        let root = RuntimeFileLayout.default.clients.appending(path: RuntimeFileLayout.Client.executions.rawValue)
        do {
            let worker = Task.detached(priority: .userInitiated) { try ApplePlaygroundSavedRun.scan(in: root) }
            let found = try await withTaskCancellationHandler {
                let result = try await worker.value
                try Task.checkCancellation()
                return result
            } onCancel: { worker.cancel() }
            guard loadID == request else { return }
            runs = found.runs; error = found.diagnostic
        } catch is CancellationError {
        } catch {
            guard loadID == request, !Task.isCancelled else { return }
            runs = []; self.error = error.localizedDescription
        }
    }
}

@MainActor
private struct ApplePlaygroundSavedRunView: View {
    let run: ApplePlaygroundSavedRun
    let scope: ApplePlaygroundScope
    @State private var contents: ApplePlaygroundSavedRun.Contents?
    @State private var error: String?
    @State private var isLoading = false
    @State private var loadID = UUID()
    @State private var exporting = false
    @State private var exportDocument: ApplePlaygroundDocument?
    @State private var exportName = "receipt.json"
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        List {
            if isLoading { ProgressView() }
            if let error { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            if let contents {
                let receipt = contents.receipt
                Section {
                    LabeledContent(text("playground.status"), value: text("playground.state." + receipt.state.rawValue))
                    LabeledContent(text("playground.consumer"),
                        value: ApplePlaygroundConsumer(rawValue: receipt.consumer)?.title ?? receipt.consumer)
                    LabeledContent(text("playground.started"), value: receipt.startedAt.formatted())
                    if let completedAt = receipt.completedAt {
                        LabeledContent(text("playground.finished"), value: completedAt.formatted())
                    }
                    if let failure = receipt.error {
                        Text(failure).foregroundStyle(.red).textSelection(.enabled)
                    }
                    if let result = receipt.runtimeResult {
                        LabeledContent(text("playground.executionID"), value: result.executionID.uuidString)
                        LabeledContent(text("playground.durationMS"), value: result.durationMilliseconds.formatted())
                        if let code = result.exitCode {
                            LabeledContent(text("playground.exitCode"), value: code.formatted())
                        }
                        if !result.stdout.isEmpty { ApplePlaygroundCodeDisclosure(title: "stdout", code: result.stdout) }
                        if !result.stderr.isEmpty { ApplePlaygroundCodeDisclosure(title: "stderr", code: result.stderr) }
                        if result.outputWasTruncated {
                            Text(text("playground.outputPreview")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if !receipt.output.isEmpty {
                        ApplePlaygroundCodeDisclosure(title: text("playground.completeReceipt"), code: receipt.output)
                    }
                    // Historical file references stay receipt data. Export only
                    // these verified snapshots, never a path supplied by JSON.
                    Button(text("playground.exportReceipt"), systemImage: "square.and.arrow.up") {
                        export(contents.receiptText, name: "receipt-" + receipt.requestID.uuidString.lowercased() + ".json")
                    }
                } header: { Text(receipt.operationID ?? text("playground.freeCode")) }
                Section(text("playground.savedSources")) {
                    if let consumer = ApplePlaygroundConsumer(rawValue: receipt.consumer) {
                        if consumer != .native {
                            NavigationLink {
                                HanlinAppleCodePlaygroundView(descriptor: nil, scope: scope,
                                    consumer: consumer, importedSource: contents.source)
                            } label: { Label(text("playground.editCopy"), systemImage: "square.and.pencil") }
                        } else if let operationID = receipt.operationID,
                                  let descriptor = HanlinAppleCapabilityCatalog.descriptor(for: operationID) {
                            NavigationLink {
                                HanlinAppleCodePlaygroundView(descriptor: descriptor, scope: scope,
                                    consumer: .native, importedSource: contents.source)
                            } label: { Label(text("playground.editCopy"), systemImage: "square.and.pencil") }
                        } else {
                            Text(text("playground.savedParametersHelp")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Text(text("playground.historyCopyHelp")).font(.footnote).foregroundStyle(.secondary)
                    Button(text("playground.exportSource"), systemImage: "square.and.arrow.up") {
                        export(contents.source, name: (receipt.sourcePath as NSString).lastPathComponent)
                    }
                    ApplePlaygroundCodeDisclosure(title: receipt.sourcePath, code: contents.source)
                    Text(receipt.sourceSHA256).font(.caption2.monospaced()).textSelection(.enabled)
                }
            }
        }
        .navigationTitle(text("playground.results"))
        .accessibilityIdentifier("hanlin-apple-playground-saved-run")
        .task(id: run.id) { await load() }
        .refreshable { await load() }
        .fileExporter(isPresented: $exporting, document: exportDocument,
            contentType: UTType(filenameExtension: (exportName as NSString).pathExtension) ?? .plainText,
            defaultFilename: exportName) { result in
                if case .failure(let error) = result { self.error = error.localizedDescription }
            }
    }

    private func export(_ source: String, name: String) {
        exportDocument = .init(text: source); exportName = name; exporting = true
    }

    private func load() async {
        let request = UUID()
        loadID = request; isLoading = true; contents = nil; error = nil
        defer { if loadID == request { isLoading = false } }
        do {
            let retainedRun = run
            let worker = Task.detached(priority: .userInitiated) { try retainedRun.read() }
            let found = try await withTaskCancellationHandler {
                let result = try await worker.value
                try Task.checkCancellation()
                return result
            } onCancel: { worker.cancel() }
            guard loadID == request else { return }
            contents = found
        } catch is CancellationError {
        } catch {
            guard loadID == request, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

@MainActor
private struct ApplePlaygroundSavedSourceView: View {
    let file: ApplePlaygroundSavedSource
    let scope: ApplePlaygroundScope
    @State private var source: String?
    @State private var error: String?
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            if let source {
                if let consumer = file.consumer {
                    NavigationLink {
                        HanlinAppleCodePlaygroundView(descriptor: nil, scope: scope,
                            consumer: consumer, importedSource: source)
                    } label: { Label(text("playground.editCopy"), systemImage: "square.and.pencil") }
                } else { Text(text("playground.savedParametersHelp")).font(.footnote).foregroundStyle(.secondary) }
                ShareLink(item: file.url) { Label(text("playground.exportSource"), systemImage: "square.and.arrow.up") }
                Text(source).font(.caption.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .navigationTitle(file.url.lastPathComponent)
        .task {
            do { source = try file.read() }
            catch { self.error = error.localizedDescription }
        }
    }
}
