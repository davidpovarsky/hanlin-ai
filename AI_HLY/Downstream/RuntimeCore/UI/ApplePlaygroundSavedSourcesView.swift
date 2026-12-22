import Foundation
import HanlinPlatformContracts
import SwiftUI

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
        HanlinHostList {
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
                        if let date = file.modifiedAt { Text(date.formatted()).font(.caption).hanlinSecondaryForeground() }
                        Text(file.workspaceName).font(.caption2).lineLimit(1).hanlinSecondaryForeground()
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
private struct ApplePlaygroundSavedSourceView: View {
    let file: ApplePlaygroundSavedSource
    let scope: ApplePlaygroundScope
    @State private var source: String?
    @State private var error: String?
    private func text(_ key: String) -> String { ApplePlaygroundText.value(key) }

    var body: some View {
        HanlinHostList {
            if let error { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            if let source {
                if let consumer = file.consumer {
                    NavigationLink {
                        HanlinAppleCodePlaygroundView(descriptor: nil, scope: scope,
                            consumer: consumer, importedSource: source)
                    } label: { Label(text("playground.editCopy"), systemImage: "square.and.pencil") }
                } else { Text(text("playground.savedParametersHelp")).font(.footnote).hanlinSecondaryForeground() }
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
