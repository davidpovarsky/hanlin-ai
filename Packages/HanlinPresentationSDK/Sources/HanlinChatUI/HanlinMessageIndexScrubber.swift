#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinPresentationKit

public struct HanlinMessageIndexEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let preview: String
    public init(id: UUID, preview: String) { self.id = id; self.preview = preview }
}

/// Maps finger position to stable message identity rather than text or title.
public enum HanlinMessageIndex {
    public static func index(at fraction: Double, count: Int) -> Int? {
        guard count > 0, fraction.isFinite else { return nil }
        return Int((min(1,max(0,fraction))*Double(count-1)).rounded())
    }
}
#endif
