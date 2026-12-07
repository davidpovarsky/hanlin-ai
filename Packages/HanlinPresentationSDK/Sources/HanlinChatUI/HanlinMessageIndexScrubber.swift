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

/// Compact native-glass navigation rail. The host owns scroll position and
/// its existing follow policy. No snapshotting or rebuilding transcript rows.
public struct HanlinMessageIndexScrubber: View {
    public let entries: [HanlinMessageIndexEntry]
    @Binding private var selectedID: UUID?
    public let hebrew: Bool
    public let onSelect: (UUID) -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var scrubbing = false
    @State private var tick = 0

    public init(entries: [HanlinMessageIndexEntry], selection: Binding<UUID?>,
                hebrew: Bool, onSelect: @escaping (UUID) -> Void) {
        self.entries = entries; _selectedID = selection; self.hebrew = hebrew; self.onSelect = onSelect
    }

    private var current: Int { entries.firstIndex(where: { $0.id == selectedID }) ?? max(0,entries.count-1) }
    private func select(_ index: Int) {
        guard entries.indices.contains(index) else { return }
        let id = entries[index].id
        if selectedID != id { selectedID = id; tick &+= 1 }
        onSelect(id)
    }

    public var body: some View {
        if !entries.isEmpty {
            HStack(spacing: 8) {
                VStack(alignment: .leading,spacing: 4) {
                    Text(hebrew ? "הודעה \(current+1) מתוך \(entries.count)" : "Message \(current+1) of \(entries.count)")
                        .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text(entries[current].preview)
                        .font(.caption).lineLimit(3).multilineTextAlignment(.leading)
                }
                .padding(10)
                .frame(width: 142,alignment: .leading)
                .background(.regularMaterial,in: RoundedRectangle(cornerRadius: 15))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                GeometryReader { geo in
                    let h = max(1,geo.size.height-28)
                    let denominator = CGFloat(max(1,entries.count-1))
                    ZStack {
                        Capsule().fill(reduceTransparency ? Color(uiColor: .secondarySystemBackground) : .clear)
                            .glassEffect(reduceTransparency ? .identity : .regular,in: Capsule())
                        ForEach(0..<min(14,entries.count),id: \.self) { i in
                            let n = min(14,entries.count)
                            let fraction = CGFloat(i)/CGFloat(max(1,n-1))
                            Capsule().fill(Color.secondary.opacity(0.34))
                                .frame(width: 9,height: 2)
                                .position(x: geo.size.width/2,y: 14+h*fraction)
                        }
                        Capsule().fill(HanlinMorphStyle.azure)
                            .frame(width: 18,height: 23)
                            .position(x: geo.size.width/2,y: 14+h*CGFloat(current)/denominator)
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .updating($scrubbing) { _,state,_ in state = true }
                        .onChanged { value in
                            if let index = HanlinMessageIndex.index(at: Double((value.location.y-14)/h),count: entries.count) {
                                if entries[index].id != selectedID { select(index) }
                            }
                        }
                        .onEnded { value in
                            if let index = HanlinMessageIndex.index(at: Double((value.location.y-14)/h),count: entries.count) { select(index) }
                        })
                }
                .frame(width: 32,height: min(280,max(104,CGFloat(entries.count)*23)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hebrew ? "ניווט בין הודעות" : "Message navigation")
                .accessibilityValue("\(current+1) / \(entries.count)")
                .accessibilityAdjustableAction { action in
                    switch action {
                    case .increment: select(min(entries.count-1,current+1))
                    case .decrement: select(max(0,current-1))
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("hanlin-message-index")
            }
            .sensoryFeedback(.selection,trigger: tick)
        }
    }
}
#endif
