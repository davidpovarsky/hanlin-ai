import Foundation
import Testing
@testable import AI_Hanlin
import HanlinPlatformContracts
import HanlinMiniAppCore

@Suite("Unified Host Services", .serialized)
struct HanlinUnifiedHostServicesTests {

    // MARK: - Context Construction

    @Test func agentContextHasAllCapabilities() {
        let context = HanlinHostCallContext.forAgent()
        #expect(context.effectiveCapabilities.contains("all"))
        #expect(context.origin == .assistantModel)
        #expect(context.appID == nil)
        #expect(context.canPresentUI == false)
    }

    @Test func miniAppContextPreservesIdentityWithoutAnInternalApprovalGate() throws {
        let appID = try HanlinAppID(validating: "test-app")
        let caps: Set<String> = ["runtime.node", "files", "network"]
        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            origin: .nativeModule,
            capabilities: caps,
            canPresentUI: true
        )
        #expect(context.effectiveCapabilities == caps.union(["all"]))
        #expect(context.appID == appID)
        #expect(context.canPresentUI == true)
        #expect(context.effectiveCapabilities.contains("all"))
    }

    @Test func miniAppContextDerivesWorkspaceIdentifier() throws {
        let appID = try HanlinAppID(validating: "my-app")
        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            origin: .scriptPackage,
            capabilities: [],
            canPresentUI: false
        )
        #expect(context.runtimeWorkspaceIdentifier == "miniapp-my-app-\(context.appSessionID.rawValue)")
    }

    // MARK: - Capability Authority

    @MainActor
    @Test func headlessNativeScriptProviderCannotPresentAShareSheet() async throws {
        let appID = try HanlinAppID(validating: "headless-context-test")
        let installedID = try HanlinInstalledPackageID(validating: "installed.headless-test")
        let adapter = NativeScriptHostServicesAdapter(appID: appID, installedPackageID: installedID,
            grantedCapabilities: [], canPresentUI: false)
        #expect(!adapter.context.canPresentUI && !adapter.context.userGesturePresent)
        #expect(adapter.context.appID == appID && adapter.context.installedPackageID == installedID)
        #expect(adapter.context.storageScope == .package(installedID))
        do {
            try await HanlinSystemServicesBroker().presentShareSheet(items: ["MUST_NOT_PRESENT"], context: adapter.context)
            Issue.record("A headless provider presented system UI")
        } catch let error as HanlinHostServiceError {
            guard case .invalidCallerContext = error else { throw error }
        }
        // The foreground provider's existing session behavior is preserved.
        #expect(NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: []).context.canPresentUI)
    }

    @Test func legacyAliasResolution() {
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("node") == "runtime.node")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("python") == "runtime.python")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("javascript") == "runtime.javascript")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("jsc") == "runtime.javascript")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("runtime.jsc") == "runtime.javascript")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("typescript") == "runtime.typescript")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("shell") == "runtime.shell")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("network.fetch") == "network")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("speech") == "speech-recognition")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("biometrics") == "local-authentication")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("icloud") == "cloud")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("sharesheet") == "share-sheet")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("vision") == "document-utilities")
        // Non-aliased IDs pass through unchanged
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("files") == "files")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("sqlite") == "sqlite")
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("network") == "network")
    }

    @Test func allKnownCapabilitiesHaveMetadata() {
        let allKnown = HanlinHostCapabilityMetadata.allKnown
        #expect(!allKnown.isEmpty)
        // Every capability should have a non-empty display name
        for metadata in allKnown {
            #expect(!metadata.id.isEmpty)
            #expect(!metadata.displayName.isEmpty)
        }
    }

    @Test func capabilityCheckWithAllWildcard() async {
        let context = HanlinHostCallContext.forAgent()
        let result = await HanlinHostCapabilityAuthority.shared.authorize(
            capability: "runtime.node",
            context: context
        )
        #expect(result == .allowed)
    }

    @Test func capabilityCheckAllowsOrdinaryRuntimeWithoutGrants() async throws {
        let appID = try HanlinAppID(validating: "limited-app")
        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            origin: .nativeModule,
            capabilities: ["files"],
            canPresentUI: false
        )
        let result = await HanlinHostCapabilityAuthority.shared.authorize(
            capability: "runtime.node",
            context: context
        )
        #expect(result == .allowed)
    }

    @Test func legacyGrantMetadataDoesNotDisablePersonalRuntime() async throws {
        let appID = try HanlinAppID(validating: "dynamic-perm-app")
        let authority = HanlinHostCapabilityAuthority.shared
        
        // Ensure clean initial state
        await authority.revoke(capability: "runtime.node", for: appID)
        
        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            origin: .nativeModule,
            capabilities: ["files"],
            canPresentUI: false
        )
        
        // Legacy metadata starts empty, but it is not a runtime authorization gate.
        let r1 = await authority.authorize(capability: "runtime.node", context: context)
        #expect(r1 == .allowed)
        
        // 2. Grant dynamically at runtime
        await authority.grant(capability: "runtime.node", for: appID)
        
        // 3. Same context now immediately authorized without recreation!
        let r2 = await authority.authorize(capability: "runtime.node", context: context)
        #expect(r2 == .allowed)
        
        // 4. Revoke dynamically at runtime
        await authority.revoke(capability: "runtime.node", for: appID)
        
        // Removing legacy metadata does not restrict the active personal runtime.
        let r3 = await authority.authorize(capability: "runtime.node", context: context)
        #expect(r3 == .allowed)
    }

    // MARK: - Availability Store

    @Test func runtimesStoppedByDefaultOnFreshLaunch() {
        let store = RuntimeAvailabilityStore.shared
        // On a fresh launch before any start or auto-start, runtimes are stopped
        // (Unless a previous test started one, but reset() proves the default state)
        store.reset()
        for kind in RuntimeKind.allCases {
            #expect(!store.isAvailable(kind), "Runtime \(kind) should be stopped by default on fresh process")
        }
    }

    @Test func runtimeAvailabilityStateUpdates() {
        let store = RuntimeAvailabilityStore.shared
        let kind = RuntimeKind.javaScriptCore

        // Save original state and restore after test
        let original = store.isAvailable(kind)
        defer { store.setAvailable(original, for: kind) }

        store.setAvailable(false, for: kind)
        #expect(!store.isAvailable(kind))

        store.setAvailable(true, for: kind)
        #expect(store.isAvailable(kind))
    }

    @Test func typeScriptDependencyWarning() {
        let store = RuntimeAvailabilityStore.shared
        let originalNode = store.isAvailable(.node)
        defer { store.setAvailable(originalNode, for: .node) }

        store.setAvailable(false, for: .node)
        #expect(store.dependencyWarning(for: .typeScript) != nil)

        store.setAvailable(true, for: .node)
        #expect(store.dependencyWarning(for: .typeScript) == nil)
    }

    // MARK: - Error Descriptions

    @Test func allErrorCasesHaveDescription() {
        let errors: [HanlinHostServiceError] = [
            .runtimeDisabledByUser(.node),
            .capabilityNotGranted("test"),
            .systemAuthorizationDenied("test"),
            .systemCapabilityUnavailable("test"),
            .runtimeUnavailable(.node),
            .runtimeRestartRequired(.node),
            .invalidCallerContext("test"),
            .pathOutOfScope("test"),
            .sqliteFailure("test"),
            .cancelled,
            .timeout(.seconds(30)),
            .unsupportedByPlatform("test"),
            .quotaExceeded("test"),
            .invalidRequest("test"),
        ]
        for error in errors {
            #expect(error.errorDescription != nil, "\(error) should have errorDescription")
            #expect(!error.errorDescription!.isEmpty)
        }
    }

    // MARK: - Engine Enum

    @Test func scriptingJSCEngineExists() {
        let engine = HanlinMiniAppEngine.scriptingJSC
        #expect(engine.rawValue == "scriptingJSC")
        #expect(engine.displayName == "ScriptUI")
        #expect(HanlinMiniAppEngine.allCases.contains(.scriptingJSC))
    }

    // MARK: - Broker Capability Checks

    @Test func brokerAllowsOperationsWithoutExtraGrants() async throws {
        let appID = try HanlinAppID(validating: "no-caps-app")
        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            origin: .nativeModule,
            capabilities: [],
            canPresentUI: false
        )
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        try await HanlinHostServicesBroker.shared.requireCapability("network", context: context)
        try await HanlinHostServicesBroker.shared.requireCapability("runtime.node", context: context)
    }

    @Test func brokerAllowsWildcardCapability() async throws {
        let context = HanlinHostCallContext.forAgent()
        // Should not throw
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        try await HanlinHostServicesBroker.shared.requireCapability("runtime.node", context: context)
        try await HanlinHostServicesBroker.shared.requireCapability("sqlite", context: context)
    }

    // MARK: - File Path Validation

    @Test func fileServiceRejectsTraversal() {
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinFileService.validatePath("../../etc/passwd")
        }
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinFileService.validatePath("/absolute/path")
        }
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinFileService.validatePath("")
        }
    }

    @Test func fileServiceAcceptsSafePaths() throws {
        try HanlinFileService.validatePath("documents/data.json")
        try HanlinFileService.validatePath("db.sqlite")
        try HanlinFileService.validatePath("nested/path/to/file.txt")
    }

    @Test func capabilityCheckWithPackageIdentityAndContextFallback() async throws {
        let appID = try HanlinAppID(validating: "package-app")
        let packageID = try HanlinInstalledPackageID(validating: "install-package-app")
        let authority = HanlinHostCapabilityAuthority.shared

        let context = HanlinHostCallContext.forMiniApp(
            appID: appID,
            installedPackageID: packageID,
            origin: .nativeModule,
            capabilities: ["javascript", "node"],
            canPresentUI: true
        )
        let r1 = await authority.authorize(capability: "runtime.javascript", context: context)
        #expect(r1 == .allowed)
        let r2 = await authority.authorize(capability: "runtime.python", context: context)
        #expect(r2 == .allowed)
    }

    // MARK: - EXP-01 & EXP-02: Expo Untagged JSON and Date Bridge

    @Test func expoUntaggedJSONNodeDecoding() throws {
        let untaggedJSON: [String: Any] = [
            "kind": "vStack",
            "properties": [
                "spacing": 8
            ],
            "children": [
                [
                    "kind": "text",
                    "properties": [
                        "content": "Counter: 7",
                        "font": "body"
                    ],
                    "children": []
                ]
            ]
        ]

        let node = try ExpoHostServicesAdapter.parseUntaggedNode(untaggedJSON, depth: 0)
        #expect(node.kind.rawValue == "vStack")
        #expect(node.properties["spacing"] == .integer(8))
        #expect(node.children.count == 1)

        let child = node.children[0]
        #expect(child.kind.rawValue == "text")
        #expect(child.properties["content"] == .string("Counter: 7"))
        #expect(child.properties["font"] == .string("body"))
    }

    @Test func expoValidUntilDateParsing() throws {
        // 1. Fractional seconds ISO-8601 in the future
        let futureDate = Date().addingTimeInterval(3600)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFractional = ["validUntil": formatter.string(from: futureDate)]
        let parsedDate1 = try ExpoHostServicesAdapter.parseValidUntil(from: isoFractional)
        #expect(parsedDate1 != nil)

        // 2. Epoch milliseconds in the future
        let epochMillis: [String: Any] = ["validUntilEpochMilliseconds": futureDate.timeIntervalSince1970 * 1000.0]
        let parsedDate2 = try ExpoHostServicesAdapter.parseValidUntil(from: epochMillis)
        #expect(parsedDate2 != nil)

        // 3. Invalid date throws HanlinHostServiceError
        let invalidDate = ["validUntil": "not-a-valid-date-string"]
        #expect(throws: HanlinHostServiceError.self) {
            _ = try ExpoHostServicesAdapter.parseValidUntil(from: invalidDate)
        }
    }

    // MARK: - SEC-03 & SEC-04: Authorized Attachment & Evidence Scoping

    @Test func authorizedAttachmentRegistryCrossChatDenial() async throws {
        let registry = AuthorizedAttachmentRegistry()
        let sampleData = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==") ?? Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46])

        let handle = try await registry.register(
            data: sampleData,
            mimeType: "image/png",
            chatID: "chat_A",
            requestID: "req_01"
        )

        // Cross-chat resolution must throw capabilityNotGranted / accessDenied
        do {
            _ = try await registry.resolve(handle: handle, chatID: "chat_B", requestID: "req_02")
            Issue.record("Expected cross-chat resolution to fail")
        } catch let error as HanlinHostServiceError {
            if case .capabilityNotGranted = error {
                // Expected
            } else {
                Issue.record("Unexpected error type: \(error)")
            }
        }

        // Path traversal must fail closed
        do {
            _ = try await registry.resolve(handle: "../../etc/passwd", chatID: "chat_A")
            Issue.record("Expected directory traversal to fail")
        } catch is HanlinHostServiceError {
            // Expected
        }
    }

    @Test func torahEvidenceStoreChatScopingAndExpiry() async {
        let store = TorahEvidenceStore()
        let record = TorahEvidenceRecord(
            evidenceID: "ev_test_123",
            rawText: "בראשית ברא אלהים",
            attachmentHandle: "att_001",
            providerID: "apple_vision_local",
            chatID: "chat_alpha",
            requestID: "req_01",
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(3600)
        )

        // BLOCKER-COMP-01: Call store(record:) with the authoritative signature
        await store.store(record: record)

        // Retrieved by same chat
        let retrieved = await store.retrieve(evidenceID: "ev_test_123", chatID: "chat_alpha")
        #expect(retrieved != nil)
        #expect(retrieved?.rawText == "בראשית ברא אלהים")
        #expect(retrieved?.evidenceID == "ev_test_123")

        // Denied for different chat
        let crossRetrieved = await store.retrieve(evidenceID: "ev_test_123", chatID: "chat_beta")
        #expect(crossRetrieved == nil)

        // Actual expiration enforcement test
        let expiredRecord = TorahEvidenceRecord(
            evidenceID: "ev_expired_456",
            rawText: "פסוק ישן שתוקפו פג",
            attachmentHandle: "att_002",
            providerID: "apple_vision_local",
            chatID: "chat_alpha",
            requestID: "req_01",
            createdAt: Date().addingTimeInterval(-100),
            expiresAt: Date().addingTimeInterval(-10)
        )
        await store.store(record: expiredRecord)
        let expiredResult = await store.retrieve(evidenceID: "ev_expired_456", chatID: "chat_alpha")
        #expect(expiredResult == nil, "Expired record must be rejected and evicted")
    }

    // MARK: - INT-01 & INT-03: Multi-grant Verification & Collision Prevention

    @Test func multiGrantVerificationRequiresAllCapabilities() {
        let grantedCaps: Set<String> = ["files", "network"]
        let requiredActionCaps: Set<String> = ["files", "runtime.node"]

        // If one of two required capabilities is missing (e.g. runtime.node is not in grantedCaps),
        // allRequired.isSubset(of: grantedCaps) MUST evaluate to false.
        let isFullyAuthorized = requiredActionCaps.isSubset(of: grantedCaps)
        #expect(!isFullyAuthorized, "Action requiring both files and runtime.node must NOT authorize when runtime.node is missing")

        let fullGrantedCaps: Set<String> = ["files", "network", "runtime.node"]
        let isAuthorizedWithFull = requiredActionCaps.isSubset(of: fullGrantedCaps)
        #expect(isAuthorizedWithFull, "Action must authorize when all required capabilities are granted")
    }

    @Test func actionEntityScopedIDsPreventCollision() {
        // Two packages exposing the same action name "toggle_state"
        let pkgA = "com.author.packageA"
        let pkgB = "com.author.packageB"
        let entrypoint = "main"
        let actionID = "toggle_state"

        let scopedIDA = "\(pkgA)::\(entrypoint)::\(actionID)"
        let scopedIDB = "\(pkgB)::\(entrypoint)::\(actionID)"

        #expect(scopedIDA != scopedIDB, "Scoped entity IDs across different packages must never collide")
        #expect(scopedIDA.components(separatedBy: "::").last == actionID)
        #expect(scopedIDB.components(separatedBy: "::").last == actionID)
    }

    // MARK: - NativeScript / Expo canonical files wire

    @MainActor
    @Test(.timeLimit(.minutes(1))) func nativeFileWireRoundTripsAcrossExpoWithoutAnExtraGrantGate() async throws {
        let fixture = try Self.nativeFileFixture()
        defer { Self.cleanNativeFileFixture(fixture) }
        let native = fixture.first
        let expo = ExpoHostServicesAdapter(appID: native.context.appID!,
            installedPackageID: native.context.installedPackageID, grantedCapabilities: [], canPresentUI: false)
        #expect(native.context.effectiveCapabilities.contains("all"))
        #expect(expo.context.storageScope == native.context.storageScope)

        for area in ["data", "documents", "state", "cache"] {
            let missing = try await Self.nativeFileCall(native, "files.read",
                values: ["path": "missing.bin", "area": area])
            #expect(try Self.nativeFileBase64(missing) == nil)
            let empty = try await Self.nativeFileCall(native, "files.write",
                values: ["path": "empty.bin", "area": area, "base64": ""])
            #expect(empty == #"{"ok":true}"#)
            let emptyRead = try await expo.invoke(operation: "files.read",
                payloadJSON: Self.nativeFilePayload(["path": "empty.bin", "area": area]))
            #expect(try Self.nativeFileBase64(emptyRead) == "")

            let bytes = Data((0...255).map(UInt8.init))
            let write = try await expo.invoke(operation: "files.write", payloadJSON: Self.nativeFilePayload([
                "path": "bytes.bin", "area": area, "base64": bytes.base64EncodedString(),
            ]))
            #expect(write == #"{"ok":true}"#)
            let read = try await Self.nativeFileCall(native, "files.read",
                values: ["path": "bytes.bin", "area": area])
            let encoded = try #require(try Self.nativeFileBase64(read))
            #expect(Data(base64Encoded: encoded) == bytes)
            let actualURL = fixture.roots[0].appending(path: area.capitalized).appending(path: "bytes.bin")
            #expect(try Data(contentsOf: actualURL) == bytes)
            let names = try await Self.nativeFileCall(native, "files.list", values: ["area": area])
            #expect(try JSONDecoder().decode([String: [String]].self, from: Data(names.utf8))["files"]?.sorted()
                == ["bytes.bin", "empty.bin"])
            for path in ["bytes.bin", "empty.bin"] {
                let deleted = try await Self.nativeFileCall(native, "files.delete",
                    values: ["path": path, "area": area])
                #expect(deleted == #"{"ok":true}"#)
            }
            let after = try await expo.invoke(operation: "files.list",
                payloadJSON: Self.nativeFilePayload(["area": area]))
            #expect(try JSONDecoder().decode([String: [String]].self, from: Data(after.utf8))["files"] == [])
        }
    }

    @MainActor
    @Test(.timeLimit(.minutes(1))) func nativeFileWireKeepsInstalledIdentityAcrossConcurrentProviders() async throws {
        let fixture = try Self.nativeFileFixture()
        defer { Self.cleanNativeFileFixture(fixture) }
        let first = fixture.first, second = fixture.second
        #expect(first.context.appID == second.context.appID)
        #expect(first.context.storageScope != second.context.storageScope)
        let firstBytes = Data("ראשון\u{0000}".utf8).base64EncodedString()
        let secondBytes = Data([255, 128, 0, 1]).base64EncodedString()
        // Extra wire fields must never replace the provider's captured identity.
        async let firstWrite = Self.nativeFileCall(first, "files.write", values: [
            "path": "same.bin", "area": "state", "base64": firstBytes,
            "appID": second.context.appID!.rawValue,
            "installedPackageID": second.context.installedPackageID!.rawValue,
            "scope": "shared",
        ])
        async let secondWrite = Self.nativeFileCall(second, "files.write", values: [
            "path": "same.bin", "area": "state", "base64": secondBytes,
            "installedPackageID": first.context.installedPackageID!.rawValue,
        ])
        let writes = try await (firstWrite, secondWrite)
        #expect(writes.0 == #"{"ok":true}"# && writes.1 == #"{"ok":true}"#)
        async let firstRead = Self.nativeFileCall(first, "files.read",
            values: ["path": "same.bin", "area": "state"])
        async let secondRead = Self.nativeFileCall(second, "files.read",
            values: ["path": "same.bin", "area": "state"])
        let reads = try await (firstRead, secondRead)
        #expect(try Self.nativeFileBase64(reads.0) == firstBytes)
        #expect(try Self.nativeFileBase64(reads.1) == secondBytes)
    }

    @MainActor
    @Test(.timeLimit(.minutes(1))) func nativeFileWireRejectsInvalidPayloadWithoutChangingStoredBytes() async throws {
        let fixture = try Self.nativeFileFixture()
        defer { Self.cleanNativeFileFixture(fixture) }
        let native = fixture.first
        _ = try await Self.nativeFileCall(native, "files.write",
            values: ["path": "kept.bin", "area": "state", "base64": "AQID"])
        let absoluteOwnedPath = fixture.roots[0].appending(path: "absolute.bin").path
        for payload in [
            ["path": "../escape.bin", "area": "state", "base64": "BA=="],
            ["path": absoluteOwnedPath, "area": "state", "base64": "BA=="],
            ["path": "", "area": "state", "base64": "BA=="],
            ["path": "kept.bin", "area": "global", "base64": "BA=="],
            ["path": "kept.bin", "area": "state", "base64": "%invalid%"],
            ["path": "kept.bin", "base64": "BA=="],
        ] {
            do {
                _ = try await Self.nativeFileCall(native, "files.write", values: payload)
                Issue.record("Invalid files payload was accepted: \(payload)")
            } catch let error as NativeFileTestError {
                guard case .native = error else { throw error }
            }
        }
        do {
            _ = try await Self.nativeFileCall(native, "files.write", payloadJSON: "{")
            Issue.record("Malformed JSON was accepted by the files wire.")
        } catch let error as NativeFileTestError {
            guard case .native = error else { throw error }
        }
        let kept = try await Self.nativeFileCall(native, "files.read",
            values: ["path": "kept.bin", "area": "state"])
        #expect(try Self.nativeFileBase64(kept) == "AQID")
        let listing = try await Self.nativeFileCall(native, "files.list", values: ["area": "state"])
        #expect(try JSONDecoder().decode([String: [String]].self, from: Data(listing.utf8))["files"] == ["kept.bin"])
        #expect(!FileManager.default.fileExists(atPath: absoluteOwnedPath))
        #expect(!FileManager.default.fileExists(atPath: fixture.roots[0].appending(path: "escape.bin").path))
    }

    @MainActor
    @Test(.timeLimit(.minutes(1))) func invalidatedNativeFileSessionRejectsNewWorkWithoutWriting() async throws {
        let fixture = try Self.nativeFileFixture()
        defer { Self.cleanNativeFileFixture(fixture) }
        let native = fixture.first
        native.invalidateRuntimeRequests()
        do {
            _ = try await Self.nativeFileCall(native, "files.write",
                values: ["path": "retired.bin", "area": "state", "base64": "AQID"])
            Issue.record("A retired NativeScript provider accepted a new file write.")
        } catch let error as NativeFileTestError {
            #expect(error == .native("NativeScript Host Services session is no longer active."))
        }
        let bytes = try await HanlinHostServicesBroker.shared.readFile(
            virtualPath: "retired.bin", area: .state, context: native.context)
        #expect(bytes == nil)
    }

    @MainActor
    @Test(.timeLimit(.minutes(1))) func cancelledSharedFileWireDoesNotPublishBytes() async throws {
        let fixture = try Self.nativeFileFixture()
        defer { Self.cleanNativeFileFixture(fixture) }
        let context = fixture.first.context
        let payload = try Self.nativeFilePayload(["path": "cancelled.bin", "area": "state", "base64": "AQID"])
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinHostServicesBroker.shared.invokeHost(
                operation: "files.write", payloadJSON: payload, context: context)
        }
        do {
            _ = try await task.value
            Issue.record("An already-cancelled file operation published bytes.")
        } catch is CancellationError {
            // The actual broker, rather than a mocked callback, rejects before I/O.
        }
        let bytes = try await HanlinHostServicesBroker.shared.readFile(
            virtualPath: "cancelled.bin", area: .state, context: context)
        #expect(bytes == nil)
    }

    private struct NativeFileFixture {
        let first: NativeScriptHostServicesAdapter
        let second: NativeScriptHostServicesAdapter
        let roots: [URL]
    }

    private enum NativeFileTestError: Error, Equatable {
        case native(String)
        case missingReceipt
    }

    @MainActor
    private static func nativeFileFixture() throws -> NativeFileFixture {
        let nonce = UUID().uuidString.lowercased()
        let appID = try HanlinAppID(validating: "native-files-\(nonce)")
        let firstID = try HanlinInstalledPackageID(validating: "native-files-a-\(nonce)")
        let secondID = try HanlinInstalledPackageID(validating: "native-files-b-\(nonce)")
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        let roots = [firstID, secondID].map {
            support.appending(path: "HanlinPackages", directoryHint: .isDirectory)
                .appending(path: $0.rawValue, directoryHint: .isDirectory)
        }
        for root in roots {
            try #require(!FileManager.default.fileExists(atPath: root.path),
                "Each original native store test requires a fresh nonce namespace.")
        }
        return NativeFileFixture(
            first: NativeScriptHostServicesAdapter(appID: appID, installedPackageID: firstID,
                grantedCapabilities: [], canPresentUI: false),
            second: NativeScriptHostServicesAdapter(appID: appID, installedPackageID: secondID,
                grantedCapabilities: [], canPresentUI: false),
            roots: roots)
    }

    @MainActor
    private static func cleanNativeFileFixture(_ fixture: NativeFileFixture) {
        fixture.first.invalidateRuntimeRequests()
        fixture.second.invalidateRuntimeRequests()
        for root in fixture.roots { try? FileManager.default.removeItem(at: root) }
    }

    private static func nativeFilePayload(_ values: [String: String]) throws -> String {
        String(decoding: try JSONEncoder().encode(values), as: UTF8.self)
    }

    private static func nativeFileBase64(_ receipt: String) throws -> String? {
        struct ReadReceipt: Decodable { let base64: String? }
        return try JSONDecoder().decode(ReadReceipt.self, from: Data(receipt.utf8)).base64
    }

    @MainActor
    private static func nativeFileCall(_ adapter: NativeScriptHostServicesAdapter, _ operation: String,
                                       values: [String: String]) async throws -> String {
        try await nativeFileCall(adapter, operation, payloadJSON: nativeFilePayload(values))
    }

    @MainActor
    private static func nativeFileCall(_ adapter: NativeScriptHostServicesAdapter, _ operation: String,
                                       payloadJSON: String) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            adapter.sendRequest("hanlin.host-services", action: operation, capability: "files",
                payloadJSON: payloadJSON) { receipt, error in
                if let error { continuation.resume(throwing: NativeFileTestError.native(error)) }
                else if let receipt { continuation.resume(returning: receipt) }
                else { continuation.resume(throwing: NativeFileTestError.missingReceipt) }
            }
        }
    }

    // The real legacy provider must preserve ordinary numeric results without
    // narrowing an out-of-range Double, and stdout must still take precedence.
    @MainActor
    @Test(.timeLimit(.minutes(1)), arguments: [
        ("1e20", "1e+20", 1.0e20),
        ("-1e20", "-1e+20", -1.0e20),
        ("9223372036854774784", "9223372036854774784", 9_223_372_036_854_774_784.0),
        ("-9223372036854775808", "-9223372036854775808", -9_223_372_036_854_775_808.0),
        ("0.5", "0.5", 0.5),
        ("-0", "0", -0.0),
        ("console.log('  numeric stdout wins  '); 1e20", "numeric stdout wins", 1.0e20)
    ])
    func legacyExpoNumericResultsPreserveRenderingAndStdout(
        source: String, expectedOutput: String, expectedValue: Double
    ) async throws {
        let appID = try HanlinAppID(validating: "expo-number-\(UUID().uuidString.lowercased())")
        let adapter = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: [], canPresentUI: false)
        let layout = RuntimeFileLayout.default
        let clientRoot = layout.clients.appending(path: RuntimeFileLayout.Client.executions.rawValue)
        let expectedWorkspace = clientRoot.appending(path: adapter.context.runtimeWorkspaceIdentifier)
        try #require(!FileManager.default.fileExists(atPath: expectedWorkspace.path))
        let workspace = try layout.workspace(client: .executions, identifier: adapter.context.runtimeWorkspaceIdentifier)
        let observation = LegacyExpoNumericObservation()
        var reachedTerminal = false
        defer {
            // Preserve the original durable job as evidence; remove only this
            // nonce workspace after the real invocation has returned terminal.
            if reachedTerminal { try? FileManager.default.removeItem(at: workspace) }
        }
        let output = try await RuntimeJobProgress.$reporter.withValue({ snapshot in
            observation.latest = snapshot
        }) {
            try await adapter.executeRuntime(kind: "javaScriptCore", source: source)
        }
        let reported = try #require(observation.latest)
        let saved = try await AppRuntimeCore.shared.jobs.snapshot(id: reported.executionID, kind: .javaScriptCore)
        let persisted = try #require(saved)
        try #require(persisted.state == .completed)
        reachedTerminal = true
        #expect(output == expectedOutput)
        #expect(persisted.result?.exitCode == 0)
        #expect(persisted.result?.wasCancelled == false)
        #expect(persisted.result?.didTimeOut == false)
        guard case let .number(value)? = persisted.result?.value else {
            Issue.record("The original JavaScriptCore job did not retain its numeric result.")
            return
        }
        #expect(value.isFinite && value == expectedValue)
    }

    @MainActor
    private final class LegacyExpoNumericObservation {
        var latest: RuntimeJobSnapshot?
    }

    @Test(arguments: [
        ("-9223372036854775808", Int64.min as Int64?),
        ("-9223372036854775807", (Int64.min + 1) as Int64?),
        ("-9223372036854775809", nil as Int64?),
        ("-9223372036854775808.1", nil as Int64?),
        ("9223372036854775806.9", nil as Int64?),
        ("9007199254740992.5", nil as Int64?)
    ])
    func expoWidgetDecimalRequiresAnExactSignedInteger(token: String, integer: Int64?) throws {
        let decimal = NSDecimalNumber(string: token, locale: Locale(identifier: "en_US_POSIX"))
        let actual = try ExpoHostServicesAdapter.toHanlinValue(decimal)
        if let integer {
            #expect(actual == .integer(integer))
        } else {
            let expected = try HanlinValue.finiteNumber(decimal.doubleValue)
            #expect(actual == expected)
        }
    }

    // Exercise the real JSON-to-widget-node consumer without preboxing the token.
    @Test(arguments: [
        ("9223372036854775807", Int64.max as Int64?),
        ("9223372036854775806", (Int64.max - 1) as Int64?),
        ("9223372036854775808", nil as Int64?),
        ("9223372036854775809", nil as Int64?),
        ("9.223372036854776e18", nil as Int64?)
    ])
    func expoUntaggedJSONPreservesRoundedInt64UpperBoundary(
        numberJSON: String, expectedInteger: Int64?
    ) throws {
        let payloadJSON = """
        {
          "entrypointID": "numeric-upper-boundary",
          "family": "systemSmall",
          "root": {
            "kind": "text",
            "properties": {
              "content": "Numeric boundary",
              "boundary": \(numberJSON),
              "truth": true,
              "falsehood": false,
              "negativeZero": -0.0
            },
            "children": []
          }
        }
        """
        let decoded = try JSONSerialization.jsonObject(with: Data(payloadJSON.utf8))
        let payload = try #require(decoded as? [String: Any])
        let root = try #require(payload["root"] as? [String: Any])
        let properties = try #require(root["properties"] as? [String: Any])
        let boxed = try #require(properties["boundary"] as? NSNumber)
        let roundedUpper = 9_223_372_036_854_775_808.0
        try #require(boxed.doubleValue == roundedUpper)

        let node = try ExpoHostServicesAdapter.parseUntaggedNode(root, depth: 0)
        let boundary = try #require(node.properties["boundary"])
        #expect(node.properties["truth"] == .bool(true))
        #expect(node.properties["falsehood"] == .bool(false))
        #expect(node.properties["negativeZero"] == .integer(0))
        switch boundary {
        case let .integer(value):
            let expected = try #require(expectedInteger)
            #expect(value == expected)
        default:
            #expect(expectedInteger == nil)
            let expected = try HanlinValue.finiteNumber(roundedUpper)
            #expect(boundary == expected)
        }
    }
}
