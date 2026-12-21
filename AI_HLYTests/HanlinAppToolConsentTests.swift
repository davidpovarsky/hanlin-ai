import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@Suite @MainActor struct HanlinAppToolConsentTests {
    private func invocation(deadline: Date = .now.addingTimeInterval(10)) throws -> HanlinHostInvocation {
        let namespace = try HanlinConversationNamespace(app: "consent-fixture", account: "account",
            workspace: "workspace", space: "space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "fixture"),
            localToolID: try .init(validating: "original-write"))
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: logical, aliasUsed: "original_write", descriptorRevision: try .init(1),
            routingTableRevision: .init(1), arguments: .object([:]), origin: .assistantModel,
            deadline: deadline, limits: try .init(maximumOutputBytes: 1024))
        return .init(request: request, session: .init(conversationID: UUID(), context: context),
            runID: UUID(), step: 0, providerCallID: UUID().uuidString,
            writeGuarantee: .hostManagedMutation, originalArgumentsJSON: Data("{}".utf8))
    }

    private func scope() -> HanlinToolApprovalScope {
        .init(app: "consent-fixture", account: "account", workspace: "workspace",
            providerID: "fixture", toolID: "original-write",
            manifestFingerprint: String(repeating: "a", count: 64),
            permissionFingerprint: String(repeating: "b", count: 64))
    }

    private func isolatedDefaults() throws -> (String, UserDefaults) {
        let name = "hanlin-consent-callback-test-" + UUID().uuidString
        return (name, try #require(UserDefaults(suiteName: name)))
    }

    @Test func terminalObserverRevokeDoesNotReplaceAnAcceptedReply() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = HanlinToolApprovalStore(defaults: defaults)
        let consent = HanlinAppToolConsent(grants: store)
        let call = try invocation()
        var decisions: [Bool] = []
        var pendingVisible = true
        consent.onChange = { request, decision in
            pendingVisible = pendingVisible && consent.pending?.id == request.id
            #expect(request.canonicalRunID == call.runID)
            #expect(request.providerCallID == call.providerCallID)
            if let decision {
                decisions.append(decision)
                // One bounded reentry reproduces owner cancellation without recursion.
                if decisions.count == 1 { consent.revoke() }
            } else {
                consent.answer(id: request.id, allowed: true)
            }
        }
        let accepted = await consent.request(call, approvalScope: scope())
        #expect(accepted)
        #expect(decisions == [true])
        #expect(pendingVisible)
        #expect(consent.pending == nil)
        #expect(store.allows(scope()))
        #expect(store.grants.count == 1)
    }

    @Test func terminalObserverCannotTurnDenialIntoADurableGrant() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = HanlinToolApprovalStore(defaults: defaults)
        let consent = HanlinAppToolConsent(grants: store)
        var decisions: [Bool] = []
        consent.onChange = { request, decision in
            if let decision {
                decisions.append(decision)
                if decisions.count == 1 { consent.answer(id: request.id, allowed: true) }
            } else {
                consent.answer(id: request.id, allowed: false)
            }
        }
        let accepted = await consent.request(try invocation(), approvalScope: scope())
        #expect(!accepted)
        #expect(decisions == [false])
        #expect(consent.pending == nil)
        #expect(store.grants.isEmpty)
    }

    @Test func synchronousAdmissionAnswerAllowsTheNextOriginalRequest() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let consent = HanlinAppToolConsent(grants: HanlinToolApprovalStore(defaults: defaults))
        var admissions: [UUID] = []
        var terminals: [UUID] = []
        consent.onChange = { request, decision in
            if decision == nil {
                admissions.append(request.id)
                consent.answer(id: request.id, allowed: false)
            } else {
                terminals.append(request.id)
                #expect(consent.pending?.id == request.id)
            }
        }
        let first = await consent.request(try invocation(), approvalScope: scope())
        let second = await consent.request(try invocation(), approvalScope: scope())
        #expect(!first && !second)
        #expect(admissions.count == 2)
        #expect(Set(admissions).count == 2)
        #expect(terminals == admissions)
        #expect(consent.pending == nil)
    }

    @Test func taskCancellationResolvesOnceWithoutRememberingApproval() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = HanlinToolApprovalStore(defaults: defaults)
        let consent = HanlinAppToolConsent(grants: store)
        let call = try invocation()
        let (stream, events) = AsyncStream<UUID>.makeStream()
        defer { events.finish() }
        var decisions: [Bool] = []
        consent.onChange = { request, decision in
            if let decision { decisions.append(decision) }
            else { events.yield(request.id) }
        }
        let waiter = Task { await consent.request(call, approvalScope: scope()) }
        defer { waiter.cancel(); consent.revoke() }
        var iterator = stream.makeAsyncIterator()
        let id = try #require(await iterator.next())
        waiter.cancel()
        let accepted = await waiter.value
        consent.answer(id: id, allowed: true)
        consent.revoke()
        #expect(!accepted)
        #expect(decisions == [false])
        #expect(consent.pending == nil)
        #expect(store.grants.isEmpty)
    }

    @Test func oldAnswerDoesNotResolveOrClearTheNextPendingInvocation() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = HanlinToolApprovalStore(defaults: defaults)
        let consent = HanlinAppToolConsent(grants: store)
        var previousID: UUID?
        consent.onChange = { request, decision in
            if decision == nil {
                previousID = request.id
                consent.answer(id: request.id, allowed: false)
            }
        }
        _ = await consent.request(try invocation(), approvalScope: scope())
        let oldID = try #require(previousID)
        let next = try invocation()
        let (stream, events) = AsyncStream<UUID>.makeStream()
        defer { events.finish() }
        var terminalIDs: [UUID] = []
        consent.onChange = { request, decision in
            if decision == nil { events.yield(request.id) }
            else { terminalIDs.append(request.id) }
        }
        let waiter = Task { await consent.request(next, approvalScope: scope()) }
        defer { waiter.cancel(); consent.revoke() }
        var iterator = stream.makeAsyncIterator()
        let nextID = try #require(await iterator.next())
        consent.answer(id: oldID, allowed: true)
        #expect(consent.pending?.id == nextID)
        #expect(consent.pending?.canonicalRunID == next.runID)
        #expect(consent.pending?.providerCallID == next.providerCallID)
        #expect(terminalIDs.isEmpty)
        consent.answer(id: nextID, allowed: false)
        let accepted = await waiter.value
        #expect(!accepted)
        #expect(terminalIDs == [nextID])
        #expect(consent.pending == nil)
        #expect(store.grants.isEmpty)
    }

    @Test func expiredRequestDoesNotPresentOrCreateAGrant() async throws {
        let (name, defaults) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = HanlinToolApprovalStore(defaults: defaults)
        let consent = HanlinAppToolConsent(grants: store)
        var notifications = 0
        consent.onChange = { _, _ in notifications += 1 }
        let accepted = await consent.request(try invocation(deadline: .now.addingTimeInterval(-1)),
            approvalScope: scope())
        #expect(!accepted)
        #expect(notifications == 0)
        #expect(consent.pending == nil)
        #expect(store.grants.isEmpty)
    }
}
