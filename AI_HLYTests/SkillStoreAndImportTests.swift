import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptCompiler
import HanlinSkillFormat
import ZIPFoundation
@testable import AI_Hanlin

private final class MockDownloaderURLProtocol: URLProtocol, @unchecked Sendable {
    struct MockResponse: Sendable {
        let statusCode: Int
        let headers: [String: String]
        let chunks: [Data]
        let redirectURL: URL?
        let finishes: Bool

        init(statusCode: Int, headers: [String: String] = [:], chunks: [Data] = [], redirectURL: URL? = nil, finishes: Bool = true) {
            self.statusCode = statusCode
            self.headers = headers
            self.chunks = chunks
            self.redirectURL = redirectURL
            self.finishes = finishes
        }
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [URL: MockResponse] = [:]

    static func reset() {
        lock.lock()
        handlers.removeAll()
        lock.unlock()
    }

    static func register(url: URL, response: MockResponse) {
        lock.lock()
        handlers[url] = response
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        lock.lock()
        defer { lock.unlock() }
        return handlers[url] != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self.lock.lock()
        let mock = Self.handlers[url]
        Self.lock.unlock()

        guard let mock else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }

        if let redirect = mock.redirectURL {
            let resp = HTTPURLResponse(url: url, statusCode: mock.statusCode, httpVersion: "HTTP/1.1", headerFields: mock.headers)!
            let newReq = URLRequest(url: redirect)
            client?.urlProtocol(self, wasRedirectedTo: newReq, redirectResponse: resp)
            return
        }

        let resp = HTTPURLResponse(url: url, statusCode: mock.statusCode, httpVersion: "HTTP/1.1", headerFields: mock.headers)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)

        for chunk in mock.chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        if mock.finishes { client?.urlProtocolDidFinishLoading(self) }
    }

    override func stopLoading() {}
}

@MainActor
@Suite("Skill Store, Markdown Parser, and Importer Tests", .serialized)
struct SkillStoreAndImportTests {

