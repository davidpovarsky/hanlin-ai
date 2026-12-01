import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptExtensions
import Security
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinWorkflowProtectedInputTests {
    private func namespace(_ space: String = "original") throws -> HanlinConversationNamespace {
        try .init(app: "vault-tests", account: "owner", workspace: "workspace", space: space)
    }
    private func keychain(service: String) -> HanlinKeychainCredentialStore {
        .init(service: service, accessGroup: nil, synchronizable: false, accessibility: .afterFirstUnlock)
    }
    private func removeTestService(_ service: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecUseDataProtectionKeychain as String: true] as CFDictionary)
    }

    @Test func nativeVaultPreservesTypesWithoutPuttingPasswordsInRecordsOrExports() throws {
        let service = "com.hanlin.tests.workflow." + UUID().uuidString, profileID = UUID()
        defer { removeTestService(service) }
        let vault = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace(),
            keychain: keychain(service: service), requireAuthority: {})
        let secret = "unique-workflow-password-" + UUID().uuidString
        let inputs: HanlinJSONValue = .object(["ownerPassword": .string(secret), "count": .integer(7),
            "accessCode": .integer(819274)])
        let schema: HanlinJSONValue = .object(["type": .string("object"), "properties": .object([
            "accessCode": .object(["type": .string("integer"), "writeOnly": .bool(true)])])])
        let protected = try vault.protect(inputs, schema: schema)
        let serialized = String(decoding: try protected.canonicalJSONData(), as: UTF8.self)
        #expect(!serialized.contains(secret) && !serialized.contains("819274"))
        #expect(serialized.contains("$hanlin.workflow.secret.v1"))
        #expect(try vault.resolve(protected) == inputs)
        let echoed = try vault.protect(.object(["ordinaryOutput": .string("Returned " + secret)]))
        #expect(!String(decoding: try echoed.canonicalJSONData(), as: UTF8.self).contains(secret))

        var definition = HanlinAgentWorkflowDefinition(title: "Protected defaults")
        definition.defaultInputs = ["password": .string(secret)]
        var profile = HanlinAgentProfile(id: profileID, name: "Owner", model: .init(provider: "fixture", modelID: "base"))
        profile.workflows = [definition]
        let protectedProfile = try vault.protect(profile)
        #expect(!String(decoding: try protectedProfile.exportedData(), as: UTF8.self).contains(secret))
        #expect(try vault.resolve(protectedProfile.workflows[0].defaultInputs["password"]!) == .string(secret))
    }

    @Test func triggerReceiptsAndDerivedTaskRetainOnlyOriginalVaultReferences() throws {
        let service = "com.hanlin.tests.trigger." + UUID().uuidString, profileID = UUID()
        defer { removeTestService(service) }
        let vault = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace(),
            keychain: keychain(service: service), requireAuthority: {})
        let secret = "event-password-" + UUID().uuidString
        let trigger = HanlinAgentTriggerDefinition(title: "Protected event", enabled: true, eventKind: .dataChanged,
            target: .agent, task: .reference("/event/payload/password"))
        let profile = HanlinAgentProfile(id: profileID, name: "Owner",
            model: .init(provider: "fixture", modelID: "base"), triggers: [trigger])
        let event = HanlinAgentTriggerEvent(id: "actual-event", kind: .dataChanged, sourceID: "original-host",
            payload: .object(["password": .string(secret)]))
        let delivery = try HanlinAgentTriggerDelivery(trigger: trigger, ownerProfileID: profileID,
            profile: profile, event: event)
        let protected = try vault.protect(delivery)
        let encoded = try JSONEncoder().encode(protected)
        #expect(!String(decoding: encoded, as: UTF8.self).contains(secret))
        #expect(protected.task == nil && protected.protectedTask != nil)
        let task = try #require(protected.protectedTask)
        #expect(try vault.resolve(task) == .string(secret))
        #expect(try vault.resolve(protected.inputs) == event.payload)
    }

    @Test func referencesStayBoundToAgentHostAndCurrentExecutionAuthority() throws {
        let service = "com.hanlin.tests.workflow." + UUID().uuidString, profileID = UUID()
        defer { removeTestService(service) }
        var current = true
        let original = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace(),
            keychain: keychain(service: service), requireAuthority: {
                guard current else { throw HanlinHostError.staleContext }
            })
        let value = try original.protect(.object(["password": .string("only-original-owner")]))
        let reopened = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace("another-conversation"),
            keychain: keychain(service: service), requireAuthority: {})
        #expect(try reopened.resolve(value) == .object(["password": .string("only-original-owner")]))
        let otherAgent = try HanlinWorkflowProtectedInputs(profileID: UUID(), namespace: namespace(),
            keychain: keychain(service: service), requireAuthority: {})
        #expect(throws: (any Error).self) { try otherAgent.resolve(value) }
        let otherHost = try HanlinWorkflowProtectedInputs(profileID: profileID,
            namespace: .init(app: "other-host", account: "owner", workspace: "workspace", space: "original"),
            keychain: keychain(service: service), requireAuthority: {})
        #expect(throws: (any Error).self) { try otherHost.resolve(value) }
        current = false
        #expect(throws: HanlinHostError.staleContext) { try original.resolve(value) }
    }

    @Test func temporarySecretLivesOnlyInOriginalTransientRowAndCannotSurviveClear() throws {
        let row = ChatRecords(name: "Temporary", type: "chat"), profileID = UUID()
        let service = "com.hanlin.tests.workflow.unused." + UUID().uuidString
        let original = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace(),
            keychain: keychain(service: service), temporaryConversation: row, requireAuthority: {})
        let value = try original.protect(.object(["password": .string("temporary-original-only")]))
        #expect(row.agentTransientWorkflowSecrets.count == 1)
        #expect(row.agentSDKRecordData == nil && row.agentChildSDKRecordsData == nil)
        let reopened = try HanlinWorkflowProtectedInputs(profileID: profileID, namespace: namespace(),
            keychain: keychain(service: service), temporaryConversation: row, requireAuthority: {})
        #expect(try reopened.resolve(value) == .object(["password": .string("temporary-original-only")]))
        row.agentTransientWorkflowSecrets = [:]
        #expect(throws: HanlinWorkflowInputUnavailable.self) { try reopened.resolve(value) }
        #expect(!String(decoding: try value.canonicalJSONData(), as: UTF8.self).contains("temporary-original-only"))
    }
}
