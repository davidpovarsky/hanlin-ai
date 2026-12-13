#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original Host admission, real passive facts and pre-native failures only.
/// Positive cases require actual original global registration. No test installs
/// descriptors, supplies a product image, or constructs an ASAccessorySession.
@MainActor
@Suite("Accessory setup original Host authority and configuration", .serialized)
struct HanlinAppleAccessorySetupHostTests {
    private func context(allowsAPI: Bool = true, operationIDs: Set<String>? = nil,
                         canPresentUI: Bool = true) throws -> HanlinHostCallContext {
        .init(subject: .provider(try HanlinProviderInstanceID(validating: "accessory-setup-host-tests")),
            origin: .assistantModel, appID: nil, installedPackageID: nil,
            appSessionID: try HanlinAppSessionID(validating: "11111111-1111-4111-8111-111111111111"),
            runtimeSessionID: try HanlinRuntimeSessionID(validating: "22222222-2222-4222-8222-222222222222"),
            effectiveCapabilities: ["bluetooth"], storageScope: .system,
            runtimeWorkspaceIdentifier: "accessory-setup-host-tests",
            userGesturePresent: false, canPresentUI: canPresentUI,
            allowsAppleAPI: allowsAPI, appleOperationIDs: operationIDs)
    }

    private func requireOriginalDescriptor(_ operation: HanlinAppleAccessorySetupOperation) throws {
        let value = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
            "The original owner must compose real AccessorySetupKit descriptors; no local test catalog.")
        #expect(value.family == "accessory_setup" && value.operationID == operation.operationID)
    }

    private func request(_ operation: HanlinAppleAccessorySetupOperation) -> HanlinAppleAccessorySetupRequest {
        switch operation {
        case .capabilities: .init(operation: operation)
        case .accessories: .init(operation: operation, timeoutSeconds: 10)
        case .showPicker: .init(operation: operation, profileIDs: ["fixture.profile"], timeoutSeconds: 10)
        case .renameAccessory, .removeAccessory:
            .init(operation: operation, accessoryID: "08f0b381-530b-4dc3-b628-c8ce66b3d8d4", timeoutSeconds: 10)
        }
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases)
    func originalAPIDenialPrecedesNativeEntry(_ operation: HanlinAppleAccessorySetupOperation) throws {
        do {
            try HanlinSystemServicesBroker().requireAccessorySetupAuthority(
                operation: operation, context: context(allowsAPI: false))
            Issue.record("Denied original Apple API policy was admitted.")
        } catch HanlinHostServiceError.capabilityNotGranted(let denied) {
            #expect(denied == operation.operationID)
        }
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases.filter { $0 != .capabilities })
    func aPassiveOperationGrantCannotAuthorizeAnAction(_ operation: HanlinAppleAccessorySetupOperation) throws {
        do {
            try HanlinSystemServicesBroker().requireAccessorySetupAuthority(operation: operation,
                context: context(operationIDs: ["accessory_setup.capabilities"]))
            Issue.record("An unrelated operation grant authorized a native action.")
        } catch HanlinHostServiceError.capabilityNotGranted(let denied) {
            #expect(denied == operation.operationID)
        }
    }

    @Test
    func preCancelledHostRequestDoesNotReadTheNativeContext() async throws {
        let broker = HanlinSystemServicesBroker()
        let owner = try context()
        var touched = false
        let native = HanlinAppleBluetoothContext { touched = true }
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await broker.executeAccessorySetup(.init(operation: .accessories),
                    nativeContext: native, context: owner)
                Issue.record("Cancelled Host task entered setup."); return false
            } catch is CancellationError { return true }
            catch { Issue.record("Unexpected cancellation result: \(error)"); return false }
        }
        let cancelled = await task.value
        #expect(cancelled && !touched)
    }

    @Test(arguments: [false, true])
    func passiveFactsUseActualConfigurationPresenceWithoutNativeWork(_ provided: Bool) throws {
        try requireOriginalDescriptor(.capabilities)
        let configuration: HanlinAppleAccessorySetupConfiguration? = provided ? .init(profiles: []) : nil
        let facts = try HanlinSystemServicesBroker(accessorySetupConfiguration: configuration)
            .accessorySetupCapabilities(context: context(canPresentUI: false))
        #expect(facts.configurationProvided == provided)
        #expect(!facts.configurationValid && facts.configuredProfileCount == 0)
        #expect(facts.configuredProfiles.isEmpty && facts.configuredOperations == [.capabilities])
        #expect(!facts.nativeSessionCreated && !facts.hardwareSupportObserved)
        #expect(facts.configurationIssues == [provided ? "profile_count" : "configuration_missing"])
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases.filter { $0 != .capabilities })
    func activeOperationsRequireOriginalVisiblePresentation(_ operation: HanlinAppleAccessorySetupOperation) throws {
        try requireOriginalDescriptor(operation)
        do {
            try HanlinSystemServicesBroker().requireAccessorySetupAuthority(
                operation: operation, context: context(canPresentUI: false))
            Issue.record("A headless Host was admitted to native setup.")
        } catch HanlinHostServiceError.invalidCallerContext { }
    }

    @Test
    func passiveRequestCannotEnterInteractiveExecutor() async throws {
        var touched = false
        do {
            _ = try await HanlinSystemServicesBroker().executeAccessorySetup(.init(operation: .capabilities),
                nativeContext: .init { touched = true }, context: context())
            Issue.record("Passive discovery entered the interactive executor.")
        } catch HanlinHostServiceError.invalidRequest { }
        #expect(!touched)
    }

    @Test
    func invalidRequestPrecedesOriginalContextAndConfiguration() async throws {
        var touched = false
        do {
            _ = try await HanlinSystemServicesBroker().executeAccessorySetup(
                .init(operation: .showPicker, profileIDs: []),
                nativeContext: .init { touched = true }, context: context())
            Issue.record("An empty discovery profile selection entered native setup.")
        } catch let error as HanlinAppleAccessorySetupError {
            #expect(error == .invalidRequest("profileIDs"))
        }
        #expect(!touched)
    }

    @Test
    func revokedOriginalContextPrecedesMissingConfiguration() async throws {
        try requireOriginalDescriptor(.accessories)
        var checks = 0
        do {
            _ = try await HanlinSystemServicesBroker().executeAccessorySetup(.init(operation: .accessories),
                nativeContext: .init {
                    checks += 1
                    throw NSError(domain: "Accessory-Host-context-fixture", code: -17)
                }, context: context())
            Issue.record("Revoked original context reached native setup.")
        } catch {
            let observed = error as NSError
            #expect(observed.domain == "Accessory-Host-context-fixture" && observed.code == -17)
        }
        #expect(checks == 1)
    }

    @Test
    func missingTrustedConfigurationCannotEnterTheNativeService() async throws {
        try requireOriginalDescriptor(.accessories)
        var checks = 0
        do {
            _ = try await HanlinSystemServicesBroker().executeAccessorySetup(.init(operation: .accessories),
                nativeContext: .init { checks += 1 }, context: context())
            Issue.record("The default nil product configuration reached native setup.")
        } catch let error as HanlinAppleAccessorySetupError {
            #expect(error == .invalidConfiguration("configuration_missing"))
        }
        #expect(checks == 1)
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases.filter { $0 != .capabilities }, [false, true])
    func genericJSONCannotTurnAPresentationFlagIntoALiveNativeContext(
        _ operation: HanlinAppleAccessorySetupOperation, _ canPresentUI: Bool
    ) async throws {
        try requireOriginalDescriptor(operation)
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: operation.operationID,
                parametersJSON: request(operation).encodedJSON(), context: context(canPresentUI: canPresentUI))
            Issue.record("Generic JSON entered an active native setup operation.")
        } catch HanlinHostServiceError.invalidCallerContext { }
    }

    @Test
    func genericPassiveHostUsesTheOriginalNativeDTOCodec() async throws {
        try requireOriginalDescriptor(.capabilities)
        let json = try await HanlinSystemServicesBroker().executeApple(
            operationID: "accessory_setup.capabilities", parametersJSON: "{}",
            context: context(canPresentUI: false))
        let facts = try JSONDecoder().decode(HanlinAppleAccessorySetupCapabilities.self, from: Data(json.utf8))
        #expect(facts == HanlinAppleBluetoothService.accessorySetupCapabilities())
        #expect(!facts.nativeSessionCreated && !facts.hardwareSupportObserved)
    }

    @Test
    func catalogExposesOnlyPassiveFactsForTheUnconfiguredHost() async throws {
        for operation in HanlinAppleAccessorySetupOperation.allCases { try requireOriginalDescriptor(operation) }
        let json = try await HanlinSystemServicesBroker().invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"accessory_setup"}"#, context: context(canPresentUI: false))
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinAppleAccessorySetupOperation.allCases.map(\.operationID)))
        for entry in entries {
            let expected = entry.operationID == "accessory_setup.capabilities" ? "exposed" : "notExposed"
            for consumer in ["agent", "expo", "nativescript", "agentFreeCode", "node", "typescript", "python", "jsc", "builtinTool"] {
                #expect(entry.exposure[consumer] == expected)
            }
            #expect(entry.toolIDs == ["apple_bluetooth"])
        }
    }
}
#endif
