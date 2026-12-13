import Foundation
import Testing
@testable import HanlinProductSplit

struct MiniAppAuthoringTransferTests {
    private func fixture() throws -> (URL, MiniAppAuthoringTransferStore, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "miniapp-authoring-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let archive = root.appending(path: "חיפוש טקסטים.hanlinExpo")
        try Data([0x50, 0x4b, 0, 1, 0xff]).write(to: archive)
        return (root, try .init(transportRoot: root), archive)
    }

    @Test func durableRequestRetainsOriginalBytesAndStructuredReport() throws {
        let (root, store, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let request = MiniAppAuthoringTransfer(purpose: .repair,
            originalFileName: archive.lastPathComponent, archiveSHA256: String(repeating: "a", count: 64))
        let report = Data(#"{"diagnostics":[{"code":"TS2322","file":"src/App.tsx","line":4,"column":7}]}"#.utf8)
        try store.enqueue(request, archive: archive, diagnosticsJSON: report)
        let reopened = try MiniAppAuthoringTransferStore(transportRoot: root)
        #expect(try reopened.request(request.id) == request)
        #expect(try Data(contentsOf: reopened.archiveURL(for: request.id)) == Data(contentsOf: archive))
        #expect(try Data(contentsOf: reopened.diagnosticsURL(for: request.id)) == report)
        #expect(try reopened.receipt(for: request.id).status == .queued)
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .repair) == request.id)
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .install) == nil)
    }

    @Test func wakeURLDoesNotAcceptAnotherPurposeOrEmbeddedParameters() throws {
        let request = MiniAppAuthoringTransfer(purpose: .install,
            originalFileName: "demo.hanlinExpo", archiveSHA256: String(repeating: "b", count: 64))
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .install) == request.id)
        #expect(MiniAppAuthoringTransfer.reference(
            in: URL(string: request.wakeURL.absoluteString + "?file=other")!, purpose: .install) == nil)
        #expect(MiniAppAuthoringTransfer.reference(
            in: URL(string: request.wakeURL.absoluteString + "/extra")!, purpose: .install) == nil)
    }

    @Test func installedReceiptSurvivesRestartAndCannotRegressToQueued() throws {
        let (root, store, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let request = MiniAppAuthoringTransfer(purpose: .install,
            originalFileName: archive.lastPathComponent, archiveSHA256: String(repeating: "c", count: 64))
        try store.enqueue(request, archive: archive, diagnosticsJSON: Data("{}".utf8))
        try store.record(.init(transferID: request.id, status: .received))
        let installed = MiniAppAuthoringTransferReceipt(transferID: request.id,
            status: .installed, installedPackageID: "install-demo")
        try store.record(installed)
        let reopened = try MiniAppAuthoringTransferStore(transportRoot: root)
        #expect(try reopened.receipt(for: request.id) == installed)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try reopened.record(.init(transferID: request.id, status: .queued))
        }
        #expect(try reopened.receipt(for: request.id) == installed)
    }

    @Test func duplicateTransferNeverReplacesOriginalPackage() throws {
        let (root, store, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let request = MiniAppAuthoringTransfer(purpose: .repair,
            originalFileName: archive.lastPathComponent, archiveSHA256: String(repeating: "d", count: 64))
        let original = try Data(contentsOf: archive)
        try store.enqueue(request, archive: archive, diagnosticsJSON: Data("{}".utf8))
        try Data("different".utf8).write(to: archive)
        #expect(throws: (any Error).self) {
            try store.enqueue(request, archive: archive, diagnosticsJSON: Data("{}".utf8))
        }
        #expect(try Data(contentsOf: store.archiveURL(for: request.id)) == original)
    }

    @Test func missingPayloadAndReservedNameNeverPublishReadyRequest() throws {
        let (root, store, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let reserved = MiniAppAuthoringTransfer(purpose: .repair,
            originalFileName: "diagnostics.json", archiveSHA256: String(repeating: "e", count: 64))
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.enqueue(reserved, archive: archive, diagnosticsJSON: Data("{}".utf8))
        }
        #expect(throws: (any Error).self) { try store.request(reserved.id) }
        let missing = MiniAppAuthoringTransfer(purpose: .repair,
            originalFileName: "missing.zip", archiveSHA256: String(repeating: "e", count: 64))
        #expect(throws: (any Error).self) {
            try store.enqueue(missing, archive: root.appending(path: "missing.zip"), diagnosticsJSON: Data("{}".utf8))
        }
        #expect(throws: (any Error).self) { try store.request(missing.id) }
    }
}


