import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing

private enum ResponseContractFailure: Error, Equatable {
    case unavailable
    case rejected
}

private final class AuditDescriptionFailure: Error, CustomStringConvertible, Sendable {
    let marker: String

    init(marker: String) {
        self.marker = marker
    }

    var description: String { marker }
}

private actor ResponseContractGate {
    private var started = false
    private var entered: [CheckedContinuation<Void, Never>] = []
    private var pending: CheckedContinuation<HanlinValue, Never>?

    func result() async -> HanlinValue {
        started = true
        entered.forEach { $0.resume() }
        entered.removeAll()
        return await withCheckedContinuation { pending = $0 }
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { entered.append($0) }
    }

    func finish(_ value: HanlinValue) {
        pending?.resume(returning: value)
        pending = nil
    }
}

@Suite("Original MiniApp broker response contracts")
struct HanlinMiniAppResponseValidationTests {
    private func request(_ value: HanlinValue = .null) throws -> HanlinMiniAppRequest {
        .init(caller: try HanlinAppID(validating: "response.caller"),
              target: try HanlinAppID(validating: "response.target"),
              action: try HanlinActionID(validating: "read.value"),
              capability: try HanlinCapabilityID(validating: "inter-app.share"),
              payload: value)
    }

    private func broker(timed: Bool) -> HanlinMiniAppRequestBroker {
        .init(limits: .init(timeout: timed ? .seconds(5) : nil))
    }

