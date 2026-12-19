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
