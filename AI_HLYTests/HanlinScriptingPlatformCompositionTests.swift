import CryptoKit
import HanlinScriptContracts
import HanlinScriptStore
import ZIPFoundation
import Foundation
import HanlinExpoRuntime
import HanlinMiniAppCore
import Observation
import HanlinScriptExtensions
import HanlinPlatformContracts
import HanlinScriptingApplicationRuntime
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Scripting Platform application services", .serialized)
struct HanlinScriptingPlatformCompositionTests {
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

    @Test func miniAppSessionsFollowCurrentServicesWithoutQueuingAnotherPublication() async throws {
        let (root, owner, queue) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = RecordingServices()
        owner.configure(applicationServices: original)
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        #expect(first !== owner && second !== owner && first !== second)
        #expect(queue.pending.count == 1)
        _ = try await first.performAssistant(.init(kind: .streaming, prompt: "first note"))
        _ = try await second.performAssistant(.init(kind: .streaming, prompt: "second note"))
        #expect(original.requests.map(\.prompt) == ["first note", "second note"])

        let replacement = RecordingServices()
        owner.configure(applicationServices: replacement)
        _ = try await first.performAssistant(.init(kind: .streaming, prompt: "current configuration"))
        #expect(original.requests.count == 2)
        #expect(replacement.requests.map(\.prompt) == ["current configuration"])
        owner.configure(applicationServices: nil)
        try await expectUnavailable(first)
        try await expectUnavailable(second)
        queue.drain()
        #expect(original.publicationCount == 0 && replacement.publicationCount == 0)
    }

    @Test func miniAppSessionCannotReplaceOwnerConfigurationAndPublishesThroughOwner() async throws {
        let (root, owner, queue) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let configured = RecordingServices()
        let unrelated = RecordingServices()
        owner.configure(applicationServices: configured)
        let session = owner.makeMiniAppSession()
        session.configure(applicationServices: unrelated)
        #expect(queue.pending.count == 1)
        _ = try await session.performAssistant(.init(kind: .streaming, prompt: "owner configuration"))
        #expect(configured.requests.count == 1 && unrelated.requests.isEmpty)
        await session.publishCompactAgentConfig()
        #expect(configured.publicationCount == 1 && unrelated.publicationCount == 0)
        owner.configure(applicationServices: nil)
        await session.publishCompactAgentConfig()
        queue.drain()
        #expect(configured.publicationCount == 1 && unrelated.publicationCount == 0)
        try await expectUnavailable(session)
    }

