import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Network)
import Network

@Suite("Original system Network information")
struct HanlinAppleNetworkTests {
    @Test(arguments: ["{}", #"{"timeoutSeconds":0.001}"#, #"{"timeoutSeconds":5}"#, #"{"timeoutSeconds":30}"#])
    func requestDefaultsAndAcceptedBounds(json: String) throws {
        let request = try HanlinAppleNetworkInformationRequest.decode(json)
        try request.validate()
        if json == "{}" { #expect(request.timeoutSeconds == 5) }
        let bytes = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(HanlinAppleNetworkInformationRequest.self, from: bytes)
        #expect(decoded == request)
    }

    @Test(arguments: ["", "[]", "null", "true",
        #"{"timeoutSeconds":null}"#, #"{"timeoutSeconds":true}"#,
        #"{"timeoutSeconds":"5"}"#, #"{"timeoutSeconds":-1}"#,
        #"{"timeoutSeconds":0}"#, #"{"timeoutSeconds":30.01}"#,
        #"{"endpoint":"https://example.invalid"}"#, #"{"permissions":["network"]}"#,
        #"{"status":"satisfied"}"#, #"{"operation":"system.information"}"#,
        #"{"timeoutSeconds":5,"extra":1}"#, #"{"timeoutSeconds":{"value":5}}"#])
    func malformedWireNeverStartsAPath(json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleNetworkInformationRequest.decode(json) }
    }

    @Test(arguments: [0.0, -1.0, 30.01, Double.infinity, -Double.infinity, Double.nan])
    func typedNonfiniteOrInvalidTimeoutsAreRejected(timeout: Double) {
        #expect(throws: HanlinAppleNetworkError.invalidRequest("timeout_seconds")) {
            try HanlinAppleNetworkInformationRequest(timeoutSeconds: timeout).validate()
        }
    }

    @Test func wireBudgetCountsUTF8BeforeAllocatingJSON() throws {
        let limit = HanlinAppleNetworkInformationRequest.maximumWireBytes
        let exact = "{}" + String(repeating: " ", count: limit - 2)
        let accepted = try HanlinAppleNetworkInformationRequest.decode(exact)
        #expect(accepted.timeoutSeconds == 5)
        let multibyte = String(repeating: "א", count: limit / 2 + 1)
        #expect(multibyte.count <= limit)
        #expect(multibyte.utf8.count > limit)
        #expect(throws: HanlinAppleNetworkError.invalidRequest("request_byte_limit")) {
            try HanlinAppleNetworkInformationRequest.decode(multibyte)
        }
    }

    @Test(arguments: [
        (NWPath.Status.satisfied, HanlinAppleNetworkStatus.satisfied),
        (.unsatisfied, .unsatisfied), (.requiresConnection, .requiresConnection)
    ])
    func nativeStatusesAreNotReadinessGuesses(native: NWPath.Status, expected: HanlinAppleNetworkStatus) {
        #expect(HanlinAppleNetworkNativeValues.status(native) == expected)
    }

    @Test(arguments: [
        (NWPath.UnsatisfiedReason.notAvailable, HanlinAppleNetworkUnsatisfiedReason.notAvailable),
        (.cellularDenied, .cellularDenied), (.wifiDenied, .wifiDenied),
        (.localNetworkDenied, .localNetworkDenied), (.vpnInactive, .vpnInactive)
    ])
    func nativeUnsatisfiedReasonsRemainDistinct(
        native: NWPath.UnsatisfiedReason, expected: HanlinAppleNetworkUnsatisfiedReason
    ) {
        #expect(HanlinAppleNetworkNativeValues.unsatisfiedReason(native) == expected)
    }

    @Test(arguments: [
        (NWInterface.InterfaceType.other, HanlinAppleNetworkInterfaceType.other),
        (.wifi, .wifi), (.cellular, .cellular), (.wiredEthernet, .wiredEthernet), (.loopback, .loopback)
    ])
    func nativeInterfaceTypesRemainDistinct(
        native: NWInterface.InterfaceType, expected: HanlinAppleNetworkInterfaceType
    ) {
        #expect(HanlinAppleNetworkNativeValues.interfaceType(native) == expected)
    }

    @Test(arguments: [
        (NWPath.LinkQuality.unknown, HanlinAppleNetworkLinkQuality.unknown),
        (.minimal, .minimal), (.moderate, .moderate), (.good, .good)
    ])
    func nativeLinkQualityUnknownIsPreserved(
        native: NWPath.LinkQuality, expected: HanlinAppleNetworkLinkQuality
    ) {
        #expect(HanlinAppleNetworkNativeValues.linkQuality(native) == expected)
    }

    @Test(arguments: [false, true])
    func terminalOutcomeBeforeWaiterCannotStartMonitoring(cancel: Bool) async throws {
        let observation = HanlinAppleNetworkObservation()
        observation.finish(cancel ? .cancelled : .timedOut)
        do {
            _ = try await observation.read(timeoutSeconds: 5)
            Issue.record("A terminal outcome was replaced with a native value.")
        } catch {
            if cancel { #expect(error is CancellationError) }
            else { #expect(error as? HanlinAppleNetworkError == .timedOut) }
        }
        #expect(observation.isFinished)
        #expect(!observation.didStart)
        #expect(observation.monitor.pathUpdateHandler == nil)
    }

    @Test func actualNativePathProjectionPreservesEveryObservedField() async throws {
        let path = try await nativePathFixture()
        let date = Date(timeIntervalSince1970: 1_700_000_000.123456)
        let value = HanlinAppleNetworkNativeValues.information(path, observedAt: date)
        #expect(value.observedAt == date)
        #expect(value.status == HanlinAppleNetworkNativeValues.status(path.status))
        #expect(value.isExpensive == path.isExpensive)
        #expect(value.isConstrained == path.isConstrained)
        #expect(value.isUltraConstrained == path.isUltraConstrained)
        #expect(value.linkQuality == HanlinAppleNetworkNativeValues.linkQuality(path.linkQuality))
        #expect(value.supportsIPv4 == path.supportsIPv4)
        #expect(value.supportsIPv6 == path.supportsIPv6)
        #expect(value.supportsDNS == path.supportsDNS)
        #expect(value.availableInterfaces.map(\.name) == path.availableInterfaces.map(\.name))
        #expect(value.availableInterfaces.map(\.index) == path.availableInterfaces.map(\.index))
        #expect(value.availableInterfaces.map(\.type) ==
            path.availableInterfaces.map { HanlinAppleNetworkNativeValues.interfaceType($0.type) })
        let types: [NWInterface.InterfaceType] = [.other, .wifi, .cellular, .wiredEthernet, .loopback]
        #expect(value.usedInterfaceTypes ==
            types.filter(path.usesInterfaceType).map(HanlinAppleNetworkNativeValues.interfaceType))
        if path.status == .unsatisfied {
            #expect(value.unsatisfiedReason == HanlinAppleNetworkNativeValues.unsatisfiedReason(path.unsatisfiedReason))
        } else {
            #expect(value.unsatisfiedReason == nil)
        }
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(value)
        let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleNetworkInformation.self, from: data)
        #expect(decoded == value)
    }

    @Test func firstNativeUpdateClosesItsActualMonitorBeforeReturn() async throws {
        let observation = HanlinAppleNetworkObservation()
        let before = Date()
        let value = try await observation.read(timeoutSeconds: 5)
        let after = Date()
        #expect(value.observedAt >= before && value.observedAt <= after)
        #expect(observation.didStart)
        #expect(observation.isFinished)
        #expect(observation.monitor.pathUpdateHandler == nil)
        // No assumption about the machine's interface, connection or Internet.
        #expect(HanlinAppleNetworkStatus.allCases.contains(value.status))
    }

    @Test func concurrentPublicCallsProduceIndependentFreshObservations() async throws {
        let before = Date()
        async let first = HanlinAppleSystemService.networkInformation(.init(timeoutSeconds: 5))
        async let second = HanlinAppleSystemService.networkInformation(.init(timeoutSeconds: 5))
        let values = try await [first, second]
        let after = Date()
        #expect(values.count == 2)
        for value in values {
            #expect(value.observedAt >= before && value.observedAt <= after)
            #expect(HanlinAppleNetworkStatus.allCases.contains(value.status))
        }
    }

    @Test func callerCancellationBeforeInstallationClosesOriginalNativeLifetime() async throws {
        let observation = HanlinAppleNetworkObservation()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await observation.read(timeoutSeconds: 5)
        }
        switch await task.result {
        case .success: Issue.record("Cancelled original observation unexpectedly returned a value.")
        case .failure(let error): #expect(error is CancellationError)
        }
        #expect(observation.isFinished)
        #expect(observation.monitor.pathUpdateHandler == nil)
        let publicTask = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleSystemService.networkInformation()
        }
        switch await publicTask.result {
        case .success: Issue.record("Cancelled public call unexpectedly returned a value.")
        case .failure(let error): #expect(error is CancellationError)
        }
    }

    @Test func timeoutRemainsAnErrorWhenCancellationArrivesLater() async throws {
        let observation = HanlinAppleNetworkObservation()
        observation.finish(.timedOut)
        observation.finish(.cancelled)
        do {
            _ = try await observation.read(timeoutSeconds: 5)
            Issue.record("A timeout became an invented network status.")
        } catch {
            #expect(error as? HanlinAppleNetworkError == .timedOut)
        }
        #expect(observation.isFinished)
        #expect(observation.monitor.pathUpdateHandler == nil)
        #expect(!observation.didStart)
    }

    @Test func originalDescriptorHasClosedNativeRequestAndResponse() throws {
        let descriptor = HanlinAppleCapabilityCatalog.networkInformation
        #expect(descriptor.operationID == "system.network_information")
        #expect(descriptor.family == "system")
        let request = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let response = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        #expect(request["additionalProperties"] as? Bool == false)
        #expect(response["additionalProperties"] as? Bool == false)
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["timeoutSeconds"])
        let output = try #require(response["properties"] as? [String: Any])
        #expect(output["ssid"] == nil && output["ipAddress"] == nil && output["endpoint"] == nil)
        #expect(response["allOf"] != nil)
    }

    @Test func emitOriginalSchemasActualNativeResponseAndTypeScriptFixtures() async throws {
        let descriptor = HanlinAppleCapabilityCatalog.networkInformation
        let actual = try await HanlinAppleSystemService.networkInformation(.init(timeoutSeconds: 5))
        let nativeData = try HanlinAppleJSONValueTransport.encodedDTOData(actual)
        let actualJSON = try #require(JSONSerialization.jsonObject(with: nativeData) as? [String: Any])
        let requestSchema = try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8))
        let responseSchema = try JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8))
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: [descriptor])
        #expect(declarations.contains("system.network_information"))
        var withoutNewAPI = actualJSON
        withoutNewAPI.removeValue(forKey: "isUltraConstrained")
        withoutNewAPI.removeValue(forKey: "linkQuality")
        var schemaUnsatisfied = actualJSON
        schemaUnsatisfied["status"] = "unsatisfied"
        schemaUnsatisfied["unsatisfiedReason"] = "vpn_inactive"
        let valid: [[String: Any]] = [
            ["schema": "request", "value": [:], "kind": "request"],
            ["schema": "request", "value": ["timeoutSeconds": 0.001], "kind": "request"],
            ["schema": "request", "value": ["timeoutSeconds": 5], "kind": "request"],
            ["schema": "request", "value": ["timeoutSeconds": 30], "kind": "request"],
            ["schema": "response", "value": actualJSON, "kind": "actualNativePath"],
            ["schema": "response", "value": withoutNewAPI, "kind": "schemaOptionalAvailabilityFixture"],
            ["schema": "response", "value": schemaUnsatisfied, "kind": "schemaUnsatisfiedFixture"]
        ]
        var invalid: [[String: Any]] = [
            ["schema": "request", "value": ["timeoutSeconds": 0]],
            ["schema": "request", "value": ["timeoutSeconds": -1]],
            ["schema": "request", "value": ["timeoutSeconds": 31]],
            ["schema": "request", "value": ["timeoutSeconds": NSNull()]],
            ["schema": "request", "value": ["timeoutSeconds": "5"]],
            ["schema": "request", "value": ["timeoutSeconds": true]],
            ["schema": "request", "value": ["permissions": ["system"]]],
            ["schema": "request", "value": ["endpoint": "https://example.invalid"]]
        ]
        func invalidResponse(_ key: String, _ value: Any) {
            var copy = actualJSON; copy[key] = value
            invalid.append(["schema": "response", "value": copy])
        }
        invalidResponse("status", "online")
        invalidResponse("linkQuality", "excellent")
        invalidResponse("isUltraConstrained", "yes")
        invalidResponse("supportsDNS", NSNull())
        invalidResponse("ssid", "not-a-public-output")
        invalidResponse("usedInterfaceTypes", ["wifi", "wifi"])
        invalidResponse("availableInterfaces", [["name": "en0", "index": "1", "type": "wifi"]])
        var missingDNS = actualJSON; missingDNS.removeValue(forKey: "supportsDNS")
        invalid.append(["schema": "response", "value": missingDNS])
        var missingReason = schemaUnsatisfied; missingReason.removeValue(forKey: "unsatisfiedReason")
        invalid.append(["schema": "response", "value": missingReason])
        var wrongReason = actualJSON; wrongReason["status"] = "satisfied"; wrongReason["unsatisfiedReason"] = "not_available"
        invalid.append(["schema": "response", "value": wrongReason])

        func json(_ value: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]), as: UTF8.self)
        }
        var ts = "import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';\n"
        for (index, fixture) in valid.enumerated() {
            let type = fixture["schema"] as? String == "request" ? "HanlinAppleParameters" : "HanlinAppleResult"
            ts += "const valid\(index): \(type)<\"system.network_information\"> = \(try json(fixture["value"]!));\n"
        }
        let negativeTS = [
            #"const bad0: HanlinAppleParameters<"system.network_information"> = {timeoutSeconds: "5"};"#,
            #"const bad1: HanlinAppleParameters<"system.network_information"> = {permissions: ["system"]};"#,
            #"const bad2: HanlinAppleParameters<"system.network_information"> = {timeoutSeconds: null};"#,
            #"const bad3: HanlinAppleResult<"system.network_information">["status"] = "online";"#,
            #"const bad4: HanlinAppleResult<"system.network_information">["linkQuality"] = "excellent";"#,
            #"const bad5: HanlinAppleResult<"system.network_information">["availableInterfaces"] = [{name:"en0", index:"1", type:"wifi"}];"#,
            #"const bad6: HanlinAppleResult<"system.network_information"> = {};"#,
            #"const bad7: HanlinAppleResult<"system.network_information">["usedInterfaceTypes"] = ["unknown"];"#
        ]
        for line in negativeTS { ts += "// @ts-expect-error intentional malformed public native contract\n" + line + "\n" }
        guard let directory = ProcessInfo.processInfo.environment["HANLIN_NETWORK_SCHEMA_OUTPUT"] else { return }
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixture: [String: Any] = [
            "operationID": descriptor.operationID,
            "schemas": ["request": requestSchema, "response": responseSchema],
            "valid": valid, "invalid": invalid, "negativeTypeScriptAssertions": negativeTS.count,
            "nativeObservation": actualJSON,
            "acceptanceBoundary": "Actual Network.framework callback on this Mac; no Internet/server probe, UI, App/bridge or physical iOS acceptance."
        ]
        try JSONSerialization.data(withJSONObject: fixture, options: [.prettyPrinted, .sortedKeys])
            .write(to: folder.appendingPathComponent("network-fixtures.json"))
        try declarations.write(to: folder.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try ts.write(to: folder.appendingPathComponent("network-acceptance.ts"), atomically: true, encoding: .utf8)
    }

    /// A real public native AsyncSequence supplies a fixture NWPath for converter
    /// parity. No replacement Network type or synthetic provider is involved.
    private func nativePathFixture() async throws -> NWPath {
        let monitor = NWPathMonitor()
        return try await withThrowingTaskGroup(of: NWPath.self) { group in
            group.addTask {
                var iterator = monitor.makeAsyncIterator()
                guard let path = await iterator.next() else { throw CancellationError() }
                return path
            }
            group.addTask {
                try await Task.sleep(for: .seconds(5))
                monitor.cancel()
                throw HanlinAppleNetworkError.timedOut
            }
            defer { monitor.cancel(); group.cancelAll() }
            guard let path = try await group.next() else { throw CancellationError() }
            return path
        }
    }
}
#endif
