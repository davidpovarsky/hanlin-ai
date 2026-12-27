import Combine
import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

/// A host that saves SwiftData from a background actor posts `ModelContext.didSave`
/// off the main thread. The application save observer must deliver it on the main
/// actor instead of trapping on an isolation check.
@MainActor
@Suite("Application save observer")
struct HanlinApplicationSaveObserverTests {
    @MainActor private final class Count {
        var value = 0
        var onMain = true
    }

    @Test func aSavePostedOffTheMainThreadRunsOnTheMainActor() async throws {
        let count = Count()
        let observer = HanlinApplicationLifecycleState.observeModelSaves {
            count.value += 1
            count.onMain = count.onMain && Thread.isMainThread
        }
        let postedOffMain = await Task.detached { () -> Bool in
            // Thread.isMainThread is unavailable in async code; this asks the same question of the current thread.
            let offMain = pthread_main_np() == 0
            NotificationCenter.default.post(name: ModelContext.didSave, object: nil)
            return offMain
        }.value
        #expect(postedOffMain)
        for _ in 0..<200 where count.value == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(count.value == 1)
        #expect(count.onMain)
        observer.cancel()
    }
}

extension HanlinApplicationSaveObserverTests {
    @Test func saveDuringRuntimePreparationIsAlreadyObserved() async throws {
        let center = NotificationCenter()
        let state = HanlinApplicationLifecycleState()
        let count = Count()
        defer { state.saveObserver?.cancel() }
        await state.observeDuringPreparation(center: center, onSave: {
            count.value += 1
            count.onMain = count.onMain && Thread.isMainThread
        }) {
            #expect(state.saveObserver != nil)
            await Task.detached {
                center.post(name: ModelContext.didSave, object: nil)
            }.value
            for _ in 0..<200 where count.value == 0 {
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(count.value > 0 && count.onMain)
        }
    }
}
