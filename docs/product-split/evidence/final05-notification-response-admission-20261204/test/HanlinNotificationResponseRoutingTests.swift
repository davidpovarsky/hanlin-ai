import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing
@preconcurrency import UserNotifications

@MainActor
@Suite("Original notification response admission", .serialized)
struct HanlinNotificationResponseRoutingTests {
    @Test func reusedIdentifierUsesReplacementInstallationAndPayload() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let controller = NotificationResponseControllerHarness(store: fixture.store)
        controller.didReceive(.init(request: fixture.first.request))
        #expect(controller.admittedIdentity == fixture.first.presentation.identity)
        #expect(fixture.first.request.identifier == fixture.second.request.identifier)
        #expect(fixture.first.presentation != fixture.second.presentation)
        #expect(fixture.first.event != fixture.second.event)

        #expect(controller.respond(to: fixture.second.request) == [.dismissAndForwardAction])
        #expect(controller.admittedIdentity == fixture.second.presentation.identity)
        #expect(try fixture.store.command(for: fixture.first.event.id) == nil)
        let command = try #require(try fixture.store.command(for: fixture.second.event.id))
        #expect(command.invocation.identity == fixture.second.event.identity)
        #expect(command.invocation.parameters == .string("new request payload"))
        #expect(try fixture.store.receipt(for: fixture.second.event.id)?.status == .queued)

        // Repeating the same response must retain the original queued receipt.
        let receipt = try fixture.store.receipt(for: fixture.second.event.id)
        #expect(controller.respond(to: fixture.second.request) == [.dismissAndForwardAction])
        #expect(try fixture.store.receipt(for: fixture.second.event.id) == receipt)
        #expect(try fixture.store.pendingCommands().map(\.id) == [fixture.second.event.id])
    }

    @Test func ordinaryReplacementCannotReplayCachedMiniAppContinuation() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let controller = NotificationResponseControllerHarness(store: fixture.store)
        controller.didReceive(.init(request: fixture.first.request))
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = "hanlin.response.fixture"
        content.title = "Ordinary replacement"
        content.userInfo = ["ordinary": true]
        let replacement = UNNotificationRequest(identifier: fixture.first.request.identifier,
            content: content, trigger: nil)
        #expect(controller.respond(to: replacement) == [.dismissAndForwardAction])
        #expect(controller.admittedIdentity == nil)
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: fixture.first.event.id) == nil)
    }

    @Test func invalidReplacementCannotForwardPreviouslyValidatedEnvelope() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let controller = NotificationResponseControllerHarness(store: fixture.store)
        controller.didReceive(.init(request: fixture.first.request))
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = "different.category"
        content.userInfo = fixture.second.request.content.userInfo
        let replacement = UNNotificationRequest(identifier: fixture.first.request.identifier,
            content: content, trigger: nil)
        #expect(controller.respond(to: replacement) == [.doNotDismiss])
        #expect(controller.admittedIdentity == nil)
        #expect(controller.admittedError != nil)
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func dismissalDoesNotEnqueueOrAdmitAnotherContinuation() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let controller = NotificationResponseControllerHarness(store: fixture.store)
        controller.didReceive(.init(request: fixture.first.request))
        #expect(controller.respond(to: fixture.second.request,
            action: UNNotificationDismissActionIdentifier) == [.dismiss])
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(controller.admittedIdentity == fixture.first.presentation.identity)
    }

    private struct Envelope {
        let presentation: HanlinNotificationPresentationPayload
        let event: HanlinNotificationEvent
        let request: UNNotificationRequest

        init(name: String, text: String) throws {
            let installation = try HanlinInstalledPackageID(validating: "installed." + name)
            let package = try HanlinPackageID(validating: "package." + name)
            presentation = try .init(identity: .init(installedPackageID: installation,
                packageID: package, generation: 1, entrypointID: "notificationUI"),
                parameters: .object(["selection": .string(name)]))
            event = try .init(id: UUID(), createdAt: .now,
                expiresAt: Date.now.addingTimeInterval(300),
                appID: .init(validating: "app." + name),
                identity: .init(installedPackageID: installation, packageID: package,
                    generation: 1, entrypointID: "receiveNotification"),
                actionID: .init(validating: "receiveNotification"),
                parameters: .string(text))
            let content = UNMutableNotificationContent()
            content.categoryIdentifier = "hanlin.response.fixture"
            content.title = "Delivery " + name
            content.userInfo = try presentation.userInfo().merging(event.userInfo()) { _, value in value }
            request = UNNotificationRequest(identifier: "same-system-replacement-id",
                content: content, trigger: nil)
        }
    }

    private struct Fixture {
        let root: URL
        let store: HanlinScriptExtensions.HanlinScriptExtensionStore
        let first: Envelope
        let second: Envelope

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent(
                "hanlin-response-admission-" + UUID().uuidString, isDirectory: true)
            store = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
            first = try .init(name: "first", text: "old cached payload")
            second = try .init(name: "second", text: "new request payload")
            let program = HanlinWidgetProgram(engine: .scriptwidget,
                sourceSHA256: String(repeating: "a", count: 64),
                compilerSHA256: String(repeating: "b", count: 64),
                javaScript: "async function $main() { $render(ScriptWidget.createElement('text', {}, 'Notification')); }",
                actions: [], families: ["systemLarge"])
            let data = try JSONEncoder().encode(program)
            var records: [HanlinNativePresentationSnapshot] = []
            for envelope in [first, second] {
                let identity = envelope.presentation.identity
                let artifact = try store.storeArtifact(data: data,
                    installedPackageID: identity.installedPackageID, generation: identity.generation)
                records.append(.init(identity: identity, displayName: identity.packageID.rawValue,
                    kind: .notificationUI, nativePresentation: .init(engine: .scriptwidget,
                        programRef: artifact.ref, programSHA256: artifact.sha256)))
            }
            try store.save(.init(schemaVersion: 2, generatedAt: .now, nativePresentations: records))
        }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
