import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Workflow intervention submission")
struct HanlinWorkflowInterventionSubmissionTests {
    @Test func admissionSnapshotsThePatchAndRejectsADuplicate() throws {
        var state = HanlinWorkflowInterventionSubmissionState()
        var variables: [String: HanlinJSONValue] = ["value": .integer(1)]
        let inputs = HanlinJSONValue.object(["answer": .string("first")])
        let admittedRequest = try state.admit(
            variables: variables, updatesInputs: true, inputPatch: inputs,
            hasInvalidFields: false, canRepairInputs: true
        )
        let request = try #require(admittedRequest)
        variables["value"] = .integer(2)

        let duplicate = try state.admit(
            variables: variables, updatesInputs: true, inputPatch: .object([:]),
            hasInvalidFields: false, canRepairInputs: true
        )
        #expect(duplicate == nil)
        #expect(state.owns(request))
        #expect(request.variables == ["value": .integer(1)])
        #expect(request.inputs == inputs)
    }

    @Test func invalidFieldsAndStaleOrMalformedInputRepairCannotBeAdmitted() throws {
        var state = HanlinWorkflowInterventionSubmissionState()
        let invalid = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: nil,
            hasInvalidFields: true, canRepairInputs: false
        )
        #expect(invalid == nil)
        #expect(throws: HanlinHostError.staleContext) {
            try state.admit(
                variables: [:], updatesInputs: true, inputPatch: .object([:]),
                hasInvalidFields: false, canRepairInputs: false
            )
        }
        #expect(throws: HanlinHostError.staleContext) {
            try state.admit(
                variables: [:], updatesInputs: true, inputPatch: .integer(2),
                hasInvalidFields: false, canRepairInputs: true
            )
        }
        let admittedVariablesOnly = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: .object([:]),
            hasInvalidFields: false, canRepairInputs: false
        )
        let variablesOnly = try #require(admittedVariablesOnly)
        #expect(variablesOnly.inputs == nil)
    }

    @Test func onlyTheActiveCompletionCanReleaseARetryAndSuccessClosesAdmission() throws {
        var state = HanlinWorkflowInterventionSubmissionState()
        let admittedFirst = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: nil,
            hasInvalidFields: false, canRepairInputs: false
        )
        let first = try #require(admittedFirst)
        let failureAccepted = state.finish(first, allowsRetry: true)
        #expect(failureAccepted)
        #expect(state.canSubmit)

        let admittedRetry = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: nil,
            hasInvalidFields: false, canRepairInputs: false
        )
        let retry = try #require(admittedRetry)
        let oldCompletionAccepted = state.finish(first, allowsRetry: true)
        #expect(!oldCompletionAccepted)
        #expect(state.owns(retry))

        let successAccepted = state.finish(retry, allowsRetry: false)
        #expect(successAccepted)
        #expect(!state.canSubmit)
        let duplicateCompletionAccepted = state.finish(retry, allowsRetry: true)
        #expect(!duplicateCompletionAccepted)
        #expect(!state.canSubmit)
    }

    @Test func dismissalRejectsQueuedAdmissionAndEitherLateCompletion() throws {
        var state = HanlinWorkflowInterventionSubmissionState()
        let admittedRequest = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: nil,
            hasInvalidFields: false, canRepairInputs: false
        )
        let request = try #require(admittedRequest)
        state.retire()
        #expect(!state.owns(request))

        let lateSuccessAccepted = state.finish(request, allowsRetry: false)
        let lateFailureAccepted = state.finish(request, allowsRetry: true)
        let lateAdmission = try state.admit(
            variables: [:], updatesInputs: false, inputPatch: nil,
            hasInvalidFields: false, canRepairInputs: false
        )
        #expect(!lateSuccessAccepted)
        #expect(!lateFailureAccepted)
        #expect(lateAdmission == nil)
    }
}
