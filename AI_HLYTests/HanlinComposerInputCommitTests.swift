import Foundation
import SwiftUI
import Testing
import UIKit
import HanlinPlatformContracts
@testable import AI_Hanlin

/// Exercises the original endpoint/bridge and first-turn state machine. The
/// held closure controls only the newly asynchronous preparation boundary;
/// HanlinAgentHomeLiveMountTests separately uses real OpenUI input ACK and CAS.
@MainActor
struct HanlinComposerInputCommitTests {
    enum Route: CaseIterable, Equatable, Sendable { case compactUser, compactObserve, mountedUser, mountedObserve }
    enum Edit: CaseIterable, Sendable { case text, prompt, document, model }
    enum Failure: CaseIterable, Sendable { case acknowledgement, cancellation }
    enum HandoffChange: CaseIterable, Equatable, Sendable { case cancel, targetModel, prompt, rejectedSend }
    enum UnicodeEdit: CaseIterable, Sendable { case promptName, promptContent, textWithoutRevision, selectedURL, capability }
    enum Refusal: Error { case acknowledgement }
    enum NavigationChange: CaseIterable, Sendable { case endpoint, route, input, cancellation }
    enum LeaveFailure: Error, CaseIterable, Equatable, Sendable { case acknowledgement, release }
    enum CallbackChange: CaseIterable, Equatable, Sendable { case current, cancellation, endpoint }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func withdrawnInputUsesOnlyItsNavigationWitnessAndStillJoinsRelease(revokeBeforeRelease: Bool) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.draft.text = "Keep the withdrawn Chat draft שמור"
        fixture.bridge.homeMessage = "Unrelated compact Home draft"
        var navigationIsCurrent = true, routes = 0, failures: [Error] = [], sends = 0
        var endpoint = fixture.endpoint()
        endpoint.isReadyToSend = false
        endpoint.validateInputOwner = { throw HanlinComposerInputCommitError.replaced }
        endpoint.validateNavigationOwner = {
            guard navigationIsCurrent else { throw HanlinComposerInputCommitError.replaced }
        }
        fixture.bridge.expectedActiveSessionID = fixture.sessionID
        fixture.bridge.register(endpoint: endpoint)
        do {
            _ = try await endpoint.withCommittedInput { sends += 1; return true }
            Issue.record("Departure validation must not authorize a revoked input continuation")
        } catch { #expect(isReplaced(error)) }
        #expect(sends == 0 && held.acknowledgements == 0 && held.releases == 0)

        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, choice: .discard,
            validating: {}, perform: { routes += 1 }, onFailure: { failures.append($0) })
        try await eventually { held.release != nil }
        #expect(routes == 0 && held.saves == 0 && held.acknowledgement == nil)
        #expect(fixture.bridge.requiresNavigationPreparation && fixture.inputCommit?.id == held.id)
        if revokeBeforeRelease { navigationIsCurrent = false }
        held.finishRelease()
        try await eventually { held.finished == 1 && fixture.bridge.navigationPreparationID == nil }
        #expect(held.released && held.releases == 1 && held.saves == 0)
        #expect(routes == (revokeBeforeRelease ? 0 : 1) && failures.isEmpty)
        #expect(fixture.draft.text == "Keep the withdrawn Chat draft שמור")
        #expect(fixture.bridge.homeMessage == "Unrelated compact Home draft")
        #expect(sends == 0 && fixture.attempts.isEmpty && !fixture.isResponding)
    }

    @Test(arguments: [false, true])
    func ownedUnavailableReplacementKeepsAnIntentionallyClearedDraft(routeIsAbsent: Bool) throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.draft.text = "Previously cached text"
        fixture.temperature = 0.2
        fixture.register()
        let previous = fixture.registrationToken
        fixture.draft.text = ""
        fixture.temperature = 0.73
        fixture.ifSearch = true
        fixture.registrationToken = UUID()
        var unavailable = fixture.endpoint()
        unavailable.isReadyToSend = false
        if routeIsAbsent { fixture.bridge.expectedActiveSessionID = nil }
        #expect(fixture.bridge.replaceOwnedUnavailableEndpoint(unavailable, replacing: previous))
        let current = try #require(fixture.bridge.activeEndpoint)
        #expect(current.registrationToken == fixture.registrationToken && current.chatRecord === fixture.row)
        #expect(!current.isReadyToSend && current.currentMessage.isEmpty && fixture.draft.text.isEmpty)
        #expect(fixture.temperature == 0.73 && fixture.ifSearch)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "")
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: previous)
        #expect(fixture.bridge.activeEndpoint?.registrationToken == current.registrationToken)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "")
        #expect(fixture.attempts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func oldUnavailableOwnerCannotReplaceOrCacheOverNewerRegistration(routeIsAbsent: Bool) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.draft.text = "Obsolete mount's draft"
        fixture.register()
        let oldToken = fixture.registrationToken
        var old = fixture.endpoint()
        old.isReadyToSend = false
        old.message = .constant("Obsolete mount's draft")
        old.readCurrentMessageState = nil
        fixture.registrationToken = UUID()
        fixture.draft.text = "New owner draft טיוטה חדשה"
        fixture.inputCommit = held.input
        fixture.register()
        if routeIsAbsent { fixture.bridge.expectedActiveSessionID = nil }
        var routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, choice: .discard,
            validating: {}, perform: { routes += 1 }, onFailure: { failures.append($0) })
        try await eventually { held.release != nil }
        let preparation = try #require(fixture.bridge.navigationPreparationID)
        #expect(!fixture.bridge.replaceOwnedUnavailableEndpoint(old, replacing: oldToken))
        fixture.bridge.update(endpoint: old)
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: oldToken)
        #expect(fixture.bridge.activeEndpoint?.registrationToken == fixture.registrationToken)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "New owner draft טיוטה חדשה")
        #expect(fixture.bridge.navigationPreparationID == preparation)

        // Reusing a public UUID and the currently active token is still not
        // the same original SwiftData row that owns this endpoint.
        let other = ChatRecords(name: "Different object with the same ID", type: "chat")
        other.id = fixture.sessionID
        var forged = fixture.endpoint()
        forged.chatRecord = other
        forged.isReadyToSend = false
        #expect(!fixture.bridge.replaceOwnedUnavailableEndpoint(forged, replacing: fixture.registrationToken))
        fixture.bridge.update(endpoint: forged)
        #expect(fixture.bridge.activeEndpoint?.chatRecord === fixture.row)
        #expect(fixture.bridge.navigationPreparationID == preparation)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "New owner draft טיוטה חדשה")
        held.finishRelease()
        try await eventually { held.finished == 1 && routes == 1 }
        #expect(failures.isEmpty && fixture.attempts.isEmpty)
    }

    @Test
    func unavailableReappearanceRequiresEmptyRegistryAndTheExplicitOriginalRoute() throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.draft.text = "Old cached draft"
        fixture.register()
        let previous = fixture.registrationToken
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: previous)
        fixture.draft.text = ""
        fixture.registrationToken = UUID()
        var endpoint = fixture.endpoint()
        endpoint.isReadyToSend = false
        fixture.bridge.expectedActiveSessionID = nil
        #expect(!fixture.bridge.registerUnavailableEndpointIfVacant(endpoint))
        fixture.bridge.expectedActiveSessionID = UUID()
        #expect(!fixture.bridge.registerUnavailableEndpointIfVacant(endpoint))
        #expect(fixture.bridge.activeEndpoint == nil && fixture.draft.text.isEmpty)
        fixture.bridge.expectedActiveSessionID = fixture.sessionID
        #expect(fixture.bridge.registerUnavailableEndpointIfVacant(endpoint))
        #expect(!fixture.bridge.registerUnavailableEndpointIfVacant(endpoint))
        #expect(fixture.bridge.activeEndpoint?.registrationToken == fixture.registrationToken)
        #expect(fixture.bridge.activeEndpoint?.isReadyToSend == false && fixture.draft.text.isEmpty)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "")
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: previous)
        #expect(fixture.bridge.activeEndpoint?.registrationToken == fixture.registrationToken)
        #expect(fixture.attempts.isEmpty)
    }

    @Test
    func absentNavigationValidatorPreservesTheOriginalInputOwnerDenial() throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        var endpoint = fixture.endpoint()
        endpoint.validateInputOwner = { throw HanlinComposerInputCommitError.replaced }
        #expect(endpoint.validateNavigationOwner == nil)
        fixture.bridge.expectedActiveSessionID = fixture.sessionID
        fixture.bridge.register(endpoint: endpoint)
        var routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {},
            perform: { routes += 1 }, onFailure: { failures.append($0) })
        #expect(routes == 0 && failures.count == 1 && isReplaced(failures.first))
        #expect(fixture.bridge.navigationPreparationID == nil && fixture.attempts.isEmpty)
    }

    @Test
    func navigationWithoutAFormIsSynchronousAndDoesNotRequireSendReadiness() throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.models = []
        fixture.isResponding = true
        fixture.draft.text = "Keep the current draft שמור"
        var endpoint = fixture.endpoint()
        endpoint.isReadyToSend = false
        fixture.bridge.expectedActiveSessionID = fixture.sessionID
        fixture.bridge.register(endpoint: endpoint)
        var routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {}, perform: {
            routes += 1
        }, onFailure: { failures.append($0) })
        #expect(routes == 1 && failures.isEmpty)
        #expect(fixture.bridge.navigationPreparationID == nil)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == "Keep the current draft שמור")
        #expect(fixture.attempts.isEmpty && fixture.isResponding)
    }

    @Test(.timeLimit(.minutes(1)))
    func navigationWaitsForAcknowledgementAndReleaseWithoutDuplicatingTheRoute() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.draft.text = "Draft before leave"
        fixture.register()
        var routes = 0, failures: [Error] = []
        let request = {
            fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {}, perform: {
                #expect(held.released)
                #expect(fixture.bridge.navigationPreparationID == nil)
                routes += 1
                fixture.bridge.unregister(sessionID: fixture.sessionID, token: fixture.registrationToken)
            }, onFailure: { failures.append($0) })
        }
        request()
        request() // A second tap before the Task starts must not become a queue.
        #expect(failures.count == 1 && isBusy(failures.first))
        try await eventually { held.acknowledgement != nil }
        #expect(routes == 0 && held.release == nil && held.saves == 0)
        held.finishAcknowledgement()
        try await eventually { held.release != nil }
        #expect(routes == 0 && held.saves == 1 && !held.released)
        fixture.draft.text = "Latest independent Composer draft טיוטה חדשה"
        held.finishRelease()
        try await eventually { routes == 1 }
        #expect(held.acknowledgements == 1 && held.releases == 1)
        #expect(fixture.bridge.activeEndpoint == nil && fixture.bridge.navigationPreparationID == nil)
        #expect(fixture.bridge.perChatDrafts[fixture.sessionID]?.message == fixture.draft.text)
        #expect(fixture.attempts.isEmpty && !fixture.isResponding)
    }

    @Test(.timeLimit(.minutes(1)), arguments: LeaveFailure.allCases)
    func failedLeaveKeepsTheSameInputBarrierForAnExplicitRetry(_ refusal: LeaveFailure) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.draft.text = "Retained after refusal נשמר"
        fixture.register()
        var routes = 0, failures: [Error] = []
        let request = {
            fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {},
                perform: { routes += 1 }, onFailure: { failures.append($0) })
        }
        request()
        try await eventually { held.acknowledgement != nil }
        if refusal == .acknowledgement {
            held.finishAcknowledgement(.failure(refusal))
        } else {
            held.finishAcknowledgement()
            try await eventually { held.release != nil }
            held.finishRelease(.failure(refusal))
        }
        try await eventually { failures.count == 1 && fixture.bridge.navigationPreparationID == nil }
        #expect(failures.first as? LeaveFailure == refusal)
        #expect(routes == 0 && fixture.bridge.requiresNavigationPreparation)
        #expect(fixture.inputCommit?.id == held.id)
        #expect(fixture.draft.text == "Retained after refusal נשמר")
        request()
        if refusal == .acknowledgement {
            try await eventually { held.acknowledgement != nil }
            held.finishAcknowledgement()
        }
        try await eventually { held.release != nil }
        #expect(held.acknowledgements == (refusal == .acknowledgement ? 2 : 1))
        held.finishRelease()
        try await eventually { routes == 1 }
        #expect(held.saves == 1 && held.released && failures.count == 1)
        #expect(fixture.attempts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func explicitDiscardStillWaitsForReleaseAndNeverCallsSave() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, choice: .discard,
            validating: {}, perform: { routes += 1 }, onFailure: { failures.append($0) })
        try await eventually { held.release != nil }
        #expect(held.acknowledgement == nil && held.saves == 0 && routes == 0)
        held.finishRelease()
        try await eventually { routes == 1 }
        #expect(held.released && held.saves == 0 && failures.isEmpty && fixture.attempts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: NavigationChange.allCases)
    func oldNavigationCannotActAfterReleaseIntoAChangedRouteOrOwner(_ change: NavigationChange) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var currentRoute = true, routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {
            guard currentRoute else { throw HanlinComposerInputCommitError.replaced }
        }, perform: { routes += 1 }, onFailure: { failures.append($0) })
        try await eventually { held.acknowledgement != nil }
        held.finishAcknowledgement()
        try await eventually { held.release != nil }
        switch change {
        case .endpoint: fixture.registrationToken = UUID(); fixture.register()
        case .route: currentRoute = false
        case .input: fixture.inputCommit = HeldLeave().input
        case .cancellation: fixture.bridge.cancelNavigationPreparation()
        }
        held.finishRelease()
        try await eventually { held.finished == 1 && fixture.bridge.navigationPreparationID == nil }
        #expect(held.released && routes == 0 && fixture.attempts.isEmpty)
        #expect(failures.isEmpty, "The retired UI request must not present a failure in a newer route or input owner")
        #expect(fixture.bridge.navigationPreparationID == nil)
    }

    @Test
    func originalCommitOnlyInitializerCannotSilentlyAuthorizeLeave() throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { held.finish(.failure(CancellationError())); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var routes = 0, failures: [Error] = []
        fixture.bridge.requestNavigation(expectedSessionID: fixture.sessionID, validating: {},
            perform: { routes += 1 }, onFailure: { failures.append($0) })
        #expect(routes == 0 && held.entries == 0 && failures.count == 1 && isReplaced(failures.first))
        #expect(fixture.bridge.requiresNavigationPreparation)
    }

    @Test(.timeLimit(.minutes(1)), arguments: LeaveFailure.allCases,
          [HanlinComposerInputCommit.LeaveChoice.save, .discard])
    func visibleFailureRecoversOnlyTheSameExplicitNavigation(
        _ refusal: LeaveFailure, _ choice: HanlinComposerInputCommit.LeaveChoice
    ) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.draft.text = "Keep this independent draft שמור את הטיוטה"
        fixture.register()
        var routes = 0, duplicateRoutes = 0
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: { routes += 1 })
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: { duplicateRoutes += 1 })
        try await eventually { held.acknowledgement != nil }
        #expect(held.acknowledgements == 1 && routes == 0 && duplicateRoutes == 0)
        if refusal == .acknowledgement {
            held.finishAcknowledgement(.failure(refusal))
        } else {
            held.finishAcknowledgement()
            try await eventually { held.release != nil }
            held.finishRelease(.failure(refusal))
        }
        try await eventually { held.finished == 1 && fixture.bridge.navigationFailure != nil }
        let failure = try #require(fixture.bridge.navigationFailure)
        #expect(fixture.bridge.showsNavigationFailure)
        #expect(failure.message == refusal.localizedDescription)
        #expect(routes == 0 && duplicateRoutes == 0 && fixture.bridge.requiresNavigationPreparation)
        #expect(fixture.bridge.navigationPreparationID == nil)

        // A native confirmation may clear isPresented before delivering its
        // selected action. The exact retained descriptor still owns that action.
        fixture.bridge.showsNavigationFailure = false
        fixture.bridge.retryNavigationFailure(id: UUID(), choice: choice)
        #expect(fixture.bridge.navigationFailure?.id == failure.id)
        #expect(held.acknowledgement == nil && held.release == nil)
        fixture.bridge.retryNavigationFailure(id: failure.id, choice: choice)
        #expect(fixture.bridge.navigationFailure == nil && !fixture.bridge.showsNavigationFailure)
        if refusal == .acknowledgement && choice == .save {
            try await eventually { held.acknowledgement != nil }
            held.finishAcknowledgement()
        }
        try await eventually { held.release != nil }
        #expect(routes == 0 && duplicateRoutes == 0)
        #expect(held.acknowledgements == (refusal == .acknowledgement && choice == .save ? 2 : 1))
        held.finishRelease()
        try await eventually { routes == 1 && held.finished == 2 }
        fixture.bridge.retryNavigationFailure(id: failure.id, choice: choice)
        #expect(routes == 1 && duplicateRoutes == 0 && held.released)
        #expect(held.saves == (refusal == .acknowledgement && choice == .discard ? 0 : 1))
        #expect(fixture.draft.text == "Keep this independent draft שמור את הטיוטה")
        #expect(fixture.attempts.isEmpty && fixture.bridge.navigationPreparationID == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: NavigationChange.allCases)
    func retainedConfirmationCannotLeaveAChangedRouteOrInputOwner(_ change: NavigationChange) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var currentRoute = true, routes = 0
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {
                guard currentRoute else { throw HanlinComposerInputCommitError.replaced }
            }, perform: { routes += 1 })
        try await eventually { held.acknowledgement != nil }
        held.finishAcknowledgement(.failure(LeaveFailure.acknowledgement))
        try await eventually { held.finished == 1 && fixture.bridge.navigationFailure != nil }
        let failure = try #require(fixture.bridge.navigationFailure)
        switch change {
        case .endpoint: fixture.registrationToken = UUID(); fixture.register()
        case .route: currentRoute = false
        case .input: fixture.inputCommit = HeldLeave().input
        case .cancellation: fixture.bridge.cancelNavigationPreparation()
        }
        fixture.bridge.retryNavigationFailure(id: failure.id, choice: .discard)
        #expect(fixture.bridge.navigationFailure == nil && !fixture.bridge.showsNavigationFailure)
        #expect(fixture.bridge.navigationPreparationID == nil && routes == 0)
        #expect(held.finished == 1 && held.acknowledgements == 1 && held.releases == 0)
        #expect(fixture.attempts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func newExplicitRouteReplacesTheFailedConfirmationWithoutReplayingIt() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var first = 0, replacement = 0
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: { first += 1 })
        try await eventually { held.acknowledgement != nil }
        held.finishAcknowledgement(.failure(LeaveFailure.acknowledgement))
        try await eventually { fixture.bridge.navigationFailure != nil }
        let previous = try #require(fixture.bridge.navigationFailure)
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: { replacement += 1 })
        #expect(fixture.bridge.navigationFailure == nil && !fixture.bridge.showsNavigationFailure)
        fixture.bridge.retryNavigationFailure(id: previous.id, choice: .discard)
        try await eventually { held.acknowledgement != nil }
        held.finishAcknowledgement()
        try await eventually { held.release != nil }
        held.finishRelease()
        try await eventually { replacement == 1 && held.finished == 2 }
        #expect(first == 0 && replacement == 1 && held.acknowledgements == 2 && held.releases == 1)
        #expect(fixture.attempts.isEmpty && fixture.bridge.navigationFailure == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: CallbackChange.allCases)
    func throwingDestinationReportsOnlyItsStillCurrentCallback(_ change: CallbackChange) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldLeave()
        defer { held.finish(); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.register()
        var callbacks = 0
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: {
                #expect(fixture.bridge.navigationPreparationID == nil && held.released)
                callbacks += 1
                switch change {
                case .current: break
                case .cancellation: fixture.bridge.cancelNavigationPreparation()
                case .endpoint: fixture.registrationToken = UUID(); fixture.register()
                }
                throw HanlinComposerInputCommitError.destinationUnavailable
            })
        try await eventually { held.acknowledgement != nil }
        held.finishAcknowledgement()
        try await eventually { held.release != nil }
        held.finishRelease()
        try await eventually { held.finished == 1 && fixture.bridge.navigationPreparationID == nil }
        #expect(callbacks == 1 && held.saves == 1 && held.releases == 1)
        if change == .current {
            let failure = try #require(fixture.bridge.navigationFailure)
            #expect(fixture.bridge.showsNavigationFailure && fixture.bridge.requiresNavigationPreparation)
            #expect(failure.message == HanlinComposerInputCommitError.destinationUnavailable.localizedDescription)
            fixture.bridge.retryNavigationFailure(id: failure.id, choice: .save)
            try await eventually { callbacks == 2 && held.finished == 2 && fixture.bridge.navigationFailure != nil }
            #expect(held.acknowledgements == 1 && held.saves == 1 && held.releases == 1,
                    "Explicit destination retry must not repeat an already completed save or release")
            #expect(fixture.bridge.navigationFailure?.id != failure.id)
        } else {
            #expect(fixture.bridge.navigationFailure == nil && !fixture.bridge.showsNavigationFailure,
                    "A cancelled or replaced synchronous destination cannot present its old failure")
        }
        #expect(fixture.attempts.isEmpty)
    }

    @Test(arguments: Route.allCases)
    func noFormKeepsTheOriginalSynchronousCallback(_ route: Route) throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.draft.text = "Immediate original draft שלום"
        fixture.register()
        request(route, fixture)
        #expect(fixture.attempts.count == 1)
        #expect(fixture.attempts.first?.text == "Immediate original draft שלום")
        #expect(fixture.attempts.first?.observing == isObserve(route))
        #expect(fixture.draft.text.isEmpty && fixture.isResponding)
        #expect(fixture.errors.isEmpty)
    }

    @Test(arguments: CallbackChange.allCases)
    func noFormFailureReportsOnlyItsCurrentSynchronousCallback(_ change: CallbackChange) throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.draft.text = "Keep the original draft שמור"
        fixture.register()
        var callbacks = 0
        fixture.bridge.requestNavigationWithRecovery(expectedSessionID: fixture.sessionID,
            validating: {}, perform: {
                #expect(fixture.bridge.navigationPreparationID == nil)
                callbacks += 1
                switch change {
                case .current: break
                case .cancellation: fixture.bridge.cancelNavigationPreparation()
                case .endpoint: fixture.registrationToken = UUID(); fixture.register()
                }
                throw HanlinComposerInputCommitError.destinationUnavailable
            })
        #expect(callbacks == 1, "Navigation without a form must remain synchronous")
        #expect(fixture.bridge.navigationPreparationID == nil && !fixture.bridge.requiresNavigationPreparation)
        if change == .current {
            let failure = try #require(fixture.bridge.navigationFailure)
            #expect(fixture.bridge.showsNavigationFailure)
            #expect(failure.message == HanlinComposerInputCommitError.destinationUnavailable.localizedDescription)
            fixture.bridge.retryNavigationFailure(id: failure.id, choice: .save)
            let retried = try #require(fixture.bridge.navigationFailure)
            #expect(callbacks == 2 && retried.id != failure.id && fixture.bridge.showsNavigationFailure)
        } else {
            #expect(fixture.bridge.navigationFailure == nil && !fixture.bridge.showsNavigationFailure,
                    "A cancelled or replaced immediate destination cannot revive its failure UI")
        }
        #expect(fixture.draft.text == "Keep the original draft שמור" && fixture.attempts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: Route.allCases)
    func mountedAndCompactRoutesWaitWithoutClearingOrDuplicating(_ route: Route) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.draft.text = "Frozen outgoing draft טיוטה 🙂"
        fixture.inputCommit = held.input
        fixture.register()
        #expect(!fixture.bridge.performSendUser(expectedSessionID: fixture.sessionID))
        #expect(!fixture.bridge.performSendObserve(expectedSessionID: fixture.sessionID))
        request(route, fixture)
        try await eventually { held.waiting != nil }
        request(route, fixture)
        try await eventually { fixture.errors.count == 1 }
        #expect(isBusy(fixture.errors.first))
        #expect(held.entries == 1 && fixture.attempts.isEmpty)
        #expect(fixture.draft.text == "Frozen outgoing draft טיוטה 🙂")
        #expect(!fixture.isResponding, "Saving a form must not pretend a model is responding")
        held.finish()
        try await eventually { fixture.attempts.count == 1 }
        #expect(fixture.attempts[0].text == "Frozen outgoing draft טיוטה 🙂")
        #expect(fixture.attempts[0].observing == isObserve(route))
        #expect(fixture.draft.text.isEmpty && fixture.isResponding)
        #expect(held.entries == 1 && held.finished == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func actualButtonEventFreezesItsDraftBeforeTheTaskCanStart() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.draft.text = "Draft at tap"
        fixture.inputCommit = held.input
        fixture.register()
        fixture.bridge.requestSendUser(expectedSessionID: fixture.sessionID)
        // No await or scheduler yield between the original tap and this edit.
        fixture.draft.text = "New draft before preparation starts טיוטה חדשה"
        try await eventually { fixture.errors.count == 1 }
        #expect(isChangedInput(fixture.errors.first))
        #expect(held.waiting == nil && fixture.attempts.isEmpty)
        #expect(fixture.draft.text == "New draft before preparation starts טיוטה חדשה")
        #expect(!fixture.isResponding)
    }

    @Test(.timeLimit(.minutes(1)), arguments: Edit.allCases)
    func editsDuringPreparationCannotSilentlyReplaceTheOutgoingPayload(_ edit: Edit) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.draft.text = "Original draft"
        let prompt = PromptRepo(name: "Original prompt", content: "Original content")
        fixture.prompts = [prompt]
        fixture.documents = [URL(fileURLWithPath: "/original-document.txt")]
        fixture.inputCommit = held.input
        fixture.register()
        let send = Task { @MainActor in
            try await fixture.bridge.performSendUserCommittingInput(expectedSessionID: fixture.sessionID)
        }
        defer { send.cancel() }
        try await eventually { held.waiting != nil }
        switch edit {
        case .text: fixture.draft.text = "Latest edited draft שלום"
        case .prompt: prompt.content = "Edited content with the same PromptRepo ID"
        case .document: fixture.documents = [URL(fileURLWithPath: "/replacement-document.txt")]
        case .model: fixture.selectedModelIndex = 1
        }
        let latestText = fixture.draft.snapshot
        let latestDocument = fixture.documents
        let latestModel = fixture.selectedModelIndex
        let latestPrompt = prompt.content
        held.finish()
        do { _ = try await send.value; Issue.record("Changed input was accepted") }
        catch { #expect(isChangedInput(error)) }
        #expect(fixture.attempts.isEmpty && !fixture.isResponding)
        #expect(fixture.draft.snapshot == latestText)
        #expect(fixture.documents == latestDocument && fixture.selectedModelIndex == latestModel)
        #expect(fixture.prompts.first === prompt && prompt.content == latestPrompt)
    }

    @Test(.timeLimit(.minutes(1)), arguments: UnicodeEdit.allCases)
    func canonicalUnicodeEqualityCannotHideAnActualPayloadEdit(_ edit: UnicodeEdit) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire(); held.finish(.failure(CancellationError())) }
        let composed = "Caf\u{00e9}", decomposed = "Cafe\u{0301}"
        #expect(composed == decomposed)
        #expect(Array(composed.utf8) != Array(decomposed.utf8))
        let prompt = PromptRepo(name: composed, content: composed)
        fixture.prompts = [prompt]
        fixture.draft.text = composed
        fixture.urls = ["https://example.invalid/\(composed)"]
        fixture.draft.capabilityAttachments = [.init(reference: .init(kind: .tool, sourceID: "fixture", capabilityID: "selected-only"),
            title: "Selected value", configuration: .object(["query": .string(composed)]))]
        fixture.readsTextState = false
        fixture.inputCommit = held.input
        fixture.register()
        let send = Task { @MainActor in
            try await fixture.bridge.performSendUserCommittingInput(expectedSessionID: fixture.sessionID)
        }
        defer { send.cancel() }
        try await eventually { held.waiting != nil }
        switch edit {
        case .promptName: prompt.name = decomposed
        case .promptContent: prompt.content = decomposed
        case .textWithoutRevision: fixture.draft.text = decomposed
        case .selectedURL: fixture.urls = ["https://example.invalid/\(decomposed)"]
        case .capability: fixture.draft.capabilityAttachments[0].setValue(.string(decomposed), forKey: "query")
        }
        let expectedText = Array(fixture.draft.text.utf8)
        let expectedName = prompt.name.map { Array($0.utf8) }
        let expectedContent = prompt.content.map { Array($0.utf8) }
        let expectedURLs = fixture.urls.map { Array($0.utf8) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let expectedCapability = try encoder.encode(fixture.draft.capabilitySnapshot)
        held.finish()
        do { _ = try await send.value; Issue.record("A byte-changing Unicode edit was sent") }
        catch { #expect(isChangedInput(error)) }
        #expect(fixture.attempts.isEmpty && !fixture.isResponding)
        #expect(Array(fixture.draft.text.utf8) == expectedText)
        #expect(prompt.name.map { Array($0.utf8) } == expectedName)
        #expect(prompt.content.map { Array($0.utf8) } == expectedContent)
        #expect(fixture.urls.map { Array($0.utf8) } == expectedURLs)
        #expect(try encoder.encode(fixture.draft.capabilitySnapshot) == expectedCapability)
    }

    @Test(.timeLimit(.minutes(1)))
    func replacementEndpointCannotReceiveAnOldPreparedSend() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.draft.text = "Retained draft"
        fixture.inputCommit = held.input
        fixture.register()
        let send = Task { @MainActor in
            try await fixture.bridge.performSendUserCommittingInput(expectedSessionID: fixture.sessionID)
        }
        defer { send.cancel() }
        try await eventually { held.waiting != nil }
        let oldToken = fixture.registrationToken
        fixture.registrationToken = UUID()
        fixture.register()
        fixture.bridge.unregister(sessionID: fixture.sessionID, token: oldToken)
        #expect(fixture.bridge.activeEndpoint?.registrationToken == fixture.registrationToken)
        held.finish()
        do { _ = try await send.value; Issue.record("Retired endpoint sent through its replacement") }
        catch { #expect(isReplaced(error)) }
        #expect(fixture.attempts.isEmpty && fixture.draft.text == "Retained draft")
        #expect(!fixture.isResponding)
    }

    @Test(.timeLimit(.minutes(1)), arguments: Failure.allCases)
    func refusalOrCancellationRetainsTheDraftAndAttachments(_ failure: Failure) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.draft.text = "Keep this draft טיוטה"
        fixture.documents = [URL(fileURLWithPath: "/kept-document.pdf")]
        fixture.inputCommit = held.input
        fixture.register()
        let before = fixture.draft.snapshot, documents = fixture.documents
        let send = Task { @MainActor in
            try await fixture.bridge.performSendUserCommittingInput(expectedSessionID: fixture.sessionID)
        }
        defer { send.cancel() }
        try await eventually { held.waiting != nil }
        switch failure {
        case .acknowledgement: held.finish(.failure(Refusal.acknowledgement))
        case .cancellation: send.cancel(); held.finish()
        }
        do { _ = try await send.value; Issue.record("Failed preparation accepted a send") }
        catch {
            switch failure {
            case .acknowledgement: #expect(error is Refusal)
            case .cancellation: #expect(error is CancellationError)
            }
        }
        #expect(fixture.draft.snapshot == before && fixture.documents == documents)
        #expect(fixture.attempts.isEmpty && !fixture.isResponding)
    }

    @Test(.timeLimit(.minutes(1)))
    func importedFirstTurnCommitsBeforeModelAndPayloadTransferExactlyOnce() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.inputCommit = held.input
        fixture.draft.text = "Existing conversation draft"
        fixture.ifSearch = true; fixture.temperature = 0.25
        fixture.bridge.homeMessage = "Unrelated Home draft"
        fixture.register()
        let submission = UUID(), imported = "Imported first turn שלום"
        let documents = [URL(fileURLWithPath: "/imported-evidence.txt")]
        #expect(fixture.bridge.beginImportedFirstTurn(submissionID: submission, text: imported,
            documentURLs: documents, targetChatID: fixture.sessionID, selectedModelIndex: 1))
        try await eventually { held.waiting != nil }
        fixture.bridge.update(endpoint: fixture.endpoint())
        fixture.bridge.update(endpoint: fixture.endpoint())
        #expect(held.entries == 1 && fixture.attempts.isEmpty && fixture.modelSelections.isEmpty)
        #expect(fixture.selectedModelIndex == 0 && fixture.draft.text == "Existing conversation draft")
        #expect(fixture.bridge.homeMessage == "Unrelated Home draft")
        held.finish()
        try await eventually { fixture.bridge.completedSubmissionIDs.contains(submission) }
        #expect(fixture.attempts.count == 1 && fixture.attempts[0].text == imported)
        #expect(fixture.attempts[0].documents == documents && fixture.attempts[0].modelID == fixture.models[1].id)
        #expect(fixture.modelSelections == [1])
        #expect(fixture.ifSearch && fixture.temperature == 0.25)
        #expect(fixture.bridge.pendingFirstTurn?.acceptedUserMessageID == fixture.chatTemps.last?.id)
        #expect(fixture.bridge.homeMessage == "Unrelated Home draft")
        #expect(fixture.bridge.beginImportedFirstTurn(submissionID: submission, text: imported,
            documentURLs: documents, targetChatID: fixture.sessionID, selectedModelIndex: 1))
        fixture.bridge.update(endpoint: fixture.endpoint())
        #expect(fixture.attempts.count == 1 && held.entries == 1)
    }

    @Test(.timeLimit(.minutes(1)), arguments: HandoffChange.allCases)
    func pendingHomeHandoffRetainsItsIdentityAndRestoresItsDraftOnFailure(_ change: HandoffChange) async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { fixture.retire() }
        defer { held.finish(.failure(CancellationError())) }
        fixture.inputCommit = held.input
        fixture.draft.text = "Mounted draft before transfer"
        let prompt = PromptRepo(name: "Home prompt", content: "Original home content")
        let documents = [URL(fileURLWithPath: "/home-document.txt")]
        fixture.bridge.homeMessage = "Original Home payload שלום"
        fixture.bridge.homeSelectedModelIndex = 1
        fixture.bridge.homeSelectedDocumentURLs = documents
        fixture.bridge.homeSelectedPrompts = [prompt]
        var created = 0
        let begunSessionID = fixture.bridge.beginHomeFirstTurn(availableModels: fixture.models) { selectedID in
            created += 1
            #expect(selectedID == fixture.models[1].id)
            return fixture.row
        }
        #expect(begunSessionID == fixture.sessionID)
        let submission = try #require(fixture.bridge.pendingFirstTurn?.submissionID)
        fixture.register()
        try await eventually { held.waiting != nil }
        #expect(fixture.bridge.homeMessage.isEmpty && fixture.modelSelections.isEmpty)
        switch change {
        case .cancel: fixture.bridge.cancelPendingFirstTurn(reason: "Original navigation cancelled")
        case .targetModel:
            fixture.models[1] = AllModels(name: "replacement-model", displayName: "Replacement", position: 1, company: "OPENAI")
            fixture.bridge.update(endpoint: fixture.endpoint())
        case .prompt: prompt.content = "Edited same-ID Home prompt"
        case .rejectedSend: fixture.acceptsSend = false
        }
        held.finish()
        try await eventually { held.finished == 1 }
        #expect(created == 1 && fixture.bridge.pendingFirstTurn?.submissionID == submission)
        #expect(!fixture.bridge.completedSubmissionIDs.contains(submission))
        #expect(fixture.bridge.homeMessage == "Original Home payload שלום")
        #expect(fixture.bridge.homeSelectedDocumentURLs == documents)
        #expect(fixture.bridge.homeSelectedPrompts.first === prompt)
        #expect(fixture.bridge.homeSelectedPrompts.first?.content == prompt.content)
        #expect(fixture.attempts.count == (change == .rejectedSend ? 1 : 0))
        #expect(!fixture.isResponding && fixture.chatTemps.isEmpty)
        switch fixture.bridge.pendingFirstTurn?.status {
        case .cancelled?: #expect(change == .cancel)
        case .failed?: #expect(change != .cancel)
        default: Issue.record("The original pending handoff was neither cancelled nor failed")
        }
        if change != .rejectedSend {
            #expect(fixture.modelSelections.isEmpty && fixture.draft.text == "Mounted draft before transfer")
        }
    }

    private func request(_ route: Route, _ fixture: HanlinComposerInputCommitFixture) {
        switch route {
        case .compactUser: fixture.bridge.requestSendUser(expectedSessionID: fixture.sessionID)
        case .compactObserve: fixture.bridge.requestSendObserve(expectedSessionID: fixture.sessionID)
        case .mountedUser: fixture.endpoint().requestSendUser()
        case .mountedObserve: fixture.endpoint().requestSendObserve()
        }
    }

    private func isObserve(_ route: Route) -> Bool { route == .compactObserve || route == .mountedObserve }
    private func isChangedInput(_ error: Error?) -> Bool {
        if case .changedInput? = error as? HanlinComposerInputCommitError { return true }; return false
    }
    private func isReplaced(_ error: Error?) -> Bool {
        if case .replaced? = error as? HanlinComposerInputCommitError { return true }; return false
    }
    private func isBusy(_ error: Error?) -> Bool {
        if case .busy? = error as? HanlinComposerInputCommitError { return true }; return false
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(predicate(), "Original Composer preparation did not reach the expected boundary")
    }

    @MainActor
    private final class HeldLeave {
        let id = UUID()
        var acknowledgements = 0, releases = 0, saves = 0, finished = 0
        var acknowledgement: CheckedContinuation<Void, Error>?
        var release: CheckedContinuation<Void, Error>?
        var retired = false, released = false
        var input: HanlinComposerInputCommit {
            .init(id: id, perform: { _, _ in throw Refusal.acknowledgement }, prepareToLeave: {
                [self] choice, validateInput, validateRoute, continuation in
                defer { finished += 1 }
                if !retired {
                    try validateInput()
                    if choice == .save {
                        acknowledgements += 1
                        try await withCheckedThrowingContinuation { acknowledgement = $0 }
                        try Task.checkCancellation()
                        try validateInput()
                        saves += 1
                    }
                    retired = true
                }
                if !released {
                    releases += 1
                    try await withCheckedThrowingContinuation { release = $0 }
                    released = true
                }
                try Task.checkCancellation()
                try validateRoute()
                return try continuation()
            })
        }
        func finishAcknowledgement(_ result: Result<Void, Error> = .success(())) {
            let held = acknowledgement; acknowledgement = nil; held?.resume(with: result)
        }
        func finishRelease(_ result: Result<Void, Error> = .success(())) {
            let held = release; release = nil; held?.resume(with: result)
        }
        func finish() {
            finishAcknowledgement(.failure(CancellationError()))
            finishRelease(.failure(CancellationError()))
        }
    }

    @MainActor
    private final class HeldInput {
        let id = UUID()
        var entries = 0, finished = 0
        var waiting: CheckedContinuation<Void, Error>?
        private var active = false
        var input: HanlinComposerInputCommit {
            .init(id: id) { [self] validate, continuation in
                guard !active else { throw HanlinComposerInputCommitError.busy }
                active = true; entries += 1
                defer { active = false; finished += 1 }
                try validate()
                try await withCheckedThrowingContinuation { waiting = $0 }
                try Task.checkCancellation()
                try validate()
                return try continuation()
            }
        }
        func finish(_ result: Result<Void, Error> = .success(())) {
            let continuation = waiting
            waiting = nil
            continuation?.resume(with: result)
        }
    }
}

