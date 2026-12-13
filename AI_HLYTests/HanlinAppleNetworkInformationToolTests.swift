import Foundation
import Testing
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

/// Original App projection/validation fixtures only. These do not observe a
/// network, grant a permission, execute a Host call or assert Internet access.
@MainActor
@Suite("Original system Network Tool")
struct HanlinAppleNetworkInformationToolTests {
    @Test(arguments: ["{}", #"{"operationID":"system.information"}"#,
                      #"{"operationID":"system.information","parameters":{}}"#])
    func legacyEmptySystemInformationKeepsItsOriginalBinding(_ json: String) throws {
        let invocation = try AppleNativeTool.systemToolInvocation(json)
        #expect(invocation.operationID == "system.information")
        #expect(invocation.parametersJSON == "{}")
    }

    @Test(arguments: ["{}", #"{"timeoutSeconds":0.125}"#, #"{"timeoutSeconds":30}"#])
    func networkUsesTheOriginalStrictRequestWithoutOperationInjection(_ parameters: String) throws {
        let invocation = try AppleNativeTool.systemToolInvocation(
            #"{"operationID":"system.network_information","parameters":"# + parameters + "}")
        #expect(invocation.operationID == "system.network_information")
        let request = try HanlinAppleNetworkInformationRequest.decode(invocation.parametersJSON)
        let expected = try HanlinAppleNetworkInformationRequest.decode(parameters)
        #expect(request == expected)
        #expect(!invocation.parametersJSON.contains("operation"))
    }

    @Test(arguments: [
        #"{"operationID":null}"#,
        #"{"operationID":"system.future"}"#,
        #"{"operationID":"notifications.pending"}"#,
        #"{"parameters":{"timeoutSeconds":5}}"#,
        #"{"operationID":"system.information","parameters":{"timeoutSeconds":5}}"#,
        #"{"operationID":"system.network_information","parameters":null}"#,
        #"{"operationID":"system.network_information","parameters":[]}"#,
        #"{"operationID":"system.network_information","parameters":{"timeoutSeconds":0}}"#,
        #"{"operationID":"system.network_information","parameters":{"timeoutSeconds":30.001}}"#,
        #"{"operationID":"system.network_information","parameters":{"timeoutSeconds":true}}"#,
        #"{"operationID":"system.network_information","parameters":{"operation":"network_information"}}"#,
        #"{"operationID":"system.network_information","parameters":{"endpoint":"https://example.invalid"}}"#,
        #"{"operationID":"system.network_information","inputAttachments":["unissued"]}"#,
        #"{"operationID":"system.network_information","context":{"allowsAppleAPI":true}}"#
    ])
    func invalidEnvelopeOrForgedNativeOptionsAreRejected(_ json: String) {
        #expect(throws: (any Error).self) { try AppleNativeTool.systemToolInvocation(json) }
    }

    @Test func wireAdmissionUsesUTF8BeforeInvalidJSON() {
        let limit = HanlinAppleNetworkInformationRequest.maximumWireBytes + 4_096
        let json = String(repeating: "😀", count: limit / 4 + 1)
        #expect(json.count < limit && json.utf8.count > limit)
        do {
            _ = try AppleNativeTool.systemToolInvocation(json)
            Issue.record("The oversized invalid envelope was admitted.")
        } catch HanlinHostServiceError.invalidRequest(let message) {
            #expect(message == "The system request exceeds its native wire allowance.")
        } catch {
            Issue.record("Wire admission returned the wrong error: \(error)")
        }
    }

    @Test func schemaPreservesOptionalSelectionAndOriginalNativeParameters() throws {
        let schema = AppleNativeTool.systemToolSchema()
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operationID", "parameters"])
        let operation = try #require(properties["operationID"] as? [String: Any])
        #expect(operation["enum"] as? [String] == ["system.information", "system.network_information",
            "system.haptics_capabilities", "system.play_haptic_pattern"])
        let required = schema["required"] as? [String] ?? []
        #expect(required.isEmpty)
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let alternatives = try #require(parameters["anyOf"] as? [[String: Any]])
        #expect(alternatives.count == 3)
        let actual = try #require(alternatives.first)
        let expected = try HanlinAppleCapabilityCatalog.networkInformation.requestSchemaObject()
        #expect(try JSONSerialization.data(withJSONObject: actual, options: [.sortedKeys])
            == JSONSerialization.data(withJSONObject: expected, options: [.sortedKeys]))
    }

    @Test(arguments: HanlinAppleNetworkStatus.allCases)
    func everyNativeStatusKeepsItsMeaningWithoutAnOnlineClaim(_ status: HanlinAppleNetworkStatus) throws {
        let json = try Self.fixture(status: status)
        let block = try #require(AppleNativeTool.networkInformationResultBlocks(json: json).first)
        #expect(block.body == RuntimeL10n.appleNative("networkNative.status." + status.rawValue))
        #expect(block.footnote == RuntimeL10n.appleNative("networkNative.pathMeaning"))
        #expect(block.actions.count == 1 && block.actions.first?.type == .copyText)
        #expect(block.actions.first?.text == json)
        #expect(block.children.flatMap(\.items).allSatisfy { $0.actions.isEmpty })
    }

    @Test func optionalValuesStayAbsentWhileExplicitFalseAndUnknownStayVisible() throws {
        let absent = try #require(AppleNativeTool.networkInformationResultBlocks(json: Self.fixture()).first)
        let ultra = RuntimeL10n.appleNative("networkNative.ultraConstrained")
        let quality = RuntimeL10n.appleNative("networkNative.linkQuality")
        let reason = RuntimeL10n.appleNative("networkNative.unsatisfiedReason")
        #expect(!absent.keyValues.contains { [ultra, quality, reason].contains($0.key) })
        let explicit = try #require(AppleNativeTool.networkInformationResultBlocks(
            json: Self.fixture(extra: ["isUltraConstrained": false, "linkQuality": "unknown"])).first)
        #expect(explicit.keyValues.contains { $0.key == ultra && $0.value == RuntimeL10n.string("No") })
        #expect(explicit.keyValues.contains {
            $0.key == quality && $0.value == RuntimeL10n.appleNative("networkNative.quality.unknown")
        })
    }

    @Test(arguments: HanlinAppleNetworkUnsatisfiedReason.allCases)
    func nativeUnsatisfiedReasonIsShownOnlyWithItsUnsatisfiedPath(_ reason: HanlinAppleNetworkUnsatisfiedReason) throws {
        let key = RuntimeL10n.appleNative("networkNative.unsatisfiedReason")
        let actual = try #require(AppleNativeTool.networkInformationResultBlocks(
            json: Self.fixture(status: .unsatisfied, extra: ["unsatisfiedReason": reason.rawValue])).first)
        #expect(actual.keyValues.contains {
            $0.key == key && $0.value == RuntimeL10n.appleNative("networkNative.reason." + reason.rawValue)
        })
        // Malformed historical data must not add a denied reason to a satisfied path.
        let mismatch = try #require(AppleNativeTool.networkInformationResultBlocks(
            json: Self.fixture(extra: ["unsatisfiedReason": reason.rawValue])).first)
        #expect(!mismatch.keyValues.contains { $0.key == key })
    }

    @Test func availableInterfacesKeepNativeOrderAndIdentitySeparateFromUsedTypes() throws {
        let interfaces: [[String: Any]] = [
            ["name": "en9", "index": 9, "type": "wired_ethernet"],
            ["name": "en0", "index": 4, "type": "wifi"],
            ["name": "en9", "index": 9, "type": "wired_ethernet"]
        ]
        let root = try #require(AppleNativeTool.networkInformationResultBlocks(
            json: Self.fixture(extra: ["availableInterfaces": interfaces, "usedInterfaceTypes": ["wifi"]])).first)
        #expect(root.children.count == 2)
        let available = root.children[0], used = root.children[1]
        #expect(available.items.map(\.title) == ["en9", "en0", "en9"])
        #expect(Set(available.items.map(\.id)).count == 3)
        #expect(available.items.map(\.body) == [9, 4, 9].map {
            Optional(RuntimeL10n.appleNative("networkNative.interfaceIndex") + ": " + String($0))
        })
        #expect(used.items.map(\.title) == [RuntimeL10n.appleNative("networkNative.interface.wifi")])
        #expect(available.items[0].subtitle == RuntimeL10n.appleNative("networkNative.interface.wired_ethernet"))
    }

    @Test func emptyNativeInterfaceArraysHaveExplicitIndependentEmptyStates() throws {
        let root = try #require(AppleNativeTool.networkInformationResultBlocks(json: Self.fixture()).first)
        #expect(root.children.count == 2 && root.children.allSatisfy { $0.items.isEmpty })
        #expect(root.children[0].body == RuntimeL10n.appleNative("networkNative.noAvailableInterfaces"))
        #expect(root.children[1].body == RuntimeL10n.appleNative("networkNative.noUsedInterfaceTypes"))
    }

    @Test func originalDTODatePrecisionAndAllBooleanFactsAreRetained() throws {
        let json = try Self.fixture(extra: [
            "observedAt": "2026-12-04T11:00:00.123456Z", "isExpensive": true,
            "isConstrained": false, "supportsIPv4": false, "supportsIPv6": true, "supportsDNS": false
        ])
        let native = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleNetworkInformation.self, from: Data(json.utf8))
        let expectedDate = try JSONDecoder().decode(String.self,
            from: HanlinAppleJSONValueTransport.encodedDTOData(native.observedAt))
        let root = try #require(AppleNativeTool.networkInformationResultBlocks(json: json).first)
        #expect(expectedDate.contains("."))
        #expect(root.keyValues.contains {
            $0.key == RuntimeL10n.appleNative("networkNative.observedAt") && $0.value == expectedDate
        })
        for (key, value) in [("expensive", true), ("constrained", false),
                             ("supportsIPv4", false), ("supportsIPv6", true), ("supportsDNS", false)] {
            #expect(root.keyValues.contains {
                $0.key == RuntimeL10n.appleNative("networkNative." + key)
                    && $0.value == RuntimeL10n.string(value ? "Yes" : "No")
            })
        }
    }

    private static func fixture(status: HanlinAppleNetworkStatus = .satisfied,
                                extra: [String: Any] = [:]) throws -> String {
        var object: [String: Any] = [
            "observedAt": "2026-12-04T11:00:00Z", "status": status.rawValue,
            "isExpensive": false, "isConstrained": false, "supportsIPv4": true,
            "supportsIPv6": true, "supportsDNS": true,
            "availableInterfaces": [], "usedInterfaceTypes": []
        ]
        if status == .unsatisfied { object["unsatisfiedReason"] = "not_available" }
        object.merge(extra) { _, new in new }
        return String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }
}
