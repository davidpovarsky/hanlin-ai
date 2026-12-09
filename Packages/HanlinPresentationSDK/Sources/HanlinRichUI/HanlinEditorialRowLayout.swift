#if canImport(SwiftUI)
import SwiftUI

/// Equal-width editorial rows with natural height and no nested scroll view.
/// Wrap when the host cannot give each item a useful readable width.
struct HanlinEditorialRowLayout: Layout {
    var spacing: CGFloat
    var minimumCellWidth: CGFloat
    var imageTextPair: Bool
    private func widths(_ width: CGFloat, count: Int) -> [CGFloat]? {
        guard count > 0 else { return [] }
        let available = max(0, width - spacing * CGFloat(count - 1))
        guard available >= minimumCellWidth * CGFloat(count) else { return nil }
        if imageTextPair && count == 2 { return [available * 0.27, available * 0.73] }
        return Array(repeating: available / CGFloat(count), count: count)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? 640
        if let widths = widths(width, count: subviews.count) {
            let heights = zip(subviews, widths).map { $0.0.sizeThatFits(.init(width: $0.1, height: nil)).height }
            return .init(width: width, height: heights.max() ?? 0)
        }
        let height = subviews.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(.init(width: width, height: nil)).height }
        return .init(width: width, height: height + spacing * CGFloat(max(0, subviews.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if let widths = widths(bounds.width, count: subviews.count) {
            var x = bounds.minX
            for (child, width) in zip(subviews, widths) {
                child.place(at: .init(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: .init(width: width, height: nil))
                x += width + spacing
            }
        } else {
            var y = bounds.minY
            for child in subviews {
                let size = child.sizeThatFits(.init(width: bounds.width, height: nil))
                child.place(at: .init(x: bounds.minX, y: y), anchor: .topLeading,
                    proposal: .init(width: bounds.width, height: nil))
                y += size.height + spacing
            }
        }
    }
}
#endif
