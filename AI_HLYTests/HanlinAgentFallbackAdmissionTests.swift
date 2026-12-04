import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Security
import SwiftData
import Synchronization
import Testing
@testable import AI_Hanlin

/// The real application owner, store, protected credential writer and provider parser remain
/// in use. Only HTTP responses are synthetic; no live-provider or native-model claim is made.
private final class FallbackAdmissionURLProtocol: URLProtocol, @unchecked Sendable {
    private struct Route: Sendable {
        let status: Int
        var requests: [URLRequest] = []
    }
    nonisolated private static let routes = Mutex<[String: Route]>([:])

    static func register(_ host: String, status: Int) {
        routes.withLock { $0[host] = Route(status: status) }
    }
    static func remove(_ host: String) { routes.withLock { _ = $0.removeValue(forKey: host) } }
    static func snapshot(_ host: String) -> [URLRequest] { routes.withLock { $0[host]?.requests ?? [] } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let host = url.host,
              let status = Self.routes.withLock({ state -> Int? in
                  guard var route = state[host] else { return nil }
                  route.requests.append(request)
                  state[host] = route
                  return route.status
              }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        let body: String
        let contentType: String
        if status == 200 {
            contentType = "text/event-stream"
            body = "data: {\"id\":\"fallback-a\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Original fallback answer\"}}]}\n\n"
                + "data: {\"id\":\"fallback-b\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
                + "data: [DONE]\n\n"
        } else {
            contentType = "application/json"
            body = status == 401
                ? #"{"error":{"message":"Synthetic unauthorized acquisition","type":"authentication_error","code":"invalid_api_key"}}"#
                : #"{"error":{"message":"Synthetic unavailable acquisition","type":"server_error","code":"server_error"}}"#
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": contentType]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

enum FallbackAdmissionMutation: CaseIterable, Sendable {
    case rotateCredential
    case disableProvider
    case disableProviderInFreshContext
    case disableModelInFreshContext
}

@MainActor private final class FallbackAdmissionFixture {
    let container: ModelContainer
    let credentials: HanlinApplicationCredentials
    let primaryProvider: APIKeys
    let fallbackProvider: APIKeys
    let primaryModel: AllModels
    let fallbackModel: AllModels
    let unrelated: ChatRecords
    let primaryHost: String
    let fallbackHost: String
    let primarySecret: String
    let fallbackSecret: String
    let rotatedSecret: String
    let engine: HanlinChatEngine
    private let frozenProfile: HanlinAgentProfile
    private(set) var transportCreations = 0
    private(set) var mutationCount = 0
    private var mutationFailure: (any Error)?
    var context: ModelContext { container.mainContext }

    init(primaryStatus: Int) throws {
        let original = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let policy = HanlinApplicationCredentials(service: "hanlin.fallback-admission." + UUID().uuidString)
        let suffix = UUID().uuidString.lowercased()
        let primaryHostname = "primary-" + suffix + ".invalid"
        let fallbackHostname = "fallback-" + suffix + ".invalid"
        let originalPrimary = APIKeys(name: "Original primary fixture", company: "FALLBACK_TEST_PRIMARY",
            requestURL: "https://" + primaryHostname + "/v1/chat/completions",
            isHidden: false, autoProbeCapabilities: false)
        let originalFallback = APIKeys(name: "Original fallback fixture", company: "FALLBACK_TEST_TARGET",
            requestURL: "https://" + fallbackHostname + "/v1/chat/completions",
            isHidden: false, autoProbeCapabilities: false)
        let firstModel = AllModels(name: "original-primary-model", displayName: "Original primary",
            position: 0, company: "FALLBACK_TEST_PRIMARY", systemProvision: false)
        let secondModel = AllModels(name: "original-fallback-model", displayName: "Original fallback",
            position: 1, company: "FALLBACK_TEST_TARGET", systemProvision: false)
        firstModel.supportsToolUse = false; secondModel.supportsToolUse = false
        firstModel.supportsTextGen = true; secondModel.supportsTextGen = true
        let existing = ChatRecords(name: "Unrelated original conversation", type: "chat")
        let primaryValue = "synthetic-primary-" + suffix
        let fallbackValue = "synthetic-fallback-" + suffix
        HanlinApplicationCredentialRegistry.shared.register(original, credentials: policy)
        original.mainContext.insert(firstModel); original.mainContext.insert(secondModel)
        original.mainContext.insert(existing)
        do {
            try HanlinAppProviderCredentials.shared.insert(originalPrimary, value: primaryValue,
                in: original.mainContext)
            try HanlinAppProviderCredentials.shared.insert(originalFallback, value: fallbackValue,
                in: original.mainContext)
        } catch {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: policy.service] as CFDictionary)
            throw error
        }
        let network = URLSessionConfiguration.ephemeral
        network.protocolClasses = [FallbackAdmissionURLProtocol.self]
        container = original; credentials = policy
        primaryProvider = originalPrimary; fallbackProvider = originalFallback
        primaryModel = firstModel; fallbackModel = secondModel; unrelated = existing
        primaryHost = primaryHostname; fallbackHost = fallbackHostname
        primarySecret = primaryValue; fallbackSecret = fallbackValue
        rotatedSecret = "synthetic-rotated-" + suffix
        var profile = HanlinAgentProfile(revision: 3, name: "Frozen primary profile",
            model: .init(provider: "FALLBACK_TEST_PRIMARY", modelID: "original-primary-model"))
        profile.instructions = "Preserve the original run and exact saved fallback."
        profile.defaultToolExposure = .disabled
        profile.runtime.temperature = 0.21
        profile.runtime.maxSteps = 2
        profile.runtime.fallbackModel = .init(provider: "FALLBACK_TEST_TARGET", modelID: "original-fallback-model")
        frozenProfile = profile
        engine = HanlinChatEngine(sessionConfiguration: network)
        FallbackAdmissionURLProtocol.register(primaryHostname, status: primaryStatus)
        FallbackAdmissionURLProtocol.register(fallbackHostname, status: 200)
    }

    func removeOwnedCredentials() {
        FallbackAdmissionURLProtocol.remove(primaryHost)
        FallbackAdmissionURLProtocol.remove(fallbackHost)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: credentials.service] as CFDictionary)
    }