/// Uses real App value/model types and the original endpoint. Its synchronous
/// callback records acceptance/clearing only; it does not simulate a provider.
@MainActor
final class HanlinComposerInputCommitFixture {
    struct Attempt {
        let text: String
        let documents: [URL]
        let modelID: UUID
        let observing: Bool
    }
    let bridge = HanlinActiveComposerSessionBridge()
    let row: ChatRecords
    let sessionID: UUID
    let draft = HanlinComposerDraft()
    var registrationToken = UUID()
    var models = [
        AllModels(name: "first-model", displayName: "First", position: 0, company: "OPENAI"),
        AllModels(name: "second-model", displayName: "Second", position: 1, company: "OPENAI")
    ]
    var selectedModelIndex = 0
    var images: [UIImage] = [], documents: [URL] = [], urls: [String] = [], prompts: [PromptRepo] = []
    var chatTemps: [ChatMessages] = []
    var isResponding = false, ifSearch = false, ifKnowledge = false, ifToolUse = true
    var ifThink = false, ifAudio = false, ifPlanning = false
    var thinkingLength = 0, maxTokens = 2048, maxMessages = 20
    var imageSize = "square", reversePrompt = ""
    var temperature = 0.8, topP = 0.9
    var inputCommit: HanlinComposerInputCommit?
    var readInputCommit: (() -> HanlinComposerInputCommit?)?
    var beforeAcceptedSend: (() -> Void)?
    var acceptsSend = true
    var readsTextState = true
    private(set) var attempts: [Attempt] = []
    private(set) var errors: [Error] = []
    private(set) var modelSelections: [Int] = []

