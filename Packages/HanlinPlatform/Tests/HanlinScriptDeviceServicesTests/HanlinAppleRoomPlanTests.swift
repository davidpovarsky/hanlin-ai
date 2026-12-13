import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(simd)
import simd
#endif
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit)
import RoomPlan
import UIKit
#endif

@Suite("Original RoomPlan request, lifecycle value boundaries and export receipts", .serialized)
struct HanlinAppleRoomPlanTests {
    private static let instant = Date(timeIntervalSince1970: 1_800_000_000.125)
    private static let id = "487313FC-59DB-44BE-B53D-917B42DC3FC5"

    @Test(arguments: HanlinAppleRoomPlanOperation.allCases)
    func originalOperationRoundTrips(_ operation: HanlinAppleRoomPlanOperation) throws {
        let request = HanlinAppleRoomPlanRequest(operation: operation)
        let json = try request.encodedJSON()
        let decoded = try HanlinAppleRoomPlanRequest.decode(json)
        #expect(decoded == request)
        #expect(operation.operationID == "roomplan." + operation.rawValue)
        let fields = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(Set(fields.keys) == ["operation"])
    }

    @Test(arguments: ["grant", "budget", "outputURL", "outputURLs", "sessionID", "presentation", "arSession", "room"])
    func rawRequestNeverCreatesAuthorityOrNativeObjects(_ field: String) throws {
        let json = #"{"operation":"capture_room",""# + field + #"":{}}"#
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("operation_or_fields")) {
            try HanlinAppleRoomPlanRequest.decode(json)
        }
    }

    @Test(arguments: [
        #"{"operation":"capabilities","isModelEnabled":false}"#,
        #"{"operation":"capabilities","exportFormats":[]}"#,
        #"{"operation":"capture_room","exportFormats":null}"#,
        #"{"operation":"capture_room","isCoachingEnabled":1}"#,
        #"{"operation":"capture_room","timeoutSeconds":true}"#,
        #"{"operation":"roomplan.capture_room"}"#,
        #"[]"#,
        #"{"operation":"capture_room","usdMode":"mesh"}"#
    ])
    func rawOperationKeysNullAndTypesRemainStrict(_ json: String) throws {
        #expect(throws: HanlinAppleRoomPlanError.self) { try HanlinAppleRoomPlanRequest.decode(json) }
    }

    @Test(arguments: [
        #"{"operation":"capture_room","exportFormats":["native_json","native_json"]}"#,
        #"{"operation":"capture_room","exportFormats":["obj"]}"#,
        #"{"operation":"capture_room","exportFormats":["usdz","native_json","usdz"]}"#,
        #"{"operation":"capture_room","exportFormats":false}"#,
        #"{"operation":"capture_room","exportFormats":["native_json"],"usdMode":"parametric"}"#
    ])
    func formatsAreExactDistinctNativeFormats(_ json: String) throws {
        #expect(throws: HanlinAppleRoomPlanError.self) { try HanlinAppleRoomPlanRequest.decode(json) }
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity, 0, -1, 601])
    func timeoutMustFitTrustedFinitePolicy(_ timeout: Double) throws {
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("timeoutSeconds")) {
            try HanlinAppleRoomPlanRequest(operation: .captureRoom, timeoutSeconds: timeout).validate()
        }
    }

    @Test
    func customTrustedPolicyControlsTimeoutWithoutChangingNativeDefaults() throws {
        let budget = HanlinAppleRoomPlanBudget(maximumCaptureSeconds: 3_600)
        let value = HanlinAppleRoomPlanRequest(operation: .captureRoom, timeoutSeconds: 1_200)
        try value.validate(budget: budget)
        #expect(value.effectiveTimeout(budget: budget) == 1_200)
        let defaults = HanlinAppleRoomPlanRequest(operation: .captureRoom)
        #expect(defaults.effectiveTimeout(budget: budget) == 3_600)
        #expect(defaults.isCoachingEnabled == nil && defaults.isModelEnabled == nil)
        #expect(defaults.usdMode == nil && defaults.exportFormats == nil)
    }

    @Test(arguments: [false, true])
    func explicitNativeBooleansAreNotLost(_ enabled: Bool) throws {
        let request = HanlinAppleRoomPlanRequest(operation: .captureRoom, isCoachingEnabled: enabled,
            isModelEnabled: enabled, exportFormats: [])
        let json = try request.encodedJSON()
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object["isCoachingEnabled"] as? Bool == enabled)
        #expect(object["isModelEnabled"] as? Bool == enabled)
        #expect((object["exportFormats"] as? [String])?.isEmpty == true)
        let decoded = try HanlinAppleRoomPlanRequest.decode(json)
        #expect(decoded == request)
    }

    @Test
    func wireLimitRunsBeforeMalformedJSONParsing() throws {
        let json = String(repeating: "א", count: 32)
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("request_wire_bytes")) {
            try HanlinAppleRoomPlanRequest.decode(json, budget: .init(maximumWireBytes: 63))
        }
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("malformed_json")) {
            try HanlinAppleRoomPlanRequest.decode(json, budget: .init(maximumWireBytes: 64))
        }
    }

    @Test
    func exactEncodedTypedBoundaryAndRawBoundaryAgree() throws {
        let value = HanlinAppleRoomPlanRequest(operation: .captureRoom, exportFormats: [.nativeJSON, .usdz], usdMode: .parametric)
        let json = try value.encodedJSON()
        try value.validate(budget: .init(maximumWireBytes: json.utf8.count))
        let decoded = try HanlinAppleRoomPlanRequest.decode(json, budget: .init(maximumWireBytes: json.utf8.count))
        #expect(decoded == value)
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("request_wire_bytes")) {
            try value.validate(budget: .init(maximumWireBytes: json.utf8.count - 1))
        }
    }

    @Test(arguments: [
        HanlinAppleRoomPlanBudget(maximumWireBytes: 0),
        HanlinAppleRoomPlanBudget(maximumGeometryElements: -1),
        HanlinAppleRoomPlanBudget(maximumPolygonCorners: 0),
        HanlinAppleRoomPlanBudget(maximumResponseBytes: 0),
        HanlinAppleRoomPlanBudget(maximumOutputBytes: 0),
        HanlinAppleRoomPlanBudget(maximumTotalOutputBytes: -1),
        HanlinAppleRoomPlanBudget(maximumCaptureSeconds: .infinity),
        HanlinAppleRoomPlanBudget(cleanupTimeoutSeconds: .nan),
        HanlinAppleRoomPlanBudget(cleanupTimeoutSeconds: 0)
    ])
    func invalidTrustedPoliciesAreRejected(_ budget: HanlinAppleRoomPlanBudget) throws {
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("invalid_trusted_budget")) { try budget.validate() }
    }

    @Test
    func countAccountingRejectsOverflowWithoutSumming() throws {
        let budget = HanlinAppleRoomPlanBudget()
        try budget.admitCounts([Int.max - 1, 1], maximum: Int.max)
        #expect(throws: HanlinAppleRoomPlanError.workLimit("geometry_processing")) {
            try budget.admitCounts([Int.max, 1], maximum: Int.max)
        }
        #expect(throws: HanlinAppleRoomPlanError.workLimit("geometry_processing")) {
            try budget.admitCounts([-1], maximum: Int.max)
        }
    }

    @Test
    func outputShapeIsExactAndContainsOnlyNewFileDestinations() throws {
        let json = URL(fileURLWithPath: "/tmp/hanlin-room-contract.json")
        let usdz = URL(fileURLWithPath: "/tmp/hanlin-room-contract.usdz")
        let request = HanlinAppleRoomPlanRequest(operation: .captureRoom, exportFormats: [.nativeJSON, .usdz])
        try request.validateOutputURLs([.nativeJSON: json, .usdz: usdz])
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("exact_output_destinations_required")) {
            try request.validateOutputURLs([.nativeJSON: json])
        }
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("new_output_destination")) {
            try request.validateOutputURLs([.nativeJSON: json, .usdz: json])
        }
        let networkURL = try #require(URL(string: "https://example.invalid/room.json"))
        #expect(throws: HanlinAppleRoomPlanError.invalidRequest("new_output_destination")) {
            try HanlinAppleRoomPlanRequest(operation: .captureRoom, exportFormats: [.nativeJSON])
                .validateOutputURLs([.nativeJSON: networkURL])
        }
        // Validation did not create, open, delete or overwrite any file.
    }

    @Test(arguments: HanlinAppleRoomPlanTermination.allCases)
    func firstCauseSurvivesLaterCancellationAndNativeCompletion(_ first: HanlinAppleRoomPlanTermination) {
        let gate = HanlinAppleRoomPlanCallbackGate()
        gate.finish(first); gate.finish(.cancelled); gate.processed(); gate.finish(.contextInvalidated)
        let state = gate.read().termination
        #expect(state.first == first)
        #expect(state.cancellationObserved)
    }

    @Test(arguments: [false, true], [0, 1, 2])
    func observedNativeErrorSurvivesFinishCloseAndLateCallback(_ cancelledFirst: Bool, _ callback: Int) {
        let gate = HanlinAppleRoomPlanCallbackGate()
        let observed = HanlinAppleRoomPlanNativeError(domain: "RoomPlanObserved", code: String(Int64.min))
        let late = HanlinAppleRoomPlanNativeError(domain: "LaterNativeCallback", code: "2")
        if cancelledFirst { gate.finish(.cancelled) }
        switch callback {
        case 0: gate.ended(error: observed)
        case 1: #expect(!gate.shouldProcess(error: observed))
        default: gate.processed(error: observed)
        }
        gate.finish(.timedOut); gate.finish(.cancelled)
        gate.processed(error: late)
        gate.close()
        gate.ended(error: late); gate.processed(error: late)
        #expect(!gate.shouldProcess(error: late))
        let facts = gate.read()
        #expect(!facts.open)
        #expect(facts.nativeError == observed)
        #expect(facts.termination.first == (cancelledFirst ? .cancelled : .nativeError))
        #expect(facts.termination.cancellationObserved)
    }

    @Test
    func cancellationFencesSynchronousNativeProcessingDecision() {
        let gate = HanlinAppleRoomPlanCallbackGate()
        gate.began(); gate.cancelProcessing()
        #expect(!gate.shouldProcess(error: nil))
        let facts = gate.read()
        #expect(facts.started && facts.ended)
        #expect(!facts.processingAccepted && !facts.processingCompleted)
    }

    @Test
    func lateProcessingCompletionRetainsItsOwnObservedFact() {
        let gate = HanlinAppleRoomPlanCallbackGate()
        #expect(gate.shouldProcess(error: nil))
        gate.cancelProcessing(); gate.processed()
        let facts = gate.read()
        #expect(facts.processingAccepted && facts.processingCompleted)
        #expect(!facts.allowsProcessing)
        #expect(!gate.shouldProcess(error: nil))
    }

    @Test
    func closedCallbackFenceCannotInventLateCompletion() {
        let gate = HanlinAppleRoomPlanCallbackGate()
        gate.close(); gate.began(); gate.ended(); gate.processed()
        #expect(!gate.shouldProcess(error: nil))
        let facts = gate.read()
        #expect(!facts.open && !facts.started && !facts.ended)
        #expect(!facts.processingAccepted && !facts.processingCompleted)
    }

    @Test
    func callbackDecisionStateIsSafeAcrossConcurrentNativeQueues() async {
        let gate = HanlinAppleRoomPlanCallbackGate()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<64 {
                group.addTask { gate.began(); gate.ended(); _ = gate.shouldProcess(error: nil); gate.processed() }
            }
        }
        gate.close()
        let facts = gate.read()
        #expect(facts.started && facts.ended && facts.processingAccepted && facts.processingCompleted)
        #expect(!facts.open)
    }

    @Test(arguments: HanlinAppleRoomPlanTermination.allCases)
    func revocationRemovesReadGeometryAndLocatorsButPreservesEffects(_ cause: HanlinAppleRoomPlanTermination) throws {
        let original = Self.receipt(cause)
        let failure = HanlinAppleRoomPlanNativeError(domain: "OriginalHostFixture", code: "-1")
        let redacted = original.redactingForContextFailure(failure)
        #expect(redacted.termination == original.termination)
        #expect(redacted.startedAt == original.startedAt && redacted.finishedAt == original.finishedAt)
        #expect(redacted.room == nil)
        #expect(redacted.exports.count == 1 && redacted.exports[0].fileURL == nil)
        #expect(redacted.exports[0].state == .committed)
        #expect(redacted.exports[0].byteCount == original.exports[0].byteCount)
        #expect(redacted.exports[0].sha256 == original.exports[0].sha256)
        #expect(redacted.startRequested == original.startRequested)
        #expect(redacted.stopRequested == original.stopRequested)
        #expect(redacted.nativeStartObserved == original.nativeStartObserved)
        #expect(redacted.nativeEndObserved == original.nativeEndObserved)
        #expect(redacted.nativeProcessingAccepted == original.nativeProcessingAccepted)
        #expect(redacted.nativeProcessingCompleted == original.nativeProcessingCompleted)
        #expect(redacted.cleanupDeadlineExpired == original.cleanupDeadlineExpired)
        #expect(redacted.dismissalCompleted == original.dismissalCompleted)
        #expect(redacted.cancellationObserved == original.cancellationObserved)
        #expect(redacted.contextError == failure && !redacted.automaticRetryAllowed)
    }

    @Test
    func canonicalDTOCodecKeepsFractionsAndExactNativeIntegerStrings() throws {
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(Self.receipt(.completed))
        let value = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((value["startedAt"] as? String)?.contains(".125") == true)
        let room = try #require(value["room"] as? [String: Any])
        #expect(room["version"] as? String == String(Int64.max))
        #expect(room["story"] as? String == String(Int64.min))
        let outputs = try #require(value["exports"] as? [[String: Any]])
        #expect(outputs[0]["byteCount"] as? String == "9007199254740993")
    }

    #if canImport(simd)
    @Test
    func originalSIMDFloatValuesAndColumnOrderArePreserved() throws {
        let vector = SIMD3<Float>(-1.25, 0, 123.125)
        let projectedVector = try roomPlanVector3(vector)
        #expect(projectedVector == [-1.25, 0, 123.125])
        let matrix = simd_float4x4(columns: (SIMD4<Float>(1, 2, 3, 4), SIMD4<Float>(5, 6, 7, 8),
                                            SIMD4<Float>(9, 10, 11, 12), SIMD4<Float>(13, 14, 15, 16)))
        let projectedMatrix = try roomPlanTransform(matrix)
        #expect(projectedMatrix == [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]])
    }

    @Test(arguments: [Float.nan, Float.infinity, -Float.infinity])
    func invalidNativeNumbersAreNotFabricatedIntoJSON(_ value: Float) throws {
        #expect(throws: HanlinAppleRoomPlanError.unavailable("non_finite_native_geometry")) {
            try roomPlanVector3(SIMD3<Float>(value, 0, 1))
        }
    }
    #endif

    @Test @MainActor
    func passiveCapabilitiesDoNotConstructACaptureSession() {
        let facts = HanlinAppleVisionService().roomPlanCapabilities()
        #expect(!facts.captureSessionCreated)
        #expect(facts.requiresExplicitStart && facts.requiresCurrentUISession && facts.requiresPhysicalDevice)
        #expect(facts.exportFormats == HanlinAppleRoomPlanExportFormat.allCases)
        #if !os(iOS)
        #expect(!facts.platformSupported && !facts.hardwareSupported)
        #endif
    }

    @Test(arguments: HanlinAppleRoomPlanOperation.allCases)
    func descriptorUsesOriginalFamilyAndStrictNativeRequest(_ operation: HanlinAppleRoomPlanOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.roomPlanOperations.first { $0.operationID == operation.operationID })
        #expect(descriptor.family == "roomplan")
        let request = try descriptor.requestSchemaObject()
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys)
        #expect(request["additionalProperties"] as? Bool == false)
        #expect(properties["budget"] == nil && properties["outputURLs"] == nil && properties["grant"] == nil)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_ROOMPLAN_OUTPUT"] != nil,
                   "Requires the owned original schema/TypeScript export directory."))
    @MainActor
    func exportActualSchemasAndOriginalDTOFixtures() throws {
        let path = try #require(ProcessInfo.processInfo.environment["HANLIN_ROOMPLAN_OUTPUT"])
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let entries = HanlinAppleCapabilityCatalog.roomPlanOperations
        var schemas: [String: Any] = [:]
        var valid: [[String: Any]] = []
        var invalid: [[String: Any]] = []
        for entry in entries {
            let operation = try #require(HanlinAppleRoomPlanOperation.allCases.first { $0.operationID == entry.operationID })
            let key = operation.rawValue
            schemas[key + "Request"] = try entry.requestSchemaObject()
            schemas[key + "Response"] = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))
            let request = try Self.object(HanlinAppleRoomPlanRequest(operation: operation))
            valid.append(["schema": key + "Request", "kind": "actualRequestDTO", "value": request])
            var wrong = request; wrong["budget"] = [:]
            invalid.append(["schema": key + "Request", "value": wrong])
            wrong = request; wrong["timeoutSeconds"] = NSNull()
            invalid.append(["schema": key + "Request", "value": wrong])
        }
        valid.append(["schema": "capabilitiesResponse", "kind": "actualPassiveService",
                      "value": try Self.object(HanlinAppleVisionService().roomPlanCapabilities())])
        let complete = try Self.object(Self.receipt(.completed))
        valid.append(["schema": "capture_roomResponse", "kind": "contractFixture_notCapturedRoom_orPhysicalWrite", "value": complete])
        for cause in HanlinAppleRoomPlanTermination.allCases {
            let value = Self.receipt(cause).redactingForContextFailure(.init(domain: "HostFixture", code: "-1"))
            valid.append(["schema": "capture_roomResponse", "kind": "receiptRedactionValue_notNativeCallback",
                          "value": try Self.object(value)])
        }
        var wrong = complete; wrong["automaticRetryAllowed"] = true
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        wrong = complete; wrong["nativeProcessingCompleted"] = false
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        wrong = complete; wrong["contextError"] = ["domain": "Host", "code": "1"]
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        var room = try #require(complete["room"] as? [String: Any])
        room["version"] = 9_007_199_254_740_993 as Int64
        wrong = complete; wrong["room"] = room
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        room = try #require(complete["room"] as? [String: Any])
        room["lengthUnit"] = "centimetre"; wrong = complete; wrong["room"] = room
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        var exports = try #require(complete["exports"] as? [[String: Any]])
        exports[0]["commitAttempted"] = false; wrong = complete; wrong["exports"] = exports
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        exports = try #require(complete["exports"] as? [[String: Any]])
        exports[0].removeValue(forKey: "fileURL"); wrong = complete; wrong["exports"] = exports
        invalid.append(["schema": "capture_roomResponse", "value": wrong])
        let request = HanlinAppleRoomPlanRequest(operation: .captureRoom, isModelEnabled: false,
            exportFormats: [.nativeJSON, .usdz], usdMode: .mesh)
        valid.append(["schema": "capture_roomRequest", "kind": "actualRequestDTO", "value": try Self.object(request)])
        invalid.append(["schema": "capture_roomRequest", "value": ["operation": "capture_room", "usdMode": "mesh"]])
        invalid.append(["schema": "capture_roomRequest", "value": ["operation": "capture_room", "exportFormats": ["usdz", "usdz"]]])
        let fixture: [String: Any] = ["schemas": schemas, "valid": valid, "invalid": invalid,
            "qualification": "Actual emitted schemas and Swift DTO/value projections; no physical room/camera/native USDZ write was executed."]
        try JSONSerialization.data(withJSONObject: fixture, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("roomplan-fixtures.json"))
        try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
            .write(to: directory.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try Self.typeScript.write(to: directory.appendingPathComponent("roomplan-acceptance.ts"), atomically: true, encoding: .utf8)
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit)
    @Test(arguments: [CapturedRoom.Confidence.high, .medium, .low])
    func nativeConfidenceValuesProjectWithoutACapture(_ value: CapturedRoom.Confidence) {
        #expect(roomPlanConfidence(value).rawValue == String(describing: value))
    }

    @Test(arguments: [false, true])
    func nativeDoorStateAndIntrinsicCategoriesRemainExact(_ open: Bool) {
        let projected = roomPlanSurfaceCategory(.door(isOpen: open))
        #expect(projected.name == "door" && projected.doorIsOpen == open)
        #expect(roomPlanSurfaceCategory(.floor).name == "floor")
        #expect(roomPlanEdge(.left) == "left")
        #expect(roomPlanObjectCategory(.washerDryer) == "washerDryer")
    }

    @Test @MainActor
    func cancelledServiceEntryCannotPresentOrConstructACaptureView() async throws {
        let observation = RoomPlanPresentationObservation()
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: { observation.admission += 1 },
            present: { _, _ in observation.presented += 1 }, dismiss: { _ in observation.dismissed += 1 })
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await HanlinAppleVisionService().captureRoom(.init(operation: .captureRoom), presentation: presentation)
                Issue.record("Cancelled entry returned a capture result")
            } catch is CancellationError {} catch { Issue.record("Unexpected entry error: \(error)") }
        }
        await task.value
        #expect(observation.admission == 0 && observation.presented == 0 && observation.dismissed == 0)
    }
    #endif

    private static func receipt(_ cause: HanlinAppleRoomPlanTermination) -> HanlinAppleRoomPlanResult {
        let room = HanlinAppleRoomPlanRoom(identifier: id, version: String(Int64.max), story: String(Int64.min),
            walls: [], doors: [], windows: [], openings: [], floors: [], objects: [], sections: [])
        let output = HanlinAppleRoomPlanExportReceipt(format: .usdz, state: .committed,
            nativeEncodingCompleted: true, commitAttempted: true, byteCount: "9007199254740993",
            sha256: String(repeating: "a", count: 64), fileURL: "file:///contract-fixture.usdz")
        return .init(termination: cause, startedAt: instant, finishedAt: instant,
            startRequested: true, nativeStartObserved: true, stopRequested: true,
            nativeEndObserved: true, nativeProcessingAccepted: true, nativeProcessingCompleted: true,
            cleanupDeadlineExpired: false, dismissalCompleted: true, cancellationObserved: cause == .cancelled,
            room: cause == .completed ? room : nil, exports: [output])
    }

    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(value)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static let typeScript = """
    import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';
    const facts: HanlinAppleParameters<'roomplan.capabilities'> = { operation: 'capabilities' };
    const scan: HanlinAppleParameters<'roomplan.capture_room'> = { operation: 'capture_room', exportFormats: ['native_json', 'usdz'], usdMode: 'mesh', isModelEnabled: false };
    declare const result: HanlinAppleResult<'roomplan.capture_room'>;
    const noRetry: false = result.automaticRetryAllowed;
    const observed: boolean = result.nativeProcessingCompleted;
    const exactVersion: string | undefined = result.room?.version;
    const exactBytes: string | undefined = result.exports[0]?.byteCount;
    // @ts-expect-error: budgets are trusted Swift policy
    const injected: HanlinAppleParameters<'roomplan.capture_room'> = { ...scan, budget: {} };
    // @ts-expect-error: paths are original FileService authority
    const path: HanlinAppleParameters<'roomplan.capture_room'> = { ...scan, outputURL: 'file:///tmp/out.usdz' };
    // @ts-expect-error: passive facts accept no camera option
    const passive: HanlinAppleParameters<'roomplan.capabilities'> = { ...facts, isModelEnabled: true };
    // @ts-expect-error: only native supported formats
    const obj: HanlinAppleParameters<'roomplan.capture_room'> = { operation: 'capture_room', exportFormats: ['obj'] };
    // @ts-expect-error: exact optional is not explicit undefined
    const missing: HanlinAppleParameters<'roomplan.capture_room'> = { ...scan, timeoutSeconds: undefined };
    // @ts-expect-error: null is not omission
    const nullValue: HanlinAppleParameters<'roomplan.capture_room'> = { ...scan, usdMode: null };
    // @ts-expect-error: native version remains an exact decimal string
    const rounded: number | undefined = result.room?.version;
    // @ts-expect-error: no retry can be inferred from a receipt
    const retry: true = result.automaticRetryAllowed;
    void [facts, scan, noRetry, observed, exactVersion, exactBytes, injected, path, passive, obj, missing, nullValue, rounded, retry];
    """
}
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(UIKit)
@MainActor private final class RoomPlanPresentationObservation {
    var admission = 0
    var presented = 0
    var dismissed = 0
}
#endif
