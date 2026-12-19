import Testing
import HanlinChatUI

@Suite("Composer Live admission")
struct HanlinLiveAdmissionTests {
    typealias Decision = HanlinLiveAdmissionDecision

    @Test func noCreationForFormUnavailableModelOrDraft() {
        #expect(!Decision.mayRequest(modelAvailable: true, hasForm: true, hasDraft: false))
        #expect(!Decision.mayRequest(modelAvailable: false, hasForm: false, hasDraft: false))
        #expect(!Decision.mayRequest(modelAvailable: true, hasForm: false, hasDraft: true))
        #expect(Decision.mayRequest(modelAvailable: true, hasForm: false, hasDraft: false))
    }

    @Test func delayedEndpointCanStartOnlyWhileOwned() {
        #expect(Decision.resolve(ownsRoute: true, registered: false, matchesRegistration: true,
            matchesSource: false, acceptsInput: false, ready: false) == .waitForMount)
        #expect(Decision.resolve(ownsRoute: true, registered: false, matchesRegistration: true,
            matchesSource: false, acceptsInput: false, ready: false, cancelled: true) == .reject)
        #expect(Decision.resolve(ownsRoute: true, registered: true, matchesRegistration: true,
            matchesSource: true, acceptsInput: true, ready: true) == .start)
    }

    @Test func denyLateCallbacksAfterRouteModelRegistrationFormOrCancellationChanges() {
        for index in 0..<5 {
            #expect(Decision.resolve(ownsRoute: index != 0, registered: true, matchesRegistration: index != 1,
                matchesSource: index != 2, acceptsInput: index != 3, ready: true,
                cancelled: index == 4) == .reject)
        }
    }
}

@MainActor
@Suite("Provisional Home voice ownership")
struct HanlinHomeLiveReceiptTests {
    @Test(arguments: ["denied", "restricted", "dismiss", "background", "cancel"])
    func abandonBeforeFirstTurnIsIdempotent(_ terminal: String) {
        var discarded: [String] = []
        let receipt = HanlinHomeLiveReceipt { discarded.append(terminal) }
        receipt.abandon()
        receipt.abandon()
        #expect(discarded == [terminal])
    }

    @Test(arguments: [true, false])
    func navigationEpochOnlyFencesTheOldRoute(parentFirst: Bool) {
        var routeIsOriginal = true
        var removed = 0
        var navigated = false
        let receipt = HanlinHomeLiveReceipt {
            removed += 1
            if routeIsOriginal { navigated = true }
        }
        if parentFirst { routeIsOriginal = false }
        receipt.abandon()
        routeIsOriginal = false
        receipt.abandon()
        #expect(removed == 1)
        #expect(navigated == !parentFirst)
    }

    @Test func admittedTurnSurvivesDismissAndBackground() {
        var removed = false
        let receipt = HanlinHomeLiveReceipt { removed = true }
        receipt.turnAdmitted()
        receipt.abandon()
        receipt.abandon()
        #expect(!removed)
    }

    @Test func guardedDraftAndReplacementArePreserved() {
        var hasDraft = false
        var removed = false
        let original = HanlinHomeLiveReceipt { if !hasDraft { removed = true } }
        let replacement = HanlinHomeLiveReceipt { removed = true }
        hasDraft = true
        original.abandon()
        replacement.turnAdmitted()
        original.abandon()
        replacement.abandon()
        #expect(!removed)
    }
}
