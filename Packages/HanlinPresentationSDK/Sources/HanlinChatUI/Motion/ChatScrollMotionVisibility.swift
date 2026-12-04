#if canImport(SwiftUI)
import SwiftUI

/// Apply only to content inside a SwiftUI ScrollView. Visibility comes from the
/// owning scroll viewport, not from appearance (lazy containers can retain rows).
/// The original activity gate remains authoritative for collapsed ancestors.
private struct HanlinScrollMotionVisibility: ViewModifier {
    @State private var isVisible = false
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible

    func body(content: Content) -> some View {
        content
            .environment(\.hanlinActivityBranchVisible, branchIsVisible && isVisible)
            // Any visible portion is sufficient, including responses taller
            // than the viewport. A fractional threshold can disable long rows.
            .onScrollVisibilityChange(threshold: 0) { visible in
                isVisible = visible
            }
            .onDisappear { isVisible = false }
    }
}

public extension View {
    /// Suspends the original shared activity effects when this scroll content
    /// leaves its viewport. Call on an existing row, never on the ScrollView
    /// itself or standalone content. Does not replace the scroll owner, renderer,
    /// motion clock, scene/accessibility gates, or conversation state.
    func hanlinMotionInScrollViewport() -> some View {
        modifier(HanlinScrollMotionVisibility())
    }
}
#endif