    var fallback: HanlinModelReference {
        .init(provider: "FALLBACK_TEST_TARGET", modelID: "original-fallback-model")
    }

    func variant() -> HanlinAgentTestVariant {
        .init(id: "saved-fallback", profile: frozenProfile, configurationID: "original-fallback-fixture")
    }

    func preparation(mutation: FallbackAdmissionMutation? = nil) throws -> HanlinAgentTestHostPreparation {
        try HanlinApplicationAgentTesting.makeHostPreparation(modelContext: context,
            evidence: .init(kind: .fixture, sourceRevision: "original-app-fallback-admission-fixture",
                environmentDescription: "Original application Session/SwiftData/Keychain/provider with HTTP fixture"),
            chatEngineFactory: { [self] in
                transportCreations += 1
                // The target's original credential and request admission were captured before
                // this second transport factory. No test changes the candidate or Session.
                if transportCreations == 2, let mutation {
                    mutationCount += 1
                    do { try apply(mutation) } catch { mutationFailure = error }
                }
                return engine
            })
    }

    func run(mutation: FallbackAdmissionMutation? = nil) async throws -> HanlinAgentTestReport {
        let report = try await HanlinAgentTestRunner().run(
            suite: .init(name: "Original fallback admission", cases: [
                .init(name: "One original run", prompt: "Use the exact saved fallback when eligible.",
                    expectations: .init(expectedText: "Original fallback answer"))
            ]), variants: [variant()], hostPreparation: preparation(mutation: mutation), localeIdentifier: "he")
        if let mutationFailure { throw mutationFailure }
        return report
    }