struct MiniAppCreationTransferTests {
    private func fixture(engine: String = "expo") throws -> (URL, MiniAppAuthoringTransferStore, MiniAppCreationRequest, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "miniapp-create-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = try MiniAppAuthoringTransferStore(transportRoot: root)
        let request = MiniAppCreationRequest(prompt: "בנה כלי ללימוד טקסט\nושמור את המקורות.", engine: engine)
        try store.enqueueCreation(request)
        let archive = root.appending(path: "generated.hanlinExpo")
        try Data([0x50, 0x4b, 0, 1, 0xff]).write(to: archive)
        return (root, store, request, archive)
    }

    private func acknowledge(_ request: MiniAppCreationRequest, in store: MiniAppAuthoringTransferStore) throws -> (UUID, UUID) {
        let conversation = UUID(), message = UUID()
        try store.record(.init(transferID: request.id, status: .received, conversationID: conversation))
        try store.record(.init(transferID: request.id, status: .submitted,
            conversationID: conversation, userMessageID: message))
        return (conversation, message)
    }

    private func installation(_ request: MiniAppCreationRequest, digest: String = "a") -> MiniAppAuthoringTransfer {
        .init(purpose: .install, originalFileName: "generated.hanlinExpo",
              archiveSHA256: String(repeating: digest, count: 64), creationRequestID: request.id)
    }

