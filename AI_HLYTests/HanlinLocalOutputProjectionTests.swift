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

    @Test
    func reasoningCompletionKeepsAnswerSeparateAcrossChunkBoundaries() {
        let cases: [(reasoning: String, answer: String)] = [
            ("thought</think>", "answer"),
            ("<think>מחשבה e\u{301}</think>", " \nשלום <tag>תשובה</tag>\te\u{301} "),
            ("thought</think>", "answer</think>tail"),
            ("thought</think>", "")
        ]

        for item in cases {
            let input = item.reasoning + item.answer
            let splitInputs = input.indices.dropFirst().map { boundary in
                [String(input[..<boundary]), String(input[boundary...])]
            }
            let partitions = [[input]] + splitInputs + [
                input.map { String($0) },
                input.unicodeScalars.map { String($0) }
            ]

            for chunks in partitions {
                var projection = HanlinLocalOutputProjection(supportsReasoning: true)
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
                #expect(text.utf8.elementsEqual(item.answer.utf8))
                #expect(reasoning.utf8.elementsEqual(item.reasoning.utf8))
                #expect(projection.accumulatedOutput.utf8.elementsEqual(input.utf8))
            }
        }
    }

    @Test
    func unfinishedReasoningPreservesEverySuppliedByte() {
        let inputs = ["", "thought", "thought<", "thought</", "thought</thi", "מחשבה e\u{301}</think"]

        for input in inputs {
            let partitions = [[input], input.map { String($0) }, input.unicodeScalars.map { String($0) }]
            for chunks in partitions {
                var projection = HanlinLocalOutputProjection(supportsReasoning: true)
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
                #expect(text.isEmpty)
                #expect(reasoning.utf8.elementsEqual(input.utf8))
                #expect(projection.accumulatedOutput.utf8.elementsEqual(input.utf8))
            }
        }
    }

    @Test
    func plainAnswerKeepsLaterAngleBracketsAcrossChunkBoundaries() {
        let inputs = [
            "2 < 3",
            "Plain answer <visible text>",
            "Plain <tag/> answer",
            "תשובה <טקסט> e\u{301}\n"
        ]

        for input in inputs {
            let splitInputs = input.indices.dropFirst().map { boundary in
                [String(input[..<boundary]), String(input[boundary...])]
            }
            let partitions = [[input]] + splitInputs + [
                input.map { String($0) },
                input.unicodeScalars.map { String($0) }
            ]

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
                #expect(text.utf8.elementsEqual(input.utf8))
                #expect(reasoning.isEmpty)
                #expect(projection.accumulatedOutput.utf8.elementsEqual(input.utf8))
            }
        }
    }

    @Test
    func ordinaryStopMarkerNamesDoNotTerminateTheOriginalStream() async {
        let inputs = [
            "The identifier im_end is ordinary text. Keep the explanation.",
            "The identifier im_start is ordinary text. Keep the explanation.",
            "Ordinary im_endings and im_startup: שלום e\u{301}\n",
            "Incomplete <|im_end and im_start|> remain text."
        ]

        for input in inputs {
            let splitInputs = input.indices.dropFirst().map { boundary in
                [String(input[..<boundary]), String(input[boundary...])]
            }
            let partitions = [[input]] + splitInputs + [
                input.map { String($0) },
                input.unicodeScalars.map { String($0) }
            ]

            for chunks in partitions {
                var update: (@Sendable (String?) -> Void)?
                var stopCount = 0
                var respondReturned = false
                let driver = LocalLLMStreamDriver(
                    setUpdate: { update = $0 },
                    respond: { _ in
                        // Queue the entire response before the adapter drains it.
                        for chunk in chunks { update?(chunk) }
                        update?(nil)
                        respondReturned = true
                    },
                    stop: { stopCount += 1 }
                )
                var projection = HanlinLocalOutputProjection(supportsReasoning: false)
                var text = ""
                var reasoning = ""
                await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "fixture") { delta in
                    projection.consume(delta, onText: { text += $0 }, onReasoning: { reasoning += $0 })
                }
                #expect(respondReturned)
                #expect(stopCount == 0)
                #expect(text.utf8.elementsEqual(input.utf8))
                #expect(reasoning.isEmpty)
                #expect(projection.accumulatedOutput.utf8.elementsEqual(input.utf8))
            }
        }
    }

    @Test
    func completeChatMLMarkersStillStopTheOriginalStream() async {
        for marker in ["<|im_end|>", "<|im_start|>"] {
            let splitMarkers = marker.indices.dropFirst().map { boundary in
                ["Answer " + String(marker[..<boundary]), String(marker[boundary...])]
            }
            let partitions = [["Answer ", marker], ["Answer " + marker + " same-callback suffix"]] + splitMarkers

            for admittedChunks in partitions {
                let expected = admittedChunks.joined()
                let chunks = admittedChunks + [" queued text after the stop boundary"]
                var update: (@Sendable (String?) -> Void)?
                var stopCount = 0
                var respondReturned = false
                let driver = LocalLLMStreamDriver(
                    setUpdate: { update = $0 },
                    respond: { _ in
                        // This tail is queued before any stop; consume must not deliver it.
                        for chunk in chunks { update?(chunk) }
                        update?(nil)
                        respondReturned = true
                    },
                    stop: { stopCount += 1 }
                )
                var projection = HanlinLocalOutputProjection(supportsReasoning: false)
                var text = ""
                var reasoning = ""
                var deliveredChunks = 0
                await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "fixture") { delta in
                    deliveredChunks += 1
                    return projection.consume(delta, onText: { text += $0 }, onReasoning: { reasoning += $0 })
                }
                #expect(respondReturned)
                #expect(stopCount == 1)
                #expect(deliveredChunks == admittedChunks.count)
                // Preserve the original current-callback delivery before its stop check.
                #expect(text.utf8.elementsEqual(expected.utf8))
                #expect(reasoning.isEmpty)
                #expect(projection.accumulatedOutput.utf8.elementsEqual(expected.utf8))
            }
        }
    }
}