    init(row: ChatRecords? = nil) throws {
        self.row = row ?? ChatRecords(name: "Original Composer boundary", type: "chat")
        sessionID = try #require(self.row.id)
    }

    func register() {
        bridge.expectedActiveSessionID = sessionID
        bridge.register(endpoint: endpoint())
    }

    func retire() {
        bridge.cancelPendingFirstTurn(reason: "Original test fixture retired")
        bridge.unregister(sessionID: sessionID, token: registrationToken)
    }

    func endpoint() -> HanlinActiveComposerSessionBridge.Endpoint {
        let token = registrationToken
        return .init(sessionID: sessionID, registrationToken: token, isReadyToSend: true,
            chatRecord: row, modelTemp: models, temporaryRecord: false, respondIndex: 0,
            selectedModelIndex: binding(\.selectedModelIndex),
            showScrollToBottomButton: .constant(false), needScrollToBottomButton: .constant(false),
            isMultiSelectMode: .constant(false), selectedMessageIDs: .constant([]), chatTemps: binding(\.chatTemps),
            showTemperatureSlider: .constant(false), temperature: binding(\.temperature),
            showTopPSlider: .constant(false), topP: binding(\.topP),
            showMaxTokensSlider: .constant(false), maxTokens: binding(\.maxTokens),
            showMaxMessagesNumSlider: .constant(false), maxMessagesNum: binding(\.maxMessages),
            message: Binding(get: { self.draft.text }, set: { self.draft.text = $0 }),
            selectedImages: binding(\.images), selectedDocumentURLs: binding(\.documents),
            selectedURLs: binding(\.urls), selectedPrompts: binding(\.prompts), showPhotoSourceOptions: .constant(false),
            showModelSuggestions: .constant(false), filteredModels: .constant([]),
            isResponding: binding(\.isResponding), isFeedBack: .constant(false),
            ifKnowledge: binding(\.ifKnowledge), ifSearch: binding(\.ifSearch), ifToolUse: binding(\.ifToolUse),
            ifThink: binding(\.ifThink), ifAudio: binding(\.ifAudio), ifPlanning: binding(\.ifPlanning),
            thinkingLength: binding(\.thinkingLength), showKnowledgeAlert: .constant(false),
            knowledgeAlertMessage: .constant(""), showSearchAlert: .constant(false),
            selectedImageSize: binding(\.imageSize), imageReversePrompt: binding(\.reversePrompt),
            onSelectModel: { self.modelSelections.append($0); self.selectedModelIndex = $0 },
            onSendUser: { self.accept(observing: false) }, onSendObserve: { self.accept(observing: true) },
            onCancel: {}, validateSendAcceptance: { self.acceptsSend },
            readCurrentMessageState: { self.readsTextState ? self.draft.snapshot : nil }, capabilityDraft: draft,
            readInputCommit: { self.readInputCommit?() ?? self.inputCommit },
            validateInputOwner: {
                guard self.registrationToken == token else { throw HanlinComposerInputCommitError.replaced }
            }, readCurrentSelectedModelID: {
                self.models.indices.contains(self.selectedModelIndex) ? self.models[self.selectedModelIndex].id : nil
            }, onInputPreparationFailure: { self.errors.append($0) })
    }

