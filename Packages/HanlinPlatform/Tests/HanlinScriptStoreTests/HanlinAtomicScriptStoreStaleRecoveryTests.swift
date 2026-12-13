import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import Testing

@Suite("Script store recovery with an already-open observer")
struct HanlinAtomicScriptStoreStaleRecoveryTests {
    @Test("An interrupted uninstall restores the package still owned by the persisted catalog")
    func restoreUsesPersistedRegistryBeforeRecoveringUninstall() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "hanlin-stale-recovery-\(UUID().uuidString.lowercased())",
            directoryHint: .isDirectory
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let storeRoot = root.appending(path: "store", directoryHint: .isDirectory)
        let artifactRoot = root.appending(path: "artifact", directoryHint: .isDirectory)

        // This actor is already open before the other actor installs the package.
        let observer = try HanlinAtomicScriptStore(root: storeRoot)
        #expect(try await observer.snapshots().isEmpty)

        try FileManager.default.createDirectory(at: artifactRoot, withIntermediateDirectories: true)
        let source = Data("export default 1".utf8)
        try source.write(to: artifactRoot.appending(path: "main.js"))
        let sourceDigest = String(repeating: "1", count: 64)
        let artifact = HanlinPackageArtifactManifest(
            compilerVersion: "6.0.3",
            compilerIntegrity: "sha512-fixture",
            compilerOptionsHash: String(repeating: "a", count: 64),
            baselineID: "stale-recovery-fixture",
            baselineDigest: String(repeating: "b", count: 64),
            hanlinABIVersion: "2",
            packageContentDigest: sourceDigest,
            cacheFingerprint: String(repeating: "c", count: 64),
            files: [
                HanlinArtifactFile(
                    logicalPath: "main.js",
                    sha256: SHA256.hash(data: source).map { String(format: "%02x", $0) }.joined(),
                    byteCount: Int64(source.count),
                    context: .app
                )
            ]
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(artifact).write(to: artifactRoot.appending(path: "artifact-manifest.json"))
        let installedID = try HanlinInstalledPackageID(validating: "stale-recovery-install")
        let plan = HanlinInstallPlan(
            installedPackageID: installedID,
            packageID: try HanlinPackageID(validating: "stale-recovery-package"),
            version: try #require(HanlinPackageVersion(rawValue: "1.0.0")),
            sourceDigest: sourceDigest,
            entrypoints: [
                HanlinPackageEntrypointDescriptor(
                    id: "app",
                    kind: .app,
                    sourcePath: "index.tsx",
                    supportedContexts: [.mainApplication],
                    runtimePolicyID: "foreground-app-v1",
                    compatibility: .supported
                )
            ],
            requestedCapabilities: [],
            grantedCapabilities: [],
            manifest: nil
        )
        let writer = try HanlinAtomicScriptStore(
            root: storeRoot, faults: InterruptMovedUninstall(),
            now: { Date(timeIntervalSince1970: 1_700_000_000) }
        )
        let installed = try await writer.install(
            plan: plan, artifactDirectory: artifactRoot, artifactManifest: artifact
        )
        let registryURL = storeRoot.appending(path: "registry/catalog.json")
        let persistedCatalog = try Data(contentsOf: registryURL)

        await #expect(throws: InterruptedUninstall.self) {
            try await writer.uninstall(installedID)
        }
        #expect(try Data(contentsOf: registryURL) == persistedCatalog)

        // Recovery must use that committed catalog before deciding whether the
        // moved package belongs in its original location or may be discarded.
        let restored = try await observer.restore()
        let snapshot = try #require(restored.first)
        #expect(restored.count == 1)
        #expect(snapshot.record == installed)
        #expect(snapshot.availableGenerations == [1])
        let active = try await observer.activeArtifactURL(for: installedID)
        #expect(try Data(contentsOf: active.appending(path: "main.js")) == source)
        #expect(try Data(contentsOf: registryURL) == persistedCatalog)
        #expect(try FileManager.default.contentsOfDirectory(
            at: storeRoot.appending(path: "registry/journals"), includingPropertiesForKeys: nil
        ).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(
            at: storeRoot.appending(path: "tombstones"), includingPropertiesForKeys: nil
        ).isEmpty)
    }
}

private struct InterruptedUninstall: Error {}

private struct InterruptMovedUninstall: HanlinInstallFaultInjector {
    func check(_ point: HanlinInstallFaultPoint) throws {
        if point == .uninstallMoved { throw InterruptedUninstall() }
    }
}
