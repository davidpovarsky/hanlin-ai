import Foundation
import Observation
import SwiftData
import HanlinHostContracts

enum HanlinTriggerDeliveryPresentation {
    static func canRun(_ delivery: HanlinAgentTriggerDelivery) -> Bool {
        (delivery.isPending || delivery.state == .blocked)
            && delivery.effectState == .notDispatched && delivery.canonicalRunID == nil
    }
    static func canCancel(_ delivery: HanlinAgentTriggerDelivery, live: Bool) -> Bool {
        delivery.isPending || delivery.state == .blocked || (delivery.state == .running && live)
    }
    static func matchesLiveAdmission(_ delivery: HanlinAgentTriggerDelivery,
                                     admission: HanlinConversationRunAdmission?,
                                     ownerRunID: UUID?, isRunning: Bool) -> Bool {
        guard isRunning, let admission, let ownerRunID,
              let conversationID = delivery.conversationID, let rowID = delivery.responseRowID,
              let uiRunID = delivery.uiRunID else { return false }
        return admission.conversationID == conversationID && admission.responseRowID == rowID
            && admission.uiRunID == uiRunID && ownerRunID == uiRunID
            && admission.profileID == delivery.profile.id
    }
    static func testEvent(_ event: HanlinAgentTriggerEvent) throws -> HanlinAgentTriggerEvent {
        var result = event
        result.isTest = true
        try result.validate()
        return result
    }
}

/// Presentation snapshots and outstanding UI requests only. The original
/// application retains its actual trigger queue, controllers and scheduling.
@MainActor @Observable
final class HanlinTriggerDeliveryCenter {
    let profileID: UUID
    let application: HanlinApplicationContext
    private(set) var profile: HanlinAgentProfile?
    private(set) var deliveries: [HanlinAgentTriggerDelivery] = []
    private(set) var rejections: [HanlinAgentTriggerRejection] = []
    private(set) var controllers: [UUID: HanlinConversationController] = [:]
    private(set) var runRequests: Set<UUID> = []
    private(set) var cancelRequests: Set<UUID> = []
    private(set) var submittingTests: Set<String> = []
    private(set) var lastTestDeliveryCount: Int?
    private(set) var lastTestEventID: String?
    private(set) var hostError: String?
    var error: String?
    @ObservationIgnored private let namespace: HanlinConversationNamespace

    init(profileID: UUID, application: HanlinApplicationContext) throws {
        self.profileID = profileID; self.application = application
        namespace = try application.configuration.namespace(conversationID: profileID, temporary: false)
    }

    private func requireOriginal() throws -> AllModels {
        guard HanlinApplicationContextRegistry.context(for: application.modelContainer) === application,
              try application.configuration.namespace(conversationID: profileID, temporary: false) == namespace
        else { throw HanlinHostError.staleContext }
        let id = profileID
        let rows = try application.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>(
            predicate: #Predicate { $0.id == id }))
        guard rows.count == 1, let row = rows.first, row.identity == "agent", !row.isDeleted else {
            throw HanlinHostError.staleContext
        }
        return row
    }

    func refresh() {
        do {
            let row = try requireOriginal()
            profile = try row.agentProfileSnapshot()
            deliveries = try application.agentTriggerDeliveries(profileID: profileID)
            rejections = try application.agentTriggerRejections(profileID: profileID)
            hostError = application.agentTriggerLastError
            let retainedIDs = Set(deliveries.compactMap(\.conversationID))
            controllers = controllers.filter { retainedIDs.contains($0.key) }
            for id in Set(deliveries.filter { $0.state == .running }.compactMap(\.conversationID)) where controllers[id] == nil {
                // The registered application returns its original controller. Merely
                // reading history creates no model request or execution admission.
                if let controller = try? application.conversationController(id) { controllers[id] = controller }
            }
        } catch {
            profile = nil; deliveries = []; rejections = []; controllers = [:]; hostError = nil
            self.error = error.localizedDescription
        }
    }

    func observe(_ id: UUID) {
        do {
            _ = try requireOriginal()
            guard let delivery = delivery(id), let conversationID = delivery.conversationID else { return }
            if controllers[conversationID] == nil {
                controllers[conversationID] = try application.conversationController(conversationID)
            }
        } catch { self.error = error.localizedDescription }
    }

    func delivery(_ id: UUID) -> HanlinAgentTriggerDelivery? { deliveries.first { $0.id == id } }

    func controller(_ delivery: HanlinAgentTriggerDelivery) -> HanlinConversationController? {
        delivery.conversationID.flatMap { controllers[$0] }
    }

    func isLive(_ delivery: HanlinAgentTriggerDelivery) -> Bool {
        guard let controller = controller(delivery) else { return false }
        return HanlinTriggerDeliveryPresentation.matchesLiveAdmission(delivery,
            admission: controller.lastAdmission, ownerRunID: controller.sessionOwner.workflowControlRunID,
            isRunning: controller.isRunning)
    }

    func run(_ reviewed: HanlinAgentTriggerDelivery) async {
        guard !runRequests.contains(reviewed.id) else { return }
        runRequests.insert(reviewed.id)
        defer { runRequests.remove(reviewed.id); refresh() }
        do {
            _ = try requireOriginal()
            let current = try application.agentTriggerDeliveries(profileID: profileID).first { $0.id == reviewed.id }
            guard let current, current == reviewed, current.ownerProfileID == profileID,
                  HanlinTriggerDeliveryPresentation.canRun(current) else { throw HanlinHostError.staleContext }
            try await application.runAgentTriggerDelivery(current.id, profileID: profileID, expectedDelivery: reviewed)
            _ = try requireOriginal()
        } catch { self.error = error.localizedDescription }
    }

    func cancel(_ reviewed: HanlinAgentTriggerDelivery) async {
        guard !cancelRequests.contains(reviewed.id) else { return }
        cancelRequests.insert(reviewed.id)
        defer { cancelRequests.remove(reviewed.id); refresh() }
        do {
            _ = try requireOriginal()
            guard reviewed.ownerProfileID == profileID else { throw HanlinHostError.staleContext }
            try await application.cancelAgentTriggerDelivery(reviewed.id, profileID: profileID)
            _ = try requireOriginal()
        } catch { self.error = error.localizedDescription }
    }

    func submitTest(_ event: HanlinAgentTriggerEvent) async throws {
        let event = try HanlinTriggerDeliveryPresentation.testEvent(event)
        guard !submittingTests.contains(event.id) else { throw HanlinHostError.duplicateInvocation }
        submittingTests.insert(event.id)
        defer { submittingTests.remove(event.id); refresh() }
        _ = try requireOriginal()
        let ids = try await application.receiveAgentTriggerEvent(event)
        _ = try requireOriginal()
        lastTestDeliveryCount = ids.count; lastTestEventID = event.id
    }
}