    @Test func creationPersistsOriginalPromptAndEngineWithoutInventingAnArchive() throws {
        let (root, store, request, _) = try fixture(engine: "scriptwidget")
        defer { try? FileManager.default.removeItem(at: root) }
        let reopened = try MiniAppAuthoringTransferStore(transportRoot: root)
        #expect(try reopened.creationRequest(request.id) == request)
        #expect(try reopened.creationRequests() == [request])
        #expect(try reopened.receipt(for: request.id).status == .queued)
        let contents = try FileManager.default.contentsOfDirectory(atPath:
            store.root.appending(path: request.id.uuidString.lowercased()).path)
        #expect(Set(contents) == ["request.json", "receipt.json"])
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try reopened.archiveURL(for: request.id)
        }
        let source = request.authoringPrompt(project: root.appending(path: "project"))
        #expect(source.contains(request.submissionMarker))
        #expect(source.contains(request.prompt))
        #expect(source.contains("Active engine: scriptwidget"))
        #expect(source.contains("creation_request_id \"\(request.id.uuidString.lowercased())\""))
        for tool in ["get_miniapp_sdk", "write_miniapp", "validate_miniapp", "build_miniapp", "import_miniapp"] {
            #expect(source.contains(tool))
        }
    }

    @Test func originalVersionOneArchiveAndReceiptDecodeWithoutCreationFields() throws {
        let id = UUID()
        let requestData = try JSONSerialization.data(withJSONObject: [
            "schemaVersion": 1, "id": id.uuidString, "purpose": "repair",
            "originalFileName": "original.hanlinExpo", "archiveSHA256": String(repeating: "a", count: 64),
            "createdAt": 0
        ])
        let request = try JSONDecoder().decode(MiniAppAuthoringTransfer.self, from: requestData)
        #expect(request.creationRequestID == nil)
        #expect(request.purpose == .repair)
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .repair) == id)
        let receiptData = try JSONSerialization.data(withJSONObject: [
            "transferID": id.uuidString, "status": "submitted", "updatedAt": 0
        ])
        let receipt = try JSONDecoder().decode(MiniAppAuthoringTransferReceipt.self, from: receiptData)
        #expect(receipt.status == .submitted)
        #expect(receipt.installationTransferID == nil)
    }

    @Test func creationRejectsInvalidEngineEmptyPromptUnknownVersionAndDuplicateIdentity() throws {
        let (root, store, request, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        for candidate in [
            MiniAppCreationRequest(prompt: "create", engine: "scripting"),
            MiniAppCreationRequest(prompt: " \n\t", engine: "expo")
        ] {
            #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) { try store.enqueueCreation(candidate) }
            #expect(!FileManager.default.fileExists(atPath: store.root.appending(path: candidate.id.uuidString.lowercased()).path))
        }
        let duplicate = MiniAppCreationRequest(id: request.id, prompt: "replacement", engine: "nativescript")
        #expect(throws: (any Error).self) { try store.enqueueCreation(duplicate) }
        #expect(try store.creationRequest(request.id) == request)
        let file = store.root.appending(path: request.id.uuidString.lowercased()).appending(path: "request.json")
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        object["schemaVersion"] = 2
        try JSONSerialization.data(withJSONObject: object).write(to: file, options: .atomic)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) { try store.creationRequest(request.id) }
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) { try store.creationRequests() }
    }

    @Test func createWakeURLIsCanonicalAndCannotBeClaimedAsRepairOrInstall() throws {
        let request = MiniAppCreationRequest(prompt: "create", engine: "nativescript")
        #expect(request.wakeURL.scheme == "chavrusachat")
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .create) == request.id)
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .repair) == nil)
        #expect(MiniAppAuthoringTransfer.reference(in: request.wakeURL, purpose: .install) == nil)
        for string in [
            request.wakeURL.absoluteString + "?prompt=other",
            request.wakeURL.absoluteString + "#other",
            request.wakeURL.absoluteString.replacingOccurrences(of: "/v1/", with: "/v2/"),
            request.wakeURL.absoluteString.replacingOccurrences(of: "chavrusachat:", with: "hanlinminiapps:")
        ] {
            #expect(MiniAppAuthoringTransfer.reference(in: URL(string: string)!, purpose: .create) == nil)
        }
    }

    @Test func onlyAnAcknowledgedComposerRequestCanPublishItsInstallation() throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let conversation = UUID()
        try store.record(.init(transferID: request.id, status: .received, conversationID: conversation))
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.record(.init(transferID: request.id, status: .submitted, conversationID: conversation))
        }
        let transfer = installation(request)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
        }
        #expect(!FileManager.default.fileExists(atPath: store.root.appending(path: transfer.id.uuidString.lowercased()).path))
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.record(.init(transferID: request.id, status: .submitted,
                conversationID: UUID(), userMessageID: UUID()))
        }
        #expect(try store.receipt(for: request.id).status == .received)
        #expect(try store.receipt(for: request.id).conversationID == conversation)
    }

    @Test func queuedAndReceivedInstallationNeverBecomeCreatedOrInstalled() throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let (conversation, message) = try acknowledge(request, in: store)
        let transfer = installation(request)
        try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
        #expect(try store.receipt(for: request.id).status == .submitted)
        #expect(try store.receipt(for: request.id).installedPackageID == nil)
        try store.record(.init(transferID: transfer.id, status: .received))
        #expect(try store.receipt(for: request.id).status == .submitted)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.record(.init(transferID: request.id, status: .installed, installedPackageID: "invented"))
        }
        try store.record(.init(transferID: transfer.id, status: .installed, installedPackageID: "actual-installed"))
        let reopened = try MiniAppAuthoringTransferStore(transportRoot: root)
        let result = try reopened.receipt(for: request.id)
        #expect(result.transferID == request.id)
        #expect(result.status == .installed)
        #expect(result.installationTransferID == transfer.id)
        #expect(result.installedPackageID == "actual-installed")
        #expect(result.conversationID == conversation)
        #expect(result.userMessageID == message)
        #expect(try Data(contentsOf: reopened.archiveURL(for: transfer.id)) == Data(contentsOf: archive))
    }

    @Test func reverseOrderCompletionKeepsEachCreationAttachedToItsOwnResult() throws {
        let (root, store, first, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let second = MiniAppCreationRequest(prompt: "second", engine: "nativescript")
        try store.enqueueCreation(second)
        _ = try acknowledge(first, in: store)
        _ = try acknowledge(second, in: store)
        let one = installation(first), two = installation(second, digest: "b")
        try store.enqueue(one, archive: archive, diagnosticsJSON: Data("{}".utf8))
        try store.enqueue(two, archive: archive, diagnosticsJSON: Data("{}".utf8))
        try store.record(.init(transferID: two.id, status: .installed, installedPackageID: "second-package"))
        #expect(try store.receipt(for: first.id).status == .submitted)
        #expect(try store.receipt(for: second.id).installedPackageID == "second-package")
        try store.record(.init(transferID: one.id, status: .installed, installedPackageID: "first-package"))
        #expect(try store.receipt(for: first.id).installedPackageID == "first-package")
        #expect(try store.receipt(for: second.id).installedPackageID == "second-package")
        let receiptFile = store.root.appending(path: first.id.uuidString.lowercased()).appending(path: "receipt.json")
        var forged = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: receiptFile)) as? [String: Any])
        forged["installationTransferID"] = two.id.uuidString
        try JSONSerialization.data(withJSONObject: forged).write(to: receiptFile, options: .atomic)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) { try store.receipt(for: first.id) }
        #expect(try store.receipt(for: second.id).installedPackageID == "second-package")
    }

    @Test func anInstalledReceiptWithoutAnActualPackageIDCannotCompleteCreation() throws {
        for packageID in [nil, "", " \n"] as [String?] {
            let (root, store, request, archive) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            _ = try acknowledge(request, in: store)
            let transfer = installation(request)
            try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
            try store.record(.init(transferID: transfer.id, status: .installed, installedPackageID: packageID))
            #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) { try store.receipt(for: request.id) }
        }
    }

    @Test func sameArchiveRetryReusesIdentityAndDifferentBytesCannotReplacePendingOrInstalled() throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try acknowledge(request, in: store)
        let transfer = installation(request)
        try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
        #expect(try store.installation(for: request.id, archiveSHA256: transfer.archiveSHA256) == transfer)
        let conflicting = installation(request, digest: "b")
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.enqueue(conflicting, archive: archive, diagnosticsJSON: Data("{}".utf8))
        }
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.installation(for: request.id, archiveSHA256: conflicting.archiveSHA256)
        }
        try store.record(.init(transferID: transfer.id, status: .installed, installedPackageID: "installed"))
        #expect(try store.installation(for: request.id, archiveSHA256: transfer.archiveSHA256) == transfer)
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.enqueue(conflicting, archive: archive, diagnosticsJSON: Data("{}".utf8))
        }
        #expect(try store.receipt(for: request.id).installationTransferID == transfer.id)
    }

    @Test func failedAttemptCanBeRepairedWithoutReplacingOriginalBytesOrAcceptingLateOldResult() throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try acknowledge(request, in: store)
        let first = installation(request)
        let originalBytes = try Data(contentsOf: archive)
        try store.enqueue(first, archive: archive, diagnosticsJSON: Data("{}".utf8))
        try store.record(.init(transferID: first.id, status: .failed, message: "real import failure"))
        #expect(try store.receipt(for: request.id).status == .failed)
        #expect(try store.installation(for: request.id, archiveSHA256: first.archiveSHA256) == first)
        let repaired = installation(request, digest: "b")
        #expect(try store.installation(for: request.id, archiveSHA256: repaired.archiveSHA256) == nil)
        try Data("repaired original archive".utf8).write(to: archive)
        try store.enqueue(repaired, archive: archive, diagnosticsJSON: Data("{}".utf8))
        #expect(try Data(contentsOf: store.archiveURL(for: first.id)) == originalBytes)
        #expect(try store.receipt(for: request.id).status == .submitted)
        try store.record(.init(transferID: first.id, status: .installed, installedPackageID: "late-old"))
        #expect(try store.receipt(for: request.id).status == .submitted)
        try store.record(.init(transferID: repaired.id, status: .installed, installedPackageID: "repaired-package"))
        #expect(try store.receipt(for: request.id).installedPackageID == "repaired-package")
        #expect(try store.receipt(for: request.id).installationTransferID == repaired.id)
    }

    @Test func publishedArchiveRecoversAfterInterruptionBeforeParentLink() throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try acknowledge(request, in: store)
        let transfer = installation(request)
        try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
        let file = store.root.appending(path: request.id.uuidString.lowercased()).appending(path: "receipt.json")
        var checkpoint = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        checkpoint.removeValue(forKey: "installationTransferID")
        try JSONSerialization.data(withJSONObject: checkpoint).write(to: file, options: .atomic)
        let reopened = try MiniAppAuthoringTransferStore(transportRoot: root)
        #expect(try reopened.receipt(for: request.id).installationTransferID == nil)
        #expect(try reopened.installation(for: request.id, archiveSHA256: transfer.archiveSHA256) == transfer)
        #expect(try reopened.receipt(for: request.id).installationTransferID == transfer.id)
        #expect(try reopened.receipt(for: request.id).status == .submitted)
    }

    @Test func concurrentDuplicateInstallationsPublishOnlyOneLinkedArchive() async throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try acknowledge(request, in: store)
        let one = installation(request), two = installation(request)
        let results = await withTaskGroup(of: Bool.self) { group in
            for transfer in [one, two] {
                group.addTask {
                    do {
                        try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8))
                        return true
                    } catch MiniAppAuthoringTransferStore.StoreError.invalidReceipt {
                        return false
                    } catch {
                        Issue.record(error)
                        return false
                    }
                }
            }
            var values: [Bool] = []
            for await value in group { values.append(value) }
            return values
        }
        #expect(results.filter { $0 }.count == 1)
        let receipt = try store.receipt(for: request.id)
        let linked = try #require(receipt.installationTransferID)
        #expect([one.id, two.id].contains(linked))
        let rejected = linked == one.id ? two.id : one.id
        #expect(!FileManager.default.fileExists(atPath: store.root.appending(path: rejected.uuidString.lowercased()).path))
        #expect(try store.request(linked).creationRequestID == request.id)
    }

    @Test func concurrentAcknowledgmentAndLinkPreserveBothOriginalIdentities() async throws {
        let (root, store, request, archive) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let (conversation, message) = try acknowledge(request, in: store)
        let transfer = installation(request)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try store.record(.init(transferID: request.id, status: .submitted,
                    conversationID: conversation, userMessageID: message))
            }
            group.addTask { try store.enqueue(transfer, archive: archive, diagnosticsJSON: Data("{}".utf8)) }
            try await group.waitForAll()
        }
        let result = try store.receipt(for: request.id)
        #expect(result.status == .submitted)
        #expect(result.conversationID == conversation)
        #expect(result.userMessageID == message)
        #expect(result.installationTransferID == transfer.id)
    }

    @Test func failedSubmissionCanRetryTheSameRequestWithoutAllowingSubmittedWorkToReplay() throws {
        let (root, store, request, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let conversation = UUID(), message = UUID()
        try store.record(.init(transferID: request.id, status: .received, conversationID: conversation))
        try store.record(.init(transferID: request.id, status: .failed, message: "composer cancelled before dispatch"))
        try store.record(.init(transferID: request.id, status: .received, conversationID: conversation))
        try store.record(.init(transferID: request.id, status: .submitted,
            conversationID: conversation, userMessageID: message))
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.record(.init(transferID: request.id, status: .queued))
        }
        #expect(throws: MiniAppAuthoringTransferStore.StoreError.self) {
            try store.record(.init(transferID: request.id, status: .received, conversationID: UUID()))
        }
        #expect(try store.receipt(for: request.id).userMessageID == message)
    }
}
