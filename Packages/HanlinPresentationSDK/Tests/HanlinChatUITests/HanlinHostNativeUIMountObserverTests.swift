#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import HanlinChatUI

@Suite(.serialized) @MainActor
struct HanlinHostNativeUIMountObserverTests {
    @MainActor private final class Fixture {
        let request: HanlinHostNativeUIRequest
        let tool: HanlinHostTool
        let window: NSWindow
        var context: HanlinHostContext
        var receipts: [HanlinHostNativeUIMount] = []
        var unmounted: [UUID] = []
        var rejections: [HanlinHostError] = []
        var allowed = true
        var acceptsWindow = true
        var onValidate: (@MainActor () throws -> Void)?

        init() throws {
            _ = NSApplication.shared
            let namespace = try HanlinConversationNamespace(app: "mount-fixture", account: "original", workspace: "w", space: "s")
            context = .init(namespace: namespace, sceneID: UUID(), generation: UUID())
            let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "fixture"), localToolID: try .init(validating: "original"))
            let revision = try HanlinDescriptorRevision(1)
            let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision, owner: .system,
                title: .init(["en": "Original"]), summary: .init(["en": "Host-owned original view"]),
                inputSchema: HanlinHostNativeUIComponent.credentialInputSchema,
                outputSchema: HanlinHostNativeUIComponent.credentialOutputSchema,
                risk: .write, presentation: .init())
            let tool = HanlinHostTool(route: .init(alias: "original", logicalToolID: logical, descriptorRevision: revision),
                descriptor: descriptor, writeGuarantee: .hostManagedMutation,
                nativeUI: .init(kind: .credential, placements: [.sheet, .inline]))
            self.tool = tool
            let call = try HanlinToolInvocationRequest(id: .init(validating: UUID().uuidString.lowercased()), logicalToolID: logical,
                aliasUsed: "original", descriptorRevision: revision, routingTableRevision: .init(1),
                arguments: .object([:]), origin: .assistantModel, deadline: .now.addingTimeInterval(60), limits: .init())
            let invocation = HanlinHostInvocation(request: call, session: .init(conversationID: UUID(), context: context),
                runID: UUID(), step: 0, providerCallID: "mount-call", writeGuarantee: .hostManagedMutation)
            request = try .init(invocation: invocation, tool: tool, placement: .sheet, currentContext: context)
            window = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 220, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "Hanlin original mount fixture"
        }

        var configuration: HanlinHostNativeUIMountConfiguration {
            .init(request: request, currentContext: { self.context },
                  isExpectedWindow: { self.acceptsWindow && $0 === self.window },
                  validateLiveAuthority: { _ in
                      guard self.allowed else { throw HanlinHostError.denied }
                      try self.onValidate?()
                  },
                  onMounted: { self.receipts.append($0) },
                  onUnmounted: { self.unmounted.append($0.invocation.resultID) },
                  onRejected: { _, error in self.rejections.append(error) })
        }

        func close() { window.orderOut(nil); window.close() }
        func changeContext() {
            context = .init(namespace: context.namespace, sceneID: context.sceneID, generation: UUID())
        }
    }

    private func drainMainActor() async {
        for _ in 0..<8 { await Task.yield() }
    }

    @Test func detachedOrHiddenOriginalViewCannotAcknowledgePresentation() async throws {
        let f = try Fixture(); defer { f.close() }
        let tracker = HanlinHostNativeUIMountTracker()
        tracker.update(f.configuration, window: nil)
        await drainMainActor()
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.unmounted.isEmpty)
        tracker.dismantle()
    }

    @Test func actualNativeProbeAcknowledgesOneWindowAttachmentAndDetaches() async throws {
        let f = try Fixture(); defer { f.close() }
        let probe = HanlinHostNativeUIProbeView(configuration: f.configuration)
        f.window.contentView?.addSubview(probe)
        f.window.orderFrontRegardless()
        probe.configure(f.configuration)
        await drainMainActor()
        #expect(probe.window === f.window)
        #expect(f.receipts.count == 1)
        probe.configure(f.configuration)
        await drainMainActor()
        #expect(f.receipts.count == 1)
        _ = try HanlinHostNativeUIResult(request: f.request, status: .completed, mount: f.receipts.first)
        probe.removeFromSuperview()
        await drainMainActor()
        #expect(f.unmounted == [f.request.invocation.resultID])
        probe.tracker.dismantle()
    }

    @Test func foreignWindowAndRevokedAuthorityAreRejectedWithoutMount() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        f.acceptsWindow = false
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.rejections == [.staleContext])
        f.acceptsWindow = true; f.allowed = false
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.rejections == [.staleContext, .denied])
        tracker.dismantle()
    }

    @Test func contextChangedByAuthorityCallbackCannotReceiveReceipt() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        f.onValidate = { f.changeContext() }
        let tracker = HanlinHostNativeUIMountTracker()
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.rejections == [.staleContext])
        tracker.dismantle()
    }

    @Test func queuedObservationCannotOutliveDismantling() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        tracker.update(f.configuration, window: f.window)
        tracker.dismantle()
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.unmounted.isEmpty)
        // A window notification or SwiftUI update can arrive before native deinit.
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.unmounted.isEmpty)
    }

    @Test func hidingAnAcknowledgedWindowEmitsOneUnmount() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.count == 1)
        f.window.orderOut(nil)
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        tracker.update(f.configuration, window: nil)
        await drainMainActor()
        tracker.dismantle()
        #expect(f.unmounted == [f.request.invocation.resultID])
    }

    @Test func synchronousReconfigurationSupersedesAnOlderObservation() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        f.onValidate = {
            f.onValidate = nil
            f.allowed = false
            tracker.update(f.configuration, window: f.window)
        }
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.rejections == [.denied])
        tracker.dismantle()
    }

    @Test func supersededThrowingAuthorityCannotDeliverAnOlderRejection() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        f.onValidate = {
            f.onValidate = nil
            f.allowed = false
            tracker.update(f.configuration, window: f.window)
            throw HanlinHostError.staleContext
        }
        tracker.update(f.configuration, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty && f.rejections == [.denied])
        tracker.dismantle()
    }

    @Test func changingPlacementWithinOneCallNeedsANewMatchingMount() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        let tracker = HanlinHostNativeUIMountTracker()
        let old = f.configuration
        tracker.update(old, window: f.window)
        await drainMainActor()
        #expect(f.receipts.count == 1)
        let inline = try HanlinHostNativeUIRequest(invocation: f.request.invocation, tool: f.tool,
                                                   placement: .inline, currentContext: f.context)
        let changed = HanlinHostNativeUIMountConfiguration(request: inline, currentContext: old.currentContext,
            isExpectedWindow: old.isExpectedWindow, validateLiveAuthority: old.validateLiveAuthority,
            onMounted: old.onMounted, onUnmounted: old.onUnmounted, onRejected: old.onRejected)
        tracker.update(changed, window: f.window)
        await drainMainActor()
        #expect(f.receipts.count == 2 && f.unmounted == [f.request.invocation.resultID])
        _ = try HanlinHostNativeUIResult(request: inline, status: .completed, mount: f.receipts.last)
        tracker.dismantle()
    }

    @Test func rejectionRebindsWhenPlacementChangesWithinOneCall() async throws {
        let f = try Fixture(); defer { f.close() }
        f.window.orderFrontRegardless()
        try #require(f.window.isVisible)
        f.allowed = false
        let tracker = HanlinHostNativeUIMountTracker()
        let original = f.configuration
        tracker.update(original, window: f.window)
        await drainMainActor()
        tracker.update(original, window: f.window)
        await drainMainActor()
        #expect(f.rejections == [.denied])

        let inline = try HanlinHostNativeUIRequest(invocation: f.request.invocation, tool: f.tool,
                                                   placement: .inline, currentContext: f.context)
        var rejectedPlacements: [HanlinHostNativeUIPlacement] = []
        let changed = HanlinHostNativeUIMountConfiguration(request: inline,
            currentContext: original.currentContext, isExpectedWindow: original.isExpectedWindow,
            validateLiveAuthority: original.validateLiveAuthority,
            onMounted: original.onMounted, onUnmounted: original.onUnmounted,
            onRejected: { request, error in
                rejectedPlacements.append(request.placement)
                f.rejections.append(error)
            })
        tracker.update(changed, window: f.window)
        await drainMainActor()
        tracker.update(changed, window: f.window)
        await drainMainActor()
        #expect(f.receipts.isEmpty)
        #expect(f.rejections == [.denied, .denied])
        #expect(rejectedPlacements == [.inline])
        tracker.dismantle()
    }
}
#endif