    @Test func miniAppSessionsShareTheOriginalStoreAndBalancedTransferAccounting() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = owner.makeMiniAppSession()
        let second = first.makeMiniAppSession()
        let originalStore = try #require(owner.miniAppSessionStorageState.storeIdentity)
        #expect(first.miniAppSessionStorageState.storeIdentity == originalStore)
        #expect(second.miniAppSessionStorageState.storeIdentity == originalStore)
        #expect(!owner.miniAppSessionStorageState.requiresFreshProcess)
        do {
            _ = try await first.withAssistantToolExecution {
                #expect(owner.miniAppSessionStorageState.activeOperations == 1)
                #expect(second.miniAppSessionStorageState.activeOperations == 1)
                return try await second.withAssistantToolExecution {
                    #expect(owner.miniAppSessionStorageState.activeOperations == 2)
                    throw FixtureFailure.loading
                }
            }
            Issue.record("Expected the original operation failure")
        } catch FixtureFailure.loading {}
        #expect(owner.miniAppSessionStorageState.activeOperations == 0)
        #expect(first.miniAppSessionStorageState.activeOperations == 0)
        #expect(second.miniAppSessionStorageState.activeOperations == 0)
        first.recordCompiledMiniAppStorageUse()
        #expect(owner.miniAppSessionStorageState.requiresFreshProcess)
        #expect(second.miniAppSessionStorageState.requiresFreshProcess)
    }

    @Test func miniAppPreviewKeepsOriginalTransferLifetimeUntilDiscardAndSessionRelease() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        var session: HanlinScriptingPlatform? = owner.makeMiniAppSession()
        weak var releasedSession = session
        let archive = try originalExpoArchive()
        #expect(owner.miniAppSessionStorageState.transferPresentationsIdle)
        await session?.importPackage(from: archive)
        try #require(session?.activity == .previewReady)
        try #require(session?.preview != nil)
        #expect(owner.activity == .idle)
        #expect(owner.miniAppSessionStorageState.activeOperations == 0)
        #expect(!owner.miniAppSessionStorageState.requiresFreshProcess)
        // This is the exact predicate used by the original transfer admission,
        // after the real import worker has returned and its counter is balanced.
        #expect(!owner.miniAppSessionStorageState.transferPresentationsIdle)
        session?.discardPreview()
        #expect(session?.activity == .idle)
        #expect(owner.miniAppSessionStorageState.transferPresentationsIdle)
        // A weak owner must also release a still-open preview, not merely an
        // already-idle child. Reuse the actual original inspection path.
        await session?.importPackage(from: archive)
        try #require(session?.activity == .previewReady)
        #expect(!owner.miniAppSessionStorageState.transferPresentationsIdle)
        session = nil
        #expect(releasedSession == nil)
        #expect(owner.miniAppSessionStorageState.transferPresentationsIdle)
    }

    @Test func miniAppSessionsObserveOriginalStoreInstallAndEnablementMutations() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        let archive = try originalExpoArchive()
        await first.importPackage(from: archive)
        try #require(first.canInstallPreview)
        guard case let .installed(id) = await first.installPreview() else {
            Issue.record("The original fixture must install through the original store")
            return
        }
        let package = try #require(second.installedPackages.first { $0.record.installedPackageID == id })
        let entry = try #require(package.entrypoints.first { $0.kind == .app })
        #expect(owner.installedPackages.contains { $0.record.installedPackageID == id })
        #expect(second.resolveResourceURL(packageID: package.record.packageID,
                                          relativePath: entry.sourcePath) != nil)

        let observation = MiniAppCatalogObservationProbe()
        withObservationTracking {
            _ = second.installedPackages
        } onChange: {
            observation.recordChange()
        }
        await owner.setEnabled(false, for: id)
        let disabled = try #require(try await owner.assistantToolPackages().first { $0.record.installedPackageID == id })
        #expect(!disabled.enabled)
        #expect(observation.changeCount == 1)
        #expect(first.installedPackages.first { $0.record.installedPackageID == id }?.enabled == false)
        #expect(second.installedPackages.first { $0.record.installedPackageID == id }?.enabled == false)
        #expect(second.resolveResourceURL(packageID: package.record.packageID,
                                          relativePath: entry.sourcePath) == nil)

        await first.setEnabled(true, for: id)
        let enabled = try #require(try await owner.assistantToolPackages().first { $0.record.installedPackageID == id })
        #expect(enabled.enabled)
        #expect(owner.installedPackages.first { $0.record.installedPackageID == id }?.enabled == true)
        #expect(second.installedPackages.first { $0.record.installedPackageID == id }?.enabled == true)
        #expect(second.resolveResourceURL(packageID: package.record.packageID,
                                          relativePath: entry.sourcePath) != nil)
        #expect(owner.activity == .idle && second.activity == .idle)
    }

    // This application-host fixture requires separately admitted private Expo,
    // Live Activity, App Group and compiled Mini App data. UnitExtensions alone
    // does not isolate the original compiled application-support storage.
    @Test(.timeLimit(.minutes(4)))
    func installedAppIntentPresentationsPublishExactArtifactsAndSchemas() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let extensionRoot = root.appending(path: "UnitExtensions", directoryHint: .isDirectory)
        #expect(try HanlinScriptExtensionStore(root: extensionRoot).loadReadOnly() == nil)
        try #require(owner.installedPackages.isEmpty)
        // Observe the real publisher's compiled exposures before installing this
        // fixture. No expected records or artifacts are written by the test.
        try await owner.refreshExtensionSnapshot()
        let unrelatedBaseline = try #require(
            try HanlinScriptExtensionStore(root: extensionRoot).loadReadOnly())
        let parityRecords = unrelatedBaseline.intentEntities.filter {
            $0.identity.installedPackageID.rawValue == "compiled.hanlin.demo.swift-parity"
        }
        try #require(parityRecords.count == 1)
        let parityRecord = try #require(parityRecords.first)
        #expect(parityRecord.identity.packageID.rawValue == "hanlin.demo.swift-parity")
        #expect(parityRecord.identity.generation == 0 && parityRecord.identity.variantID == "default")
        #expect(parityRecord.identity.entrypointID == "SwiftParityMiniAppExposures.performIntent")
        #expect(parityRecord.id == "ReadSwiftParityState" && parityRecord.appID?.rawValue == "hanlin.demo.swift-parity")
        #expect(parityRecord.hostActionHandler == nil && parityRecord.nativePresentation == nil &&
                parityRecord.richPresentation == nil)

        let nativeOutput = Data(
            #"{"$schema":"https://json-schema.org/draft/2020-12/schema","additionalProperties":false,"properties":{"receipt":{"const":9007199254740993}},"required":["receipt"],"type":"object"}"#.utf8)
        let richOutput = Data(
            #"{"$schema":"https://json-schema.org/draft/2020-12/schema","additionalProperties":false,"properties":{"amount":{"minimum":0.125,"type":"number"}},"required":["amount"],"type":"object"}"#.utf8)
        let nativeSource = Data(#"props => ({ type: "TextView", props: { text: props.label } })"#.utf8)
        let richSource = Data("""
            $result = "Initial draft"
            root = Input("shareDraft", "Share draft", "text", null, $result)
            """.utf8)
        let manifest: HanlinJSONValue = .object([
            "name": .string("Publisher fixture " + UUID().uuidString.lowercased()),
            "version": .string("1.0.0"), "entry": .string("bundle.js"),
            "hanlinRuntime": .string("hanlin-expo"),
            "entrypoints": .array([
                .object(["id": .string("native"), "kind": .string("appIntent"),
                         "sourcePath": .string("bundle.js"), "exportedSymbol": .string("nativeResult")]),
                .object(["id": .string("rich"), "kind": .string("appIntent"),
                         "sourcePath": .string("bundle.js"), "exportedSymbol": .string("richResult")])
            ]),
            "nativePresentations": .object([
                "native": .object(["engine": .string("expo"), "sourcePath": .string("native/layout.json"),
                    "sourceFormat": .string("expo-layout"), "input": .object([
                        "title": .string("Receipt"), "placeholder": .string("Enter receipt"),
                        "submitTitle": .string("Return receipt")])]),
                "rich": .object(["contentType": .string("openUI"), "sourcePath": .string("native/share.openui"),
                    "profileID": .string("hanlin.standard"), "profileVersion": .integer(1),
                    "resultStateKey": .string("$result")])
            ]),
            "actions": .array([
                .object(["id": .string("nativeResult"), "handler": .string("bundle.js"),
                    "capability": .string("inter-app.share"), "inputSchema": .object(["type": .string("object")]),
                    "outputSchema": try HanlinJSONValue.decodeCanonicalJSON(nativeOutput)]),
                .object(["id": .string("richResult"), "handler": .string("bundle.js"),
                    "capability": .string("inter-app.share"), "inputSchema": .object(["type": .string("object")]),
                    "outputSchema": try HanlinJSONValue.decodeCanonicalJSON(richOutput)])
            ])
        ])
        let archive = root.appending(path: "publisher.hanlinExpo", directoryHint: .notDirectory)
        try makePublicationArchive(at: archive, files: [
            "script.json": try manifest.canonicalJSONData(limits: .unbounded),
            "package.json": Data(#"{"name":"fixture","main":"bundle.js","hanlinRuntime":"hanlin-expo"}"#.utf8),
            "bundle.js": Data("console.log('prepared')".utf8),
            "native/layout.json": nativeSource, "native/share.openui": richSource
        ])
        // Import Preview and installation must prepare and verify both artifacts.
        // The fixture never prepublishes an expected record or artifact.
        await owner.importPackage(from: archive)
        try #require(owner.canInstallPreview)
        let preview = try #require(owner.preview)
        let previewIntents = preview.entrypoints.filter { $0.kind == .appIntent }
        #expect(Set(previewIntents.map(\.id)) == ["native", "rich"])
        #expect(previewIntents.count == 2)
        #expect(previewIntents.allSatisfy {
            $0.runtimePolicyID == "prepared-foreground-action-v1" && $0.sourcePath == "bundle.js"
        })
        guard case let .installed(id) = await owner.installPreview() else {
            Issue.record("The original importer, preparation and atomic installation must succeed")
            return
        }
        let installed = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        #expect(installed.enabled)
        #expect(installed.entrypoints.filter { $0.kind == .appIntent }.allSatisfy {
            $0.sourcePath == "source/bundle.js" && $0.runtimePolicyID == "prepared-foreground-action-v1"
        })
        let installedStore = try HanlinAtomicScriptStore(
            root: root.appending(path: "Installed", directoryHint: .isDirectory))
        let artifactRoot = try await installedStore.activeArtifactURL(for: id)
        let artifactManifestBytes = try Data(contentsOf: artifactRoot.appending(path: "artifact-manifest.json"))
        let artifactManifest = try JSONDecoder().decode(HanlinPackageArtifactManifest.self, from: artifactManifestBytes)
        let nativeArtifact = try Data(contentsOf: artifactRoot.appending(
            path: HanlinNativePresentationMetadata.artifactPath(for: "native")))
        let richArtifact = try Data(contentsOf: artifactRoot.appending(
            path: HanlinNativePresentationMetadata.artifactPath(for: "rich")))
        let nativeProgram = try JSONDecoder().decode(HanlinWidgetProgram.self, from: nativeArtifact)
        try nativeProgram.validate(engine: .expo)
        #expect(nativeProgram.sourceSHA256 == SHA256.hash(data: nativeSource).map { String(format: "%02x", $0) }.joined())
        #expect(richArtifact == richSource)
        #expect(artifactManifest.packageContentDigest == installed.record.sourceDigest)
        #expect(artifactManifest.cacheFingerprint == installed.record.artifactDigest)

        @MainActor
        func verifyUnrelatedPublication(_ snapshot: HanlinScriptExtensionSnapshot) throws {
            #expect(snapshot.intentEntities.filter { $0.identity.installedPackageID != id } ==
                    unrelatedBaseline.intentEntities)
            #expect(snapshot.widgets.filter { $0.identity.installedPackageID == id }.isEmpty)
            #expect(snapshot.widgetInstances.filter { $0.identity.installedPackageID == id }.isEmpty)
            #expect(snapshot.translationApps.filter { $0.identity.installedPackageID == id }.isEmpty)
            #expect(snapshot.nativePresentations.filter { $0.identity.installedPackageID == id }.isEmpty)
            #expect(snapshot.widgetInstances.filter { $0.identity.installedPackageID != id } ==
                    unrelatedBaseline.widgetInstances)
            #expect(snapshot.translationApps.filter { $0.identity.installedPackageID != id } ==
                    unrelatedBaseline.translationApps)
            #expect(snapshot.nativePresentations.filter { $0.identity.installedPackageID != id } ==
                    unrelatedBaseline.nativePresentations)
            let unrelatedWidgets = snapshot.widgets.filter { $0.identity.installedPackageID != id }
            #expect(unrelatedWidgets.count == unrelatedBaseline.widgets.count)
            for expected in unrelatedBaseline.widgets {
                let matches = unrelatedWidgets.filter {
                    $0.identity == expected.identity && $0.family == expected.family
                }
                #expect(matches.count == 1)
                let actual = try #require(matches.first)
                #expect(actual.displayName == expected.displayName && actual.actionIdentity == expected.actionIdentity)
                #expect(actual.relevance == expected.relevance && actual.engine == expected.engine)
                #expect(actual.payload == expected.payload && actual.root == expected.root)
                #expect(actual.deepLink == expected.deepLink)
                // The original publisher refreshes validUntil and generatedAt;
                // all stable public widget content above must remain unchanged.
            }
        }

        @MainActor
        func verifyPublication(_ package: HanlinStoredPackageSnapshot,
                               expectedHandler: String?) throws -> [HanlinScriptIntentEntityRecord] {
            // Reopen the original read-only store instead of using an in-memory
            // record assembled by this fixture.
            let store = HanlinScriptExtensionStore(root: extensionRoot)
            let snapshot = try #require(try store.loadReadOnly())
            let records = snapshot.intentEntities.filter { $0.identity.installedPackageID == id }
            #expect(records.count == 2)
            #expect(Set(records.map(\.id)) == ["nativeResult", "richResult"])
            try verifyUnrelatedPublication(snapshot)
            let currentArtifactRoot = try #require(owner.activeArtifactURL(for: package))
            #expect(try Data(contentsOf: currentArtifactRoot.appending(path: "artifact-manifest.json")) == artifactManifestBytes)
            for (entryID, actionID, expectedBytes, expectedSchema) in [
                ("native", "nativeResult", nativeArtifact, nativeOutput),
                ("rich", "richResult", richArtifact, richOutput)
            ] {
                let matches = records.filter { $0.identity.entrypointID == entryID }
                #expect(matches.count == 1)
                let record = try #require(matches.first)
                #expect(record.identity.installedPackageID == id)
                #expect(record.identity.packageID == package.record.packageID)
                #expect(record.identity.generation == package.record.activeGeneration)
                #expect(record.identity.variantID == "default")
                #expect(record.id == actionID && record.appID == package.appID)
                #expect(record.hostActionHandler == expectedHandler)
                let programRef: String
                let programSHA256: String
                if entryID == "native" {
                    #expect(record.richPresentation == nil)
                    let descriptor = try #require(record.nativePresentation)
                    #expect(descriptor.engine == .expo)
                    #expect(descriptor.input == .init(title: "Receipt", placeholder: "Enter receipt",
                                                       submitTitle: "Return receipt"))
                    #expect(try #require(descriptor.outputSchema).canonicalJSONData() == expectedSchema)
                    programRef = descriptor.programRef
                    programSHA256 = descriptor.programSHA256
                } else {
                    #expect(record.nativePresentation == nil)
                    let descriptor = try #require(record.richPresentation)
                    #expect(descriptor.profileID == "hanlin.standard" && descriptor.profileVersion == 1)
                    #expect(descriptor.resultStateKey == "$result" && descriptor.allowedKinds == [.share])
                    #expect(try #require(descriptor.outputSchema).canonicalJSONData() == expectedSchema)
                    programRef = descriptor.programRef
                    programSHA256 = descriptor.programSHA256
                }
                let expectedSHA256 = SHA256.hash(data: expectedBytes).map { String(format: "%02x", $0) }.joined()
                let path = HanlinNativePresentationMetadata.artifactPath(for: entryID)
                let manifestMatches = artifactManifest.files.filter { $0.logicalPath == path }
                #expect(manifestMatches.count == 1)
                let file = try #require(manifestMatches.first)
                #expect(file.sha256 == expectedSHA256 && file.byteCount == Int64(expectedBytes.count))
                #expect(file.context == .appIntent)
                #expect(try Data(contentsOf: currentArtifactRoot.appending(path: path)) == expectedBytes)
                #expect(programSHA256 == expectedSHA256)
                #expect(programRef == "Packages/\(id.rawValue)/generations/\(package.record.activeGeneration)/artifacts/\(expectedSHA256)")
                #expect(try store.loadVerifiedArtifact(ref: programRef, sha256: programSHA256,
                    installedPackageID: id, generation: package.record.activeGeneration) == expectedBytes)
            }
            #expect(owner.widgetPublicationDiagnostics[id] == nil)
            #expect(owner.lastWidgetStorageDiagnostic == nil)
            #expect(owner.activity == .idle)
            return records
        }

        let preparedRecords = try verifyPublication(installed, expectedHandler: "source/bundle.js")
        await owner.setEnabled(false, for: id)
        let disabled = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        #expect(!disabled.enabled && disabled.record.activeGeneration == installed.record.activeGeneration)
        let disabledSnapshot = try #require(try HanlinScriptExtensionStore(root: extensionRoot).loadReadOnly())
        #expect(disabledSnapshot.intentEntities.filter { $0.identity.installedPackageID == id }.isEmpty)
        try verifyUnrelatedPublication(disabledSnapshot)
        #expect(owner.widgetPublicationDiagnostics[id] == nil && owner.lastWidgetStorageDiagnostic == nil)
        #expect(owner.activity == .idle)
        await owner.setEnabled(true, for: id)
        let enabled = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        #expect(enabled.enabled && enabled.record.activeGeneration == installed.record.activeGeneration)
        #expect(try verifyPublication(enabled, expectedHandler: "source/bundle.js") == preparedRecords)

        // The current analyzer emits prepared-foreground-action-v1 for AppIntent
        // entries. Exercise the separate publisher policy using the same genuine
        // installed artifacts and original atomic update, changing only that
        // typed entrypoint field. This is not an Import Preview policy claim.
        _ = try await installedStore.restore()
        let presentationEntries = installed.entrypoints.map { entry in
            guard entry.kind == .appIntent else { return entry }
            return HanlinPackageEntrypointDescriptor(
                id: entry.id, kind: entry.kind, sourcePath: entry.sourcePath,
                exportedSymbol: entry.exportedSymbol, supportedContexts: entry.supportedContexts,
                requiredCapabilities: entry.requiredCapabilities, runtimePolicyID: "native-presentation-v1",
                runtimeProfile: entry.runtimeProfile, artifactDigest: entry.artifactDigest,
                compatibility: entry.compatibility, widgetEngine: entry.widgetEngine,
                assistantTool: entry.assistantTool)
        }
        let updated = try await installedStore.update(plan: .init(
            installedPackageID: id, packageID: installed.record.packageID, version: installed.record.version,
            sourceDigest: installed.record.sourceDigest, entrypoints: presentationEntries,
            requestedCapabilities: preview.requestedCapabilities, grantedCapabilities: installed.grantedCapabilities,
            manifest: installed.manifest), artifactDirectory: artifactRoot, artifactManifest: artifactManifest)
        #expect(updated.activeGeneration == installed.record.activeGeneration + 1)
        #expect(updated.sourceDigest == installed.record.sourceDigest && updated.artifactDigest == installed.record.artifactDigest)
        // A separate writer does not refresh the owner's cached store. The real
        // session restore reloads that shared store and returns before queue work.
        let reloader = owner.makeMiniAppSession()
        await reloader.restore()
        #expect(reloader.bootstrapError == nil)
        let reloaded = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        try #require(reloaded.record.activeGeneration == updated.activeGeneration)
        #expect(reloaded.entrypoints == presentationEntries)
        await owner.setEnabled(true, for: id)
        let presentationPackage = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        #expect(presentationPackage.enabled)
        #expect(presentationPackage.record.activeGeneration == updated.activeGeneration)
        let presentationRecords = try verifyPublication(presentationPackage, expectedHandler: nil)
        #expect(presentationRecords.allSatisfy { $0.identity.generation != installed.record.activeGeneration })
        #expect(owner.activeApplicationID == nil && owner.activeExpoController == nil)
        #expect(owner.activeNativeScriptController == nil)
    }

    @Test(.timeLimit(.minutes(4)))
    func disablingOriginalExpoPackageShutsDownBothLiveMiniAppSessions() async throws {
        let (root, owner, _) = makePlatform(expoRuntimeRegistration: {
            HanlinExpoSession.ensureAppDefinesLoaded()
        })
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        defer {
            first.dismissActiveApplication()
            second.dismissActiveApplication()
            try? FileManager.default.removeItem(at: root)
        }
        await owner.importPackage(from: try originalExpoArchive())
        try #require(owner.canInstallPreview)
        guard case let .installed(id) = await owner.installPreview() else {
            Issue.record("The actual Metro fixture must install before native session acceptance")
            return
        }
        let package = try #require(owner.installedPackages.first { $0.record.installedPackageID == id })
        await first.launch(id)
        await second.launch(id)
        let firstRuntime = try #require(first.miniAppActiveExpoSession)
        let secondRuntime = try #require(second.miniAppActiveExpoSession)
        #expect(firstRuntime !== secondRuntime && firstRuntime.sessionID != secondRuntime.sessionID)
        try #require(firstRuntime.isActive && secondRuntime.isActive)
        let firstController = try #require(first.activeExpoController)
        let secondController = try #require(second.activeExpoController)
        #expect(firstController !== secondController)
        let firstID = UUID(), secondID = UUID()
        let firstReply = try await originalExpoEcho(first, targetAppID: package.appID,
                                                    id: firstID, payload: .object(["ordinal": .integer(19)]))
        let secondReply = try await originalExpoEcho(second, targetAppID: package.appID,
                                                     id: secondID, payload: .object(["ordinal": .integer(41)]))
        guard case let .object(firstValue) = firstReply, case let .object(secondValue) = secondReply else {
            Issue.record("Both installed Hermes handlers must return their actual replies")
            return
        }
        #expect(firstValue["id"] == .string(firstID.uuidString) && firstValue["computed"] == .integer(20))
        #expect(secondValue["id"] == .string(secondID.uuidString) && secondValue["computed"] == .integer(42))

        await owner.setEnabled(false, for: id)
        #expect(!firstRuntime.isActive && !secondRuntime.isActive)
        #expect(first.activeApplicationID == nil && second.activeApplicationID == nil)
        #expect(first.activeExpoController == nil && second.activeExpoController == nil)
        #expect(first.miniAppActiveExpoSession == nil && second.miniAppActiveExpoSession == nil)
        #expect(owner.installedPackages.first { $0.record.installedPackageID == id }?.enabled == false)
        do {
            _ = try await originalExpoEcho(first, targetAppID: package.appID, id: UUID(), payload: .null)
            Issue.record("A disabled package must not reopen a closed original runtime")
        } catch HanlinMiniAppRequestError.routeNotFound {}
    }

    @Test func miniAppSessionRestoreAndDismissLeaveTheOwnersDurableQueueUntouched() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let queue = HanlinScriptExtensionStore(root: root.appending(path: "UnitExtensions"))
        let command = HanlinScriptResumeCommand(
            createdAt: .now.addingTimeInterval(-172_800),
            invocation: .init(identity: .init(
                installedPackageID: try .init(validating: "installed.session"),
                packageID: try .init(validating: "test.session"), generation: 1,
                entrypointID: "app.intent"), entityID: "probe", continueInForeground: true))
        try queue.enqueue(command)
        let original = try #require(try queue.receipt(for: command.id))
        #expect(original.status == .queued)
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        await first.restore()
        await second.restore()
        await first.resumePendingInvocations()
        first.dismissActiveApplication()
        await Task.yield()
        #expect(try queue.command(for: command.id) == command)
        #expect(try queue.receipt(for: command.id) == original)
        #expect(first.pendingResumeCommands.isEmpty && second.pendingResumeCommands.isEmpty)
        // Positive control: the original owner's executor must still reach the
        // real queue and expire this command without invoking a package engine.
        await owner.restore()
        #expect(try queue.receipt(for: command.id)?.status == .expired)
    }

    @Test func miniAppNotificationIngressStaysWithOwnerAcrossUnavailableStorageAndChildRestore() async throws {
        let availability = ExtensionStoreAvailability()
        let (root, owner, _) = makePlatform(beforeExtensionStoreOpen: {
            if !availability.isAvailable { throw HanlinScriptExtensionStoreError.appGroupUnavailable }
        })
        defer { try? FileManager.default.removeItem(at: root) }
        let queue = HanlinScriptExtensionStore(root: root.appending(path: "UnitExtensions"))
        let session = owner.makeMiniAppSession()
        let event = try HanlinNotificationEvent(
            id: UUID(), createdAt: .now.addingTimeInterval(-7_200),
            expiresAt: .now.addingTimeInterval(-3_600),
            appID: .init(validating: "notification.session"),
            identity: .init(installedPackageID: .init(validating: "installed.session"),
                            packageID: .init(validating: "test.session"), generation: 1,
                            entrypointID: "app.intent"),
            actionID: .init(validating: "probe"), parameters: .object(["source": .string("notification")]))
        try session.receiveNotificationEvent(event)
        #expect(owner.miniAppSessionStorageState.pendingNotificationEventIDs == [event.id])
        #expect(session.miniAppSessionStorageState.pendingNotificationEventIDs.isEmpty)
        #expect(!owner.miniAppSessionStorageState.ownsInvocationExecutor)
        #expect(!session.miniAppSessionStorageState.ownsInvocationExecutor)
        #expect(try queue.receipt(for: event.id) == nil)

        await session.restore()
        await session.resumePendingInvocations()
        session.dismissActiveApplication()
        await Task.yield()
        #expect(owner.miniAppSessionStorageState.pendingNotificationEventIDs == [event.id])
        #expect(session.miniAppSessionStorageState.pendingNotificationEventIDs.isEmpty)
        #expect(try queue.receipt(for: event.id) == nil)
        #expect(session.pendingResumeCommands.isEmpty)

        // Only the original owner recovers the store and commits the real
        // notification. Expiry produces a durable receipt without an engine.
        availability.isAvailable = true
        await owner.restore()
        let receipt = try #require(try queue.receipt(for: event.id))
        #expect(receipt.status == .expired)
        #expect(try queue.command(for: event.id) == HanlinNotificationInvocation.command(for: event))
        #expect(owner.miniAppSessionStorageState.pendingNotificationEventIDs.isEmpty)
        #expect(owner.miniAppSessionStorageState.ownsInvocationExecutor)
        #expect(!session.miniAppSessionStorageState.ownsInvocationExecutor)
        #expect(try session.resumeReceipt(event.id) == receipt)
        #expect(session.miniAppSessionStorageState.activeOperations == 0)
    }

    @Test func miniAppSessionCreationPreservesTheExistingForegroundContinuation() async {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root.appending(path: "UnitExtensions"))
        let probe = ForegroundContinuationProbe()
        HanlinWidgetHostActionContinuation.register(owner: owner, storeRoot: store.root) {
            probe.resumes += 1
        }
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        await HanlinWidgetHostActionContinuation.resume(storeRoot: store.root)
        #expect(probe.resumes == 1)
        #expect(first !== second)
    }

    @Test func miniAppSessionAdmissionAndCallbacksStayIndependent() async throws {
        let (root, owner, _) = makePlatform()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = owner.makeMiniAppSession()
        let second = owner.makeMiniAppSession()
        first.externalMiniAppCanLaunch = { false }
        second.externalMiniAppCanLaunch = { true }
        first.externalMiniAppOperation = { _, _ in "first" }
        second.externalMiniAppOperation = { _, _ in "second" }
        #expect(throws: CancellationError.self) { try first.requireLaunchAdmission() }
        try second.requireLaunchAdmission()
        let secondOperation = try #require(second.externalMiniAppOperation)
        #expect(try await secondOperation("fixture", "{}") == "second")
        first.dismissActiveApplication()
        try second.requireLaunchAdmission()
        #expect(try await secondOperation("fixture", "{}") == "second")
        #expect(owner.externalMiniAppOperation == nil && owner.externalMiniAppCanLaunch == nil)
    }

    @MainActor
    private final class ExtensionStoreAvailability {
        var isAvailable = false
    }

    @MainActor
    private final class ForegroundContinuationProbe {
        var resumes = 0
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

    private func originalExpoEcho(_ platform: HanlinScriptingPlatform, targetAppID: HanlinAppID,
                                  id: UUID, payload: HanlinValue) async throws -> HanlinValue {
        // Match the original HostServices acceptance's 60-second reply bound.
        // Structured cancellation joins the original channel request on failure.
        try await withThrowingTaskGroup(of: HanlinValue.self) { group in
            group.addTask { @MainActor in
                try await platform.executeHeadlessAction(
                    caller: .init(validating: "hanlin.host"), targetAppID: targetAppID,
                    action: .init(validating: "hostServicesEcho"),
                    capability: .init(validating: "inter-app.share"),
                    payload: payload, invocationID: id)
            }
            group.addTask {
                try await Task.sleep(for: .seconds(60))
                throw FixtureFailure.runtimeTimeout
            }
            defer { group.cancelAll() }
            return try #require(try await group.next())
        }
    }

    private func makePublicationArchive(at url: URL, files: [String: Data]) throws {
        let archive = try Archive(url: url, accessMode: .create)
        for (path, data) in files.sorted(by: { $0.key < $1.key }) {
            try archive.addEntry(
                with: path,
                type: .file,
                uncompressedSize: Int64(data.count),
                compressionMethod: .deflate,
                provider: { position, size in
                    let start = Int(position)
                    let end = min(start + size, data.count)
                    return data.subdata(in: start ..< end)
                }
            )
        }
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
        expoRuntimeRegistration: (() -> Void)? = nil,
        beforeExtensionStoreOpen: (() throws -> Void)? = nil,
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
            registerExpoDefines: {
                expoRegistrationCount += 1
                expoRuntimeRegistration?()
            },
            makeExtensionStore: {
                storeConstructionCount += 1
                try beforeExtensionStoreOpen?()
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
        case loading, publishing, stream, runtimeTimeout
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


// Observation callbacks may arrive outside MainActor; this probe records only
// invalidation of the real owner-backed catalog, without replacing its storage.
private final class MiniAppCatalogObservationProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var changes = 0

    func recordChange() {
        lock.lock()
        changes += 1
        lock.unlock()
    }

    var changeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return changes
    }
}
