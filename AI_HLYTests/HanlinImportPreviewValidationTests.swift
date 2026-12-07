import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import Testing
import ZIPFoundation
@testable import AI_Hanlin

@MainActor
@Suite("Import preview validation ownership", .serialized)
struct HanlinImportPreviewValidationTests {
    @Test("The inspected preview is visible while the original authoring check is pending")
    func inspectedPreviewPrecedesValidationAndCannotInstallEarly() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try await preparedArchive(in: root)
        let attempt = UUID()
        let checkpoint = ValidationCheckpoint(attemptID: attempt)
        let platform = makePlatform(root: root.appending(path: "platform"),
            beforeValidation: { await checkpoint.pause($0) })
        defer { platform.discardPreview() }

        try await withPausedImport(platform, archive: archive, attempt: attempt,
                                   checkpoint: checkpoint) { operation in
            let preview = try #require(platform.preview)
            #expect(preview.manifest?.name == "Import Preview Validation")
            #expect(preview.canInstall)
            #expect(platform.currentImportAttemptID == attempt)
            #expect(platform.isValidatingImport)
            #expect(platform.authoringReport == nil)
            #expect(!platform.canInstallPreview)
            expectRejected(await platform.installPreview(expectedAttemptID: attempt))
            #expect(platform.installedPackages.isEmpty)
            #expect(platform.preview == preview)
            #expect(platform.isValidatingImport)
            #expect(FileManager.default.fileExists(atPath:
                ownedInput(root: root, attempt: attempt, archive: archive).path))

            checkpoint.release()
            let completed = await operation.value
            #expect(completed == attempt)
            let report = try #require(platform.authoringReport)
            #expect(report.succeeded)
            #expect(report.operation == "validate")
            #expect(platform.preview == preview)
            #expect(!platform.isValidatingImport)
            #expect(platform.canInstallPreview)
            #expect(platform.activity == .previewReady)
            #expect(platform.installedPackages.isEmpty)
        }
    }

    @Test("Original retained-source TypeScript rejection keeps the preview and blocks installation")
    func originalValidationRejectionPreservesPreviewAndBlocksInstall() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let prepared = try await preparedArchive(in: root)
        let archive = try rejectedArchive(from: prepared, in: root)
        let attempt = UUID()
        let checkpoint = ValidationCheckpoint(attemptID: attempt)
        let platform = makePlatform(root: root.appending(path: "platform"),
            beforeValidation: { await checkpoint.pause($0) })
        defer { platform.discardPreview() }

        try await withPausedImport(platform, archive: archive, attempt: attempt,
                                   checkpoint: checkpoint) { operation in
            let preview = try #require(platform.preview)
            #expect(preview.canInstall)
            #expect(platform.isValidatingImport)
            #expect(platform.authoringReport == nil)
            #expect(!platform.canInstallPreview)
            checkpoint.release()
            let completed = await operation.value
            #expect(completed == attempt)
            let report = try #require(platform.authoringReport)
            #expect(!report.succeeded)
            #expect(report.diagnostics.contains { $0.code == "TS2322" && $0.file == "index.ts" })
            #expect(platform.preview == preview)
            #expect(!platform.isValidatingImport)
            #expect(!platform.canInstallPreview)
            expectRejected(await platform.installPreview(expectedAttemptID: attempt))
            #expect(platform.installedPackages.isEmpty)
            #expect(platform.preview == preview)
            #expect(platform.authoringReport == report)
        }
    }

    @Test("Cancellation before entry cannot replace an already validated original preview")
    func cancellationBeforeEntryPreservesCurrentValidatedAttempt() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try await preparedArchive(in: root)
        let platform = makePlatform(root: root.appending(path: "platform"))
        defer { platform.discardPreview() }
        let current = UUID()
        let completed = await platform.importPackage(from: archive, attemptID: current)
        try #require(completed == current)
        let preview = try #require(platform.preview)
        let report = try #require(platform.authoringReport)
        try #require(report.succeeded && platform.canInstallPreview)

        let cancelledID = UUID()
        // This actor does not yield between task creation and cancellation.
        let cancelled = Task { @MainActor in
            await platform.importPackage(from: archive, attemptID: cancelledID)
        }
        cancelled.cancel()
        let result = await cancelled.value
        #expect(result == nil)
        #expect(platform.currentImportAttemptID == current)
        #expect(platform.preview == preview)
        #expect(platform.authoringReport == report)
        #expect(platform.canInstallPreview)
        #expect(!platform.isValidatingImport)
        #expect(!FileManager.default.fileExists(atPath:
            ownedInput(root: root, attempt: cancelledID, archive: archive).path))
    }

    @Test("Discard revokes pending validation without removing a worker's retained input",
          arguments: [false, true])
    func discardPendingValidationRetainsInputUntilActualAwaitExit(cancelCaller: Bool) async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try await preparedArchive(in: root)
        let attempt = UUID()
        let checkpoint = ValidationCheckpoint(attemptID: attempt)
        let platform = makePlatform(root: root.appending(path: "platform"),
            beforeValidation: { await checkpoint.pause($0) })
        defer { platform.discardPreview() }

        try await withPausedImport(platform, archive: archive, attempt: attempt,
                                   checkpoint: checkpoint) { operation in
            try #require(platform.preview != nil && platform.isValidatingImport)
            let input = ownedInput(root: root, attempt: attempt, archive: archive)
            #expect(FileManager.default.fileExists(atPath: input.path))
            if cancelCaller { operation.cancel() }
            #expect(platform.discardPreview(expectedAttemptID: attempt))
            #expect(platform.preview == nil)
            #expect(platform.currentImportAttemptID == nil)
            #expect(!platform.canInstallPreview)
            #expect(!platform.isValidatingImport)
            #expect(FileManager.default.fileExists(atPath: input.path))
            checkpoint.release()
            let result = await operation.value
            #expect(result == nil)
            #expect(!FileManager.default.fileExists(atPath: input.path))
            #expect(platform.currentImportAttemptID == nil)
            #expect(platform.preview == nil)
            #expect(platform.authoringReport == nil)
            #expect(platform.installedPackages.isEmpty)
        }
    }

    @Test("A late actual validation result cannot overwrite or dispose the same URL's newer attempt",
          arguments: [false, true], [false, true])
    func lateOriginalValidationCannotAlterReplacement(cancelOlder: Bool, invalidOlder: Bool) async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let prepared = try await preparedArchive(in: root)
        let olderArchive = invalidOlder ? try rejectedArchive(from: prepared, in: root) : prepared
        let incoming = root.appending(path: "incoming.hanlinNativeScript")
        try FileManager.default.copyItem(at: olderArchive, to: incoming)
        let oldID = UUID(), newID = UUID()
        let checkpoint = ValidationCheckpoint(attemptID: oldID)
        let platform = makePlatform(root: root.appending(path: "platform"),
            afterValidation: { id, report in await checkpoint.pause(id, report: report) })
        defer { platform.discardPreview() }

        try await withPausedImport(platform, archive: incoming, attempt: oldID,
                                   checkpoint: checkpoint) { older in
            let actualOlderReport = try #require(checkpoint.report)
            #expect(actualOlderReport.succeeded == !invalidOlder)
            if invalidOlder {
                #expect(actualOlderReport.diagnostics.contains { $0.code == "TS2322" && $0.file == "index.ts" })
            }
            #expect(platform.isValidatingImport)
            #expect(platform.authoringReport == nil)
            let oldInput = ownedInput(root: root, attempt: oldID, archive: incoming)
            let oldBytes = try Data(contentsOf: oldInput)

            // Reuse the actual selected URL, while each original attempt keeps its own copied archive.
            try FileManager.default.removeItem(at: incoming)
            try FileManager.default.copyItem(at: prepared, to: incoming)
            let newResult = await platform.importPackage(from: incoming, attemptID: newID)
            try #require(newResult == newID)
            let newPreview = try #require(platform.preview)
            let newReport = try #require(platform.authoringReport)
            try #require(newReport.succeeded && platform.canInstallPreview)
            let newInput = ownedInput(root: root, attempt: newID, archive: incoming)
            let newBytes = try Data(contentsOf: newInput)
            #expect(try Data(contentsOf: oldInput) == oldBytes)
            #expect(!platform.discardPreview(expectedAttemptID: oldID))
            if cancelOlder { older.cancel() }
            checkpoint.release()
            let oldResult = await older.value

            #expect(oldResult == nil)
            #expect(platform.currentImportAttemptID == newID)
            #expect(platform.preview == newPreview)
            #expect(platform.authoringReport == newReport)
            #expect(platform.canInstallPreview)
            #expect(!platform.isValidatingImport)
            #expect(platform.activity == .previewReady)
            #expect(!FileManager.default.fileExists(atPath: oldInput.path))
            #expect(try Data(contentsOf: newInput) == newBytes)
            #expect(platform.installedPackages.isEmpty)
        }
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "import-preview-validation-" + UUID().uuidString, directoryHint: .isDirectory)
    }

    /// Use the same installed SDK and genuine write/build service as the original authoring tests.
    /// No report, compiler, analyzer, or package store is replaced.
    private func preparedArchive(in root: URL) async throws -> URL {
        let project = root.appending(path: "project", directoryHint: .isDirectory)
        let files: [HanlinMiniAppSourceFile] = [
            .init(path: "script.json", content:
                #"{"name":"Import Preview Validation","version":"1.0.0","entry":"nativescript/app/bundle.mjs","runInApp":true,"hanlinRuntime":"hanlin-nativescript"}"#),
            .init(path: "package.json", content:
                #"{"name":"hanlin-import-preview-validation","version":"1.0.0","private":true,"type":"module"}"#),
            .init(path: "tsconfig.json", content:
                #"{"compilerOptions":{"strict":true},"include":["*.ts"]}"#),
            .init(path: "hanlin.authoring.json", content:
                #"{"schemaVersion":1,"engine":"nativescript","entry":"index.ts","tsconfig":"tsconfig.json"}"#),
            .init(path: "index.ts", content: "export const answer: number = 42;\n")
        ]
        _ = try MiniAppAuthoringService.write(project: project, files: files)
        let archive = root.appending(path: "prepared.hanlinNativeScript")
        let report = try await MiniAppAuthoringService.build(project: project,
            engine: "nativescript", archive: archive)
        try #require(report.succeeded, Comment(rawValue: String(describing: report.diagnostics)))
        try #require(report.archivePath == archive.path)
        try #require(FileManager.default.fileExists(atPath: archive.path))
        return archive
    }

    private func rejectedArchive(from original: URL, in root: URL) throws -> URL {
        let extracted = root.appending(path: "rejected-source", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: extracted, withIntermediateDirectories: true)
        try FileManager.default.unzipItem(at: original, to: extracted)
        // The genuine write service follows the package's original retained-source descriptor.
        _ = try MiniAppAuthoringService.write(project: extracted, files: [
            .init(path: "index.ts", content: "export const answer: number = \"wrong\";\n")
        ])
        let archive = root.appending(path: "rejected.hanlinNativeScript")
        try FileManager.default.zipItem(at: extracted, to: archive, shouldKeepParent: false)
        return archive
    }

    private func makePlatform(
        root: URL,
        beforeValidation: (@MainActor @Sendable (UUID) async throws -> Void)? = nil,
        afterValidation: (@MainActor @Sendable (UUID, HanlinMiniAppAuthoringReport?) async throws -> Void)? = nil
    ) -> HanlinScriptingPlatform {
        HanlinScriptingPlatform(rootOverride: root, initialization: .init(
            registerExpoDefines: {},
            makeExtensionStore: { HanlinScriptExtensionStore(root: root.appending(path: "UnitExtensions")) },
            enqueuePublication: { _ in },
            beforeImportValidation: beforeValidation,
            afterImportValidation: afterValidation
        ))
    }

    private func ownedInput(root: URL, attempt: UUID, archive: URL) -> URL {
        root.appending(path: "platform/ImportStaging", directoryHint: .isDirectory)
            .appending(path: "repair-input-" + attempt.uuidString.lowercased(), directoryHint: .isDirectory)
            .appending(path: archive.lastPathComponent)
    }

    private func expectRejected(_ result: HanlinScriptingPlatform.ImportInstallationResult) {
        if case .rejected = result { return }
        Issue.record("A pending or rejected original validation must not install a package")
    }

    /// Every failure path joins the original task before the test removes its fixture directory.
    private func withPausedImport(
        _ platform: HanlinScriptingPlatform,
        archive: URL,
        attempt: UUID,
        checkpoint: ValidationCheckpoint,
        body: @MainActor (Task<UUID?, Never>) async throws -> Void
    ) async throws {
        let operation = Task { await platform.importPackage(from: archive, attemptID: attempt) }
        do {
            try await checkpoint.waitUntilEntered()
            try await body(operation)
        } catch {
            operation.cancel()
            checkpoint.release()
            _ = await operation.value
            throw error
        }
        checkpoint.release()
        _ = await operation.value
    }

    @MainActor
    private final class ValidationCheckpoint {
        private let attemptID: UUID
        private var entered = false
        private var released = false
        private var continuation: CheckedContinuation<Void, Never>?
        private(set) var report: HanlinMiniAppAuthoringReport?

        init(attemptID: UUID) { self.attemptID = attemptID }

        func pause(_ incomingID: UUID, report: HanlinMiniAppAuthoringReport? = nil) async {
            guard incomingID == attemptID else { return }
            self.report = report
            entered = true
            if !released { await withCheckedContinuation { continuation = $0 } }
        }

        func waitUntilEntered() async throws {
            // Fixture liveness bound; this is not a warm-preview performance acceptance threshold.
            let deadline = ContinuousClock.now.advanced(by: .seconds(30))
            while !entered {
                try Task.checkCancellation()
                guard ContinuousClock.now < deadline else { throw CheckpointFailure.notReached }
                try await Task.sleep(for: .milliseconds(10))
            }
        }

        func release() {
            released = true
            continuation?.resume()
            continuation = nil
        }
    }

    private enum CheckpointFailure: Error { case notReached }
}
