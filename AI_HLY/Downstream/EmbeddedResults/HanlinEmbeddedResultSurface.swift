import Foundation
import HanlinLocalization
import Observation
import SwiftUI

/// Surface view managing the presentation and lifecycle of an embedded result session.
public struct HanlinEmbeddedResultSurface: View {
    private let suppliedSession: (any HanlinEmbeddedResultSession)?
    private let ownsSuppliedSession: Bool
    private let resolver: (@MainActor () -> (any HanlinEmbeddedResultSession)?)?
    @State private var lifetime = HanlinEmbeddedResultLifetime()

    public init(session: any HanlinEmbeddedResultSession) {
        suppliedSession = session; ownsSuppliedSession = true; resolver = nil
    }

    /// The enclosing transcript lifetime owns the compact renderer. The expanded
    /// surface gets a separate lifecycle; one UIViewController is never mounted
    /// in both compact and expanded presentations.
    init(session: any HanlinEmbeddedResultSession, ownsSession: Bool) {
        suppliedSession = session; ownsSuppliedSession = ownsSession; resolver = nil
    }

    init(resolve: @escaping @MainActor () -> (any HanlinEmbeddedResultSession)?) {
        suppliedSession = nil; ownsSuppliedSession = false; resolver = resolve
    }

    public var body: some View {
        Group {
            if let session = suppliedSession ?? lifetime.session {
                session.rootView
            } else {
                HanlinEmbeddedResultStatusView(isLoading: !lifetime.didResolve)
            }
        }
        .task {
            guard !Task.isCancelled, let resolver else { return }
            lifetime.open(resolve: resolver)
        }
        .onDisappear {
            lifetime.close()
            if ownsSuppliedSession { suppliedSession?.tearDown() }
        }
    }

}

struct HanlinEmbeddedResultStatusView: View {
    let isLoading: Bool
    var body: some View {
        if isLoading {
            ProgressView(embeddedText("loading"))
        } else {
            ContentUnavailableView(embeddedText("unavailable"), systemImage: "rectangle.slash",
                description: Text(embeddedText("unavailableDescription")))
        }
    }

    private func embeddedText(_ key: String) -> String {
        String(localized: String.LocalizationValue("embeddedResult." + key),
            table: "EmbeddedResultLifecycle", bundle: HanlinLocalization.bundle)
    }
}

/// Per-view ownership of the existing resolver's result, not another renderer or
/// session registry. SwiftUI body/probe evaluation never calls open().
@MainActor
@Observable
final class HanlinEmbeddedResultLifetime {
    private(set) var session: (any HanlinEmbeddedResultSession)?
    private(set) var didResolve = false
    private(set) var isActive = false
    @ObservationIgnored private var generation: UUID?
    var hasResolvedCurrentLifetime: Bool { generation != nil && didResolve }

    func open(resolve: @MainActor () -> (any HanlinEmbeddedResultSession)?) {
        guard generation == nil else { return }
        let attempt = UUID(); generation = attempt
        let candidate = resolve()
        // Native initialization can call back into its host synchronously. A
        // retired generation must release even a just-created renderer.
        guard generation == attempt else { candidate?.tearDown(); return }
        session = candidate; didResolve = true; isActive = candidate != nil
    }

    func close(keepingPresentation: Bool = false) {
        generation = nil; isActive = false
        let original = session
        // A full-screen cover can hide its presenter without removing it from
        // SwiftUI. Retain that structural branch while retiring the real VM;
        // appearance creates a fresh session instead of reusing the closed one.
        if !keepingPresentation { session = nil; didResolve = false }
        original?.tearDown()
    }
}
