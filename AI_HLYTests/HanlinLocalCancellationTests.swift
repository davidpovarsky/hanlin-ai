import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinLocalCancellationTests {
    @Test func cancelBeforeFirstTokenStopsOnlyTheOwnedDriverAndDrains() async {
        let (started, start) = AsyncStream<Void>.makeStream()
        let (release, gate) = AsyncStream<Void>.makeStream()
        var stops = 0
        var drained = false
        let driver = LocalLLMStreamDriver(setUpdate: { _ in }, respond: { _ in
            start.finish()
            for await _ in release {}
            drained = true
        }, stop: {
            stops += 1
            gate.finish()
        })
        let consumer = Task {
            await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "test") { _ in
                Issue.record("Unexpected delta")
                return true
            }
        }
        for await _ in started {}
        consumer.cancel()
        let watchdog = Task {
            try await Task.sleep(for: .seconds(2))
            Issue.record("Cancelled generation did not stop before first token")
            gate.finish()
        }
        await consumer.value
        watchdog.cancel()
        #expect(stops == 1)
        #expect(drained)
    }

    @Test func ownerAndTaskCancellationShareOneStopAndAwaitNonCooperativeDriver() async {
        let (started, start) = AsyncStream<Void>.makeStream()
        var release: CheckedContinuation<Void, Never>?
        var callback: (@Sendable (String?) -> Void)?
        var stops = 0
        var returned = false
        var drained = false
        let driver = LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
            await withCheckedContinuation {
                release = $0
                start.finish()
            }
            callback?("late")
            drained = true
        }, stop: {
            stops += 1
            callback?("after stop")
        })
        let consumer = Task {
            await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "first") { _ in
                Issue.record("A stopped driver published a delta")
                return true
            }
            returned = true
        }
        for await _ in started {}
        let stale = callback
        driver.stop()
        consumer.cancel()
        driver.stop()
        await Task.yield()
        #expect(stops == 1)
        #expect(!returned && !drained)
        release?.resume()
        await consumer.value
        stale?("after drain")
        callback?("after detach")
        driver.stop()
        #expect(stops == 1)
        #expect(returned && drained)
    }

    @Test func rejectedDeltaStopsOnceAndDiscardsQueuedCallbacks() async {
        var callback: (@Sendable (String?) -> Void)?
        var received: [String] = []
        var stops = 0
        let driver = LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
            callback?("first")
            callback?("discard")
            callback?(nil)
        }, stop: { stops += 1 })
        await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "test") {
            received.append($0)
            return false
        }
        #expect(received == ["first"])
        #expect(stops == 1)
    }

    @Test func normalCompletionIgnoresLateStop() async {
        var callback: (@Sendable (String?) -> Void)?
        var received: [String] = []
        let driver = LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
            callback?("first")
            callback?("second")
        }, stop: { Issue.record("Stopped a completed generation") })
        await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "test") {
            received.append($0)
            return true
        }
        driver.stop()
        #expect(received == ["first", "second"])
    }

    @Test func alreadyCancelledConsumerDoesNotStartAGeneration() async {
        let driver = LocalLLMStreamDriver(
            setUpdate: { _ in Issue.record("Installed callback before checking cancellation") },
            respond: { _ in Issue.record("Started cancelled generation") },
            stop: { Issue.record("Stopped a driver that never started") }
        )
        let consumer = Task { @MainActor in
            await LocalLLMStreamingAdapter.consume(driver: driver, prompt: "test") { _ in
                Issue.record("Unexpected token")
                return false
            }
        }
        consumer.cancel()
        await consumer.value
    }

    @Test func canvasCancelsFirstPromptWithoutStoppingTheNextOne() async throws {
        let (started, start) = AsyncStream<Void>.makeStream()
        let (stopped, stopSignal) = AsyncStream<Void>.makeStream()
        let (drained, drainSignal) = AsyncStream<Void>.makeStream()
        var release: CheckedContinuation<Void, Never>?
        var firstStops = 0
        var secondStops = 0
        var firstCallback: (@Sendable (String?) -> Void)?
        let consumer = Task {
            let first = localToolTextStream(prompt: "first") {
                LocalLLMStreamDriver(setUpdate: { firstCallback = $0 }, respond: { _ in
                    await withCheckedContinuation {
                        release = $0
                        start.finish()
                    }
                    firstCallback?("late")
                    drainSignal.finish()
                }, stop: {
                    firstStops += 1
                    stopSignal.finish()
                })
            }
            for try await _ in first { Issue.record("Unexpected cancelled output") }
        }
        for await _ in started {}
        consumer.cancel()
        let watchdog = Task {
            try await Task.sleep(for: .seconds(2))
            Issue.record("Canvas did not stop the cancelled producer")
            stopSignal.finish()
        }
        for await _ in stopped {}
        watchdog.cancel()
        defer { release?.resume() }
        var secondCallback: (@Sendable (String?) -> Void)?
        let second = localToolTextStream(prompt: "second") {
            LocalLLMStreamDriver(setUpdate: { secondCallback = $0 }, respond: { prompt in
                secondCallback?(prompt + " <b/> שלום<|im_")
                secondCallback?("end|>discard")
                secondCallback?("ignored")
            }, stop: { secondStops += 1 })
        }
        var output = ""
        for try await chunk in second { output += chunk }
        release?.resume()
        release = nil
        for await _ in drained {}
        _ = await consumer.result
        #expect(output == "second <b/> שלום")
        #expect(firstStops == 1)
        #expect(secondStops == 1)
    }

    @Test func canvasPreservesLiteralPartialMarkerAtEOF() async throws {
        var callback: (@Sendable (String?) -> Void)?
        let stream = localToolTextStream(prompt: "literal") {
            LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
                callback?("literal im_end <|im_")
            }, stop: { Issue.record("Stopped on literal text") })
        }
        var output = ""
        for try await chunk in stream { output += chunk }
        #expect(output == "literal im_end <|im_")
    }

    @Test func localToolsPreserveMarkupAndSuppressEveryChatMLBoundarySplit() async throws {
        for marker in ["<|im_end|>", "<|im_start|>"] {
            for offset in 0...marker.count {
                var callback: (@Sendable (String?) -> Void)?
                var stops = 0
                let stream = localToolTextStream(prompt: "translate") {
                    LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
                        callback?("שלום <br/> " + String(marker.prefix(offset)))
                        callback?(String(marker.dropFirst(offset)) + "discard")
                    }, stop: { stops += 1 })
                }
                var text = ""
                for try await part in stream { text += part }
                #expect(text == "שלום <br/> ")
                #expect(stops == 1)
            }
        }
    }
}
