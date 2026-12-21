import Foundation
import HanlinExpoRuntime
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinScriptStore
import XCTest
@testable import AI_Hanlin

/// Actual installed Metro/Hermes bundle -> Expo module -> owning platform/store.
/// WidgetKit preparation is checked separately from an OS placement/render claim.
@MainActor
final class HanlinExpoHostServicesAcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    func testInstalledExpoActionsReturnActualReplyAndFailure() async throws {
        let fixture = try await installedFixture(inProductionHost: true)
        defer { fixture.platform.dismissActiveApplication(); try? FileManager.default.removeItem(at: fixture.root) }
        // Both alternatives and the output contract must survive the original installed-package reader.
        let descriptor = try fixture.package.appDescriptor()
        let echoAction = try XCTUnwrap(descriptor.actions.first { $0.id.rawValue == "hostServicesEcho" })
        let expectedCapabilities = [try HanlinCapabilityID(validating: "storage"),
                                    try HanlinCapabilityID(validating: "inter-app.share")]
        XCTAssertEqual(echoAction.capabilities, expectedCapabilities,
                       "The original installed parser must preserve both declared action capabilities")
        guard echoAction.capabilities == expectedCapabilities else { return }
        XCTAssertTrue(Set(expectedCapabilities).isSubset(of: Set(descriptor.capabilities.map(\.id))),
                      "Both alternatives must already be granted to the installed app")
        let outputSchema = try XCTUnwrap(echoAction.outputSchema)
        XCTAssertEqual(try outputSchema.canonicalJSONData(), Data(
            #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"computed":{"minimum":0,"type":"integer"},"storageVerified":{"const":true}},"required":["computed","storageVerified"],"type":"object"}"#.utf8))
        let host = HanlinMiniAppHost.shared
        await host.refresh(installedPackages: fixture.platform.installedPackages)
        XCTAssertNil(host.lastError)
        let publishedItem = try XCTUnwrap(host.items.first { $0.id == fixture.package.appID })
        let publishedAction = try XCTUnwrap(publishedItem.descriptor.actions.first { $0.id == echoAction.id })
        XCTAssertEqual(publishedAction, echoAction,
                       "The broker factory and expectedAction must bind the installed action")

        let id = UUID()
        let payload: HanlinValue = .object(["ordinal": .integer(19), "unicode": .string("שלום"),
            "nested": .array([.null, .bool(true)])])
        let value = try await invoke(fixture, action: "hostServicesEcho", id: id, payload: payload)
        guard case let .object(reply) = value else { return XCTFail("Actual JS action returned no object") }
        XCTAssertEqual(reply["id"], .string(id.uuidString))
        XCTAssertEqual(reply["caller"], .string("hanlin.host"))
        XCTAssertEqual(reply["action"], .string("hostServicesEcho"))
        XCTAssertEqual(reply["parameters"], payload)
        XCTAssertEqual(reply["computed"], .integer(20))
        XCTAssertEqual(reply["storageVerified"], .bool(true))
        let failureID = UUID()
        do {
            _ = try await invoke(fixture, action: "hostServicesFail", id: failureID, payload: .null)
            XCTFail("An actual JS rejection must not become a successful acknowledgement")
        } catch let error as HanlinMiniAppActionChannel.ChannelError {
            XCTAssertEqual(error, .executionFailed("HOST_SERVICES_EXPECTED_FAILURE:" + failureID.uuidString))
        }
        // The failure must not poison the next request/response or reuse its UUID.
        let next = try await invoke(fixture, action: "hostServicesEcho", id: UUID(), payload: payload)
        guard case let .object(nextReply) = next else { return XCTFail("Action channel did not recover") }
        XCTAssertEqual(nextReply["computed"], .integer(20))
        XCTAssertNotEqual(nextReply["id"], reply["id"])
        attach(value, name: "expo-installed-action-reply")

        // Use the same installed Hermes handler through the real notification
        // ingress, durable queue, live-target validation and Host broker.
        // This establishes native action delivery, not OS push/tap execution.
        let challenge = UUID().uuidString
        let notificationPayload: HanlinJSONValue = .object([
            "ordinal": .integer(41), "unicode": .string("שלום🙂"), "challenge": .string(challenge)
        ])
        let notification = try notificationEvent(fixture, action: "hostServicesEcho", payload: notificationPayload)
        try fixture.platform.receiveNotificationEvent(notification)
        let notificationReceipt = try await waitForNotificationReceipt(fixture, id: notification.id)
        XCTAssertEqual(notificationReceipt.invocationID, notification.id)
        XCTAssertEqual(notificationReceipt.status, .succeeded)
        XCTAssertEqual(notificationReceipt.attempt, 1)
        XCTAssertNil(notificationReceipt.failure)
        guard case let .object(notificationReply)? = notificationReceipt.value else {
            return XCTFail("The notification queue must retain the actual installed JS action result")
        }
        XCTAssertEqual(notificationReply["id"], .string(notification.id.uuidString))
        XCTAssertEqual(notificationReply["caller"], .string("hanlin.host"))
        XCTAssertEqual(notificationReply["action"], .string("hostServicesEcho"))
        XCTAssertEqual(notificationReply["parameters"], try HanlinValue(jsonValue: notificationPayload))
        XCTAssertEqual(notificationReply["computed"], .integer(42))
        XCTAssertEqual(notificationReply["storageVerified"], .bool(true))
        let reopened = HanlinScriptExtensions.HanlinScriptExtensionStore(root: fixture.extensions.root)
        XCTAssertEqual(try reopened.receipt(for: notification.id), notificationReceipt)
        try fixture.platform.receiveNotificationEvent(notification)
        await fixture.platform.resumePendingInvocations()
        XCTAssertEqual(try reopened.receipt(for: notification.id), notificationReceipt,
                       "A later delivery/tap must retain the same terminal receipt and action attempt")

        let rejected = try notificationEvent(fixture, action: "hostServicesFail", payload: .null)
        try fixture.platform.receiveNotificationEvent(rejected)
        let rejectedReceipt = try await waitForNotificationReceipt(fixture, id: rejected.id)
        XCTAssertEqual(rejectedReceipt.status, .failed)
        XCTAssertEqual(rejectedReceipt.failure, .actionFailed)
        XCTAssertEqual(rejectedReceipt.attempt, 1)
        XCTAssertNil(rejectedReceipt.value)
        for (name, receipt) in [("notification-installed-expo-result", notificationReceipt),
                                ("notification-installed-expo-action-error", rejectedReceipt)] {
            let attachment = XCTAttachment(data: try JSONEncoder().encode(receipt), uniformTypeIdentifier: "public.json")
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        // The original notification queue selects the first declared capability (storage).
        // Exercise the second alternative through that same shared Host registration.
        let brokerID = UUID()
        let brokerPayload: HanlinValue = .object(["ordinal": .integer(43), "unicode": .string("שלום🙂")])
        let brokerValue = try await invoke(fixture, action: "hostServicesEcho", id: brokerID,
                                           payload: brokerPayload, brokerCapability: expectedCapabilities[1])
        guard case let .object(brokerReply) = brokerValue else {
            return XCTFail("The shared Host broker must retain the actual installed JS result")
        }
        XCTAssertEqual(brokerReply["id"], .string(brokerID.uuidString))
        XCTAssertEqual(brokerReply["caller"], .string("hanlin.host"))
        XCTAssertEqual(brokerReply["action"], .string("hostServicesEcho"))
        XCTAssertEqual(brokerReply["parameters"], brokerPayload)
        XCTAssertEqual(brokerReply["computed"], .integer(44))
        XCTAssertEqual(brokerReply["storageVerified"], .bool(true))
        let admittedAudit = await host.requestBroker.auditEvents()
        for acceptedID in [notification.id, brokerID] {
            let events = admittedAudit.filter { $0.requestID == acceptedID }
            XCTAssertEqual(events.count, 1)
            XCTAssertEqual(events.first?.allowed, true)
            XCTAssertEqual(events.first?.outcome, "success")
        }
        attach(brokerValue, name: "expo-installed-second-capability-result")

        // The unchanged real handler can produce this ordinary JSON result. Its
        // declared output contract must reject it before a queue success is saved.
        let invalidPayload: HanlinJSONValue = .object(["ordinal": .integer(-2), "unicode": .string("שלום🙂")])
        let invalidControlID = UUID()
        let invalidControl = try await invoke(fixture, action: "hostServicesEcho", id: invalidControlID,
                                              payload: try HanlinValue(jsonValue: invalidPayload))
        guard case let .object(invalidControlReply) = invalidControl else {
            return XCTFail("The real Echo handler must produce the invalid-output control")
        }
        XCTAssertEqual(invalidControlReply["id"], .string(invalidControlID.uuidString))
        XCTAssertEqual(invalidControlReply["parameters"], try HanlinValue(jsonValue: invalidPayload))
        XCTAssertEqual(invalidControlReply["computed"], .integer(-1))
        XCTAssertEqual(invalidControlReply["storageVerified"], .bool(true))
        attach(invalidControl, name: "expo-installed-schema-invalid-control")

        let invalidOutput = try notificationEvent(fixture, action: "hostServicesEcho", payload: invalidPayload)
        XCTAssertNotEqual(invalidOutput.id, invalidControlID)
        try fixture.platform.receiveNotificationEvent(invalidOutput)
        let invalidOutputReceipt = try await waitForNotificationReceipt(fixture, id: invalidOutput.id)
        XCTAssertEqual(invalidOutputReceipt.invocationID, invalidOutput.id)
        XCTAssertEqual(invalidOutputReceipt.status, .failed)
        XCTAssertEqual(invalidOutputReceipt.failure, .actionFailed)
        XCTAssertEqual(invalidOutputReceipt.attempt, 1)
        XCTAssertNil(invalidOutputReceipt.value)
        let invalidAudit = await host.requestBroker.auditEvents().filter { $0.requestID == invalidOutput.id }
        XCTAssertEqual(invalidAudit.count, 1)
        XCTAssertEqual(invalidAudit.first?.allowed, true)
        XCTAssertEqual(invalidAudit.first?.outcome, "failure: action_failed")
        XCTAssertFalse(invalidAudit.contains { $0.outcome == "success" })
        XCTAssertEqual(try reopened.receipt(for: invalidOutput.id), invalidOutputReceipt)
        try fixture.platform.receiveNotificationEvent(invalidOutput)
        await fixture.platform.resumePendingInvocations()
        XCTAssertEqual(try reopened.receipt(for: invalidOutput.id), invalidOutputReceipt,
                       "Schema rejection must remain terminal after reopening and redelivery")
        let retainedInvalidAudit = await host.requestBroker.auditEvents().filter { $0.requestID == invalidOutput.id }
        XCTAssertEqual(retainedInvalidAudit, invalidAudit,
                       "Redelivery must not rerun the rejected action or publish success")
        for (name, data) in [("notification-installed-expo-schema-rejection", try JSONEncoder().encode(invalidOutputReceipt)),
                             ("notification-installed-expo-schema-rejection-audit", try JSONEncoder().encode(invalidAudit))] {
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testPreparedExpoWidgetPublicationReachesExistingConsumer() async throws {
        let fixture = try await installedFixture()
        defer { fixture.platform.dismissActiveApplication(); try? FileManager.default.removeItem(at: fixture.root) }
        let before = try XCTUnwrap(fixture.extensions.load())
        let instance = try XCTUnwrap(before.widgetInstances.first(where: {
            $0.identity.installedPackageID == fixture.package.record.installedPackageID && $0.engine == .expo && $0.isDefault
        }))
        let template = try XCTUnwrap(before.widgets.first(where: { $0.identity == instance.identity && $0.family == "systemMedium" }))
        let (_, originalDigest) = try fixture.extensions.loadProgram(for: template)
        let props: HanlinValue = .object(["title": .string("HOST_SERVICES_PUBLISHED_WIDGET"), "counter": .integer(31)])
        let invocationID = UUID()
        // The real JS handler calls the public tagged facade; only its native
        // acknowledgement can complete this installed-package invocation.
        let value = try await invoke(fixture, action: "hostServicesPublishWidget", id: invocationID, payload: props)
        guard case let .object(receipt) = value else { return XCTFail("Missing publication receipt") }
        XCTAssertEqual(receipt["invocationID"], .string(invocationID.uuidString))
        XCTAssertEqual(receipt["installedPackageID"], .string(fixture.package.record.installedPackageID.rawValue))
        XCTAssertEqual(receipt["packageID"], .string(fixture.package.record.packageID.rawValue))
        XCTAssertEqual(receipt["generation"], .integer(Int64(fixture.package.record.activeGeneration)))
        XCTAssertEqual(receipt["entityID"], .string(instance.entityID))
        XCTAssertEqual(receipt["artifactSHA256"], .string(originalDigest))
        XCTAssertEqual(receipt["publication"], .string("prepared-expo-state"))
        for key in ["ok", "published", "stateCommitted", "catalogVisible", "reloadRequested"] {
            XCTAssertEqual(receipt[key], .bool(true), key)
        }
        XCTAssertEqual(receipt["osRendered"], .null)
        let reopened = HanlinScriptExtensions.HanlinScriptExtensionStore(root: fixture.extensions.root)
        let state = try XCTUnwrap(reopened.load()?.widgetStates.first(where: { $0.identity == instance.identity && $0.engine == .expo }))
        XCTAssertEqual(try .object(HanlinObject(uniqueMembers: Array(state.values))), props)
        XCTAssertEqual(receipt["revision"], .integer(Int64(state.revision)))
        XCTAssertEqual(state.artifactSHA256, originalDigest)
        let prepared = HanlinWidgetPreparation.prepare(store: reopened, entityID: instance.entityID, family: "systemMedium")
        guard case let .expo(node, context) = prepared else { return XCTFail("The actual Expo program consumer failed: \(prepared)") }
        XCTAssertEqual(context.identity, instance.identity)
        XCTAssertEqual(context.artifactSHA256, originalDigest)
        let texts = nativeTexts(node)
        XCTAssertTrue(texts.contains("HOST_SERVICES_PUBLISHED_WIDGET"), "The original layout must consume the new title")
        XCTAssertTrue(texts.contains("Counter: 31"), "The original layout must consume the new counter")
        let stale = HanlinScriptExtensionIdentity(installedPackageID: instance.identity.installedPackageID,
            packageID: instance.identity.packageID, generation: instance.identity.generation + 1,
            entrypointID: instance.identity.entrypointID, variantID: instance.identity.variantID)
        XCTAssertThrowsError(try reopened.publishExpoWidgetProps(identity: stale, props: [:])) { error in
            XCTAssertEqual(error as? HanlinWidgetActionError, .inactiveInstance)
        }
        let unchanged = try XCTUnwrap(reopened.load()?.widgetStates.first(where: { $0.identity == instance.identity && $0.engine == .expo }))
        XCTAssertEqual(unchanged, state)
        attach(value, name: "expo-prepared-widget-state-receipt")
        attach(node, name: "expo-prepared-widget-actual-consumer")
    }

    private struct Fixture {
        let root: URL
        let platform: HanlinScriptingPlatform
        let extensions: HanlinScriptExtensions.HanlinScriptExtensionStore
        let package: HanlinStoredPackageSnapshot
    }

    private func installedFixture(inProductionHost: Bool = false) async throws -> Fixture {
        let bundle = Bundle(for: Self.self)
        let resources = try XCTUnwrap(bundle.url(forResource: "HostServicesProbe", withExtension: "bundle", subdirectory: "Fixtures")
            ?? bundle.url(forResource: "HostServicesProbe", withExtension: "bundle"))
        let archive = resources.appending(path: "ExpoSwiftUIProbeA.hanlinExpo")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path), "The original Metro preparation must stage the actual fixture")
        let root = FileManager.default.temporaryDirectory.appending(path: "ExpoHostServices-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let extensions: HanlinScriptExtensions.HanlinScriptExtensionStore
        let platform: HanlinScriptingPlatform
        if inProductionHost {
            // The production broker deliberately targets the shared owning
            // platform. Import there, without installing a test broker route.
            extensions = try HanlinScriptingPlatform.productExtensionStore()
            platform = .shared
        } else {
            extensions = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root.appending(path: "Extensions"))
            platform = HanlinScriptingPlatform(rootOverride: root.appending(path: "InstalledPlatform"), initialization: .init(
                registerExpoDefines: { HanlinExpoSession.ensureAppDefinesLoaded() },
                makeExtensionStore: { extensions }, enqueuePublication: { work in work() }))
        }
        do {
            XCTAssertNil(platform.bootstrapError)
            if inProductionHost { await platform.restore() }
            let previousIDs = Set(platform.installedPackages.map { $0.record.installedPackageID })
            await platform.importPackage(from: archive)
            XCTAssertTrue(platform.canInstallPreview, platform.importDiagnostics.map(\.message).joined(separator: "\n"))
            let importedName = try XCTUnwrap(platform.preview?.manifest?.name)
            if inProductionHost && platform.installedPackages.contains(where: { $0.manifest?.name == importedName }) {
                XCTFail("The acceptance fixture must not replace a pre-existing package in the owning Host")
                throw NSError(domain: "HanlinNotificationAcceptance", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Pre-existing acceptance fixture"])
            }
            await platform.installPreview()
            let newPackages = platform.installedPackages.filter {
                !previousIDs.contains($0.record.installedPackageID) && $0.manifest?.name == importedName
            }
            if inProductionHost {
                // Register exact owned cleanup before assertions can stop the case.
                for owned in newPackages {
                    let installedID = owned.record.installedPackageID
                    addTeardownBlock {
                        await platform.uninstall(installedID)
                        let remainsInstalled = await MainActor.run {
                            platform.installedPackages.contains { $0.record.installedPackageID == installedID }
                        }
                        XCTAssertFalse(remainsInstalled, "The acceptance-owned import must be removed after the case")
                    }
                }
            }
            XCTAssertEqual(newPackages.count, 1)
            let package = try XCTUnwrap(newPackages.first)
            XCTAssertTrue(package.enabled)
            XCTAssertGreaterThan(package.record.activeGeneration, 0)
            let descriptor = try package.appDescriptor()
            let app = try XCTUnwrap(package.entrypoints.first(where: { $0.kind == .app && $0.runtimeProfile == .hanlinExpo }))
            for name in ["hostServicesEcho", "hostServicesFail", "hostServicesPublishWidget"] {
                let action = try XCTUnwrap(descriptor.actions.first(where: { $0.id.rawValue == name }))
                XCTAssertEqual(action.handler, app.sourcePath)
                XCTAssertTrue(action.capabilities.contains(try .init(validating: "inter-app.share")))
            }
            XCTAssertTrue(package.entrypoints.contains(where: { $0.kind == .widget && $0.widgetEngine == .expo }))
            await platform.launch(package.record.installedPackageID)
            XCTAssertEqual(platform.activeApplicationID, package.record.installedPackageID)
            XCTAssertNotNil(platform.activeExpoController)
            return Fixture(root: root, platform: platform, extensions: extensions, package: package)
        } catch {
            platform.discardPreview()
            platform.dismissActiveApplication()
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    private func invoke(_ fixture: Fixture, action: String, id: UUID, payload: HanlinValue,
                        brokerCapability: HanlinCapabilityID? = nil) async throws -> HanlinValue {
        let completed = XCTestExpectation(description: "Real Expo action acknowledgement: " + action)
        var result: Result<HanlinValue, any Error>?
        let task = Task { @MainActor in
            defer { completed.fulfill() }
            do {
                if let brokerCapability {
                    let response = try await HanlinMiniAppHost.shared.requestBroker.request(.init(
                        id: id, caller: try .init(validating: "hanlin.host"), target: fixture.package.appID,
                        action: try .init(validating: action), capability: brokerCapability, payload: payload))
                    XCTAssertEqual(response.requestID, id)
                    result = .success(response.value)
                    return
                }
                result = .success(try await fixture.platform.executeHeadlessAction(
                    caller: try .init(validating: "hanlin.host"), targetAppID: fixture.package.appID,
                    action: try .init(validating: action), capability: try .init(validating: "inter-app.share"),
                    payload: payload, invocationID: id))
            } catch { result = .failure(error) }
        }
        let completion = await XCTWaiter.fulfillment(of: [completed], timeout: 60)
        task.cancel()
        XCTAssertEqual(completion, .completed, "The actual installed action must acknowledge before the test deadline")
        return try XCTUnwrap(result, "No native acknowledgement was received").get()
    }

    private func notificationEvent(_ fixture: Fixture, action: String,
                                   payload: HanlinJSONValue) throws -> HanlinNotificationEvent {
        let catalog = try XCTUnwrap(fixture.extensions.load())
        let entity = try XCTUnwrap(catalog.intentEntities.first(where: {
            $0.identity.installedPackageID == fixture.package.record.installedPackageID
                && $0.identity.generation == fixture.package.record.activeGeneration && $0.id == action
        }), "The installed package must publish its actual declared intent identity")
        let createdAt = Date.now
        return try .init(id: UUID(), createdAt: createdAt, expiresAt: createdAt.addingTimeInterval(60),
                         appID: fixture.package.appID, identity: entity.identity,
                         actionID: .init(validating: action), parameters: payload)
    }

    private func waitForNotificationReceipt(_ fixture: Fixture, id: UUID) async throws -> HanlinInvocationReceipt {
        let deadline = ContinuousClock.now + .seconds(60)
        while ContinuousClock.now < deadline {
            if let receipt = try fixture.extensions.receipt(for: id), receipt.status.isTerminal {
                return receipt
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        let status = try fixture.extensions.receipt(for: id)?.status.rawValue ?? "missing"
        XCTFail("The actual notification action did not reach a terminal receipt: " + status)
        throw NSError(domain: "HanlinNotificationAcceptance", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Notification receipt remained " + status])
    }

    private func nativeTexts(_ value: HanlinValue) -> [String] {
        switch value {
        case let .object(fields):
            let own: [String]
            if case let .string(type)? = fields["type"], type == "TextView",
               case let .object(props)? = fields["props"], case let .string(text)? = props["text"] { own = [text] }
            else { own = [] }
            return own + fields.values.flatMap(nativeTexts)
        case let .array(values): return values.flatMap(nativeTexts)
        default: return []
        }
    }

    private func attach(_ value: HanlinValue, name: String) {
        if let data = try? value.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .unbounded) {
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
