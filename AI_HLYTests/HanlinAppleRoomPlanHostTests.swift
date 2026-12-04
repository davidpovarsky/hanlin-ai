import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original Host/FileService boundaries with explicit native receipt fixtures.
/// These tests never construct a camera, RoomCaptureView or replacement service.
@MainActor
@Suite("RoomPlan original Host authority and committed exports", .serialized)
struct HanlinAppleRoomPlanHostTests {
    private func context(operations: Set<String>? = nil, allowsAPI: Bool = true,
                         canPresentUI: Bool = true, files: Bool = true) throws -> HanlinHostCallContext {
        let app = try HanlinAppID(validating: "room-host-tests-" + UUID().uuidString.lowercased())
        let original = HanlinHostCallContext.forMiniApp(appID: app, origin: .system,
            capabilities: files ? ["camera", "files"] : ["camera"], canPresentUI: canPresentUI)
        return .init(subject: original.subject, origin: original.origin, appID: original.appID,
            installedPackageID: original.installedPackageID, appSessionID: original.appSessionID,
            runtimeSessionID: original.runtimeSessionID, effectiveCapabilities: original.effectiveCapabilities,
            storageScope: original.storageScope, runtimeWorkspaceIdentifier: original.runtimeWorkspaceIdentifier,
            userGesturePresent: original.userGesturePresent, canPresentUI: original.canPresentUI,
            allowsAppleAPI: allowsAPI, appleOperationIDs: operations)
    }

