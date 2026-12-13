import Foundation
import Observation

/// Shared transient feedback for one message. The host retains clipboard
/// authority and calls recordCopy only after its actual copy action succeeds.
/// No SwiftUI, UIKit, storage, provider, or application dependency is required.
@MainActor
@Observable
public final class HanlinMessageCopyFeedback {
    public private(set) var isCopied = false
    public private(set) var feedbackPulse = false

    @ObservationIgnored private let resetDelay: Duration
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var resetTask: Task<Void, Never>?

    public nonisolated init(resetDelay: Duration = .milliseconds(1400)) {
        self.resetDelay = max(.zero, resetDelay)
    }

    deinit {
        resetTask?.cancel()
    }

    /// Each successful copy produces a fresh pulse and owns its own deadline.
    /// Cancellation and identity prevent an earlier deadline clearing a later tap.
    public func recordCopy() {
        resetTask?.cancel()
        let ticket = UUID()
        generation = ticket
        isCopied = true
        feedbackPulse.toggle()
        let delay = resetDelay
        resetTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard let self, self.generation == ticket else { return }
            self.isCopied = false
            self.resetTask = nil
        }
    }

    /// For hosts that explicitly revoke a message lifetime.
    public func reset() {
        resetTask?.cancel()
        resetTask = nil
        generation = UUID()
        isCopied = false
    }
}
