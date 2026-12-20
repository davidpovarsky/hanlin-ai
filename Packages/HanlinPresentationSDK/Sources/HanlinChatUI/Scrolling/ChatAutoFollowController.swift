import Foundation
import Observation

public enum ChatAutoFollowMode: String, Hashable, Sendable {
    case following
    case pausedByUser
}

public struct ChatAutoFollowState: Equatable, Sendable {
    public var mode: ChatAutoFollowMode = .following
    public var isNearBottom = true
    public var isUserInteracting = false

    public init(mode: ChatAutoFollowMode = .following, isNearBottom: Bool = true,
                isUserInteracting: Bool = false) {
        self.mode = mode
        self.isNearBottom = isNearBottom
        self.isUserInteracting = isUserInteracting
    }
}

public struct ChatAutoFollowLayout: Equatable {
    public let contentHeight: Double
    public let viewportHeight: Double
    public let topInset: Double
    public let bottomInset: Double

    public init(contentHeight: Double, viewportHeight: Double, topInset: Double, bottomInset: Double) {
        self.contentHeight = contentHeight
        self.viewportHeight = viewportHeight
        self.topInset = topInset
        self.bottomInset = bottomInset
    }

    /// Insets are already measured by the scroll view. Composer clearance is
    /// part of contentHeight and must not be added a second time. Validate the
    /// arithmetic as well as its inputs: finite components can still overflow.
    public var validOffsetRange: ClosedRange<Double>? {
        guard contentHeight.isFinite, viewportHeight.isFinite,
              topInset.isFinite, bottomInset.isFinite,
              contentHeight >= 0, viewportHeight > 0 else { return nil }
        let minimum = -topInset
        let measuredMaximum = contentHeight - viewportHeight + bottomInset
        let maximum = max(minimum, measuredMaximum)
        let extent = contentHeight + topInset + bottomInset
        guard measuredMaximum.isFinite, maximum.isFinite, extent.isFinite,
              (maximum - minimum).isFinite else { return nil }
        return minimum...maximum
    }

    public var hasScrollableContent: Bool {
        guard let range = validOffsetRange else { return false }
        return range.upperBound - range.lowerBound > 1
    }

    public func isNearBottom(contentOffsetY: Double, tolerance: Double = 96) -> Bool? {
        guard let range = validOffsetRange, contentOffsetY.isFinite,
              tolerance.isFinite, tolerance >= 0 else { return nil }
        // Clamp elastic overscroll before subtracting to avoid overflow and to
        // keep pull-to-refresh/bottom bounce from producing a false position.
        let offset = min(range.upperBound, max(range.lowerBound, contentOffsetY))
        return range.upperBound - offset <= tolerance
    }
}

/// One sample owns both the layout and its offset. Keeping them together
/// prevents an older near-bottom Boolean from surviving a resize or reattach.
public struct ChatAutoFollowPosition: Equatable {
    public let layout: ChatAutoFollowLayout
    public let contentOffsetY: Double

    public init(layout: ChatAutoFollowLayout, contentOffsetY: Double) {
        self.layout = layout
        self.contentOffsetY = contentOffsetY
    }

    public var isNearBottom: Bool? {
        layout.isNearBottom(contentOffsetY: contentOffsetY)
    }
}

@MainActor
@Observable
public final class ChatAutoFollowController {
    public private(set) var state = ChatAutoFollowState()
    @ObservationIgnored private let onTrace: HanlinPresentationTraceHandler?
    private let waitBeforeScroll: @MainActor () async throws -> Void
    @ObservationIgnored public private(set) var latestLayout: ChatAutoFollowLayout?
    @ObservationIgnored private var layoutTraceCount = 0
    @ObservationIgnored private var pendingScroll: Task<Void, Never>?
    @ObservationIgnored private var pendingID: UUID?
    @ObservationIgnored private var pendingAnimated = false
    @ObservationIgnored private var pendingForced = false
    @ObservationIgnored private var pendingAction: (@MainActor (Bool) -> Void)?
    @ObservationIgnored private var requested = 0
    @ObservationIgnored private var performed = 0
    @ObservationIgnored private var coalesced = 0

    public init(waitBeforeScroll: @escaping @MainActor () async throws -> Void = {
        try await Task.sleep(for: .milliseconds(80))
    }, onTrace: HanlinPresentationTraceHandler? = nil) {
        self.waitBeforeScroll = waitBeforeScroll
        self.onTrace = onTrace
    }

    public var mode: ChatAutoFollowMode { state.mode }

    /// Unknown, detached and fitting transcripts have no available "jump".
    /// Hosts can bind directly to this observable owner rather than retaining
    /// a snapshot of a separate SwiftUI State value in an external composer.
    public var showsScrollToBottomButton: Bool { !state.isNearBottom }

    public func updatePosition(_ position: ChatAutoFollowPosition) {
        guard let isNearBottom = position.isNearBottom else {
            invalidateLayout()
            return
        }
        updateLayout(position.layout)
        updateNearBottom(isNearBottom)
    }

    public func beginRun() {
        cancelPendingScroll()
        layoutTraceCount = 0
        state.mode = .following
        state.isUserInteracting = false
        trace("autoFollowEnabled")
    }

