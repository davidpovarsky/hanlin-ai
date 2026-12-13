#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import Testing
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original MessageUI tool and native continuation", .serialized)
@MainActor
struct HanlinAppleMessageComposeToolIntegrationTests {
    private func context(composer: HanlinJSONValue? = nil) -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            composerConfiguration: composer, attachmentResolver: { _ in
                Issue.record("A composition continuation must never read a file or issue an attachment grant.")
                return Data()
            })
    }

    @Test(arguments: ["prepare_mail", "prepare_message"])
    func preparationReturnsOnlyTheOriginalReviewRoute(operation: String) async throws {
        let arguments = #"{"operationID":"message_compose.\#(operation)","parameters":{"recipients":["example@example.test"],"body":"שלום","attachments":[{"inputIndex":0,"fileName":"report.pdf","typeIdentifier":"com.adobe.pdf"}]}}"#
        let result = await AppleNativeTool(kind: .messageCompose).execute(argumentsJSON: arguments, context: context())
        #expect(result.outcome == .rejectedByAvailability)
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(result.modelText.utf8), limits: .unbounded) else {
            Issue.record("Expected a structured continuation receipt."); return
        }
        #expect(value["operationExecuted"] == .bool(false))
        #expect(value["submissionOccurred"] == .bool(false))
        #expect(value["continuationScope"] == .string("nativeApplicationSession"))
        let action = try #require(result.uiBlocks.flatMap(\.actions).first { $0.type == .openAppRoute })
        let route = try #require(action.route)
        #expect(route.appID == HanlinAppleMessageComposeRoute.appID)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        let request = try #require(try HanlinAppleMessageComposeRoute.request(from: route))
        #expect(request.operation.rawValue == operation && request.body == "שלום")
        #expect(request.recipients == ["example@example.test"])
        #expect(request.attachments?.first?.fileName == "report.pdf")
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openURL })
    }

    @Test(arguments: [
        #"{"operationID":"message_compose.prepare_mail","inputAttachments":["attachment"],"parameters":{}}"#,
        #"{"operationID":"message_compose.prepare_mail","parameters":{"operation":"prepare_message"}}"#,
        #"{"operationID":"message_compose.prepare_mail","parameters":{"canPresentUI":true}}"#,
        #"{"operationID":"message_compose.send","parameters":{}}"#
    ])
    func invalidAuthorityOrSendClaimsReturnNoNavigation(json: String) async {
        let result = await AppleNativeTool(kind: .messageCompose).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute })
    }

    @Test func untouchedComposerPreservesNativeAndModelDefaults() async throws {
        let config = AppleNativeTool.messageComposeComposer.defaultValues
        let arguments = #"{"operationID":"message_compose.prepare_mail","parameters":{"subject":"Original","body":"<b>Body</b>","isHTML":true}}"#
        let result = await AppleNativeTool(kind: .messageCompose).execute(argumentsJSON: arguments, context: context(composer: config))
        let route = try #require(result.uiBlocks.flatMap(\.actions).first?.route)
        let request = try #require(try HanlinAppleMessageComposeRoute.request(from: route))
        #expect(request.subject == "Original" && request.isHTML == true)
        var missing: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyMessageComposeComposer(configuration: [
            "messageSubjectMode": .string("model"), "mailBodyFormat": .string("model")
        ], operationID: "message_compose.prepare_mail", parameters: &missing)
        #expect(missing["subject"] == nil && missing["isHTML"] == nil)
    }

    @Test func explicitComposerOverridesRemainDistinctFromAbsence() throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["subject": .string("Original"), "isHTML": .bool(true)]
        try AppleNativeTool.applyMessageComposeComposer(configuration: [
            "messageSubjectMode": .string("replace"), "messageSubject": .string("חדש"),
            "mailBodyFormat": .string("plain")
        ], operationID: "message_compose.prepare_mail", parameters: &parameters)
        #expect(parameters["subject"] == .string("חדש") && parameters["isHTML"] == .bool(false))
        try AppleNativeTool.applyMessageComposeComposer(configuration: ["messageSubjectMode": .string("clear")],
            operationID: "message_compose.prepare_message", parameters: &parameters)
        #expect(parameters["subject"] == .string(""))
        var discovery: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyMessageComposeComposer(configuration: ["messageSubjectMode": .string("clear")],
            operationID: "message_compose.capabilities", parameters: &discovery)
        #expect(discovery.isEmpty)
    }

    @Test func passiveAvailabilityUsesNativeBooleansAndHasNoComposeAction() throws {
        let values = HanlinAppleMessageComposeCapabilities(canSendMail: true, canSendText: false,
            canSendSubject: false, canSendAttachments: true)
        let json = String(decoding: try JSONEncoder().encode(values), as: UTF8.self)
        let blocks = try AppleNativeTool.messageComposeResultBlocks(json: json)
        let rows = blocks.flatMap(\.keyValues)
        #expect(rows.count == 4)
        #expect(rows.first { $0.id == "mail" }?.value == RuntimeL10n.appleNative("messageComposeNative.available"))
        #expect(rows.first { $0.id == "text" }?.value == RuntimeL10n.appleNative("messageComposeNative.unavailable"))
        #expect(blocks.flatMap(\.actions).isEmpty)
    }

    @Test func moduleAndCanonicalProviderAreRegisteredExactlyOnce() {
        let id = HanlinAppleMessageComposeRoute.appID
        #expect(BuiltinAppsIndex.modules().filter { $0.manifest.id == id }.count == 1)
        #expect(BuiltinCanonicalRegistrations.all.filter { $0.appID.rawValue == id }.count == 1)
        #expect(BuiltinCanonicalRegistrations.all.filter { $0.appID.rawValue == id }.count == 1)
        #expect(BuiltinAppsIndex.modules().first { $0.manifest.id == id }?.manifest.requiredCapabilities.contains("message_compose") == true)
    }

    @Test func schemaExposesNativeOperationsWithoutResourceHandlesOrSend() throws {
        let schema = AppleNativeTool(kind: .messageCompose).openAIToolSchema()
        let function = try #require(schema["function"] as? [String: Any])
        let parameters = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(parameters["properties"] as? [String: Any])
        #expect(properties["inputAttachments"] == nil && properties["path"] == nil)
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(Set(ids) == Set(HanlinAppleMessageComposeOperation.allCases.map(\.operationID)))
        #expect(!ids.contains("message_compose.send"))
    }

    @Test func genericHostRefusesPreparationEvenWithNativeCapability() async {
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: "message_compose.prepare_mail",
                parametersJSON: "{}", context: .forAgent())
            Issue.record("The JSON Host must require the original visible typed continuation.")
        } catch let HanlinHostServiceError.invalidCallerContext(reason) {
            #expect(reason == "Message composition requires the original visible NativeApp continuation.")
        } catch { Issue.record("Unexpected Host admission failure: \(error)") }
    }
}
#endif
