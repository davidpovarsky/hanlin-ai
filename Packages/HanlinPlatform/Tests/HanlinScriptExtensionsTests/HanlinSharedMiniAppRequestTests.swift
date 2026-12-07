import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
@testable import HanlinScriptExtensions
import Testing

@Suite("Original MiniApp Share request admission")
struct HanlinSharedMiniAppRequestTests {
    @Test func prepareAndDecodePreserveTheInputWithoutQueueingOrRunningTheProgram() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let text = "שלום\né e\u{0301} — exact text"
        let parameters = HanlinValue.object([
            "integer": .integer(Int64.max), "boolean": .bool(false), "nothing": .null,
            "bytes": .data(Data([0, 255, 128])), "list": .array([.integer(-42), .string("עברית")]),
        ])
        let request = try fixture.request(text: text, parameters: parameters)
        let bytes = try request.encoded()
        let decoded = try HanlinSharedMiniAppRequest.decode(bytes, store: fixture.store, now: fixture.now)
        let presentation = try decoded.validatedPresentation(in: fixture.store, now: fixture.now)
        #expect(decoded.invocationID == request.invocationID)
        #expect(try decoded.encoded() == bytes)
        #expect(presentation.sessionID == request.invocationID && presentation.kind == .share)
        #expect(presentation.requiresConfirmation == true)
        #expect(presentation.actionName == Fixture.actionID)
        #expect(presentation.inputText.utf8.elementsEqual(text.utf8))
        #expect(try presentation.parameters.canonicalJSONData() == parameters.canonicalJSONData())
        #expect(!request.command.invocation.continueInForeground)
        #expect(request.command.invocation.delivery?.source == .share)
        #expect(request.command.invocation.delivery?.canPresentUI == true)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
        #expect(try fixture.store.pendingCommands().isEmpty)
        // The fixture's actual immutable native program throws if rendered.
        // Admission verifies its artifact but must not execute that program.
    }

    @Test(arguments: [false, true])
    func changedTextForTheSameUUIDIsRejectedByTheOriginalQueue(canonicallyEquivalent: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let id = UUID()
        let originalText = canonicallyEquivalent ? "é" : "first text"
        let changedText = canonicallyEquivalent ? "e\u{0301}" : "changed text"
        let first = try fixture.request(id: id, text: originalText)
        let second = try fixture.request(id: id, text: changedText)
        let firstBytes = try HanlinScriptExtensionStore.encoded(first.command)
        let secondBytes = try HanlinScriptExtensionStore.encoded(second.command)
        #expect(firstBytes != secondBytes, "Every exact input byte must participate in command identity.")
        _ = try #require(try fixture.store.enqueueAndClaim(first.command, now: fixture.now))
        #expect(throws: HanlinInvocationQueueError.duplicateIdentity) {
            try fixture.store.enqueueAndClaim(second.command, now: fixture.now)
        }
        #expect(try fixture.store.command(for: id)?.invocation.parameters == first.command.invocation.parameters)
        #expect(try fixture.store.receipt(for: id)?.attempt == 1)
    }

    @Test func repeatedDeliveryOfTheSameFileKeepsTheOriginalExecutorReceipt() async throws {
        let fixture = try Fixture(now: .now)
        defer { fixture.remove() }
        let prepared = try fixture.request(text: "actual original input")
        let bytes = try prepared.encoded()
        let first = try HanlinSharedMiniAppRequest.decode(bytes, store: fixture.store)
        let second = try HanlinSharedMiniAppRequest.decode(bytes, store: fixture.store)
        let executor = HanlinInvocationExecutor(store: fixture.store)
        let receipt = try #require(try await executor.execute(first.command) { command in
            #expect(command.id == prepared.invocationID)
            return .string("ACTUAL_HANDLER_RESULT")
        })
        let replay = try await executor.execute(second.command) { _ in
            Issue.record("The original executor replayed a completed Share request.")
            return .string("MUST_NOT_RUN")
        }
        #expect(receipt.status == .succeeded && receipt.value == .string("ACTUAL_HANDLER_RESULT"))
        #expect(replay == receipt)
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func futureCreationIsRejectedBeforeAnyQueueAdmission() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let data = try changingCommand(request) { command in
            command["createdAt"] = fixture.now.addingTimeInterval(1).timeIntervalSince1970 * 1_000
        }
        #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
            try HanlinSharedMiniAppRequest.decode(data, store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func expiryAndTheOriginalMaximumLifetimeAreEnforced() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        #expect(throws: HanlinSharedMiniAppRequestError.expired) {
            try HanlinSharedMiniAppRequest.decode(request.encoded(), store: fixture.store,
                                                 now: fixture.now.addingTimeInterval(600))
        }
        let oversizedLifetime = try changingDelivery(request) { delivery in
            delivery["expiresAt"] = fixture.now.addingTimeInterval(
                HanlinInvocationDelivery.maximumLifetime + 1).timeIntervalSince1970 * 1_000
        }
        #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
            try HanlinSharedMiniAppRequest.decode(oversizedLifetime, store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["generation", "disabled", "missing-action", "legacy-engine", "app-id"])
    func theCurrentInstalledPublicationOwnsAdmission(change: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        switch change {
        case "generation": try fixture.publish(generation: 2)
        case "disabled": try fixture.publish(disabled: true)
        case "missing-action": try fixture.publish(includeAction: false)
        case "legacy-engine": try fixture.publish(engine: .legacy)
        case "app-id": try fixture.publish(appID: .init(validating: "app.other-share"))
        default: Issue.record("Unknown publication mutation.")
        }
        if change == "disabled" || change == "legacy-engine" {
            do {
                _ = try HanlinSharedMiniAppRequest.decode(request.encoded(), store: fixture.store, now: fixture.now)
                Issue.record("An unavailable native descriptor was admitted.")
            } catch HanlinNativePresentationError.unavailable {
                // The original resolver owns this rejection.
            }
        } else {
            #expect(throws: HanlinSharedMiniAppRequestError.unavailable) {
                try HanlinSharedMiniAppRequest.decode(request.encoded(), store: fixture.store, now: fixture.now)
            }
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func duplicateKeysUseTheOriginalStrictParser() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let valid = String(decoding: try request.encoded(), as: UTF8.self)
        let duplicate = Data(("{\"format\":\"" + HanlinSharedMiniAppRequest.formatMarker + "\"," + String(valid.dropFirst())).utf8)
        do {
            _ = try HanlinSharedMiniAppRequest.decode(duplicate, store: fixture.store, now: fixture.now)
            Issue.record("A duplicate format key was admitted.")
        } catch HanlinContractError.duplicateObjectKey(let key, _) {
            #expect(key == "format")
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func encodedByteBudgetIsCheckedBeforeAdmission() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let bytes = try request.encoded()
        let maximum = bytes.count - 1
        let limits = HanlinValueLimits(maximumPayloadBytes: maximum)
        do {
            _ = try HanlinSharedMiniAppRequest.decode(bytes, store: fixture.store, now: fixture.now, limits: limits)
            Issue.record("An oversized marked request was admitted.")
        } catch HanlinContractError.sizeLimitExceeded(_, let measured, let actualMaximum, _) {
            #expect(measured == bytes.count && actualMaximum == maximum)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["{\"name\":\"ordinary JSON\"}", "[1,true,null]", "\"hanlin-miniapp-share\"",
                      "{\"format\":\"some-other-document\"}"])
    func ordinaryJSONIsNotAMiniAppRequest(json: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        #expect(throws: HanlinSharedMiniAppRequestError.notARequest) {
            try HanlinSharedMiniAppRequest.decode(Data(json.utf8), store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func unknownSchemaDoesNotExecuteOrMigrateTheRequest() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let data = try changingEnvelope(request) { $0["schemaVersion"] = 2 }
        #expect(throws: HanlinSharedMiniAppRequestError.unsupportedSchema(2)) {
            try HanlinSharedMiniAppRequest.decode(data, store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["foreground", "source", "gesture", "presentation"])
    func shareDeliveryCannotBecomeAnImplicitForegroundRequest(field: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let data: Data
        if field == "foreground" {
            data = try changingInvocation(request) { $0["continueInForeground"] = true }
        } else {
            data = try changingDelivery(request) { delivery in
                switch field {
                case "source": delivery["source"] = "foreground"
                case "gesture": delivery["userGesturePresent"] = false
                case "presentation": delivery["canPresentUI"] = false
                default: Issue.record("Unknown delivery mutation.")
                }
            }
        }
        #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
            try HanlinSharedMiniAppRequest.decode(data, store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func anUnboundInputPayloadCannotReachTheNativePresentation() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let data = try changingInvocation(request) { invocation in
            let unbound = try HanlinScriptExtensionStore.encoded(HanlinValue.string("missing exact text envelope"))
            invocation["parameters"] = try JSONSerialization.jsonObject(with: unbound)
        }
        #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
            try HanlinSharedMiniAppRequest.decode(data, store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func aChangedImmutableProgramIsRejectedByTheOriginalArtifactVerifier() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let snapshot = try #require(try fixture.store.loadReadOnly())
        let descriptor = try #require(snapshot.intentEntities.first?.nativePresentation)
        try Data("changed outside the original publication".utf8)
            .write(to: fixture.store.root.appending(path: descriptor.programRef), options: .atomic)
        #expect(throws: HanlinScriptExtensionStoreError.integrityMismatch) {
            try HanlinSharedMiniAppRequest.decode(request.encoded(), store: fixture.store, now: fixture.now)
        }
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    private func changingEnvelope(
        _ request: HanlinSharedMiniAppRequest,
        _ change: (inout [String: Any]) throws -> Void
    ) throws -> Data {
        var object = try #require(try JSONSerialization.jsonObject(with: request.encoded()) as? [String: Any])
        try change(&object)
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func changingCommand(
        _ request: HanlinSharedMiniAppRequest,
        _ change: (inout [String: Any]) throws -> Void
    ) throws -> Data {
        try changingEnvelope(request) { object in
            var command = try #require(object["command"] as? [String: Any])
            try change(&command)
            object["command"] = command
        }
    }

    private func changingInvocation(
        _ request: HanlinSharedMiniAppRequest,
        _ change: (inout [String: Any]) throws -> Void
    ) throws -> Data {
        try changingCommand(request) { command in
            var invocation = try #require(command["invocation"] as? [String: Any])
            try change(&invocation)
            command["invocation"] = invocation
        }
    }

    private func changingDelivery(
        _ request: HanlinSharedMiniAppRequest,
        _ change: (inout [String: Any]) throws -> Void
    ) throws -> Data {
        try changingInvocation(request) { invocation in
            var delivery = try #require(invocation["delivery"] as? [String: Any])
            try change(&delivery)
            invocation["delivery"] = delivery
        }
    }

    private struct Fixture {
        static let actionID = "action.present"
        let root: URL
        let store: HanlinScriptExtensionStore
        let identity: HanlinScriptExtensionIdentity
        let appID: HanlinAppID
        let now: Date
        let programData: Data

        init(now: Date = Date(timeIntervalSince1970: 1_700_000_000)) throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-share-request-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = HanlinScriptExtensionStore(root: root)
            identity = .init(installedPackageID: try .init(validating: "installed.share-request"),
                             packageID: try .init(validating: "package.share-request"),
                             generation: 1, entrypointID: "intents.main")
            appID = try .init(validating: "app.share-request")
            self.now = now
            let program = HanlinWidgetProgram(engine: .expo,
                sourceSHA256: String(repeating: "a", count: 64),
                compilerSHA256: String(repeating: "b", count: 64),
                javaScript: "() => { throw new Error('MUST_NOT_EXECUTE_DURING_ADMISSION'); }",
                actions: [], families: ["systemLarge"])
            programData = try JSONEncoder().encode(program)
            try publish()
        }

        func publish(generation: UInt64 = 1, disabled: Bool = false,
                     includeAction: Bool = true, engine: HanlinWidgetEngine = .expo,
                     appID: HanlinAppID? = nil) throws {
            let current = HanlinScriptExtensionIdentity(installedPackageID: identity.installedPackageID,
                packageID: identity.packageID, generation: generation, entrypointID: identity.entrypointID)
            let artifact = try store.storeArtifact(data: programData,
                installedPackageID: current.installedPackageID, generation: current.generation)
            let descriptor = HanlinNativePresentationDescriptor(engine: engine,
                programRef: artifact.ref, programSHA256: artifact.sha256)
            try store.save(.init(schemaVersion: 2, generatedAt: now,
                intentEntities: includeAction ? [
                    .init(identity: current, id: Self.actionID, displayName: "Original native Share action",
                          appID: appID ?? self.appID, nativePresentation: descriptor)
                ] : [], inactiveWidgetInstallations: disabled ? [current.installedPackageID.rawValue] : []))
        }

        func request(id: UUID = UUID(), text: String = "", parameters: HanlinValue = .null) throws -> HanlinSharedMiniAppRequest {
            try .prepare(identity: identity, actionID: Self.actionID, inputText: text,
                         parameters: parameters, store: store, invocationID: id,
                         now: now, expiresAt: now.addingTimeInterval(600))
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
