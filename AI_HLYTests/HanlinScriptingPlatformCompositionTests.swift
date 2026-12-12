import Foundation
import HanlinScriptExtensions
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptingApplicationRuntime
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Scripting Platform application services", .serialized)
struct HanlinScriptingPlatformCompositionTests {
    @Test func unavailableBootstrapDoesNotAcknowledgeUninstall() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "uninstall-acknowledgement-\(UUID().uuidString)", directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let blockedPlatformRoot = root.appending(path: "Platform")
        let retainedBytes = Data("An existing file must not be removed by unavailable uninstall.".utf8)
        try retainedBytes.write(to: blockedPlatformRoot)
        let platform = HanlinScriptingPlatform(rootOverride: blockedPlatformRoot, initialization: .init(
            registerExpoDefines: {},
            makeExtensionStore: {
                HanlinScriptExtensionStore(root: root.appending(path: "Extensions", directoryHint: .isDirectory))
            },
            enqueuePublication: { _ in }
        ), actionPresentationAllowed: false, registersForegroundContinuation: false)
        try #require(platform.bootstrapError != nil,
            "The real initializer must reject a file where its storage directory is required")
        let id = try HanlinInstalledPackageID(validating: "install-unavailable-acknowledgement")

        let acknowledged = await platform.uninstallWithAcknowledgement(id)

        #expect(!acknowledged)
        #expect(platform.installedPackages.isEmpty)
        #expect(try Data(contentsOf: blockedPlatformRoot) == retainedBytes)
        #expect(!FileManager.default.fileExists(
            atPath: blockedPlatformRoot.appending(path: "Installed", directoryHint: .isDirectory).path))
    }

    @Test func unconfiguredAssistantIsExplicitlyUnavailable() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        await platform.publishCompactAgentConfig()
        try await expectUnavailable(platform)
    }

    @Test func requestChunksAndStreamFailureAreForwardedUnchanged() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        services.streamFailure = .stream
        platform.configure(applicationServices: services)
        let request = HanlinScriptingAssistantRequest(
            kind: .streaming, prompt: "unchanged prompt", images: ["fixture-image"],
            schemaJSON: Data("{}".utf8), systemPrompt: "unchanged system",
            messagesJSON: Data("[]".utf8), provider: .custom("fixture-provider"), modelID: "fixture-model"
        )
        let stream = try await platform.performAssistant(request)
        var values: [String] = []
        do {
            for try await chunk in stream {
                switch chunk {
                case let .text(text): values.append("text:" + text)
                case let .reasoning(text): values.append("reasoning:" + text)
                default: Issue.record("Unexpected unit fixture chunk")
                }
            }
            Issue.record("Expected the original stream failure")
        } catch FixtureFailure.stream {}
        #expect(values == ["text:unit-text", "reasoning:unit-reasoning"])
        let forwarded = try #require(services.requests.first)
        #expect(services.requests.count == 1)
        #expect(forwarded.kind == request.kind)
        #expect(forwarded.prompt == request.prompt)
        #expect(forwarded.images == request.images)
        #expect(forwarded.schemaJSON == request.schemaJSON)
        #expect(forwarded.systemPrompt == request.systemPrompt)
        #expect(forwarded.messagesJSON == request.messagesJSON)
        #expect(forwarded.provider == request.provider)
        #expect(forwarded.modelID == request.modelID)
    }

    @Test func loaderFailureIsNotTranslated() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        services.loadFailure = .loading
        platform.configure(applicationServices: services)
        do {
            _ = try await platform.performAssistant(.init(kind: .streaming))
            Issue.record("Expected the original loader failure")
        } catch FixtureFailure.loading {}
        #expect(services.requests.count == 1)
    }

    @Test func removingServicesDoesNotPublishOrClearTheirConfiguration() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        platform.configure(applicationServices: services)
        await platform.publishCompactAgentConfig()
        let publicationCount = services.publicationCount
        #expect(publicationCount == 1)
        platform.configure(applicationServices: nil)
        await platform.publishCompactAgentConfig()
        #expect(services.publicationCount == publicationCount)
        try await expectUnavailable(platform)
        #expect(services.requests.isEmpty)
    }

    @Test func publicationFailureDoesNotDiscardTheAssistantService() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        services.publicationFailure = .publishing
        platform.configure(applicationServices: services)
        await platform.publishCompactAgentConfig()
        let stream = try await platform.performAssistant(.init(kind: .streaming))
        var count = 0
        for try await _ in stream { count += 1 }
        #expect(count == 2)
        #expect(services.requests.count == 1)
    }

    @Test func platformInstancesDoNotShareApplicationServices() async throws {
        let (firstRoot, first, _) = makePlatform()
        let (secondRoot, second, _) = makePlatform()
        defer {
            try? FileManager.default.removeItem(at: firstRoot)
            try? FileManager.default.removeItem(at: secondRoot)
        }
        let services = RecordingServices()
        first.configure(applicationServices: services)
        await second.publishCompactAgentConfig()
        try await expectUnavailable(second)
        _ = try await first.performAssistant(.init(kind: .streaming))
        #expect(services.requests.count == 1)
    }

    @Test func queuedPublicationIsRevokedWhenServicesAreRemoved() async throws {
        let (root, platform, queue) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        platform.configure(applicationServices: services)
        #expect(queue.pending.count == 1)
        platform.configure(applicationServices: nil)
        queue.drain()
        #expect(services.publicationCount == 0)
        try await expectUnavailable(platform)
    }

    @Test func replacingServicesPublishesOnlyTheCurrentConfigurationOnce() {
        let (root, platform, queue) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = RecordingServices()
        let second = RecordingServices()
        platform.configure(applicationServices: first)
        platform.configure(applicationServices: second)
        #expect(queue.pending.count == 2)
        queue.drain()
        #expect(first.publicationCount == 0)
        #expect(second.publicationCount == 1)
        #expect(queue.pending.isEmpty)
    }

    @Test func malformedImportedArchiveRetainsOriginalAndStructuredDiagnostic() async throws {
        let (root, platform, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appending(path: "invalid-miniapp.zip")
        try Data("This is not a valid ZIP archive.".utf8).write(to: original)
        await platform.importPackage(from: original)
        guard case .failed = platform.activity else {
            Issue.record("Malformed archive must return the original import failure")
            return
        }
        #expect(!platform.canInstallPreview)
        #expect(platform.preview == nil)
        #expect(platform.authoringReport == nil)
        #expect(platform.canRepairImport)
        try FileManager.default.removeItem(at: original)
        // The original file-provider URL can disappear; the owned repair copy remains.
        #expect(platform.canRepairImport)
        let report = try JSONDecoder().decode(HanlinMiniAppAuthoringReport.self,
            from: platform.importDiagnosticJSON())
        #expect(!report.succeeded)
        #expect(report.operation == "import")
        #expect(report.diagnostics.contains { $0.code == "PACKAGE_IMPORT" && $0.category == "error" })
        platform.discardPreview()
        #expect(!platform.canRepairImport)
        platform.clearFailure()
        #expect(platform.importDiagnostics.isEmpty)
    }

    @Test func installingAttemptRetainsItsInputsAndCannotConsumeIdenticalNewPreview() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let checkpoint = ImportCheckpoint(attemptID: firstID)
        let (root, platform, _) = makePlatform(beforeInstallArtifact: { await checkpoint.pause($0) })
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try originalExpoArchive()
        try #require(platform.bootstrapError == nil)
        #expect(await platform.importPackage(from: archive, attemptID: firstID) == firstID)
        try #require(platform.canInstallPreview)
        let digest = try #require(platform.preview?.source.contentSHA256)
        let firstInput = ownedImportArchive(root: root, attemptID: firstID, source: archive)
        let secondInput = ownedImportArchive(root: root, attemptID: secondID, source: archive)
        let installation = Task { await platform.installPreview(expectedAttemptID: firstID) }
        await checkpoint.waitUntilEntered()

        // Identical bytes deliberately defeat digest/name-based attempt matching.
        #expect(await platform.importPackage(from: archive, attemptID: secondID) == secondID)
        #expect(platform.currentImportAttemptID == secondID)
        #expect(platform.preview?.source.contentSHA256 == digest)
        #expect(FileManager.default.fileExists(atPath: firstInput.path))
        #expect(FileManager.default.fileExists(atPath: secondInput.path))
        #expect(!platform.discardPreview(expectedAttemptID: firstID))
        if case .installed = await platform.installPreview(expectedAttemptID: firstID) {
            Issue.record("A stale Install must not install the newer identical preview")
        }
        #expect(platform.currentImportAttemptID == secondID)
        #expect(platform.activity == .previewReady)

        checkpoint.release()
        let result = await installation.value
        guard case let .installed(installedID) = result else {
            Issue.record("The original installation must finish with its real installed ID: \(result)")
            return
        }
        #expect(platform.currentImportAttemptID == secondID)
        #expect(platform.activity == .previewReady)
        #expect(platform.preview?.source.contentSHA256 == digest)
        #expect(platform.canInstallPreview)
        #expect(platform.canRepairImport)
        #expect(!FileManager.default.fileExists(atPath: firstInput.path))
        #expect(FileManager.default.fileExists(atPath: secondInput.path))
        let firstGeneration = try #require(platform.installedPackages.first {
            $0.record.installedPackageID == installedID
        }?.record.activeGeneration)

        guard case let .installed(updatedID) = await platform.installPreview(expectedAttemptID: secondID) else {
            Issue.record("The newer preview must remain independently installable")
            return
        }
        #expect(updatedID == installedID)
        #expect(platform.installedPackages.first {
            $0.record.installedPackageID == installedID
        }?.record.activeGeneration == firstGeneration + 1)
        #expect(platform.currentImportAttemptID == nil)
        #expect(!FileManager.default.fileExists(atPath: secondInput.path))
    }

    @Test func olderInstallationCannotClearNewerMalformedPackageDiagnostic() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let checkpoint = ImportCheckpoint(attemptID: firstID)
        let (root, platform, _) = makePlatform(beforeInstallArtifact: { await checkpoint.pause($0) })
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try originalExpoArchive()
        let malformed = root.appending(path: "newer-invalid-miniapp.zip")
        try Data("The newer archive is malformed.".utf8).write(to: malformed)
        try #require(platform.bootstrapError == nil)
        #expect(await platform.importPackage(from: archive, attemptID: firstID) == firstID)
        try #require(platform.canInstallPreview)
        let firstInput = ownedImportArchive(root: root, attemptID: firstID, source: archive)
        let secondInput = ownedImportArchive(root: root, attemptID: secondID, source: malformed)
        let installation = Task { await platform.installPreview(expectedAttemptID: firstID) }
        await checkpoint.waitUntilEntered()
        #expect(await platform.importPackage(from: malformed, attemptID: secondID) == secondID)
        var newerFailure: String?
        if case let .failed(message) = platform.activity { newerFailure = message }
        #expect(newerFailure != nil)
        #expect(FileManager.default.fileExists(atPath: firstInput.path))
        checkpoint.release()
        let result = await installation.value

        guard case let .installed(installedID) = result else {
            Issue.record("An unrelated import failure cannot change an actual install result: \(result)")
            return
        }
        #expect(platform.installedPackages.contains { $0.record.installedPackageID == installedID })
        #expect(platform.currentImportAttemptID == secondID)
        if case let .failed(message) = platform.activity {
            #expect(message == newerFailure)
        } else {
            Issue.record("Older installation erased the newer import error")
        }
        #expect(platform.preview == nil)
        #expect(platform.canRepairImport)
        #expect(!FileManager.default.fileExists(atPath: firstInput.path))
        #expect(FileManager.default.fileExists(atPath: secondInput.path))
        do {
            _ = try platform.importDiagnosticJSON(expectedAttemptID: firstID)
            Issue.record("A stale diagnostic request read another import's report")
        } catch {
            #expect((error as NSError).domain == "HanlinMiniApps.Import")
        }
        do {
            _ = try platform.prepareImportRepair(expectedAttemptID: firstID)
            Issue.record("A stale repair request enqueued another import's archive")
        } catch {
            #expect((error as NSError).domain == "HanlinMiniApps.Import")
        }
        let report = try JSONDecoder().decode(HanlinMiniAppAuthoringReport.self,
            from: platform.importDiagnosticJSON(expectedAttemptID: secondID))
        #expect(report.diagnostics.contains { $0.message == newerFailure })
        #expect(platform.discardPreview(expectedAttemptID: secondID))
        #expect(!FileManager.default.fileExists(atPath: secondInput.path))
    }

    @Test func dismissingAndCancellingInstallCallerRetainsInputsUntilWorkerTerminates() async throws {
        let attemptID = UUID()
        let checkpoint = ImportCheckpoint(attemptID: attemptID)
        let (root, platform, _) = makePlatform(beforeInstallArtifact: { await checkpoint.pause($0) })
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try originalExpoArchive()
        try #require(platform.bootstrapError == nil)
        #expect(await platform.importPackage(from: archive, attemptID: attemptID) == attemptID)
        try #require(platform.canInstallPreview)
        let input = ownedImportArchive(root: root, attemptID: attemptID, source: archive)
        let installation = Task { await platform.installPreview(expectedAttemptID: attemptID) }
        await checkpoint.waitUntilEntered()
        installation.cancel()
        #expect(platform.discardPreview(expectedAttemptID: attemptID))
        #expect(platform.currentImportAttemptID == nil)
        #expect(platform.isInstallingImport(attemptID))
        #expect(FileManager.default.fileExists(atPath: input.path))
        checkpoint.release()
        let result = await installation.value

        guard case let .installed(installedID) = result else {
            Issue.record("Cancelling the presenter cannot erase a completed atomic installation: \(result)")
            return
        }
        #expect(platform.installedPackages.contains { $0.record.installedPackageID == installedID })
        #expect(!platform.isInstallingImport(attemptID))
        #expect(platform.currentImportAttemptID == nil)
        #expect(platform.activity == .idle)
        #expect(!FileManager.default.fileExists(atPath: input.path))
    }

    @Test(arguments: [false, true])
    func supersededInspectionCleansOnlyItsOwnInputsAfterActualTermination(cancelCaller: Bool) async throws {
        let firstID = UUID()
        let secondID = UUID()
        let checkpoint = ImportCheckpoint(attemptID: firstID)
        let (root, platform, _) = makePlatform(beforeImportInspection: { await checkpoint.pause($0) })
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try originalExpoArchive()
        let malformed = root.appending(path: "current-invalid-miniapp.zip")
        try Data("Current import diagnostic must survive late inspection.".utf8).write(to: malformed)
        try #require(platform.bootstrapError == nil)
        let firstInput = ownedImportArchive(root: root, attemptID: firstID, source: archive)
        let secondInput = ownedImportArchive(root: root, attemptID: secondID, source: malformed)
        let inspection = Task { await platform.importPackage(from: archive, attemptID: firstID) }
        await checkpoint.waitUntilEntered()
        if cancelCaller { inspection.cancel() }
        #expect(FileManager.default.fileExists(atPath: firstInput.path))
        #expect(await platform.importPackage(from: malformed, attemptID: secondID) == secondID)
        var newerFailure: String?
        if case let .failed(message) = platform.activity { newerFailure = message }
        #expect(newerFailure != nil)
        #expect(FileManager.default.fileExists(atPath: firstInput.path))
        checkpoint.release()
        #expect(await inspection.value == nil)

        #expect(platform.currentImportAttemptID == secondID)
        if case let .failed(message) = platform.activity {
            #expect(message == newerFailure)
        } else {
            Issue.record("Late inspection replaced the current import diagnostic")
        }
        #expect(platform.preview == nil)
        #expect(platform.canRepairImport)
        #expect(!FileManager.default.fileExists(atPath: firstInput.path))
        #expect(FileManager.default.fileExists(atPath: secondInput.path))
        #expect(platform.discardPreview(expectedAttemptID: secondID))
    }

    private func originalExpoArchive() throws -> URL {
        let bundle = Bundle(for: HanlinExpoHostServicesAcceptanceTests.self)
        let resources = try #require(bundle.url(forResource: "HostServicesProbe", withExtension: "bundle", subdirectory: "Fixtures")
            ?? bundle.url(forResource: "HostServicesProbe", withExtension: "bundle"))
        let archive = resources.appending(path: "ExpoSwiftUIProbeA.hanlinExpo")
        try #require(FileManager.default.fileExists(atPath: archive.path),
            "The original Metro fixture preparation must supply the actual hosted Expo archive")
        return archive
    }

    private func ownedImportArchive(root: URL, attemptID: UUID, source: URL) -> URL {
        root.appending(path: "ImportStaging", directoryHint: .isDirectory)
            .appending(path: "repair-input-\(attemptID.uuidString.lowercased())", directoryHint: .isDirectory)
            .appending(path: source.lastPathComponent)
    }

    @MainActor
    private final class ImportCheckpoint {
        private let attemptID: UUID
        private var entered = false
        private var released = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var continuation: CheckedContinuation<Void, Never>?

        init(attemptID: UUID) { self.attemptID = attemptID }

        func pause(_ incomingID: UUID) async {
            guard incomingID == attemptID else { return }
            entered = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
            if !released {
                await withCheckedContinuation { continuation = $0 }
            }
        }

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { waiters.append($0) }
        }

        func release() {
            released = true
            continuation?.resume()
            continuation = nil
        }
    }

    private func makePlatform(
        beforeImportInspection: (@MainActor @Sendable (UUID) async throws -> Void)? = nil,
        beforeInstallArtifact: (@MainActor @Sendable (UUID) async throws -> Void)? = nil
    ) -> (URL, HanlinScriptingPlatform, PublicationQueue) {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "platform-composition-\(UUID().uuidString)", directoryHint: .isDirectory
        )
        let extensionRoot = root.appending(path: "UnitExtensions", directoryHint: .isDirectory)
        let queue = PublicationQueue()
        var expoRegistrationCount = 0
        var storeConstructionCount = 0
        let platform = HanlinScriptingPlatform(rootOverride: root, initialization: .init(
            registerExpoDefines: { expoRegistrationCount += 1 },
            makeExtensionStore: {
                storeConstructionCount += 1
                let store = HanlinScriptExtensionStore(root: extensionRoot)
                #expect(store.root.deletingLastPathComponent().pathComponents == root.resolvingSymlinksInPath().pathComponents)
                return store
            },
            enqueuePublication: { queue.pending.append($0) },
            beforeImportInspection: beforeImportInspection,
            beforeInstallArtifact: beforeInstallArtifact
        ))
        #expect(expoRegistrationCount == 1)
        #expect(storeConstructionCount == 1)
        #expect(platform.bootstrapError == nil)
        return (root, platform, queue)
    }

    @MainActor
    private final class PublicationQueue {
        var pending: [@MainActor () -> Void] = []

        func drain() {
            let work = pending
            pending.removeAll()
            for publication in work { publication() }
        }
    }

    private func expectUnavailable(_ platform: HanlinScriptingPlatform) async throws {
        do {
            _ = try await platform.performAssistant(.init(kind: .streaming))
            Issue.record("Unconfigured services must not fabricate an Assistant response")
        } catch let error as HanlinScriptingNativeError {
            #expect(error.code == "assistant_configuration_unavailable")
            #expect(error.name == "Error")
            #expect(error.message == "The Assistant configuration is unavailable.")
        }
    }

    private enum FixtureFailure: Error, Sendable {
        case loading, publishing, stream
    }

    @MainActor
    private final class RecordingServices: HanlinScriptingApplicationServices {
        var requests: [HanlinScriptingAssistantRequest] = []
        var publicationCount = 0
        var loadFailure: FixtureFailure?
        var publicationFailure: FixtureFailure?
        var streamFailure: FixtureFailure?

        func publishCompactAgentConfig() throws {
            publicationCount += 1
            if let publicationFailure { throw publicationFailure }
        }

        func loadAssistant(_ request: HanlinScriptingAssistantRequest) async throws -> AsyncThrowingStream<HanlinScriptingAssistantChunk, Error> {
            requests.append(request)
            if let loadFailure { throw loadFailure }
            let failure = streamFailure
            return AsyncThrowingStream { continuation in
                continuation.yield(.text("unit-text"))
                continuation.yield(.reasoning("unit-reasoning"))
                if let failure { continuation.finish(throwing: failure) }
                else { continuation.finish() }
            }
        }
    }
}