    private func binding<Value>(_ path: ReferenceWritableKeyPath<HanlinComposerInputCommitFixture, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: path] }, set: { self[keyPath: path] = $0 })
    }

    private func accept(observing: Bool) {
        attempts.append(.init(text: draft.text, documents: documents,
            modelID: models[selectedModelIndex].id, observing: observing))
        guard acceptsSend else { return }
        beforeAcceptedSend?()
        chatTemps.append(ChatMessages(role: "user", text: draft.text))
        draft.text = ""; draft.clearCapabilities()
        images.removeAll(); documents.removeAll(); urls.removeAll(); prompts.removeAll()
        isResponding = true
    }
}

extension HanlinComposerInputCommitTests {
    @Test func homeDispatchUsesCreatedUUIDWhenRegistrationOrderChanges() throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        fixture.bridge.homeMessage = "Original"
        fixture.bridge.homeSelectedModelIndex = 1
        let chosen = fixture.models[1].id
        let id = fixture.bridge.beginHomeFirstTurn(availableModels: fixture.models) { modelID in
            fixture.row.selectedModelID = modelID
            return fixture.row
        }
        #expect(id == fixture.sessionID)
        fixture.models.swapAt(0, 1)
        fixture.register()
        #expect(fixture.attempts.map(\.modelID) == [chosen])
        #expect(fixture.modelSelections.isEmpty && fixture.row.selectedModelID == chosen)
    }

    @Test func importedDispatchRevalidatesTheOriginalSelectionBeforePayloadTransfer() throws {
        let fixture = try HanlinComposerInputCommitFixture()
        defer { fixture.retire() }
        let chosen = fixture.models[1].id
        fixture.row.selectedModelID = chosen
        fixture.draft.text = "Mounted"
        #expect(fixture.bridge.beginImportedFirstTurn(submissionID: UUID(), text: "Import", documentURLs: [],
            targetChatID: fixture.sessionID, selectedModelIndex: 1, selectedModelID: chosen))
        fixture.row.selectedModelID = fixture.models[0].id
        fixture.register()
        #expect(fixture.attempts.isEmpty && fixture.modelSelections.isEmpty && fixture.draft.text == "Mounted")
        #expect(fixture.row.selectedModelID == fixture.models[0].id)
    }

    @Test func firstTurnRefusesDuplicateOrReplacedIdentityAndRestoresHome() throws {
        for duplicate in [false, true] {
            let fixture = try HanlinComposerInputCommitFixture()
            defer { fixture.retire() }
            fixture.bridge.homeMessage = "Original"
            fixture.bridge.homeSelectedModelIndex = 1
            let chosen = fixture.models[1].id
            let created = fixture.bridge.beginHomeFirstTurn(availableModels: fixture.models) { _ in fixture.row }
            #expect(created == fixture.sessionID)
            if duplicate { fixture.models[0].id = chosen }
            else { fixture.models[1].id = UUID() }
            fixture.register()
            #expect(fixture.attempts.isEmpty && fixture.modelSelections.isEmpty)
            #expect(fixture.bridge.homeMessage == "Original")
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func firstTurnRechecksRecordDuringInputConfirmation() async throws {
        let fixture = try HanlinComposerInputCommitFixture(), held = HeldInput()
        defer { held.finish(.failure(CancellationError())); fixture.retire() }
        fixture.inputCommit = held.input
        fixture.bridge.homeMessage = "Original"
        fixture.bridge.homeSelectedModelIndex = 1
        let id = fixture.bridge.beginHomeFirstTurn(availableModels: fixture.models) { selected in
            fixture.row.selectedModelID = selected
            return fixture.row
        }
        #expect(id == fixture.sessionID)
        fixture.selectedModelIndex = 1
        fixture.register()
        try await eventually { held.waiting != nil }
        fixture.row.selectedModelID = fixture.models[0].id
        held.finish()
        try await eventually { held.finished == 1 }
        #expect(fixture.attempts.isEmpty && fixture.modelSelections.isEmpty)
        #expect(fixture.bridge.homeMessage == "Original" && fixture.row.selectedModelID == fixture.models[0].id)
    }
}
