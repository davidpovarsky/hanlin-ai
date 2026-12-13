import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MediaIntelligence) && canImport(ImageIO)
import MediaIntelligence
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
#endif

@Suite(.serialized)
struct HanlinAppleFaceGroupTests {
    @Test
    func nativeConstructionAdmissionAllowsOnlyOneConcurrentAttemptWithoutTouchingTheProcessSingleton() async throws {
        let before = try await HanlinAppleFaceGroupService().execute(.init(operation: .capabilities)).capabilities
        let admission = HanlinFaceGroupNativeConstructionAdmission()
        #expect(await admission.isAvailable)
        let accepted = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<32 {
                group.addTask {
                    do { try await admission.admit(); return true }
                    catch {
                        #expect(error as? HanlinAppleFaceGroupError == .nativeProcessAlreadyAdmitted)
                        return false
                    }
                }
            }
            var count = 0
            for await allowed in group { if allowed { count += 1 } }
            return count
        }
        #expect(accepted == 1)
        #expect(!(await admission.isAvailable))
        await #expect(throws: HanlinAppleFaceGroupError.nativeProcessAlreadyAdmitted) { try await admission.admit() }
        let after = try await HanlinAppleFaceGroupService().execute(.init(operation: .capabilities)).capabilities
        #expect(after?.newNativeSessionAvailable == before?.newNativeSessionAvailable)
        #expect(after?.nativeSessionPolicy.contains("neverResetAfterFailureCloseOrPurge") == true)
    }

    @Test(arguments: [
        #"{"operation":"unknown"}"#,
        #"{"operation":"capabilities","workingDirectory":"/private"}"#,
        #"{"operation":"capabilities","imagesBase64":["AA=="]}"#,
        #"{"operation":"insert_or_update_images","imagesBase64":["AA=="]}"#,
        #"{"operation":"insert_or_update_images","sourceIdentifiers":["a"]}"#,
        #"{"operation":"insert_or_update_images","sourceIdentifiers":[],"imagesBase64":[]}"#,
        #"{"operation":"insert_or_update_images","sourceIdentifiers":["a","a"],"imagesBase64":["AA==","AA=="]}"#,
        #"{"operation":"identify_images","sourceIdentifiers":[""],"imagesBase64":["AA=="]}"#,
        #"{"operation":"identify_images","sourceIdentifiers":["a","b"],"imagesBase64":["AA=="]}"#,
        #"{"operation":"identify_images","sourceIdentifiers":["a"],"imagesBase64":["?"]}"#,
        #"{"operation":"all_faces","faceIDs":["a"]}"#,
        #"{"operation":"delete_assets","assetIDs":[]}"#,
        #"{"operation":"faces_for_entities","entityIDs":null}"#,
        #"{"operation":"faces_by_id","faceIDs":"a"}"#
    ])
    func invalidContractsFailBeforeResourceAndDirectoryAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinFaceGroupRequest.decode(json) }
    }

    @Test
    func passiveCapabilitiesAndCatalogDoNotOpenAStore() async throws {
        let result = try await HanlinAppleFaceGroupService().execute(.init(operation: .capabilities))
        #expect(result.capabilities?.modelReadiness == "notExposedByNativeAPI")
        #expect(!result.acknowledged && result.state == nil && result.faces == nil)
        let descriptors = HanlinAppleCapabilityCatalog.faceGroupOperations
        #expect(descriptors.count == 17)
        for operation in HanlinFaceGroupOperation.allCases {
            let descriptor = try #require(descriptors.first { $0.operationID == "face_group." + operation.rawValue })
            let keys = try #require(try descriptor.requestSchemaObject()["properties"] as? [String: Any])
            #expect(Set(keys.keys) == operation.requestKeys)
            #expect(descriptor.exposure["builtinTool"] == "notExposed")
            #expect(!descriptor.mayRequestSystemPermission)
        }
    }

    @Test
    func externalImagesRequireExactIdentifiersAndOneSourceSet() throws {
        var request = HanlinFaceGroupRequest(operation: .insertOrUpdateImages)
        request.sourceIdentifiers = ["מקור-א", "source-b"]
        try request.validate(externalImageCount: 2)
        #expect(throws: (any Error).self) { try request.validate(externalImageCount: 1) }
        request.imagesBase64 = ["AA==", "AA=="]
        #expect(throws: (any Error).self) { try request.validate(externalImageCount: 2) }
        #expect(throws: (any Error).self) { try HanlinFaceGroupRequest(operation: .state).validate(externalImageCount: 0) }
    }

    @Test
    func cancellationStopsBeforeNativeSessionAccess() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleFaceGroupService().execute(.init(operation: .state))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test
    func nativeSessionIsRequired() async {
        await #expect(throws: HanlinAppleFaceGroupError.workingDirectoryRequired) {
            try await HanlinAppleFaceGroupService().execute(.init(operation: .state))
        }
    }

    @Test(arguments: ["same", "outside", "symlink_escape", "remote", "root", "missing", "traversal", "root_alias"])
    func unsafeDirectoriesStopAtGrantAdmission(_ variant: String) throws {
        let fixture = try fixture(); defer { cleanup(fixture) }
        let outside = fixture.root.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
        var directory = fixture.gallery, ownedRoot = fixture.ownedRoot
        switch variant {
        case "same": directory = ownedRoot
        case "outside": directory = outside
        case "symlink_escape", "root_alias":
            directory = ownedRoot.appendingPathComponent("alias", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: directory,
                withDestinationURL: variant == "root_alias" ? ownedRoot : outside)
        case "remote": directory = URL(string: "https://example.invalid/native-gallery")!
        case "root": directory = URL(fileURLWithPath: "/"); ownedRoot = directory
        case "missing": directory = ownedRoot.appendingPathComponent("missing", isDirectory: true)
        case "traversal": directory = ownedRoot.appendingPathComponent("../outside", isDirectory: true)
        default: Issue.record("Unknown fixture variant")
        }
        // No native session or analyzer is constructed in any negative-path test.
        #expect(throws: (any Error).self) {
            try HanlinFaceGroupDirectoryGrant(workingDirectory: directory, withinOwnedRoot: ownedRoot)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.gallery.path).isEmpty)
    }

    @Test
    func changedDirectoryIdentityIsRejectedBeforeNativeConstruction() async throws {
        let fixture = try fixture(); defer { cleanup(fixture) }
        let session = HanlinAppleFaceGroupSession(directoryGrant: try admittedGrant(fixture))
        try FileManager.default.moveItem(at: fixture.gallery, to: fixture.ownedRoot.appendingPathComponent("old-gallery"))
        try FileManager.default.createDirectory(at: fixture.gallery, withIntermediateDirectories: false)
        await #expect(throws: HanlinAppleFaceGroupError.workingDirectoryChanged) {
            try await HanlinAppleFaceGroupService().execute(.init(operation: .state), session: session)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.gallery.path).isEmpty)
        try await session.close()
    }

    @Test
    func closingPassiveSessionCannotOpenNativeState() async throws {
        let fixture = try fixture(); defer { cleanup(fixture) }
        let session = HanlinAppleFaceGroupSession(directoryGrant: try admittedGrant(fixture))
        try await session.close()
        await #expect(throws: HanlinAppleFaceGroupError.sessionRetired) {
            try await HanlinAppleFaceGroupService().execute(.init(operation: .state), session: session)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.gallery.path).isEmpty)
    }

    #if canImport(MediaIntelligence) && canImport(ImageIO)
    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func unopenedNativeSessionCannotDispatchPurge() async throws {
        let fixture = try fixture(); defer { cleanup(fixture) }
        let session = HanlinAppleFaceGroupSession(directoryGrant: try admittedGrant(fixture))
        await #expect(throws: HanlinAppleFaceGroupError.nativeSessionNotInitialized) {
            try await HanlinAppleFaceGroupService().execute(.init(operation: .purge), session: session)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.gallery.path).isEmpty)
        try await session.close()
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func undecodableImagesAreRejectedBeforeNativeStoreInitialization() async throws {
        let fixture = try fixture(); defer { cleanup(fixture) }
        let image = fixture.root.appendingPathComponent("signature-source.png")
        try writePNG(image, red: 0.15, green: 0.7)
        let bytes = try Data(contentsOf: image)
        let session = HanlinAppleFaceGroupSession(directoryGrant: try admittedGrant(fixture))
        var request = HanlinFaceGroupRequest(operation: .insertOrUpdateImages)
        request.sourceIdentifiers = ["signature-only"]
        request.imagesBase64 = [bytes.prefix(8).base64EncodedString()]
        await #expect(throws: HanlinAppleFaceGroupError.undecodableImage) {
            try await HanlinAppleFaceGroupService().execute(request, session: session)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.gallery.path).isEmpty)
        print("HANLIN_FACE_GROUP_DECODE_ADMISSION signature_bytes=8 native_directory_empty=true")
        try await session.close()
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func oneOriginalNativeSessionProcessesRealNoFaceImagesAndPreservesSources() async throws {
        let fixture = try fixture()
        // Keep this one exact generated UUID root for the native receipt. No
        // native constructor/mutation may use a directory outside its child.
        let firstImage = fixture.root.appendingPathComponent("source-a.png")
        let secondImage = fixture.root.appendingPathComponent("source-b.png")
        try writePNG(firstImage, red: 0.15, green: 0.7); try writePNG(secondImage, red: 0.7, green: 0.15)
        let firstBytes = try Data(contentsOf: firstImage), secondBytes = try Data(contentsOf: secondImage)
        let admission = try JSONSerialization.data(withJSONObject: ["fixtureRoot": fixture.root.path,
            "ownedRoot": fixture.ownedRoot.path, "nativeChild": fixture.gallery.path,
            "beforeStateManifest": fixture.root.appendingPathComponent("before-native.json").path], options: [.sortedKeys])
        try admission.write(to: fixture.root.appendingPathComponent("native-admission.json"), options: .atomic)
        FileHandle.standardOutput.write(Data("HANLIN_FACE_GROUP_ADMISSION ".utf8) + admission + Data("\n".utf8))
        try recordManifest(fixture, name: "before-native.json")
        let session = HanlinAppleFaceGroupSession(directoryGrant: try admittedGrant(fixture))
        let service = HanlinAppleFaceGroupService()
        let initial = try await service.execute(.init(operation: .state), session: session)
        #expect(initial.state != nil && !initial.acknowledged)
        var ingest = HanlinFaceGroupRequest(operation: .insertOrUpdateImages)
        ingest.sourceIdentifiers = ["מקור-א", "source-b"]
        let events = AsyncStream<String>.makeStream(), resume = AsyncStream<Void>.makeStream()
        let inserting = Task { [ingest] in
            do {
                let result = try await service.execute(ingest, session: session,
                    inputs: [.fileURL(firstImage), .fileURL(secondImage)], onObservation: { _ in
                        events.continuation.yield("observed")
                        var iterator = resume.stream.makeAsyncIterator(); _ = await iterator.next()
                    })
                events.continuation.yield("completed"); return result
            } catch { events.continuation.yield("failed"); throw error }
        }
        defer { resume.continuation.finish(); events.continuation.finish() }
        var iterator = events.stream.makeAsyncIterator()
        let event = await iterator.next()
        if event == "observed" {
            await #expect(throws: HanlinAppleFaceGroupError.workingDirectoryBusy) {
                try await service.execute(.init(operation: .state), session: session)
            }
        } else { Issue.record("The actual native ingest did not produce its first observation: \(event ?? "nil")") }
        // Finishing releases this and every remaining native observation.
        resume.continuation.finish()
        let inserted = try await inserting.value
        #expect(inserted.acknowledged)
        let observations = try #require(inserted.imageObservations)
        #expect(Set(observations.map(\.assetID)) == Set(ingest.sourceIdentifiers!))
        #expect(observations.allSatisfy { $0.faces.isEmpty })
        let updated = try await service.execute(.init(operation: .updateGroups), session: session)
        #expect(updated.acknowledged && updated.state == "ready")
        let faces = try await service.execute(.init(operation: .allFaces), session: session)
        let entities = try await service.execute(.init(operation: .allEntities), session: session)
        let groups = try await service.execute(.init(operation: .allFacesByEntity), session: session)
        let assetsByGroup = try await service.execute(.init(operation: .allAssetsByEntity), session: session)
        #expect(faces.faces == [] && entities.entityIDs == [] && groups.facesByEntity == [] && assetsByGroup.assetsByEntity == [])
        let assets = try await service.execute(.init(operation: .allAssets), session: session)
        #expect(Set(assets.assetIDs ?? []).isSubset(of: Set(ingest.sourceIdentifiers!)))
        var identify = HanlinFaceGroupRequest(operation: .identifyImages)
        identify.sourceIdentifiers = ["query-only"]; identify.imagesBase64 = [firstBytes.base64EncodedString()]
        let identified = try await service.execute(identify, session: session)
        #expect(!identified.acknowledged)
        #expect(identified.imageObservations?.allSatisfy { $0.assetID == "query-only" && $0.faces.isEmpty } == true)
        let afterIdentify = try await service.execute(.init(operation: .allAssets), session: session)
        #expect(Set(afterIdentify.assetIDs ?? []) == Set(assets.assetIDs ?? []))
        var inAssets = HanlinFaceGroupRequest(operation: .facesInAssets); inAssets.assetIDs = ingest.sourceIdentifiers
        let queried = try await service.execute(inAssets, session: session)
        #expect(queried.imageObservations?.allSatisfy { ingest.sourceIdentifiers!.contains($0.assetID) && $0.faces.isEmpty } == true)
        for operation in [HanlinFaceGroupOperation.facesByID, .facesForEntities, .assetsForEntities] {
            var request = HanlinFaceGroupRequest(operation: operation)
            if operation == .facesByID { request.faceIDs = ["missing-face-fixture"] }
            else { request.entityIDs = ["missing-entity-fixture"] }
            do {
                let result = try await service.execute(request, session: session)
                #expect(!result.acknowledged && result.operation == operation)
                print("HANLIN_FACE_GROUP_MISSING_ID operation=\(operation.rawValue) native_count=\(result.faces?.count ?? result.facesByEntity?.count ?? result.assetsByEntity?.count ?? -1)")
            } catch {
                // Preserve actual SDK failures without inventing an empty result.
                #expect(!(error is HanlinAppleFaceGroupError))
                print("HANLIN_FACE_GROUP_MISSING_ID operation=\(operation.rawValue) native_error_domain=\((error as NSError).domain) code=\((error as NSError).code)")
            }
        }
        var remove = HanlinFaceGroupRequest(operation: .deleteAssets); remove.assetIDs = ["מקור-א"]
        #expect(try await service.execute(remove, session: session).acknowledged)
        #expect(try await service.execute(.init(operation: .deleteAllAssets), session: session).acknowledged)
        #expect(try await service.execute(.init(operation: .allAssets), session: session).assetIDs == [])
        let purged = try await service.execute(.init(operation: .purge), session: session)
        #expect(purged.acknowledged && purged.state == nil)
        await #expect(throws: HanlinAppleFaceGroupError.sessionRetired) {
            try await service.execute(.init(operation: .state), session: session)
        }
        #expect(try Data(contentsOf: firstImage) == firstBytes && Data(contentsOf: secondImage) == secondBytes)
        try recordManifest(fixture, name: "after-native.json")
        print("HANLIN_FACE_GROUP_NATIVE fixture_root=\(fixture.root.path) observed_sources=\(observations.count) faces=0 persisted_asset_ids=\(assets.assetIDs ?? []) state_after_update=\(updated.state ?? "nil") identify_did_not_insert=true purge_acknowledged=true")
    }

    private func writePNG(_ url: URL, red: CGFloat, green: CGFloat) throws {
        let context = try #require(CGContext(data: nil, width: 192, height: 192, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: red, green: green, blue: 0.25, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 192, height: 192))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
    #endif

    private struct Fixture {
        let root: URL
        let ownedRoot: URL
        let gallery: URL
        let rootInode: UInt64
    }
    private func fixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("hanlin-face-fixture-" + UUID().uuidString, isDirectory: true)
        let owned = root.appendingPathComponent("owned", isDirectory: true)
        let gallery = owned.appendingPathComponent("native-gallery", isDirectory: true)
        try FileManager.default.createDirectory(at: gallery, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let inode = try #require(FileManager.default.attributesOfItem(atPath: root.path)[.systemFileNumber] as? NSNumber)
        return Fixture(root: root, ownedRoot: owned, gallery: gallery, rootInode: inode.uint64Value)
    }
    private func admittedGrant(_ fixture: Fixture) throws -> HanlinFaceGroupDirectoryGrant {
        try validateFixture(fixture)
        guard fixture.gallery.resolvingSymlinksInPath().deletingLastPathComponent() == fixture.ownedRoot.resolvingSymlinksInPath(),
              fixture.ownedRoot.resolvingSymlinksInPath().deletingLastPathComponent() == fixture.root.resolvingSymlinksInPath() else {
            throw HanlinAppleFaceGroupError.invalidWorkingDirectory
        }
        return try HanlinFaceGroupDirectoryGrant(workingDirectory: fixture.gallery, withinOwnedRoot: fixture.ownedRoot)
    }
    private func validateFixture(_ fixture: Fixture) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: fixture.root.path)
        guard fixture.root.deletingLastPathComponent().resolvingSymlinksInPath() == FileManager.default.temporaryDirectory.resolvingSymlinksInPath(),
              fixture.root.lastPathComponent.hasPrefix("hanlin-face-fixture-"),
              fixture.root.standardizedFileURL.path == fixture.root.resolvingSymlinksInPath().path,
              (attributes[.systemFileNumber] as? NSNumber)?.uint64Value == fixture.rootInode,
              attributes[.type] as? FileAttributeType == .typeDirectory else {
            throw HanlinAppleFaceGroupError.invalidWorkingDirectory
        }
    }
    private func cleanup(_ fixture: Fixture) {
        do { try validateFixture(fixture); try FileManager.default.removeItem(at: fixture.root) }
        catch { Issue.record("Owned test-root cleanup refused: \(error)") }
    }
    private func recordManifest(_ fixture: Fixture, name: String) throws {
        try validateFixture(fixture)
        let urls = try #require(FileManager.default.enumerator(at: fixture.root, includingPropertiesForKeys: [.isSymbolicLinkKey]))
        var entries: [[String: String]] = []
        for case let url as URL in urls {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
                throw HanlinAppleFaceGroupError.invalidWorkingDirectory
            }
            var entry = ["path": String(url.path.dropFirst(fixture.root.path.count + 1)),
                         "inode": String((attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0),
                         "type": (attributes[.type] as? FileAttributeType)?.rawValue ?? "unknown",
                         "size": String((attributes[.size] as? NSNumber)?.uint64Value ?? 0)]
            if attributes[.type] as? FileAttributeType == .typeRegular {
                // Complete original bytes are recorded before native work.
                entry["bytesBase64"] = try Data(contentsOf: url).base64EncodedString()
            }
            entries.append(entry)
        }
        let data = try JSONSerialization.data(withJSONObject: entries.sorted { $0["path"]! < $1["path"]! }, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: fixture.root.appendingPathComponent(name), options: .atomic)
    }
}