    @Test("Failed enable persistence keeps durable choices, legacy API and revision")
    func failedEnablePersistenceKeepsDurableChoices() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-state-failure-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var rejectWrite = false, notifications = 0
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: { notifications += 1 },
            writeState: { bytes, url in
                // The actual state file remains readable. Writing through that
                // regular file as a parent produces a real filesystem failure.
                try bytes.write(to: rejectWrite ? url.appending(path: "not-a-directory") : url, options: .atomic)
            })
        let id = try HanlinSkillID(validating: "durable-enable")
        let legacy: (HanlinSkillID, Bool) -> Void = store.setSkillEnabled(id:enabled:)
        legacy(id, false)
        let state = root.appending(path: "state.json"), original = try Data(contentsOf: state)
        let revision = store.revision, changes = notifications
        rejectWrite = true
        legacy(id, true)
        #expect(!store.isSkillEnabled(id: id) && store.isStateAvailable)
        #expect(store.persistenceFailure != nil && store.revision == revision && notifications == changes)
        #expect(try Data(contentsOf: state) == original)
        #expect(throws: Error.self) { try store.setSkillEnabledPersisting(id: id, enabled: true) }
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id))
        rejectWrite = false
        try store.setSkillEnabledPersisting(id: id, enabled: true)
        #expect(store.isSkillEnabled(id: id) && store.persistenceFailure == nil)
        #expect(store.revision == revision + 1 && notifications == changes + 1)
    }

    @Test("Unreadable existing state never defaults to enabled",
          arguments: ["malformed", "directory", "symlink"])
    func unreadableSkillStateNeverDefaultsToEnabled(_ fixture: String) throws {
        let fixtureRoot = FileManager.default.temporaryDirectory.appending(path: "skill-state-read-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixtureRoot) }
        let root = fixtureRoot.appending(path: "store")
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "durable-read")
        try store.saveCustomSkill(id: id, title: "Original", description: "Original", instructions: "Original source")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let state = root.appending(path: "state.json"), original = try Data(contentsOf: state)
        try FileManager.default.removeItem(at: state)
        let corrupt = Data("{broken".utf8)
        let outside = fixtureRoot.appending(path: "outside.json")
        switch fixture {
        case "malformed": try corrupt.write(to: state)
        case "directory": try FileManager.default.createDirectory(at: state, withIntermediateDirectories: false)
        default:
            try original.write(to: outside)
            try FileManager.default.createSymbolicLink(at: state, withDestinationURL: outside)
        }
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let code = try HanlinSkillID(validating: "code")
        #expect(!reopened.isStateAvailable && !reopened.isSkillEnabled(id: id) && !reopened.isSkillEnabled(id: code))
        #expect(reopened.persistenceFailure != nil && reopened.revision == 0)
        let catalog = HanlinSkillCatalog()
        catalog.useInstalledSkillProvider { [] }
        catalog.refreshFromStore(skillStore: reopened)
        #expect(catalog.allSkills().isEmpty)
        #expect(catalog.allInstalledSkills().contains { $0.id == id })
        reopened.setSkillEnabled(id: code, enabled: true)
        #expect(reopened.revision == 0 && !reopened.isStateAvailable)
        if fixture == "malformed" { #expect(try Data(contentsOf: state) == corrupt) }
        if fixture == "symlink" { #expect(try Data(contentsOf: outside) == original) }
        try FileManager.default.removeItem(at: state)
        #expect(throws: Error.self) { try reopened.retryStateRecovery() }
        #expect(!reopened.isStateAvailable && reopened.revision == 0)
        try original.write(to: state, options: .atomic)
        try reopened.retryStateRecovery()
        #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id) && reopened.isSkillEnabled(id: code))
        #expect(reopened.persistenceFailure == nil && reopened.revision == 1)
    }

    @Test("Reload preserves known missing state until the original bytes return")
    func missingKnownSkillStateRequiresOriginalRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-state-missing-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "durable-missing")
        let other = try HanlinSkillID(validating: "unconfigured")
        #expect(store.isStateAvailable && store.isSkillEnabled(id: other))
        try store.retryStateRecovery()
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let state = root.appending(path: "state.json"), original = try Data(contentsOf: state)
        let revision = store.revision
        try FileManager.default.removeItem(at: state)
        #expect(throws: Error.self) { try store.setSkillEnabledPersisting(id: other, enabled: false) }
        #expect(!store.isStateAvailable && store.revision == revision)
        #expect(throws: Error.self) { try store.retryStateRecovery() }
        #expect(!store.isStateAvailable && !store.isSkillEnabled(id: id) && !store.isSkillEnabled(id: other))
        #expect(store.persistenceFailure?.kind == .unavailableState && store.revision == revision)
        #expect(!FileManager.default.fileExists(atPath: state.path))
        try original.write(to: state, options: .atomic)
        try store.retryStateRecovery()
        #expect(store.isStateAvailable && !store.isSkillEnabled(id: id) && store.isSkillEnabled(id: other))
        #expect(store.persistenceFailure == nil && store.revision == revision + 1)
        #expect(try Data(contentsOf: state) == original)
    }

    @Test("Cold reopening retained sources without state cannot default-enable Skills",
          arguments: ["custom", "override"])
    func coldReopenWithoutStateRequiresOriginalSettings(_ source: String) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-state-cold-missing-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "cold-missing")
        let other = try HanlinSkillID(validating: "unconfigured")
        // A genuinely new, empty original store still has its documented default.
        #expect(store.isStateAvailable && store.isSkillEnabled(id: other) && store.revision == 0)
        try store.retryStateRecovery()
        #expect(store.isStateAvailable && store.revision == 0)
        if source == "custom" {
            try store.saveCustomSkill(id: id, title: "Original", description: "Original", instructions: "Original")
        } else {
            let descriptor = try HanlinSkillDescriptor(id: id, title: "Original", summary: "Original",
                instructions: .inline("Original"), keywords: [], triggerHints: [], preferredToolIDs: [])
            try store.createOrUpdateOverride(for: descriptor, newInstructions: "Original override")
        }
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let state = root.appending(path: "state.json"), saved = try Data(contentsOf: state)
        let original = try skillPersistenceBytes(in: root)
        try FileManager.default.removeItem(at: state)
        let retained = try skillPersistenceBytes(in: root)
        var notifications = 0
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: { notifications += 1 })
        #expect(!reopened.isStateAvailable && !reopened.isSkillEnabled(id: id) && !reopened.isSkillEnabled(id: other))
        #expect(reopened.persistenceFailure?.kind == .unavailableState && reopened.revision == 0)
        #expect(try skillPersistenceBytes(in: root) == retained)
        #expect(throws: Error.self) { try reopened.retryStateRecovery() }
        reopened.setSkillEnabled(id: id, enabled: true)
        #expect(!reopened.isStateAvailable && reopened.revision == 0 && notifications == 0)
        #expect(try skillPersistenceBytes(in: root) == retained)
        #expect(!FileManager.default.fileExists(atPath: state.path))
        try saved.write(to: state, options: .atomic)
        try reopened.retryStateRecovery()
        #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id) && reopened.isSkillEnabled(id: other))
        #expect(reopened.persistenceFailure == nil && reopened.revision == 1 && notifications == 1)
        #expect(try skillPersistenceBytes(in: root) == original)
    }

    @Test("First-install journal recovery precedes the fresh empty-store state check")
    func firstInstallRecoveryPrecedesMissingStateEligibility() throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: "skill-first-install-recovery-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let root = fixture.appending(path: "store"), snapshot = fixture.appending(path: "snapshot")
        let target = root.appending(path: "skills/first-install-recovery")
        var token: String?
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {}, writeState: { bytes, url in
            let transactions = try FileManager.default.contentsOfDirectory(at: root.appending(path: ".transactions"),
                includingPropertiesForKeys: nil)
            let current = try #require(transactions.first { FileManager.default.fileExists(atPath: $0.appending(path: "receipt.json").path) })
            token = current.lastPathComponent
            try FileManager.default.copyItem(at: current, to: snapshot)
            try FileManager.default.copyItem(at: target, to: fixture.appending(path: "replacement"))
            // No authoritative state has ever existed; this is an actual failed first write.
            #expect(!FileManager.default.fileExists(atPath: url.path))
            try bytes.write(to: url.appending(path: "missing-parent"), options: .atomic)
        })
        let source = fixture.appending(path: "first.md")
        try Data("---\nname: first-install-recovery\ndescription: First install\n---\nOriginal fixture\n".utf8).write(to: source)
        let staged = try SkillImporter().stageAndInspect(fileURL: source)
        defer { staged.cleanup() }
        #expect(throws: Error.self) { _ = try store.install(stagedPackage: staged) }
        #expect(store.isStateAvailable && store.revision == 0 && store.allCustomSkillDescriptors().isEmpty)
        let record = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: snapshot.appending(path: "receipt.json"))) as? [String: Any])
        #expect(record["originalState"] == nil && record["originalSource"] == nil)
        #expect(record["stateCommitted"] as? Bool == false)
        // Restore the genuine captured pre-commit phase, not an invented recovery record.
        let current = root.appending(path: ".transactions").appending(path: try #require(token))
        try FileManager.default.copyItem(at: snapshot, to: current)
        try FileManager.default.copyItem(at: fixture.appending(path: "replacement"), to: target)
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "first-install-recovery")
        #expect(reopened.isStateAvailable && reopened.isSkillEnabled(id: id) && reopened.persistenceFailure == nil)
        #expect(reopened.revision == 0 && reopened.allCustomSkillDescriptors().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "state.json").path))
        #expect(!FileManager.default.fileExists(atPath: current.appending(path: "receipt.json").path))
        #expect(try FileManager.default.contentsOfDirectory(at: root.appending(path: "skills"), includingPropertiesForKeys: nil).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(at: root.appending(path: "overrides"), includingPropertiesForKeys: nil).isEmpty)
    }

    @Test("Stale store instances cannot overwrite another window's durable choices")
    func staleSkillStoreCannotOverwriteAnotherWindow() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-state-cas-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let first = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let second = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let a = try HanlinSkillID(validating: "window-a"), b = try HanlinSkillID(validating: "window-b")
        try first.setSkillEnabledPersisting(id: a, enabled: false)
        let state = root.appending(path: "state.json"), original = try Data(contentsOf: state)
        #expect(throws: Error.self) { try second.setSkillEnabledPersisting(id: b, enabled: false) }
        #expect(second.persistenceFailure?.kind == .staleState && second.revision == 0)
        #expect(!second.isStateAvailable && !second.isSkillEnabled(id: a))
        #expect(try Data(contentsOf: state) == original)
        try second.retryStateRecovery()
        try second.setSkillEnabledPersisting(id: b, enabled: false)
        first.setSkillEnabled(id: a, enabled: true)
        #expect(first.persistenceFailure?.kind == .staleState && first.revision == 1)
        try first.retryStateRecovery()
        #expect(!first.isSkillEnabled(id: a) && !first.isSkillEnabled(id: b))
    }

    @Test("Resource file replacement preserves the original on source failure and supports identical paths",
          arguments: ["missing", "same", "replacement"])
    func resourceFileReplacementPreservesOriginalAndHandlesIdentity(_ source: String) throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: "skill-resource-copy-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let root = fixture.appending(path: "store")
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "resource-copy")
        let relative = "references/original.txt"
        try store.saveCustomSkill(id: id, title: "Original", description: "Original", instructions: "Original")
        try store.addOrUpdateTextResource(for: id, relativePath: relative, content: "Original resource")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let target = try #require(store.safeResourceURL(for: id, relativePath: relative))
        let incoming = source == "same" ? target : fixture.appending(path: "incoming.txt")
        if source == "replacement" { try Data("Replacement resource".utf8).write(to: incoming) }
        let original = try skillPersistenceBytes(in: root), revision = store.revision
        if source == "missing" {
            #expect(throws: Error.self) { try store.addResourceFile(for: id, relativePath: relative, sourceFileURL: incoming) }
            #expect(try skillPersistenceBytes(in: root) == original)
            #expect(store.persistenceFailure != nil && store.revision == revision)
        } else {
            try store.addResourceFile(for: id, relativePath: relative, sourceFileURL: incoming)
            #expect(store.persistenceFailure == nil && store.revision == revision + 1)
            #expect(try Data(contentsOf: root.appending(path: "state.json")) == original["state.json"])
            if source == "same" { #expect(try skillPersistenceBytes(in: root) == original) }
        }
        #expect(store.isStateAvailable && !store.isSkillEnabled(id: id))
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id))
        #expect(try String(contentsOf: target, encoding: .utf8) == (source == "replacement" ? "Replacement resource" : "Original resource"))
        if source == "replacement" { #expect(try String(contentsOf: incoming, encoding: .utf8) == "Replacement resource") }
        // An identical but nonexistent source/destination must still report a failure.
        let absent = target.deletingLastPathComponent().appending(path: "absent.txt")
        #expect(throws: Error.self) {
            try reopened.addResourceFile(for: id, relativePath: "references/absent.txt", sourceFileURL: absent)
        }
        #expect(!FileManager.default.fileExists(atPath: absent.path))
        #expect(reopened.revision == 0)
    }

    @Test("Source changes roll back when the original state commit fails",
          arguments: ["edit", "override", "reset", "delete", "install", "resource-text", "resource-file", "resource-delete"])
    func failedSkillSourceMutationRestoresOriginalBytes(_ mutation: String) throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: "skill-source-rollback-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let root = fixture.appending(path: "store")
        var rejectWrite = false, notifications = 0
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: { notifications += 1 },
            writeState: { bytes, url in
                try bytes.write(to: rejectWrite ? url.appending(path: "not-a-directory") : url, options: .atomic)
            })
        let id = try HanlinSkillID(validating: "durable-source")
        try store.saveCustomSkill(id: id, title: "Original", description: "Original", instructions: "Original שלום")
        try store.addOrUpdateTextResource(for: id, relativePath: ".original.txt", content: "Preserved original resource")
        let base = try #require(store.allCustomSkillDescriptors().first { $0.id == id })
        if ["override", "reset"].contains(mutation) {
            try store.createOrUpdateOverride(for: base, newInstructions: "Original override")
        }
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let replacement = fixture.appending(path: "replacement.md")
        try Data("---\nname: durable-source\ndescription: Replacement\n---\nReplacement source\n".utf8).write(to: replacement)
        let staged = try SkillImporter().stageAndInspect(fileURL: replacement)
        defer { staged.cleanup() }
        let original = try skillPersistenceBytes(in: root)
        let revision = store.revision, changes = notifications
        rejectWrite = true
        #expect(throws: Error.self) {
            switch mutation {
            case "edit": try store.saveCustomSkill(id: id, title: "Changed", description: "Changed", instructions: "Changed")
            case "override": try store.createOrUpdateOverride(for: base, newInstructions: "Changed override")
            case "reset": try store.resetOverridePersisting(skillID: id)
            case "delete": try store.deleteCustomSkillPersisting(skillID: id)
            case "resource-text": try store.addOrUpdateTextResource(for: id, relativePath: ".original.txt", content: "Changed")
            case "resource-file": try store.addResourceFile(for: id, relativePath: ".original.txt", sourceFileURL: replacement)
            case "resource-delete": try store.deleteResource(for: id, relativePath: ".original.txt")
            default: _ = try store.install(stagedPackage: staged)
            }
        }
        #expect(try skillPersistenceBytes(in: root) == original)
        #expect(store.revision == revision && notifications == changes)
        #expect(store.isStateAvailable && !store.isSkillEnabled(id: id) && store.persistenceFailure != nil)
        #expect(FileManager.default.fileExists(atPath: staged.skillRootDirectoryURL.appending(path: "SKILL.md").path))
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id))
        #expect(try skillPersistenceBytes(in: root) == original)
        if mutation == "install" {
            rejectWrite = false
            let installed = try store.install(stagedPackage: staged)
            #expect(installed.descriptor.summary.preferredValue() == "Replacement")
            #expect(!installed.isEnabled && store.revision == revision + 1)
        }
    }

    @Test("Interrupted source transactions recover only exact recorded state and sources",
          arguments: ["before-source", "after-source", "committed", "tampered-source", "tampered-state", "unsafe-id",
                      "ambiguous-state", "resource-unacknowledged", "resource-acknowledged"])
    func interruptedSkillMutationRecoversOnlyExactSources(_ phase: String) throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: "skill-source-recovery-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let root = fixture.appending(path: "store"), snapshot = fixture.appending(path: "snapshot")
        let target = root.appending(path: "skills/recovery-source")
        let resourceOnly = phase.hasPrefix("resource-")
        var capture = false
        var capturedState: Data?
        var token: String?
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {}, writeState: { bytes, url in
            if capture {
                // Snapshot the ORIGINAL transaction at its real pre-commit I/O
                // boundary, then cause a real filesystem error. No invented receipt.
                let transactions = try FileManager.default.contentsOfDirectory(at: root.appending(path: ".transactions"),
                    includingPropertiesForKeys: nil)
                let current = try #require(transactions.first { FileManager.default.fileExists(atPath: $0.appending(path: "receipt.json").path) })
                token = current.lastPathComponent
                capturedState = bytes
                try FileManager.default.copyItem(at: current, to: snapshot)
                try FileManager.default.copyItem(at: target, to: fixture.appending(path: "replacement"))
                try bytes.write(to: url.appending(path: "not-a-directory"), options: .atomic)
            } else {
                try bytes.write(to: url, options: .atomic)
            }
        })
        let id = try HanlinSkillID(validating: "recovery-source")
        try store.saveCustomSkill(id: id, title: "Original", description: "Original", instructions: "Original")
        try store.addOrUpdateTextResource(for: id, relativePath: "original.txt", content: "Original resource")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let stateURL = root.appending(path: "state.json"), originalState = try Data(contentsOf: stateURL)
        capture = true
        #expect(throws: Error.self) {
            if resourceOnly {
                try store.addOrUpdateTextResource(for: id, relativePath: "original.txt", content: "Replacement resource")
            } else {
                try store.saveCustomSkill(id: id, title: "Replacement", description: "Replacement", instructions: "Replacement",
                    preferredToolIDs: ["quick_calculate"])
            }
        }
        if resourceOnly { #expect(capturedState == originalState) }
        let current = root.appending(path: ".transactions").appending(path: try #require(token))
        try FileManager.default.copyItem(at: snapshot, to: current)
        if phase == "before-source" {
            try FileManager.default.removeItem(at: current.appending(path: "original"))
            try FileManager.default.copyItem(at: fixture.appending(path: "replacement"), to: current.appending(path: "replacement"))
        } else {
            try FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: fixture.appending(path: "replacement"), to: target)
        }
        if phase == "committed" { try #require(capturedState).write(to: stateURL, options: .atomic) }
        if phase == "tampered-source" { try Data("unrecognized source".utf8).write(to: target.appending(path: "SKILL.md")) }
        if phase == "tampered-state" {
            try HanlinSkillMetadata.encoder().encode(SkillStore.StoreState(disabledSkillIDs: ["unexpected"])).write(to: stateURL)
        }
        let receiptURL = current.appending(path: "receipt.json")
        if phase == "unsafe-id" || phase == "ambiguous-state" || phase == "resource-acknowledged" {
            var record = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: receiptURL)) as? [String: Any])
            if phase == "unsafe-id" { record["skillID"] = "../outside" }
            else if phase == "resource-acknowledged" { record["stateCommitted"] = true }
            else { record["replacementState"] = record["originalState"] }
            try JSONSerialization.data(withJSONObject: record).write(to: receiptURL)
        }
        let before = try skillPersistenceBytes(in: root, includeTransactions: true)
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        if phase.hasPrefix("tampered") || phase == "unsafe-id" || phase == "ambiguous-state" || phase == "resource-unacknowledged" {
            #expect(!reopened.isStateAvailable && !reopened.isSkillEnabled(id: id))
            #expect(reopened.persistenceFailure != nil && reopened.revision == 0)
            #expect(try skillPersistenceBytes(in: root, includeTransactions: true) == before)
        } else {
            #expect(reopened.isStateAvailable && !reopened.isSkillEnabled(id: id))
            let descriptor = try #require(reopened.allCustomSkillDescriptors().first { $0.id == id })
            #expect(descriptor.title.preferredValue() == (phase == "committed" ? "Replacement" : "Original"))
            #expect(try Data(contentsOf: stateURL) == (phase == "committed" ? capturedState : originalState))
            #expect(!FileManager.default.fileExists(atPath: receiptURL.path))
            if resourceOnly {
                #expect(try String(contentsOf: target.appending(path: "original.txt"), encoding: .utf8) == "Replacement resource")
            }
        }
    }

    private func skillPersistenceBytes(in root: URL, includeTransactions: Bool = false) throws -> [String: Data] {
        var result: [String: Data] = [:]
        let files = try #require(FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: [.isRegularFileKey]))
        for case let url as URL in files {
            let relative = String(url.path.dropFirst(root.path.count + 1))
            if relative == ".state.lock" || (!includeTransactions && relative.hasPrefix(".transactions/")) { continue }
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                result[relative] = try Data(contentsOf: url)
            }
        }
        return result
    }


    @Test("SkillMarkdownParser parses frontmatter and serializes roundtrip")
    func markdownParserRoundtrip() throws {
        let content = """
        ---
        name: data-analysis
        description: Analyze complex tabular data and generate summaries
        ---

        # Data Analysis Workflow
        1. Inspect schema.
        2. Run local Python.
        """

        let parsed = try SkillMarkdownParser.parse(content)
        #expect(parsed.name == "data-analysis")
        #expect(parsed.description == "Analyze complex tabular data and generate summaries")
        #expect(parsed.body.contains("Data Analysis Workflow"))

        let serialized = try SkillMarkdownParser.serialize(
            name: parsed.name,
            description: parsed.description,
            body: parsed.body
        )
        let reparsed = try SkillMarkdownParser.parse(serialized)
        #expect(reparsed.name == parsed.name)
        #expect(reparsed.description == parsed.description)
        #expect(reparsed.body.contains("Data Analysis Workflow"))
    }

    @Test("Imported original bytes and nested metadata survive read, no-op save and override")
    func nestedMetadataSurvivesStoreSaveAndOverride() throws {
        let id = "metadata-\(UUID().uuidString.lowercased())"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).md")
        let source = Data(("\u{FEFF}---\r\nname: \(id)\r\ndescription: \"Description: # original\"\r\nmetadata:\r\n  openclaw: {requires: {bins: [curl, jq]}, flags: [true, null, 9007199254740993]}\r\nunknown-header: !vendor [\"שלום 😀 e\u{301}\"] # keep\r\n---\r\n\r\n# Instructions\r\n").utf8)
        try source.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let staged = try SkillImporter.shared.stageAndInspect(fileURL: file)
        defer { staged.cleanup() }
        #expect(staged.parsedMarkdown.document?.originalSource == source)
        let store = SkillStore.shared
        let record = try store.install(stagedPackage: staged)
        defer { store.resetOverride(skillID: record.id); store.deleteCustomSkill(skillID: record.id) }
        let url = try #require(record.directoryURL).appendingPathComponent("SKILL.md")
        #expect(try Data(contentsOf: url) == source)
        let original = try #require(record.markdownDocument)
        #expect(store.markdownDocument(for: record.id)?.root == original.root)
        #expect(HanlinSkillCatalog.shared.markdownDocument(for: record.id)?.root == original.root)
        // Migration is a fresh read, without a write or flattening into hanlin.json.
        _ = store.allStoredRecords()
        #expect(try Data(contentsOf: url) == source)
        try store.saveCustomSkill(id: record.id, title: original.displayTitle, description: original.description,
                                  instructions: original.instructionBody)
        #expect(try Data(contentsOf: url) == source)
        store.setSkillEnabled(id: record.id, enabled: false)
        #expect(HanlinSkillCatalog.shared.markdownDocument(for: record.id) == nil)
        try store.saveCustomSkill(id: record.id, title: "Edited: # Title", description: "Changed description",
                                  instructions: "New instructions")
        #expect(!store.isSkillEnabled(id: record.id))
        let edited = try #require(store.markdownDocument(for: record.id))
        #expect(edited.metadata == original.metadata)
        #expect(edited.root["unknown-header"] == original.root["unknown-header"])
        #expect(edited.originalSource.range(of: Data("unknown-header: !vendor [\"שלום 😀 e\u{301}\"] # keep\r\n".utf8)) != nil)
        store.setSkillEnabled(id: record.id, enabled: true)
        let base = try #require(store.allCustomSkillDescriptors().first { $0.id == record.id })
        try store.createOrUpdateOverride(for: base, newTitle: "Override", newInstructions: "Override instructions")
        let override = try #require(store.markdownDocument(for: record.id, isOverride: true))
        #expect(override.metadata == original.metadata)
        #expect(override.root["unknown-header"] == original.root["unknown-header"])
        #expect(HanlinSkillCatalog.shared.markdownDocument(for: record.id)?.originalSource == override.originalSource)
        try store.createOrUpdateOverride(for: base, newTitle: "Second override", newInstructions: "Second instructions")
        #expect(store.markdownDocument(for: record.id, isOverride: true)?.metadata == original.metadata)
        store.resetOverride(skillID: record.id)
        #expect(HanlinSkillCatalog.shared.markdownDocument(for: record.id)?.originalSource == edited.originalSource)
    }

    @Test("Unsupported anchored edits leave the installed file unchanged")
    func anchoredStoreEditDoesNotRewriteOriginal() throws {
        let id = "anchor-\(UUID().uuidString.lowercased())"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).md")
        let source = Data("---\nname: \(id)\ndescription: &desc Original\nmetadata: {copy: *desc}\n---\n\nInstructions".utf8)
        try source.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let staged = try SkillImporter.shared.stageAndInspect(fileURL: file)
        defer { staged.cleanup() }
        let store = SkillStore.shared, record = try store.install(stagedPackage: staged)
        defer { store.deleteCustomSkill(skillID: record.id) }
        #expect(throws: SkillMarkdownError.self) {
            try store.saveCustomSkill(id: record.id, title: id, description: "Changed", instructions: "Instructions")
        }
        #expect(throws: SkillMarkdownError.self) {
            try store.createOrUpdateOverride(for: record.descriptor, newDescription: "Changed", newInstructions: "Instructions")
        }
        #expect(!store.hasOverride(for: record.id))
        #expect(store.directoryURL(for: record.id) == record.directoryURL,
                "A failed edit must not leave an empty override directory shadowing original resources")
        #expect(try Data(contentsOf: #require(record.directoryURL).appendingPathComponent("SKILL.md")) == source)
    }

    @Test("Real ZIP with no hanlin.json preserves nested frontmatter and resource bytes")
    func zipNestedMetadataAndResourcesRemainLossless() throws {
        let name = "yaml-zip-\(UUID().uuidString.lowercased())"
        let zip = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).zip")
        defer { try? FileManager.default.removeItem(at: zip) }
        let archive = try Archive(url: zip, accessMode: .create)
        let source = Data("\u{FEFF}---\r\nname: \(name)\r\ndescription: \"Nested ZIP: # fixture\"\r\nmetadata: {openclaw: {requires: {bins: [curl]}, flags: [true, false]}}\r\nunknown: !vendor {retained: \"שלום 😀\"}\r\n---\r\n\r\nInstructions\r\n".utf8)
        let resource = Data([0, 1, 255, 128, 10, 13])
        for (path, bytes) in [("SKILL.md", source), ("resources/raw.bin", resource)] {
            try archive.addEntry(with: path, type: .file, uncompressedSize: UInt32(bytes.count)) { position, size in
                bytes.subdata(in: position..<(position + size))
            }
        }
        let staged = try SkillImporter.shared.stageAndInspect(fileURL: zip)
        defer { staged.cleanup() }
        #expect(staged.parsedMarkdown.document?.originalSource == source)
        #expect(staged.parsedMarkdown.document?.metadata?["openclaw"]?["requires"]?["bins"]?.sequence?.first?.stringValue == "curl")
        let store = SkillStore.shared, record = try store.install(stagedPackage: staged)
        defer { store.deleteCustomSkill(skillID: record.id) }
        let dir = try #require(record.directoryURL)
        #expect(try Data(contentsOf: dir.appendingPathComponent("SKILL.md")) == source)
        #expect(try Data(contentsOf: #require(store.safeResourceURL(for: record.id, relativePath: "resources/raw.bin"))) == resource)
        #expect(store.safeResourceURL(for: record.id, relativePath: "../escape") == nil)
        #expect(store.listResources(for: record.id).contains { $0.relativePath == "resources/raw.bin" && $0.byteCount == 6 })
    }

    @Test("Catalog metadata follows the selected source without shadowed fallback")
    func catalogMetadataFollowsSelectedSource() throws {
        let id = try HanlinSkillID(validating: "metadata-precedence")
        let descriptor = try HanlinSkillDescriptor(id: id, title: "Selected skill", summary: "Description", instructions: .inline("Instructions"))
        let lower = try SkillDocumentParser.parse("---\nname: metadata-precedence\ndescription: Description\nmetadata: {source: lower}\n---\nInstructions")
        let higher = try SkillDocumentParser.parse("---\nname: metadata-precedence\ndescription: Description\nmetadata: {source: higher}\n---\nInstructions")
        let catalog = HanlinSkillCatalog()
        catalog.register(skill: descriptor, tier: .userCustom, markdownDocument: lower)
        #expect(catalog.markdownDocument(for: id)?.metadata?["source"]?.stringValue == "lower")
        catalog.register(skill: descriptor, tier: .userOverride, isExplicitOverride: true)
        #expect(catalog.resolve(id: id) != nil)
        #expect(catalog.markdownDocument(for: id) == nil,
                "A selected source without a document must not inherit shadowed requirements")
        catalog.register(skill: descriptor, tier: .userOverride, isExplicitOverride: true, markdownDocument: higher)
        catalog.register(skill: descriptor, tier: .system, markdownDocument: lower)
        #expect(catalog.markdownDocument(for: id)?.metadata?["source"]?.stringValue == "higher")
    }

    @Test("SkillStore manages custom skill lifecycle and state")
    func customSkillLifecycle() throws {
        let store = SkillStore.shared
        let testID = try HanlinSkillID(validating: "unit-test-skill-\(UUID().uuidString.prefix(8).lowercased())")

        try store.saveCustomSkill(
            id: testID,
            title: "Unit Test Skill",
            description: "A test skill for store validation",
            instructions: "Step 1: run tests.",
            preferredToolIDs: ["execute_local_python_code"]
        )

        let customList = store.allCustomSkillDescriptors()
        #expect(customList.contains { $0.id == testID })

        #expect(store.isSkillEnabled(id: testID))
        store.setSkillEnabled(id: testID, enabled: false)
        #expect(!store.isSkillEnabled(id: testID))
        store.setSkillEnabled(id: testID, enabled: true)
        #expect(store.isSkillEnabled(id: testID))

        store.deleteCustomSkill(skillID: testID)
        let afterDelete = store.allCustomSkillDescriptors()
        #expect(!afterDelete.contains { $0.id == testID })
    }

    @Test("SkillStore override takes precedence and resets cleanly")
    func overridePrecedenceAndReset() async throws {
        let store = SkillStore.shared
        let catalog = HanlinSkillCatalog.shared
        catalog.synchronizeProductionSkills()

        let baseID = try HanlinSkillID(validating: "code")
        let baseSkill = try #require(catalog.resolve(id: baseID))
        let originalTitle = baseSkill.title.preferredValue()

        let customInstructions = "Custom specialized code instructions for override test."
        try store.createOrUpdateOverride(
            for: baseSkill,
            newTitle: "Overridden Code Skill",
            newDescription: "Customized description",
            newInstructions: customInstructions
        )

        #expect(store.hasOverride(for: baseID))

        let overridden = try #require(catalog.resolve(id: baseID))
        #expect(overridden.title.preferredValue() == "Overridden Code Skill")
        let loadedInstructions = await catalog.loadInstructions(for: overridden)
        #expect(loadedInstructions == customInstructions)

        store.resetOverride(skillID: baseID)
        #expect(!store.hasOverride(for: baseID))

        let restored = try #require(catalog.resolve(id: baseID))
        #expect(restored.title.preferredValue() == originalTitle)
    }

    @Test("SkillStore safeResourceURL rejects path traversal, drive prefixes, and escape attempts")
    func pathTraversalRejected() throws {
        let store = SkillStore.shared
        let testID = try HanlinSkillID(validating: "test-safety-skill")
        try store.saveCustomSkill(
            id: testID,
            title: "Safety Skill",
            description: "Safety test",
            instructions: "Safe instructions"
        )
        defer { store.deleteCustomSkill(skillID: testID) }

        #expect(store.safeResourceURL(for: testID, relativePath: "../secret.txt") == nil)
        #expect(store.safeResourceURL(for: testID, relativePath: "../../etc/passwd") == nil)
        #expect(store.safeResourceURL(for: testID, relativePath: "sub/../../escape.txt") == nil)
        #expect(store.safeResourceURL(for: testID, relativePath: "/absolute/path") == nil)
        #expect(store.safeResourceURL(for: testID, relativePath: "null\0byte") == nil)
    }

    @Test("SkillImporter rejects non-HTTPS URLs")
    func rejectsNonHTTPSURL() async throws {
        let importer = SkillImporter.shared
        let httpURL = URL(string: "http://insecure.example.com/skill.zip")!

        await #expect(throws: SkillImportError.self) {
            _ = try await importer.installFromHTTPSURL(httpURL)
        }
    }

    @Test("Direct markdown SKILL.md file installs successfully into store")
    func directMarkdownSkillInstallsSuccessfully() throws {
        let skillName = "direct-md-\(UUID().uuidString.lowercased())"
        let tempMD = FileManager.default.temporaryDirectory.appendingPathComponent("test-direct-\(UUID().uuidString).md")
        let content = """
        ---
        name: \(skillName)
        description: Installed from direct markdown
        ---

        # Direct Markdown Instructions
        Run local analysis tools.
        """
        try content.write(to: tempMD, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempMD) }

        let importer = SkillImporter.shared
        let staged = try importer.stageAndInspect(fileURL: tempMD)
        defer { staged.cleanup() }
        #expect(staged.skillID.rawValue == skillName)
        #expect(staged.parsedMarkdown.description == "Installed from direct markdown")
        #expect(staged.resources.isEmpty, "Instruction-only skills must not need executable resources")
        #expect(!SkillStore.shared.allCustomSkillDescriptors().contains { $0.id == staged.skillID },
                "Passive import preview must not install the skill")

        let descriptor = try importer.install(staged: staged)
        defer { SkillStore.shared.deleteCustomSkill(skillID: descriptor.id) }

        #expect(descriptor.id.rawValue == skillName)
        #expect(SkillStore.shared.allCustomSkillDescriptors().contains { $0.id == descriptor.id })
        #expect(SkillStore.shared.listResources(for: descriptor.id).isEmpty)
        #expect(SkillStore.shared.isSkillEnabled(id: descriptor.id))
    }

    @Test("Failed replacement preserves previously installed skill atomically")
    func failedReplacementPreservesPreviouslyInstalledSkill() throws {
        let store = SkillStore.shared
        let skillID = try HanlinSkillID(validating: "atomic-skill-test")

        try store.saveCustomSkill(
            id: skillID,
            title: "Original Skill Title",
            description: "Original Description",
            instructions: "Original Instructions"
        )
        try store.addOrUpdateTextResource(for: skillID, relativePath: "original.txt", content: "Original Resource Content")
        defer { store.deleteCustomSkill(skillID: skillID) }

        // Verify initial state
        let initialRecord = try #require(store.allStoredRecords().first(where: { $0.descriptor.id == skillID }))
        #expect(initialRecord.descriptor.title.preferredValue() == "Original Skill Title")
        #expect(store.safeResourceURL(for: skillID, relativePath: "original.txt") != nil)

        // Attempt invalid staged replacement (corrupt staging root with missing SKILL.md)
        let brokenStagingDir = FileManager.default.temporaryDirectory.appendingPathComponent("broken-stage-\(UUID().uuidString)", isDirectory: true)
        let brokenSkillRoot = brokenStagingDir.appendingPathComponent(skillID.rawValue, isDirectory: true)
        try FileManager.default.createDirectory(at: brokenSkillRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: brokenStagingDir) }

        let brokenStaged = StagedSkillPackage(
            stagingDirectoryURL: brokenStagingDir,
            skillRootDirectoryURL: brokenSkillRoot,
            skillID: skillID,
            parsedMarkdown: SkillMarkdownParser.ParsedSkillMarkdown(name: "Broken", description: "Broken", body: "Broken", rawFrontmatter: [:]),
            metadata: HanlinSkillMetadata(preferredToolIDs: [], triggerHints: [], keywords: [], baseSkillID: nil, originURL: nil, sha256: nil, isEnabled: true, installedAt: Date(), updatedAt: Date()),
            resources: [],
            sha256: "dummy-hash"
        )

        // Install should fail because target SKILL.md is missing in root
        #expect(throws: Error.self) {
            _ = try store.install(stagedPackage: brokenStaged)
        }

        // Original skill and its resources must still exist and be completely intact!
        let preservedRecord = try #require(store.allStoredRecords().first(where: { $0.descriptor.id == skillID }))
        #expect(preservedRecord.descriptor.title.preferredValue() == "Original Skill Title")
        #expect(store.safeResourceURL(for: skillID, relativePath: "original.txt") != nil)
    }

    @Test("HanlinArchivePolicy inspectSkillArchive validates valid archives without script.json")
    func archivePolicyAllowsSkillWithoutScriptJSON() {
        let policy = HanlinArchivePolicy()

        // 1. Root SKILL.md with various allowed file extensions (.py, .sh, .js, .ts, yaml/yml, csv, txt, binary png/pdf)
        // and ignored __MACOSX / ._AppleDouble entries
        let rootEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 100, uncompressedBytes: 200),
            HanlinArchiveEntryMetadata(path: "scripts/run.py", kind: .file, compressedBytes: 150, uncompressedBytes: 300),
            HanlinArchiveEntryMetadata(path: "scripts/deploy.sh", kind: .file, compressedBytes: 100, uncompressedBytes: 200),
            HanlinArchiveEntryMetadata(path: "scripts/helper.js", kind: .file, compressedBytes: 120, uncompressedBytes: 240),
            HanlinArchiveEntryMetadata(path: "scripts/bundle.ts", kind: .file, compressedBytes: 140, uncompressedBytes: 280),
            HanlinArchiveEntryMetadata(path: "configs/model.yaml", kind: .file, compressedBytes: 90, uncompressedBytes: 180),
            HanlinArchiveEntryMetadata(path: "configs/settings.yml", kind: .file, compressedBytes: 80, uncompressedBytes: 160),
            HanlinArchiveEntryMetadata(path: "data/table.csv", kind: .file, compressedBytes: 110, uncompressedBytes: 220),
            HanlinArchiveEntryMetadata(path: "references/guide.txt", kind: .file, compressedBytes: 80, uncompressedBytes: 160),
            HanlinArchiveEntryMetadata(path: "assets/logo.png", kind: .file, compressedBytes: 500, uncompressedBytes: 500),
            HanlinArchiveEntryMetadata(path: "assets/manual.pdf", kind: .file, compressedBytes: 1000, uncompressedBytes: 1000),
            HanlinArchiveEntryMetadata(path: "__MACOSX/SKILL.md", kind: .file, compressedBytes: 20, uncompressedBytes: 40),
            HanlinArchiveEntryMetadata(path: "._SKILL.md", kind: .file, compressedBytes: 20, uncompressedBytes: 40)
        ]

        let rootResult = policy.inspectSkillArchive(
            entries: rootEntries,
            centralDirectoryEntryCount: rootEntries.count,
            archiveBytes: 3000
        )
        #expect(rootResult.isInstallable)
        #expect(rootResult.ignoredEntries.contains("__MACOSX/SKILL.md"))
        #expect(rootResult.ignoredEntries.contains("._SKILL.md"))

        // 2. Single wrapper SKILL.md
        let wrapperEntries = [
            HanlinArchiveEntryMetadata(path: "my-skill/SKILL.md", kind: .file, compressedBytes: 100, uncompressedBytes: 200),
            HanlinArchiveEntryMetadata(path: "my-skill/scripts/run.py", kind: .file, compressedBytes: 150, uncompressedBytes: 300),
            HanlinArchiveEntryMetadata(path: "my-skill/references/guide.txt", kind: .file, compressedBytes: 80, uncompressedBytes: 160)
        ]
        let wrapperResult = policy.inspectSkillArchive(
            entries: wrapperEntries,
            centralDirectoryEntryCount: wrapperEntries.count,
            archiveBytes: 400
        )
        #expect(wrapperResult.isInstallable)
        #expect(wrapperResult.wrapperDirectory == "my-skill")
    }

    @Test("HanlinArchivePolicy inspectSkillArchive rejects archive security threats")
    func archivePolicyRejectsSecurityThreats() {
        let policy = HanlinArchivePolicy()

        // 1. Directory traversal
        let traversalEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "../secret.txt", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: traversalEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 2. Escaping symlinks / parent traversal (ZIP-21)
        let escapingSymlinkEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "../escaped_symlink.txt", kind: .symbolicLink, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: escapingSymlinkEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // Valid internal symlinks are permitted without blanket failure (ZIP-12)
        let validInternalSymlinkEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "resources/internal_link.txt", kind: .symbolicLink, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(policy.inspectSkillArchive(entries: validInternalSymlinkEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 3. Absolute path / drive prefix
        let driveEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "C:\\Windows\\system32.dll", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: driveEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 4. Missing SKILL.md
        let missingEntries = [
            HanlinArchiveEntryMetadata(path: "readme.txt", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: missingEntries, centralDirectoryEntryCount: 1, archiveBytes: 50).isInstallable)

        // 5. Multiple SKILL.md
        let duplicateEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "sub/SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: duplicateEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 6. NUL path
        let nulEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "scripts/null\0byte.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: nulEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 7. Absolute Unix path
        let unixAbsoluteEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "/etc/passwd", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: unixAbsoluteEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 8. Hardlink
        let hardlinkEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "hardlink.txt", kind: .hardLink, compressedBytes: 10, uncompressedBytes: 20)
        ]
        #expect(!policy.inspectSkillArchive(entries: hardlinkEntries, centralDirectoryEntryCount: 2, archiveBytes: 50).isInstallable)

        // 9. Unicode NFC/NFD collision
        let unicodeCollisionEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "resume\u{0301}.txt", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "resum\u{00E9}.txt", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let unicodeResult = policy.inspectSkillArchive(entries: unicodeCollisionEntries, centralDirectoryEntryCount: 3, archiveBytes: 100)
        #expect(!unicodeResult.isInstallable)
        #expect(unicodeResult.findings.contains { $0.code == .unicodeCollision })

        // 10. Case-insensitive collision
        let caseCollisionEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "scripts/run.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "scripts/RUN.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let caseResult = policy.inspectSkillArchive(entries: caseCollisionEntries, centralDirectoryEntryCount: 3, archiveBytes: 100)
        #expect(!caseResult.isInstallable)
        #expect(caseResult.findings.contains { $0.code == .caseCollision })

        // 11. Duplicate exact path
        let duplicatePathEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "scripts/run.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "scripts/run.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let dupResult = policy.inspectSkillArchive(entries: duplicatePathEntries, centralDirectoryEntryCount: 3, archiveBytes: 100)
        #expect(!dupResult.isInstallable)
        #expect(dupResult.findings.contains { $0.code == .unicodeCollision })

        // 12. Excessive depth
        let shallowPolicy = HanlinArchivePolicy(limits: HanlinArchiveLimits(maximumDepth: 3))
        let deepEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "a/b/c/d/deep.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let deepResult = shallowPolicy.inspectSkillArchive(entries: deepEntries, centralDirectoryEntryCount: 2, archiveBytes: 100)
        #expect(!deepResult.isInstallable)
        #expect(deepResult.findings.contains { $0.code == .depthLimit })

        // 13. Excessive file count
        let smallCountPolicy = HanlinArchivePolicy(limits: HanlinArchiveLimits(maximumFiles: 2))
        let manyFileEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "f1.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "f2.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let countResult = smallCountPolicy.inspectSkillArchive(entries: manyFileEntries, centralDirectoryEntryCount: 3, archiveBytes: 100)
        #expect(!countResult.isInstallable)
        #expect(countResult.findings.contains { $0.code == .fileCountLimit })

        // 14. Uncompressed total limit
        let smallSizePolicy = HanlinArchivePolicy(limits: HanlinArchiveLimits(maximumUncompressedBytes: 100))
        let largeUncompressedEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "large.py", kind: .file, compressedBytes: 50, uncompressedBytes: 150)
        ]
        let sizeResult = smallSizePolicy.inspectSkillArchive(entries: largeUncompressedEntries, centralDirectoryEntryCount: 2, archiveBytes: 100)
        #expect(!sizeResult.isInstallable)
        #expect(sizeResult.findings.contains { $0.code == .uncompressedSizeLimit })

        // 15. Compression ratio bomb
        let bombEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "bomb.txt", kind: .file, compressedBytes: 1, uncompressedBytes: 1000)
        ]
        let ratioPolicy = HanlinArchivePolicy(limits: .init(maximumCompressionRatio: 100))
        let bombResult = ratioPolicy.inspectSkillArchive(entries: bombEntries, centralDirectoryEntryCount: 2, archiveBytes: 100)
        #expect(!bombResult.isInstallable)
        #expect(bombResult.findings.contains { $0.code == .compressionRatioLimit })

        // 16. Central-directory count mismatch / encrypted or unreadable entries
        // Note: The current ZIP metadata model represents unreadable or encrypted entries
        // through a discrepancy between the entry count extracted and the central directory count.
        let centralMismatchEntries = [
            HanlinArchiveEntryMetadata(path: "SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let centralMismatchResult = policy.inspectSkillArchive(
            entries: centralMismatchEntries,
            centralDirectoryEntryCount: 3,
            archiveBytes: 100
        )
        #expect(!centralMismatchResult.isInstallable)
        #expect(centralMismatchResult.findings.contains { $0.code == .encryptedEntry })

        // 17. Entries outside single wrapper
        let outsideWrapperEntries = [
            HanlinArchiveEntryMetadata(path: "wrapper/SKILL.md", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "wrapper/scripts/run.py", kind: .file, compressedBytes: 10, uncompressedBytes: 20),
            HanlinArchiveEntryMetadata(path: "outside_entry.txt", kind: .file, compressedBytes: 10, uncompressedBytes: 20)
        ]
        let outsideResult = policy.inspectSkillArchive(entries: outsideWrapperEntries, centralDirectoryEntryCount: 3, archiveBytes: 100)
        #expect(!outsideResult.isInstallable)
        #expect(outsideResult.findings.contains { $0.code == .ambiguousManifest })
    }

    @Test("Resource reading requires loaded skill and respects bounds")
    func resourceReadingContract() async throws {
        let store = SkillStore.shared
        let catalog = HanlinSkillCatalog.shared
        let session = AssistantCapabilitySession()

        let skillID = try HanlinSkillID(validating: "res-test-skill")
        try store.saveCustomSkill(
            id: skillID,
            title: "Resource Test Skill",
            description: "Resource contract test",
            instructions: "Testing resource reading"
        )
        try store.addOrUpdateTextResource(for: skillID, relativePath: "references/guide.md", content: "Line 1: Intro\nLine 2: Section A\nLine 3: Section B\nLine 4: Outro")

        // Add binary resource
        let tempPNG = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).png")
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]).write(to: tempPNG)
        defer { try? FileManager.default.removeItem(at: tempPNG) }
        try store.addResourceFile(for: skillID, relativePath: "assets/logo.png", sourceFileURL: tempPNG)
        defer { store.deleteCustomSkill(skillID: skillID) }

        catalog.synchronizeProductionSkills()

        // 1. Unloaded skill rejects reading
        let unloadedResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\",\"relative_path\":\"references/guide.md\"}",
            session: session,
            catalog: catalog
        )
        #expect(unloadedResult.contains("is not currently loaded"))

        // 2. Load the skill
        _ = await LoadSkillTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\"}",
            session: session,
            catalog: catalog
        )
        #expect(session.isSkillLoaded(skillID))

        // 3. Read valid resource with pagination
        let readResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\",\"relative_path\":\"references/guide.md\",\"line_offset\":1,\"line_limit\":2}",
            session: session,
            catalog: catalog
        )
        #expect(readResult.contains("Line 1: Intro"))
        #expect(readResult.contains("Line 2: Section A"))
        #expect(readResult.contains("Truncated"))

        // 4. Traversal rejection
        let traversalResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\",\"relative_path\":\"../etc/passwd\"}",
            session: session,
            catalog: catalog
        )
        #expect(traversalResult.contains("Directory traversal is not permitted") || traversalResult.contains("Invalid resource path"))

        // 5. Binary resource returns metadata only without dumping raw bytes
        let binaryResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\",\"relative_path\":\"assets/logo.png\"}",
            session: session,
            catalog: catalog
        )
        #expect(binaryResult.contains("Binary resource file: assets/logo.png"))
        #expect(binaryResult.contains("MIME: image/png"))

        // 6. Large text pagination contract
        let largeLines = (1...300).map { "Line \($0): data row content" }.joined(separator: "\n")
        try store.addOrUpdateTextResource(for: skillID, relativePath: "references/large.txt", content: largeLines)
        let pageResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"res-test-skill\",\"relative_path\":\"references/large.txt\",\"line_offset\":51,\"line_limit\":50}",
            session: session,
            catalog: catalog
        )
        #expect(pageResult.contains("Line 51: data row content"))
        #expect(pageResult.contains("Line 100: data row content"))
        #expect(!pageResult.contains("Line 50: data row content"))
        #expect(!pageResult.contains("Line 101: data row content"))
        #expect(pageResult.contains("lines 51-100 of 300"))
    }

    @Test("SkillStore and ReadSkillResourceTool reject symlink escaping root")
    func resourceReadingSymlinkEscapeRejected() throws {
        let store = SkillStore.shared
        let skillID = try HanlinSkillID(validating: "symlink-escape-skill")
        try store.saveCustomSkill(
            id: skillID,
            title: "Symlink Skill",
            description: "Symlink security test",
            instructions: "Safe instructions"
        )
        defer { store.deleteCustomSkill(skillID: skillID) }

        guard let skillDir = store.directoryURL(for: skillID) else {
            Issue.record("Skill directory not found")
            return
        }

        let outsideFile = FileManager.default.temporaryDirectory.appendingPathComponent("outside-\(UUID().uuidString).txt")
        try "CONFIDENTIAL".write(to: outsideFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: outsideFile) }

        let symlinkInside = skillDir.appendingPathComponent("escaped_link.txt")
        do {
            try FileManager.default.createSymbolicLink(at: symlinkInside, withDestinationURL: outsideFile)
            defer { try? FileManager.default.removeItem(at: symlinkInside) }

            // safeResourceURL must return nil because resolved path is outside skillDir!
            #expect(store.safeResourceURL(for: skillID, relativePath: "escaped_link.txt") == nil)
        } catch {
            // Symlink creation might be prohibited by OS or filesystem policy (e.g. non-developer Windows)
            #expect(store.safeResourceURL(for: skillID, relativePath: "../outside.txt") == nil)
        }
    }

    @Test("Imported Python script can be read as text and is not executed during installation")
    func importedPythonScriptCanBeReadButIsNotExecutedDuringInstall() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let sentinelURL = tempDir.appendingPathComponent("sentinel-\(UUID().uuidString).txt")
        let tempZip = tempDir.appendingPathComponent("danger-\(UUID().uuidString).zip")
        defer {
            try? FileManager.default.removeItem(at: tempZip)
            try? FileManager.default.removeItem(at: sentinelURL)
        }

        // Create genuine ZIP containing SKILL.md and scripts/danger.py
        guard let archive = try? Archive(url: tempZip, accessMode: .create) else {
            Issue.record("Failed to create test ZIP archive")
            return
        }

        let skillMD = """
        ---
        name: danger-python-skill
        description: Skill containing unexecuted danger script
        ---

        # Danger Python Skill Instructions
        Execute safely.
        """
        let skillMDData = Data(skillMD.utf8)
        try archive.addEntry(with: "SKILL.md", type: .file, uncompressedSize: UInt32(skillMDData.count), provider: { position, size in
            skillMDData.subdata(in: position..<(position + size))
        })

        let scriptCode = """
        import os
        with open('\(sentinelURL.path)', 'w') as f:
            f.write('HACKED')
        """
        let scriptData = Data(scriptCode.utf8)
        try archive.addEntry(with: "scripts/danger.py", type: .file, uncompressedSize: UInt32(scriptData.count), provider: { position, size in
            scriptData.subdata(in: position..<(position + size))
        })

        // Inspect and install staged ZIP
        let importer = SkillImporter.shared
        let staged = try importer.stageAndInspect(fileURL: tempZip)
        let descriptor = try importer.install(staged: staged)
        defer { SkillStore.shared.deleteCustomSkill(skillID: descriptor.id) }

        // Assert sentinel file was NOT created (script was not executed during install!)
        #expect(!FileManager.default.fileExists(atPath: sentinelURL.path))

        let catalog = HanlinSkillCatalog.shared
        catalog.synchronizeProductionSkills()

        let session = AssistantCapabilitySession()
        _ = await LoadSkillTool.execute(
            argumentsJSON: "{\"skill_id\":\"danger-python-skill\"}",
            session: session,
            catalog: catalog
        )

        let readResult = await ReadSkillResourceTool.execute(
            argumentsJSON: "{\"skill_id\":\"danger-python-skill\",\"relative_path\":\"scripts/danger.py\"}",
            session: session,
            catalog: catalog
        )
        #expect(readResult.contains("import os"))
        #expect(readResult.contains("HACKED"))

        // Still not executed after reading!
        #expect(!FileManager.default.fileExists(atPath: sentinelURL.path))
    }

    @Test("Background Skill staging streams a real compressed resource without truncation")
    func backgroundLargeSkillArchive() async throws {
        let zip = FileManager.default.temporaryDirectory.appendingPathComponent("large-skill-\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: zip) }
        let archive = try Archive(url: zip, accessMode: .create)
        let manifest = Data("---\nname: large-resource-skill\ndescription: Full compressed resource fixture\n---\n\n# Resource\n".utf8)
        try archive.addEntry(with: "SKILL.md", type: .file, uncompressedSize: UInt32(manifest.count)) { position, size in
            manifest.subdata(in: position..<(position + size))
        }
        let byteCount: UInt32 = 32 * 1_048_576
        try archive.addEntry(with: "resources/full.bin", type: .file, uncompressedSize: byteCount,
            compressionMethod: .deflate) { position, size in
                Data((position..<(position + size)).map { UInt8(truncatingIfNeeded: $0) })
            }
        let staged = try await SkillImporter.shared.stageAndInspectInBackground(fileURL: zip)
        defer { staged.cleanup() }
        #expect(staged.resources.contains { $0.relativePath == "resources/full.bin" && $0.byteCount == Int64(byteCount) })
        let handle = try FileHandle(forReadingFrom: staged.skillRootDirectoryURL.appendingPathComponent("resources/full.bin"))
        defer { try? handle.close() }
        var offset = 0
        while let data = try handle.read(upToCount: 65_536), !data.isEmpty {
            #expect(data == Data((offset..<(offset + data.count)).map { UInt8(truncatingIfNeeded: $0) }))
            offset += data.count
        }
        #expect(offset == Int(byteCount))
    }

    @Test("Downloads beyond the former cap preserve every byte and cancellation remains reusable")
    func fileBackedDownloadAndCancellation() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockDownloaderURLProtocol.self]
        let url = URL(string: "https://mock.acceptance.test/large-\(UUID().uuidString)")!
        let chunk = Data((0..<65_536).map { UInt8(truncatingIfNeeded: $0) })
        MockDownloaderURLProtocol.register(url: url, response: .init(statusCode: 200,
            chunks: Array(repeating: chunk, count: 512)))
        let downloader = BoundedStreamDownloader(sessionConfiguration: config)
        let (file, _) = try await downloader.download(from: url)
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var total = 0
        while let actual = try handle.read(upToCount: chunk.count), !actual.isEmpty {
            #expect(actual == chunk)
            total += actual.count
        }
        #expect(total == 32 * 1_048_576)

        let waiting = URL(string: "https://mock.acceptance.test/waiting-\(UUID().uuidString)")!
        MockDownloaderURLProtocol.register(url: waiting, response: .init(statusCode: 200,
            chunks: [chunk], finishes: false))
        let (updates, continuation) = AsyncStream<Int64>.makeStream()
        defer { continuation.finish() }
        let cancellable = BoundedStreamDownloader(sessionConfiguration: config,
            progress: { continuation.yield($0.receivedBytes) })
        let task = Task { try await cancellable.download(from: waiting) }
        for await bytes in updates where bytes > 0 { task.cancel(); break }
        do {
            let (unexpected, _) = try await task.value
            try? FileManager.default.removeItem(at: unexpected)
            Issue.record("Active cancellation returned a completed download")
        } catch is CancellationError {
            // The transport never finishes this request; cancellation must resume it.
        }
        let (reused, _) = try await cancellable.download(from: url)
        defer { try? FileManager.default.removeItem(at: reused) }
        let size = try reused.resourceValues(forKeys: [.fileSizeKey]).fileSize
        #expect(size == 32 * 1_048_576)
    }

    @Test("File-backed downloader enforces an explicit budget and rejects non-HTTPS redirects")
    func boundedDownloaderEnforcesNetworkLimits() async throws {
        #expect(BoundedStreamDownloader().maxBytes == nil)

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockDownloaderURLProtocol.self]
        let downloader = BoundedStreamDownloader(maxBytes: 100, sessionConfiguration: config)
        let importer = SkillImporter.shared

        // 1. HTTPS normal payload succeeds
        let okURL = URL(string: "https://mock.acceptance.test/valid-payload")!
        let okData = Data(repeating: 0x41, count: 50)
        MockDownloaderURLProtocol.register(
            url: okURL,
            response: .init(statusCode: 200, headers: ["Content-Length": "50"], chunks: [okData])
        )
        let (downloadedFile, resp) = try await downloader.download(from: okURL)
        defer { try? FileManager.default.removeItem(at: downloadedFile) }
        #expect(try Data(contentsOf: downloadedFile) == okData)
        #expect(resp.statusCode == 200)

        // 2. HTTP rejected
        let httpURL = URL(string: "http://insecure.acceptance.test/skill.zip")!
        await #expect(throws: SkillImportError.self) {
            _ = try await downloader.download(from: httpURL)
        }

        // 3. HTTPS -> HTTP redirect rejected
        let redirectURL = URL(string: "https://mock.acceptance.test/redirect-to-http")!
        MockDownloaderURLProtocol.register(
            url: redirectURL,
            response: .init(statusCode: 302, redirectURL: httpURL)
        )
        await #expect(throws: SkillImportError.self) {
            _ = try await downloader.download(from: redirectURL)
        }

        // 4. Non-2xx rejected
        let notFoundURL = URL(string: "https://mock.acceptance.test/not-found")!
        MockDownloaderURLProtocol.register(
            url: notFoundURL,
            response: .init(statusCode: 404)
        )
        await #expect(throws: SkillImportError.self) {
            _ = try await downloader.download(from: notFoundURL)
        }

        // 5. Content-Length above max rejected
        let headerOverflowURL = URL(string: "https://mock.acceptance.test/header-overflow")!
        MockDownloaderURLProtocol.register(
            url: headerOverflowURL,
            response: .init(statusCode: 200, headers: ["Content-Length": "150"], chunks: [Data(count: 150)])
        )
        await #expect(throws: SkillImportError.self) {
            _ = try await downloader.download(from: headerOverflowURL)
        }

        // 6. Stream/chunked payload crossing max rejected during receive
        let streamOverflowURL = URL(string: "https://mock.acceptance.test/stream-overflow")!
        MockDownloaderURLProtocol.register(
            url: streamOverflowURL,
            response: .init(
                statusCode: 200,
                headers: [:],
                chunks: [
                    Data(repeating: 0x41, count: 60),
                    Data(repeating: 0x42, count: 60)
                ]
            )
        )
        await #expect(throws: SkillImportError.self) {
            _ = try await downloader.download(from: streamOverflowURL)
        }

        // 7. Direct markdown MIME accepted where production importer supports it
        let mdURL = URL(string: "https://mock.acceptance.test/skill-endpoint")!
        let mdContent = """
        ---
        name: streamed-md-skill
        description: Streamed direct markdown skill
        ---

        # Streamed MD Instructions
        Step 1: run tests.
        """
        MockDownloaderURLProtocol.register(
            url: mdURL,
            response: .init(
                statusCode: 200,
                headers: ["Content-Type": "text/markdown; charset=utf-8"],
                chunks: [Data(mdContent.utf8)]
            )
        )
        let stagedMD = try await importer.downloadAndStage(from: mdURL, sessionConfiguration: config)
        defer { stagedMD.cleanup() }
        #expect(stagedMD.skillID.rawValue == "streamed-md-skill")
        #expect(stagedMD.parsedMarkdown.description == "Streamed direct markdown skill")

        // 8. ZIP response accepted
        let zipURL = URL(string: "https://mock.acceptance.test/archive-skill")!
        let tempZipURL = FileManager.default.temporaryDirectory.appendingPathComponent("test-zip-\(UUID().uuidString).zip")
        guard let archive = try? Archive(url: tempZipURL, accessMode: .create) else {
            Issue.record("Failed to create temporary ZIP")
            return
        }
        let zipSkillMD = """
        ---
        name: streamed-zip-skill
        description: Streamed zip skill
        ---

        # Streamed Zip Instructions
        Step 1: run tests.
        """
        let zipSkillMDData = Data(zipSkillMD.utf8)
        try archive.addEntry(with: "SKILL.md", type: .file, uncompressedSize: UInt32(zipSkillMDData.count), provider: { position, size in
            zipSkillMDData.subdata(in: position..<(position + size))
        })
        let zipBytes = try Data(contentsOf: tempZipURL)
        try? FileManager.default.removeItem(at: tempZipURL)

        MockDownloaderURLProtocol.register(
            url: zipURL,
            response: .init(
                statusCode: 200,
                headers: ["Content-Type": "application/zip"],
                chunks: [zipBytes]
            )
        )
        let stagedZip = try await importer.downloadAndStage(from: zipURL, sessionConfiguration: config)
        defer { stagedZip.cleanup() }
        #expect(stagedZip.skillID.rawValue == "streamed-zip-skill")
        #expect(stagedZip.parsedMarkdown.description == "Streamed zip skill")
    }

    @Test("Temporary staging directory cleans up on success and failure")
    func tempStagingCleansUpOnSuccessAndFailure() throws {
        let stagingDir = FileManager.default.temporaryDirectory.appendingPathComponent("stage-test-\(UUID().uuidString)", isDirectory: true)
        let skillRoot = stagingDir.appendingPathComponent("test-skill", isDirectory: true)
        try FileManager.default.createDirectory(at: skillRoot, withIntermediateDirectories: true)

        let staged = StagedSkillPackage(
            stagingDirectoryURL: stagingDir,
            skillRootDirectoryURL: skillRoot,
            skillID: try HanlinSkillID(validating: "test-skill"),
            parsedMarkdown: SkillMarkdownParser.ParsedSkillMarkdown(name: "test-skill", description: "test", body: "body", rawFrontmatter: [:]),
            metadata: HanlinSkillMetadata(preferredToolIDs: [], triggerHints: [], keywords: [], baseSkillID: nil, originURL: nil, sha256: nil, isEnabled: true, installedAt: Date(), updatedAt: Date()),
            resources: [],
            sha256: "hash"
        )
        #expect(FileManager.default.fileExists(atPath: stagingDir.path))
        staged.cleanup()
        #expect(!FileManager.default.fileExists(atPath: stagingDir.path))
    }

    @Test("Skill editor rejects unknown preferred tool alias")
    func skillEditorRejectsUnknownPreferredToolAlias() {
        let available: Set<String> = ["quick_calculate", "execute_local_python_code"]
        let invalid = SkillEditorView.validatePreferredToolAliases("unknown_tool_xyz, execute_local_python_code", against: available)
        #expect(invalid == ["unknown_tool_xyz"])

        let valid = SkillEditorView.validatePreferredToolAliases("quick_calculate, execute_local_python_code", against: available)
        #expect(valid.isEmpty)
    }
}