    private func apply(_ mutation: FallbackAdmissionMutation) throws {
        switch mutation {
        case .rotateCredential:
            try HanlinAppProviderCredentials.shared.save(rotatedSecret, for: fallbackProvider,
                expectedStoredValue: fallbackProvider.key, in: context)
        case .disableProvider:
            try HanlinAppProviderCredentials.shared.saveMetadata(for: fallbackProvider,
                expectedStoredValue: fallbackProvider.key, in: context) { $0.isHidden = true }
        case .disableProviderInFreshContext:
            let writer = ModelContext(container)
            writer.autosaveEnabled = false
            let provider = try HanlinApplicationModelAccess(context: writer).provider("FALLBACK_TEST_TARGET")
            try HanlinAppProviderCredentials.shared.saveMetadata(for: provider,
                expectedStoredValue: provider.key, in: writer) { $0.isHidden = true }
        case .disableModelInFreshContext:
            let writer = ModelContext(container)
            writer.autosaveEnabled = false
            _ = try HanlinApplicationModelAccess(context: writer).setModelEnabled(false, forModel: fallbackModel.id)
        }
    }

    func assertMutationRecorded(_ mutation: FallbackAdmissionMutation) throws {
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        let access = HanlinApplicationModelAccess(context: reader)
        switch mutation {
        case .rotateCredential:
            let provider = try access.provider("FALLBACK_TEST_TARGET")
            #expect(try HanlinAppProviderCredentials.shared.resolve(provider) == rotatedSecret)
        case .disableProvider, .disableProviderInFreshContext:
            #expect(try access.provider("FALLBACK_TEST_TARGET").isHidden)
        case .disableModelInFreshContext:
            #expect(try access.model(fallbackModel.id).isHidden)
        }
    }

    func assertOriginalRun(_ report: HanlinAgentTestReport) throws
        -> (record: HanlinConversationRecord, runID: UUID, attempts: [HanlinModelAttemptEvent]) {
        #expect(report.observations.count == 1 && report.unpreparedObservations == nil)
        let observation = try #require(report.observations.first)
        let run = try #require(observation.runID)
        let rows = try context.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.count == 2 && rows.contains { $0 === unrelated })
        #expect(unrelated.agentSDKRecordData == nil && (unrelated.messages ?? []).isEmpty)
        let row = try #require(rows.first { $0.id == observation.session.conversationID })
        let bytes = try #require(row.agentSDKRecordData)
        let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
        #expect(observation.variant.id == variant().id)
        #expect(observation.variant.configurationID == variant().configurationID)
        #expect(observation.variant.profile == variant().profile)
        #expect(record.conversationID == observation.session.conversationID)
        #expect(record.namespace == observation.session.context.namespace)
        #expect(record.agentProfileSnapshots?[run] == variant().profile)
        let bindings = try HanlinAppAgentSessionOwner.historicalBindings(in: record)
        #expect(bindings.count == 1 && bindings.first?.session == observation.session)
        #expect(bindings.first?.canonicalRunID == run)
        let attempts = try #require(record.modelAttempts?[run])
        try #require(!attempts.isEmpty)
        #expect(Set(record.modelAttempts?.keys.map { $0 } ?? []) == [run])
        #expect(attempts.map(\.sequence) == Array(1...UInt64(attempts.count)))
        #expect(attempts.allSatisfy { $0.step == 0 })
        #expect(Set(record.entries.map(\.runID)) == [run])
        let lastAdmission = try #require(attempts.last { $0.phase == .admitted })
        #expect(record.model == (lastAdmission.selection == .primary ? variant().profile.model : fallback))
        let reportJSON = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        let recordJSON = String(decoding: bytes, as: UTF8.self)
        for secret in [primarySecret, fallbackSecret, rotatedSecret] {
            #expect(!reportJSON.contains(secret) && !recordJSON.contains(secret))
        }
        #expect(primaryProvider.key != primarySecret && fallbackProvider.key != fallbackSecret)
        return (record, run, attempts)
    }

    func assertPrimaryRequests() throws -> [URLRequest] {
        let requests = FallbackAdmissionURLProtocol.snapshot(primaryHost)
        try #require(!requests.isEmpty)
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer " + primarySecret })
        for request in requests {
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["model"] as? String == variant().profile.model.modelID)
            #expect(!String(decoding: body, as: UTF8.self).contains(fallbackSecret))
        }
        return requests
    }
}

