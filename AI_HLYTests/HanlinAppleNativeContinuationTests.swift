import Foundation
import MusicKit
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original Apple native continuation integration", .serialized)
@MainActor
struct HanlinAppleNativeContinuationTests {
    private func context() -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            attachmentResolver: { _ in
                Issue.record("A navigation-only continuation must never read an attachment.")
                return Data()
            })
    }

    private func object(_ json: String) throws -> HanlinObject<HanlinJSONValue> {
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            throw HanlinContractError.invalidSchema(reason: "Expected an object fixture.")
        }
        return value
    }

    @Test func allAppleNativeScreensAreInTheOriginalModuleAndCanonicalRegistriesExactlyOnce() {
        let ids = [HanlinAppleMusicRoute.appID, HanlinAppleScreenCaptureRoute.appID, HanlinAppleContactsRoute.appID]
        let modules = BuiltinAppsIndex.modules()
        let registrations = BuiltinCanonicalRegistrations.all
        let screenFiles = HanlinAppleScreenCaptureRegistration().descriptor.capabilities.first { $0.id.rawValue == "files" }
        #expect(screenFiles?.risk == .write)
        for id in ids {
            #expect(modules.filter { $0.manifest.id == id }.count == 1)
            #expect(registrations.filter { $0.appID.rawValue == id }.count == 1)
        }
        #expect(modules.first { $0.manifest.id == HanlinAppleMusicRoute.appID }?.manifest.requiredCapabilities.contains("music") == true)
        #expect(modules.first { $0.manifest.id == HanlinAppleScreenCaptureRoute.appID }?.manifest.requiredCapabilities.contains("screen_capture") == true)
    }

    @Test(arguments: ["authorized", "limited", "denied", "notDetermined"])
    func contactRowsCannotConfuseGroupIdentifiersOrReusePermission(_ authorization: String) throws {
        let json = #"{"operation":"search","committed":false,"authorizationStatus":"\#(authorization)","contacts":[{"identifier":"same-id","displayName":"Contact","contactType":"person","imageAvailable":false,"fields":{}}],"groups":[{"identifier":"same-id","name":"Group"}],"containers":[{"identifier":"same-id","name":"Container","type":1,"isDefault":false}],"affectedIdentifiers":[]}"#
        let result = try JSONDecoder().decode(HanlinContactOperationResult.self, from: Data(json.utf8))
        let items = AppleNativeTool.contactResultItems(result)
        #expect(items.count == 3 && Set(items.map(\.id)).count == 3)
        #expect(items.dropFirst().allSatisfy { !$0.actions.contains { $0.type == .openAppRoute } })
        let routes = items.first?.actions.filter { $0.type == .openAppRoute } ?? []
        if ["authorized", "limited"].contains(authorization) {
            let route = try #require(routes.first?.route)
            #expect(route.appID == HanlinAppleContactsRoute.appID)
            #expect(route.payload.values.count == 1)
            #expect(route.payload.string("identifier") == "same-id")
        } else {
            #expect(routes.isEmpty)
        }
        if authorization == "limited" {
            let action = try #require(AppleNativeTool.contactAccessAction(result))
            #expect(action.type == .openAppRoute)
            #expect(action.route?.payload.values.isEmpty == true)
        } else {
            #expect(AppleNativeTool.contactAccessAction(result) == nil)
        }
    }

    @Test func builtinContinuationsDoNotRequestPermissionOrStartCapture() async throws {
        let musicBefore = MusicAuthorization.currentStatus
        let screenBefore = try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: .capabilities),
            ownerID: "continuation-integration-test")
        for (kind, json): (AppleNativeTool.Kind, String) in [
            (.music, #"{"operationID":"music.request_authorization","parameters":{}}"#),
            (.screenCapture, #"{"operationID":"screen_capture.request_selection","parameters":{"source":"fullDisplay","capturesAudio":false,"samplingIntervalSeconds":0}}"#)
        ] {
            let result = await AppleNativeTool(kind: kind).execute(argumentsJSON: json, context: context())
            #expect(result.outcome == .rejectedByAvailability)
            let value = try object(result.modelText)
            #expect(value["operationExecuted"] == .bool(false))
            #expect(value["continuationScope"] == .string("nativeApplicationSession"))
            let action = try #require(result.uiBlocks.flatMap(\.actions).first { $0.type == .openAppRoute })
            let route = try #require(action.route)
            if kind == .music {
                try HanlinAppleMusicRoute.validate(route)
                #expect(route.payload.values.isEmpty)
            } else {
                let request = try #require(try HanlinAppleScreenCaptureRoute.request(from: route))
                #expect(request.operation == .requestSelection && request.sessionID == nil)
                #expect(request.source == .fullDisplay && request.capturesAudio == false)
                #expect(request.samplingIntervalSeconds == 0)
            }
        }
        let screenAfter = try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: .capabilities),
            ownerID: "continuation-integration-test")
        #expect(MusicAuthorization.currentStatus == musicBefore)
        #expect(screenAfter.status.sessionID == screenBefore.status.sessionID)
        #expect(screenAfter.status.phase == screenBefore.status.phase)
    }

    @Test(arguments: [
        #"{"operationID":"music.request_authorization","parameters":{"operation":"play"}}"#,
        #"{"operationID":"music.request_authorization","parameters":{"ownerID":"other"}}"#,
        #"{"operationID":"music.request_authorization","parameters":{"canPresentUI":true}}"#,
        #"{"operationID":"music.request_authorization","parameters":{"sessionID":"other"}}"#,
        #"{"operationID":"screen_capture.request_selection","parameters":{"source":"fullDisplay","sessionID":"00000000-0000-0000-0000-000000000001"}}"#,
        #"{"operationID":"screen_capture.request_selection","parameters":{}}"#,
        #"{"operationID":"screen_capture.request_selection","parameters":{"source":"fullDisplay","backend":"replayKit"}}"#
    ])
    func invalidContinuationClaimsAreRejectedBeforeAnAppRouteIsReturned(_ json: String) async throws {
        let values = try object(json)
        guard case let .string(operationID)? = values["operationID"] else { Issue.record("Invalid fixture"); return }
        let kind: AppleNativeTool.Kind = operationID.hasPrefix("music.") ? .music : .screenCapture
        let result = await AppleNativeTool(kind: kind).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute })
    }

    @Test func failedOutputStatesRemainIncompleteEvenWhenTheStreamIsCapturing() throws {
        var status = HanlinScreenCaptureStatus()
        status.phase = .capturing
        func encoded(_ value: HanlinScreenCaptureStatus) throws -> String {
            try HanlinSystemServicesBroker.screenCaptureJSON(HanlinScreenCaptureResult(operation: .status, status: value))
        }
        #expect(!AppleNativeTool.screenCaptureResultIsIncomplete(try encoded(status)))
        status.recording = .failed
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(try encoded(status)))
        status.recording = .inactive; status.buffering = .failed
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(try encoded(status)))
        status.buffering = .inactive; status.lastError = "Native stop failed after a committed recording."
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(try encoded(status)))
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete("{}"))
    }

    @Test func committedOutputWithoutAnOriginalFileGrantCannotBecomeSuccess() throws {
        var status = HanlinScreenCaptureStatus(); status.phase = .stopped
        var response = try object(HanlinSystemServicesBroker.screenCaptureJSON(
            HanlinScreenCaptureResult(operation: .stop, status: status)))
        let output = HanlinAppleScreenCaptureHostOutput(nativeReceipt: .object(["committed": .bool(true)]),
            file: nil, artifactReceipt: nil, registrationError: "Original file grant unavailable.",
            namingError: nil, automaticRetryAllowed: false)
        response["hostOutputs"] = try HanlinSystemServicesBroker.screenCaptureHostOutputValues([output])
        let json = String(decoding: try HanlinJSONValue.object(response).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let decoded = try HanlinSystemServicesBroker.screenCaptureHostOutputs(json)
        #expect(decoded.first?.nativeReceipt == .object(["committed": .bool(true)]))
        guard case let .array(wireOutputs)? = response["hostOutputs"],
              case let .object(wireOutput)? = wireOutputs.first,
              case let .object(wireReceipt)? = wireOutput["nativeReceipt"] else {
            Issue.record("Expected the original receipt as ordinary native JSON."); return
        }
        #expect(wireReceipt["committed"] == .bool(true))
        #expect(wireReceipt["type"] == nil)
        #expect(AppleNativeTool.screenCaptureResultIsIncomplete(json))
        let blocks = try AppleNativeTool.screenCaptureResultBlocks(json: json)
        #expect(blocks.first?.type == .error)
        #expect(blocks.flatMap(\.actions).contains { $0.type == .copyText && $0.text == json })
    }
}