    public func updateLayout(_ layout: ChatAutoFollowLayout) {
        guard layout.validOffsetRange != nil else {
            invalidateLayout()
            return
        }
        guard latestLayout != layout else { return }
        latestLayout = layout
        if !layout.hasScrollableContent { updateNearBottom(true) }
        if layoutTraceCount < 64 {
            layoutTraceCount += 1
            trace("autoFollowLayoutObserved", fields: [
                "contentHeight": layout.contentHeight, "viewportHeight": layout.viewportHeight,
                "topInset": layout.topInset, "bottomInset": layout.bottomInset,
                "hasScrollableContent": layout.hasScrollableContent
            ])
        }
    }

    /// A previous window or conversation's viewport is not evidence that a
    /// newly attached transcript can be repositioned. Wait for a fresh measure.
    public func invalidateLayout() {
        cancelPendingScroll()
        latestLayout = nil
        updateNearBottom(true)
    }

    public func updateNearBottom(_ isNearBottom: Bool) {
        // A nested @Observable value mutation invalidates its readers even when
        // the Boolean is unchanged. Geometry can emit hundreds of intermediate
        // samples while a lazy transcript settles; only visibility transitions
        // should ask its host and external composer to render again.
        guard state.isNearBottom != isNearBottom else { return }
        state.isNearBottom = isNearBottom
    }

    public func userInteractionBegan() {
        cancelPendingScroll()
        state.isUserInteracting = true
    }

    public func userInteractionEnded() {
        guard state.isUserInteracting else { return }
        state.isUserInteracting = false
        if state.isNearBottom {
            resumeFollowing(reason: "manualBottom")
        } else if state.mode != .pausedByUser {
            state.mode = .pausedByUser
            trace("autoFollowPausedByUser")
        }
    }

    /// Opening or closing a branch is an explicit request to read at the
    /// tapped header. Invalidate even a queued forced jump before its first
    /// height change. Only a new gesture, jump or turn can resume following.
    public func activityDisclosureWillToggle() {
        pauseFollowing(reason: "activityDisclosure")
    }

    /// Load just the missing page, never the stale fetched copy of an
    /// already mounted row. The current suffix owns streaming and edits.
    public static func prependingHistory<Row>(_ history: [Row], loaded: Int, through requested: Int,
                                              to current: [Row], id: (Row) -> UUID,
                                              admitting: (Row) -> Bool = { _ in true }) -> [Row] {
        let end = history.count - min(max(0, loaded), history.count)
        let start = history.count - min(max(0, requested), history.count)
        guard start < end else { return current }
        var mounted = Set(current.map(id))
        return history[start..<end].filter { admitting($0) && mounted.insert(id($0)).inserted } + current
    }

    public func pauseFollowing(reason: String) {
        cancelPendingScroll()
        state.mode = .pausedByUser
        state.isUserInteracting = false
        trace("autoFollowPausedByUser", fields: ["reason": reason])
    }

    public func resumeFollowing(reason: String = "bottomButton") {
        let wasPaused = state.mode == .pausedByUser
        state.mode = .following
        state.isUserInteracting = false
        if wasPaused { trace("autoFollowResumed", fields: ["reason": reason]) }
    }

    public func shouldRequestScrollForVisualUpdate() -> Bool {
        guard state.mode == .following, !state.isUserInteracting else { return false }
        return true
    }

    /// A fixed coalescing window, not a trailing debounce. Continuous streaming
    /// cannot postpone scrolling indefinitely by restarting the timer.
    @discardableResult
    public func scheduleScroll(animated: Bool, force: Bool = false,
                        action: @escaping @MainActor (Bool) -> Void) -> Task<Void, Never>? {
        // A forced resume can override a user pause, but cannot create an
        // offset range in a transcript that already fits inside its viewport.
        guard latestLayout?.hasScrollableContent == true,
              force || shouldRequestScrollForVisualUpdate() else { return nil }
        requested += 1
        pendingAnimated = pendingAnimated || animated
        pendingForced = pendingForced || force
        pendingAction = action
        guard pendingScroll == nil else { coalesced += 1; return pendingScroll }
        let id = UUID()
        pendingID = id
        pendingScroll = Task { [weak self, waitBeforeScroll] in
            do { try await waitBeforeScroll() } catch {
                if self?.pendingID == id { self?.clearPendingScroll() }
                return
            }
            guard let self, !Task.isCancelled, self.pendingID == id else { return }
            let animated = self.pendingAnimated, force = self.pendingForced, action = self.pendingAction
            self.clearPendingScroll()
            // Completion/collapse can make a formerly long transcript fit
            // while the coalescing window is waiting. Use the latest geometry.
            guard self.latestLayout?.hasScrollableContent == true,
                  force || self.shouldRequestScrollForVisualUpdate() else { return }
            self.performed += 1
            self.trace("autoFollowScrollPerformed", fields: ["requested": self.requested,
                "performed": self.performed, "coalesced": self.coalesced, "forced": force])
            action?(animated)
        }
        return pendingScroll
    }

    public func cancelPendingScroll() {
        pendingScroll?.cancel()
        clearPendingScroll()
    }

    private func clearPendingScroll() {
        pendingScroll = nil
        pendingID = nil
        pendingAnimated = false
        pendingForced = false
        pendingAction = nil
    }

    public func runEnded() {
        // Response finalization can relayout the transcript during a touch.
        // The scroll view's idle transition owns the end of that interaction.
        if state.isUserInteracting { cancelPendingScroll() }
    }

    private func trace(_ event: String, fields: [String: Any] = [:]) {
        var metadata = fields
        metadata["autoFollowMode"] = state.mode.rawValue
        metadata["isNearBottom"] = state.isNearBottom
        onTrace?(event, metadata)
    }
}