    private func requireOriginalCatalog() throws {
        for operation in HanlinAppleRoomPlanOperation.allCases {
            let entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
                "The original App owner must compose real RoomPlan descriptors; no local catalog injection.")
            #expect(entry.family == "roomplan")
        }
    }

    private func room() -> HanlinAppleRoomPlanRoom {
        .init(identifier: "native-receipt-fixture", version: "1", story: "0",
              walls: [], doors: [], windows: [], openings: [], floors: [], objects: [], sections: [])
    }

    private func native(_ exports: [HanlinAppleRoomPlanExportReceipt],
                        contextError: HanlinAppleRoomPlanNativeError? = nil) -> HanlinAppleRoomPlanResult {
        .init(termination: .completed,
            startedAt: Date(timeIntervalSinceReferenceDate: 10.25),
            finishedAt: Date(timeIntervalSinceReferenceDate: 12.75),
            startRequested: true, nativeStartObserved: true, stopRequested: true,
            nativeEndObserved: true, nativeProcessingAccepted: true, nativeProcessingCompleted: true,
            dismissalCompleted: true, room: room(), exports: exports, contextError: contextError)
    }

    private func committedFixture(_ owner: HanlinHostCallContext) async throws
        -> (HanlinAppleRoomPlanHostDestination, HanlinAppleRoomPlanExportReceipt, Data) {
        let destination = try await HanlinSystemServicesBroker.roomPlanDestination(format: .nativeJSON, context: owner)
        let data = Data(#"{"fixture":"already-committed-native-export"}"#.utf8)
        let stream = AsyncThrowingStream<Data, Error> { continuation in
            continuation.yield(data); continuation.finish()
        }
        let saved = try await HanlinFileService.writeStream(stream, virtualPath: destination.virtualPath,
            area: .documents, context: owner, expectedByteCount: data.count)
        return (destination, .init(format: .nativeJSON, state: .committed,
            nativeEncodingCompleted: true, commitAttempted: true,
            byteCount: String(saved.byteCount), sha256: saved.sha256,
            fileURL: destination.url.absoluteString), data)
    }

    @Test(arguments: [
        #"{"operation":"capabilities"}"#,
        #"{"operation":"capture_room","budget":{}}"#,
        #"{"outputPath":"/tmp/room.usdz"}"#,
        #"{"presenter":{}}"#,
        #"{"grant":"camera"}"#,
        #"{"isCoachingEnabled":null}"#,
        #"{"isModelEnabled":"false"}"#,
        #"{"exportFormats":["usdz","usdz"]}"#,
        #"{"usdMode":"mesh"}"#,
        #"{"timeoutSeconds":0}"#,
        #"{"operation":"capture_room","operation":"capture_room"}"#
    ])
    func sharedAdmissionRejectsConflictingOrAuthorityBearingParameters(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.roomPlanRequest(operationID: "roomplan.capture_room", parametersJSON: json)
        }
    }

    @Test func sharedAdmissionPreservesNativeDefaultsFalseAndExportOrder() throws {
        let defaults = try HanlinSystemServicesBroker.roomPlanRequest(
            operationID: "roomplan.capture_room", parametersJSON: "{}")
        #expect(defaults.isCoachingEnabled == nil && defaults.isModelEnabled == nil)
        #expect(defaults.exportFormats == nil && defaults.usdMode == nil && defaults.timeoutSeconds == nil)
        let explicit = try HanlinSystemServicesBroker.roomPlanRequest(operationID: "roomplan.capture_room",
            parametersJSON: #"{"isCoachingEnabled":false,"isModelEnabled":false,"exportFormats":["usdz","native_json"],"usdMode":"parametric","timeoutSeconds":0.25}"#)
        #expect(explicit.isCoachingEnabled == false && explicit.isModelEnabled == false)
        #expect(explicit.exportFormats == [.usdz, .nativeJSON] && explicit.usdMode == .parametric)
        #expect(explicit.timeoutSeconds == 0.25)
    }

    @Test func sharedAdmissionRejectsInputResourcesAndOversizedWireBeforeDecoding() {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.roomPlanRequest(operationID: "roomplan.capture_room",
                parametersJSON: "{}", inputCount: 1)
        }
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.roomPlanRequest(operationID: "roomplan.capture_room",
                parametersJSON: String(repeating: " ", count: HanlinAppleRoomPlanBudget.standard.maximumWireBytes + 1))
        }
    }

    @Test(arguments: [false, true])
    func originalPolicyCannotConvertAPassiveGrantIntoCapture(_ allowsAPI: Bool) throws {
        do {
            try HanlinSystemServicesBroker().requireRoomPlanAuthority(writesFiles: false,
                context: context(operations: ["roomplan.capabilities"], allowsAPI: allowsAPI))
            Issue.record("A passive or denied Apple grant authorized capture.")
        } catch HanlinHostServiceError.capabilityNotGranted(let operation) {
            #expect(operation == "roomplan.capture_room")
        }
    }

    @Test func currentUIIsRequiredAndOriginalAllGrantRemainsAuthoritative() throws {
        try requireOriginalCatalog()
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinSystemServicesBroker().requireRoomPlanAuthority(
                writesFiles: false, context: context(canPresentUI: false))
        }
        let owner = try context(files: false)
        // The original personal Host adds all; a sparse capability list is not a restricted grant.
        #expect(owner.effectiveCapabilities.contains("all"))
        try HanlinSystemServicesBroker().requireRoomPlanAuthority(writesFiles: false, context: owner)
        try HanlinSystemServicesBroker().requireRoomPlanAuthority(writesFiles: true, context: owner)
    }

    @Test(arguments: [false, true])
    func genericJSONNeverTurnsAPresentationFlagIntoLiveCapture(_ canPresentUI: Bool) async throws {
        try requireOriginalCatalog()
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: "roomplan.capture_room",
                context: context(canPresentUI: canPresentUI))
            Issue.record("Generic JSON entered an active camera operation.")
        } catch HanlinHostServiceError.invalidCallerContext { }
    }

    @Test func passiveHostReturnsActualNativeFactsWithoutCreatingCaptureSession() async throws {
        try requireOriginalCatalog()
        let response = try await HanlinSystemServicesBroker().executeApple(operationID: "roomplan.capabilities",
            context: context(canPresentUI: false))
        let facts = try JSONDecoder().decode(HanlinAppleRoomPlanCapabilities.self, from: Data(response.utf8))
        #expect(facts == HanlinAppleVisionService().roomPlanCapabilities())
        #expect(!facts.captureSessionCreated && facts.requiresExplicitStart && facts.requiresCurrentUISession)
    }

    @Test func originalCatalogUsesCameraGrantAndKeepsHeadlessCaptureUnexposed() async throws {
        try requireOriginalCatalog()
        let response = try await HanlinSystemServicesBroker().invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"roomplan"}"#, context: context(canPresentUI: false, files: false))
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(response.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinAppleRoomPlanOperation.allCases.map(\.operationID)))
        for entry in entries {
            #expect(entry.toolIDs == ["apple_visionkit"])
            for consumer in ["expo", "nativescript", "agentFreeCode", "node", "typescript", "python", "jsc"] {
                #expect(entry.exposure[consumer] == (entry.operationID == "roomplan.capabilities" ? "exposed" : "notExposed"))
            }
        }
    }

    @Test func alreadyCommittedExportRegistersThroughRealScopedFileSnapshot() async throws {
        try requireOriginalCatalog()
        let owner = try context()
        let (destination, receipt, bytes) = try await committedFixture(owner)
        defer { try? FileManager.default.removeItem(at: destination.url.deletingLastPathComponent()) }
        let result = await HanlinSystemServicesBroker().registerRoomPlanResult(native([receipt]),
            destinations: [.nativeJSON: destination], context: owner, requireCurrent: {})
        let output = try #require(result.hostOutputs.first)
        let file = try #require(output.file)
        #expect(output.committed && output.registrationError == nil && !output.automaticRetryAllowed)
        #expect(!result.resultWithheld && !result.automaticRetryAllowed && result.nativeResult.nativeEndObserved)
        #expect(file.virtualPath == destination.virtualPath && file.scope == .app)
        #expect(file.ownerID == owner.appID?.rawValue && file.byteCount == bytes.count)
        #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        let preservedBytes = try Data(contentsOf: destination.url)
        #expect(preservedBytes == bytes)
        let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath,
            area: .documents, context: owner, expectedByteCount: file.byteCount, expectedSHA256: file.sha256)
        try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
        try snapshot.handle.close()
    }

    @Test(arguments: ["url", "hash", "count", "encoding", "commit"])
    func inconsistentNativeReceiptCannotExposeAFileOrEraseCommittedFact(_ defect: String) async throws {
        try requireOriginalCatalog()
        let owner = try context()
        let (destination, receipt, bytes) = try await committedFixture(owner)
        defer { try? FileManager.default.removeItem(at: destination.url.deletingLastPathComponent()) }
        let invalid = HanlinAppleRoomPlanExportReceipt(format: .nativeJSON, state: .committed,
            nativeEncodingCompleted: defect != "encoding", commitAttempted: defect != "commit",
            byteCount: defect == "count" ? String(bytes.count + 1) : receipt.byteCount,
            sha256: defect == "hash" ? String(repeating: "0", count: 64) : receipt.sha256,
            fileURL: defect == "url" ? destination.url.deletingLastPathComponent().absoluteString : receipt.fileURL)
        let result = await HanlinSystemServicesBroker().registerRoomPlanResult(native([invalid]),
            destinations: [.nativeJSON: destination], context: owner, requireCurrent: {})
        let output = try #require(result.hostOutputs.first)
        #expect(output.committed && output.file == nil && output.registrationError != nil)
        #expect(result.nativeResult.exports.first?.state == .committed && !result.automaticRetryAllowed)
        let preservedBytes = try Data(contentsOf: destination.url)
        #expect(preservedBytes == bytes)
    }

    @Test func duplicateCommittedFormatDoesNotRegisterTheSameOutputTwice() async throws {
        try requireOriginalCatalog()
        let owner = try context()
        let (destination, receipt, _) = try await committedFixture(owner)
        defer { try? FileManager.default.removeItem(at: destination.url.deletingLastPathComponent()) }
        let result = await HanlinSystemServicesBroker().registerRoomPlanResult(native([receipt, receipt]),
            destinations: [.nativeJSON: destination], context: owner, requireCurrent: {})
        #expect(result.hostOutputs.count == 2 && result.hostOutputs.allSatisfy(\.committed))
        #expect(result.hostOutputs[0].file != nil && result.hostOutputs[1].file == nil)
        #expect(result.hostOutputs[1].registrationError != nil)
    }

    @Test func contextRevokedAfterActualCommitWithholdsGeometryAndLocatorsOnly() async throws {
        try requireOriginalCatalog()
        let owner = try context()
        let (destination, receipt, bytes) = try await committedFixture(owner)
        defer { try? FileManager.default.removeItem(at: destination.url.deletingLastPathComponent()) }
        let original = native([receipt])
        let result = await HanlinSystemServicesBroker().registerRoomPlanResult(original,
            destinations: [.nativeJSON: destination], context: owner, requireCurrent: {
                guard !FileManager.default.fileExists(atPath: destination.url.path) else {
                    throw HanlinAppleVisionKitRoute.Failure.invalidSession
                }
            })
        #expect(result.resultWithheld && result.nativeResult.room == nil)
        #expect(result.nativeResult.termination == original.termination)
        #expect(result.nativeResult.nativeEndObserved && result.nativeResult.dismissalCompleted)
        #expect(result.nativeResult.exports.first?.state == .committed)
        #expect(result.nativeResult.exports.first?.fileURL == nil)
        #expect(result.hostOutputs.first?.committed == true && result.hostOutputs.first?.file == nil)
        #expect(result.nativeResult.contextError != nil && !result.automaticRetryAllowed)
        let preservedBytes = try Data(contentsOf: destination.url)
        #expect(preservedBytes == bytes)
        let json = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
        #expect(!json.contains(destination.url.path) && !json.contains(destination.virtualPath))
        #expect(!json.contains("native-receipt-fixture"))
    }

    @Test func laterPresentationRedactionKeepsOriginalNativeContextErrorAndCommit() {
        let first = HanlinAppleRoomPlanNativeError(domain: "first-context", code: "17")
        let receipt = HanlinAppleRoomPlanExportReceipt(format: .nativeJSON, state: .committed,
            nativeEncodingCompleted: true, commitAttempted: true, byteCount: "1",
            sha256: String(repeating: "a", count: 64), fileURL: "file:///private/fixture.json")
        let result = HanlinAppleRoomPlanHostResult(nativeResult: native([receipt], contextError: first),
            hostOutputs: [.init(format: .nativeJSON, committed: true, file: nil,
                registrationError: nil, automaticRetryAllowed: false)],
            resultWithheld: false, automaticRetryAllowed: false)
            .redactingForContextFailure(NSError(domain: "later-context", code: 19))
        #expect(result.nativeResult.contextError == first && result.resultWithheld)
        #expect(result.nativeResult.termination == .completed && result.nativeResult.room == nil)
        #expect(result.nativeResult.exports.first?.state == .committed && result.nativeResult.exports.first?.fileURL == nil)
        #expect(result.hostOutputs.first?.committed == true && !result.automaticRetryAllowed)
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit) && canImport(VisionKit)
    @Test func preCancelledCaptureNeverTouchesPresentationOrCamera() async throws {
        let owner = try context()
        var contextReads = 0, presentations = 0
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: { contextReads += 1 },
            present: { _, _ in presentations += 1 }, dismiss: { _ in })
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await HanlinSystemServicesBroker().captureRoomPlan(.init(operation: .captureRoom),
                    presentation: presentation, context: owner)
                Issue.record("Cancelled capture entered the original camera."); return false
            } catch is CancellationError { return true }
            catch { Issue.record("Unexpected cancellation result: \(error)"); return false }
        }
        #expect(await task.value)
        #expect(contextReads == 0 && presentations == 0)
    }
    #endif
}
