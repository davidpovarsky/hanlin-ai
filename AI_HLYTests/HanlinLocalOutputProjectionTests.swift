import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinLocalOutputProjectionTests {
    @Test
    func recognizedPrefixPreservesExactSuffixAcrossChunkBoundaries() {
        let prefix = "<Message from local model/>"
        let expected = " שלום\n\tanswer e\u{301} "
        let input = prefix + expected
        let splitInputs = input.indices.dropFirst().map { boundary in
            [String(input[..<boundary]), String(input[boundary...])]
        }
        let partitions = [[input]] + splitInputs + [input.map { String($0) }]

        for chunks in partitions {
            var projection = HanlinLocalOutputProjection(supportsReasoning: false)
            var text = ""
            var reasoning = ""
            for chunk in chunks {
                let continuing = projection.consume(
                    chunk,
                    onText: { text += $0 },
                    onReasoning: { reasoning += $0 }
                )
                #expect(continuing)
            }
            #expect(text.utf8.elementsEqual(expected.utf8))
            #expect(reasoning.isEmpty)
            #expect(projection.accumulatedOutput.utf8.elementsEqual(input.utf8))
        }
    }

    @Test
    func leadingWhitespaceStillAllowsAnOrdinaryAnswerToStart() {
        let cases: [(chunks: [String], expected: String)] = [
            (["", " \t\n", "Hello", " world\n"], "Hello world\n"),
            ([" \n", " שלום ", "\tתשובה\n"], " שלום \tתשובה\n"),
            (["Plain answer", " <visible text>"], "Plain answer <visible text>")
        ]

        for item in cases {
            var projection = HanlinLocalOutputProjection(supportsReasoning: false)
            var text = ""
            var reasoning = ""
            for chunk in item.chunks {
                let continuing = projection.consume(
                    chunk,
                    onText: { text += $0 },
                    onReasoning: { reasoning += $0 }
                )
                #expect(continuing)
            }
            #expect(text.utf8.elementsEqual(item.expected.utf8))
            #expect(reasoning.isEmpty)
        }
    }
}
