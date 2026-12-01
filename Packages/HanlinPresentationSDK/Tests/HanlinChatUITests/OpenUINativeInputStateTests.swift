import Testing
import HanlinPresentationKit
@testable import HanlinRichUI

struct OpenUINativeInputStateTests {
    @Test func bindingsRetainEveryKeystrokeUntilTheLatestEvaluatedTree() {
        for expected in ["David Cohen", "דוד כהן", "Cafe\u{301} 👩🏽‍💻"] {
            var state = OpenUINativeInputState()
            state.beginGeneration()
            var prefix = ""
            for character in expected {
                prefix.append(character)
                let sequence = state.write(.string(prefix), for: "name")
                #expect(state.value(for: "name", fallback: .string("old")) == .string(prefix))
                if sequence > 1 {
                    let accepted1 = state.acceptTree(generation: 1, editSequence: sequence - 1, eventSequence: sequence)
                    #expect(!accepted1)
                    #expect(state.value(for: "name", fallback: .string("old")) == .string(prefix))
                }
            }
            let accepted2 = state.acceptTree(generation: 1, editSequence: state.latestEditSequence, eventSequence: 100)
            #expect(accepted2)
            #expect(state.value(for: "name", fallback: .string(expected)) == .string(expected))
            #expect(state.value(for: "name", fallback: nil) == nil)
        }
    }

    @Test func differentPendingFieldsDoNotOverwriteEachOther() {
        var state = OpenUINativeInputState()
        state.beginGeneration()
        _ = state.write(.string("David Cohen"), for: "name")
        _ = state.write(.bool(true), for: "check")
        let accepted3 = state.acceptState(generation: 1, editSequence: 1, eventSequence: 2)
        #expect(accepted3)
        #expect(state.acknowledgedEditSequence == 1)
        let accepted4 = state.acceptTree(generation: 1, editSequence: 1, eventSequence: 3)
        #expect(!accepted4)
        #expect(state.value(for: "name", fallback: nil) == .string("David Cohen"))
        #expect(state.value(for: "check", fallback: nil) == .bool(true))
        let accepted5 = state.acceptState(generation: 1, editSequence: 2, eventSequence: 4)
        #expect(accepted5)
        let accepted6 = state.acceptTree(generation: 1, editSequence: 2, eventSequence: 5)
        #expect(accepted6)
        #expect(state.value(for: "check", fallback: nil) == nil)
    }

    @Test func delayedAndImpossibleAcknowledgementsCannotMoveStateBackwards() {
        var state = OpenUINativeInputState()
        state.beginGeneration()
        _ = state.write(.string("D"), for: "name")
        _ = state.write(.string("David Cohen"), for: "name")
        let accepted7 = state.acceptState(generation: 1, editSequence: 2, eventSequence: 6)
        #expect(accepted7)
        let accepted8 = state.acceptState(generation: 1, editSequence: 1, eventSequence: 3)
        #expect(!accepted8)
        let accepted9 = state.acceptState(generation: 1, editSequence: 1, eventSequence: 7)
        #expect(!accepted9)
        let accepted10 = state.acceptState(generation: 1, editSequence: 99, eventSequence: 8)
        #expect(!accepted10)
        #expect(state.acknowledgedEditSequence == 2)
    }

    @Test func replacementResetAndUndoBeginAnAuthoritativeNewGeneration() {
        var state = OpenUINativeInputState()
        state.beginGeneration()
        _ = state.write(.string("Edited"), for: "name")
        state.beginGeneration()
        #expect(state.value(for: "name", fallback: .string("Undo")) == .string("Undo"))
        #expect(state.latestEditSequence == 0)
        let accepted11 = state.acceptState(generation: 1, editSequence: 1, eventSequence: 99)
        #expect(!accepted11)
        let accepted12 = state.acceptTree(generation: 1, editSequence: 1, eventSequence: 99)
        #expect(!accepted12)
        let accepted13 = state.acceptState(generation: 2, editSequence: 0, eventSequence: 1)
        #expect(accepted13)
        let accepted14 = state.acceptTree(generation: 2, editSequence: 0, eventSequence: 2)
        #expect(accepted14)
    }
}
