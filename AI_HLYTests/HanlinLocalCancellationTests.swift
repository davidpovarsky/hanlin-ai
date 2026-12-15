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
}