    @Test(arguments: [false, true])
    func legacyAndValidatedResponsesKeepExactIdentity(timed: Bool) async throws {
        let broker = broker(timed: timed)
        let request = try request(.string("שלום🙂"))
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              handler: { $0.payload })
        let legacy = try await broker.request(request)
        #expect(legacy.requestID == request.id)
        #expect(legacy.value == request.payload)

        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            { value in
                guard value == request.payload else { throw ResponseContractFailure.rejected }
            }
        }) { $0.payload }
        let validated = try await broker.request(request)
        #expect(validated == legacy)
        #expect(await broker.auditEvents().filter { $0.outcome == "success" }.count == 2)
    }

    @Test(arguments: [false, true])
    func invalidPlanCannotStartTheHandler(timed: Bool) async throws {
        let broker = broker(timed: timed)
        let request = try request()
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            throw ResponseContractFailure.unavailable
        }) { _ in
            Issue.record("A rejected output contract started its handler")
            return .null
        }
        await #expect(throws: ResponseContractFailure.unavailable) {
            try await broker.request(request)
        }
        #expect(await broker.auditEvents().allSatisfy { $0.outcome != "success" })
    }

    @Test(arguments: [false, true])
    func rejectedResponseCannotReturnOrRecordSuccess(timed: Bool) async throws {
        let broker = broker(timed: timed)
        let request = try request()
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            { _ in throw ResponseContractFailure.rejected }
        }) { _ in .string("invalid output") }
        await #expect(throws: ResponseContractFailure.rejected) {
            try await broker.request(request)
        }
        let events = await broker.auditEvents()
        #expect(events.count == 1)
        #expect(events.first?.requestID == request.id)
        #expect(events.allSatisfy { $0.outcome != "success" })
    }

    @Test(arguments: [false, true])
    func responseSizeGuardPrecedesValidation(timed: Bool) async throws {
        let broker = HanlinMiniAppRequestBroker(
            limits: .init(maximumResponseBytes: 1, timeout: timed ? .seconds(5) : nil))
        let request = try request()
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            { _ in Issue.record("Oversized output reached the response validator") }
        }) { _ in .string("too large") }
        await #expect(throws: HanlinMiniAppRequestError.responseTooLarge) {
            try await broker.request(request)
        }
        #expect(await broker.auditEvents().allSatisfy { $0.outcome != "success" })
    }

    @Test func authorizationPrecedesPlanPreparation() async throws {
        let broker = HanlinMiniAppRequestBroker(authorizer: { _ in false })
        let request = try request()
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            Issue.record("Unauthorized caller reached schema preparation")
            throw ResponseContractFailure.unavailable
        }) { _ in
            Issue.record("Unauthorized caller reached its handler")
            return .null
        }
        await #expect(throws: HanlinMiniAppRequestError.unauthorized) {
            try await broker.request(request)
        }
    }

    @Test(arguments: [false, true])
    func cancellationAtEitherValidationStageCannotSucceed(duringPreparation: Bool) async throws {
        let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
        let request = try request()
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            if duringPreparation { throw CancellationError() }
            return { _ in throw CancellationError() }
        }) { _ in
            if duringPreparation { Issue.record("Cancelled preparation started its handler") }
            return .null
        }
        await #expect(throws: HanlinMiniAppRequestError.cancelled) {
            try await broker.request(request)
        }
        let events = await broker.auditEvents()
        #expect(events.count == 1)
        #expect(events.first?.outcome == "cancelled")
    }

    @Test func cancelledInvocationDoesNotPoisonThePublishedRoute() async throws {
        let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
        let request = try request(.string("valid"))
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            try Task.checkCancellation()
            return { value in
                guard value == request.payload else { throw ResponseContractFailure.rejected }
            }
        }) { $0.payload }
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await broker.request(request)
        }
        do {
            _ = try await cancelled.value
            Issue.record("Cancelled invocation returned a result")
        } catch {
            #expect(error as? HanlinMiniAppRequestError == .cancelled)
        }
        #expect(try await broker.request(request).value == request.payload)
    }

    @Test func routeReplacementCannotChangeAnInflightResultContract() async throws {
        let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
        let old = try request(.string("old contract"))
        let current = try request(.string("new contract"))
        let gate = ResponseContractGate()
        await broker.register(target: old.target, action: old.action,
                              capability: old.capability,
                              prepareResponseValidation: {
            { value in
                guard value == old.payload else { throw ResponseContractFailure.rejected }
            }
        }) { _ in await gate.result() }
        let first = Task { try await broker.request(old) }
        await gate.waitUntilStarted()

        await broker.register(target: current.target, action: current.action,
                              capability: current.capability,
                              prepareResponseValidation: {
            { value in
                guard value == current.payload else { throw ResponseContractFailure.rejected }
            }
        }) { $0.payload }
        let second: HanlinMiniAppResponse
        do {
            second = try await broker.request(current)
        } catch {
            await gate.finish(old.payload)
            _ = try? await first.value
            throw error
        }
        await gate.finish(old.payload)
        let previous = try await first.value
        #expect(previous.requestID == old.id)
        #expect(previous.value == old.payload)
        #expect(second.requestID == current.id)
        #expect(second.value == current.payload)
        #expect(await broker.auditEvents().filter { $0.outcome == "success" }.count == 2)
    }

    @Test(arguments: [false, true], ["preparation", "handler", "validation"])
    func genericFailuresKeepErrorIdentityWithoutAuditingDescriptions(timed: Bool, stage: String) async throws {
        let broker = broker(timed: timed)
        let request = try request(.string("public request"))
        let failure = AuditDescriptionFailure(marker: "synthetic-private-\(stage)-\(timed)")
        await broker.register(target: request.target, action: request.action,
                              capability: request.capability,
                              prepareResponseValidation: {
            if stage == "preparation" { throw failure }
            return { value in
                #expect(stage == "validation")
                #expect(value == request.payload)
                throw failure
            }
        }) { received in
            #expect(received == request)
            if stage == "preparation" {
                Issue.record("Failed preparation reached its handler")
            }
            if stage == "handler" { throw failure }
            return received.payload
        }

        do {
            _ = try await broker.request(request)
            Issue.record("A failed action returned a successful response")
        } catch {
            let received = try #require(error as? AuditDescriptionFailure)
            #expect(received === failure)
            #expect(String(describing: error) == failure.marker)
        }

        let events = await broker.auditEvents()
        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.requestID == request.id)
        #expect(event.caller == request.caller)
        #expect(event.target == request.target)
        #expect(event.action == request.action)
        #expect(event.allowed)
        #expect(event.payloadBytes == (try JSONEncoder().encode(request.payload)).count)
        #expect(event.outcome == "failure: action_failed")
        let encodedAudit = try JSONEncoder().encode(events)
        #expect(!String(decoding: encodedAudit, as: UTF8.self).contains(failure.marker))
    }

    @Test(arguments: ["inter-app.share", "inter-app.reply"])
    func capabilitySetPreservesValidatedResponses(selectedCapability: String) async throws {
        let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
        let template = try request(.string("valid capability-set response"))
        let capability = try HanlinCapabilityID(validating: selectedCapability)
        let accepted = HanlinMiniAppRequest(
            caller: template.caller, target: template.target, action: template.action,
            capability: capability, payload: template.payload
        )
        let rejected = HanlinMiniAppRequest(
            caller: template.caller, target: template.target, action: template.action,
            capability: capability, payload: .string("invalid capability-set response")
        )
        let capabilities: Set<HanlinCapabilityID> = [
            try HanlinCapabilityID(validating: "inter-app.share"),
            try HanlinCapabilityID(validating: "inter-app.reply")
        ]
        await broker.registerCapabilities(
            target: accepted.target, action: accepted.action, capabilities: capabilities,
            prepareResponseValidation: {
                { value in
                    guard value == accepted.payload else { throw ResponseContractFailure.rejected }
                }
            }
        ) { $0.payload }

        let response = try await broker.request(accepted)
        #expect(response.requestID == accepted.id)
        #expect(response.value == accepted.payload)
        await #expect(throws: ResponseContractFailure.rejected) {
            try await broker.request(rejected)
        }
        let events = await broker.auditEvents()
        #expect(events.count == 2)
        #expect(events.first?.requestID == accepted.id)
        #expect(events.first?.outcome == "success")
        #expect(events.last?.requestID == rejected.id)
        #expect(events.last?.outcome == "failure: action_failed")
    }
}