@Suite @MainActor struct HanlinAgentFallbackAdmissionTests {
    @Test(.timeLimit(.minutes(1)))
    func eligibleAcquisitionUsesExactSavedTargetAndItsProtectedCredentialInOneOriginalRun() async throws {
        let fixture = try FallbackAdmissionFixture(primaryStatus: 500)
        defer { fixture.removeOwnedCredentials() }
        let report = try await fixture.run()
        #expect(report.allDeterministicAssertionsPassed && fixture.transportCreations == 2)
        let (_, _, attempts) = try fixture.assertOriginalRun(report)
        let primaryRequests = try fixture.assertPrimaryRequests()
        let targetRequests = FallbackAdmissionURLProtocol.snapshot(fixture.fallbackHost)
        #expect(targetRequests.count == 1)
        let target = try #require(targetRequests.first)
        #expect(target.value(forHTTPHeaderField: "Authorization") == "Bearer " + fixture.fallbackSecret)
        let body = try #require(target.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == fixture.fallback.modelID)
        #expect((json["temperature"] as? NSNumber)?.doubleValue == 0.21)
        #expect(String(decoding: body, as: UTF8.self).contains(fixture.variant().profile.instructions))
        let primary = attempts.filter { $0.selection == .primary }
        let fallback = attempts.filter { $0.selection == .fallback }
        #expect(Set(primary.map(\.candidateID)).count == 1 && Set(fallback.map(\.candidateID)).count == 1)
        #expect(Set(attempts.map(\.candidateID)).count == 2)
        #expect(primary.filter { $0.phase == .admitted }.count == primaryRequests.count)
        #expect(primary.filter { $0.phase == .failed }.count == primaryRequests.count)
        #expect(primary.filter { $0.phase == .failed }.allSatisfy { $0.failure?.httpStatus == 500 })
        #expect(!primary.contains { $0.phase == .streamOpened })
        #expect(fallback.map(\.phase) == [.admitted, .streamOpened])
        #expect(fallback.allSatisfy { $0.modelID == fixture.fallback.modelID })
    }

    @Test(.timeLimit(.minutes(1)))
    func authenticationFailureNeverResolvesOrContactsTheSavedFallback() async throws {
        let fixture = try FallbackAdmissionFixture(primaryStatus: 401)
        defer { fixture.removeOwnedCredentials() }
        let report = try await fixture.run()
        #expect(!report.allDeterministicAssertionsPassed && fixture.transportCreations == 1)
        let (_, _, attempts) = try fixture.assertOriginalRun(report)
        let requests = try fixture.assertPrimaryRequests()
        #expect(requests.count == 1 && FallbackAdmissionURLProtocol.snapshot(fixture.fallbackHost).isEmpty)
        #expect(attempts.allSatisfy { $0.selection == .primary })
        #expect(attempts.map(\.phase) == [.admitted, .failed])
        #expect(attempts.last?.failure == nil)
        #expect(Set(attempts.map(\.candidateID)).count == 1)
    }

    @Test(.timeLimit(.minutes(1)), arguments: FallbackAdmissionMutation.allCases)
    func targetRevocationAfterCredentialCapturePreventsItsHTTPAdmission(mutation: FallbackAdmissionMutation) async throws {
        let fixture = try FallbackAdmissionFixture(primaryStatus: 500)
        defer { fixture.removeOwnedCredentials() }
        let report = try await fixture.run(mutation: mutation)
        #expect(!report.allDeterministicAssertionsPassed)
        #expect(fixture.transportCreations == 2 && fixture.mutationCount == 1)
        try fixture.assertMutationRecorded(mutation)
        let (_, _, attempts) = try fixture.assertOriginalRun(report)
        _ = try fixture.assertPrimaryRequests()
        #expect(FallbackAdmissionURLProtocol.snapshot(fixture.fallbackHost).isEmpty)
        let fallback = attempts.filter { $0.selection == .fallback }
        // A credential may be revoked after typed candidate admission but before HTTP.
        // Preserve that failed attempt without claiming that a provider stream opened.
        #expect(!fallback.contains { $0.phase == .streamOpened })
        #expect(fallback.filter { $0.phase == .admitted }.count <= 1)
        #expect(Set(attempts.map(\.candidateID)).count <= 2)
    }
}
