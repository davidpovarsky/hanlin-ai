#if canImport(SwiftUI)
import SwiftUI
import Observation

/// Host-provided images; there is no network fetch, fake gesture or sample data
/// inside the SDK. The host chooses when an image result becomes available.
public struct HanlinResponsePhoto: Identifiable {
    public let id: String
    public let image: Image
    public let title: String
    public let subtitle: String
    public init(id: String, image: Image, title: String, subtitle: String = "") {
        self.id = id; self.image = image; self.title = title; self.subtitle = subtitle
    }
}

/// Owned by a message, not an ephemeral LazyVStack row.
@Observable public final class HanlinPhotoCarouselPresentation {
    public var selectedID: String?
    public private(set) var revealID: Int?
    public private(set) var began = Date()
    public private(set) var settled = true

    public init() {}

    @discardableResult
    public func begin(revealID: Int, firstID: String?, animated: Bool, now: Date = .now) -> Bool {
        guard self.revealID != revealID else {
            settled = true
            return false
        }
        self.revealID = revealID
        selectedID = firstID
        began = now
        settled = !animated
        return animated
    }

    public func settle(revealID: Int? = nil) {
        guard revealID == nil || self.revealID == revealID else { return }
        settled = true
    }
}

/// ML-231's staggered 40-point entrance and distance-based parallax with a
/// real native, view-aligned horizontal scroll view instead of scripted swipes.
public struct HanlinResponsePhotoCarousel: View {
    public let photos: [HanlinResponsePhoto]
    public let revealID: Int
    public let cardWidth: CGFloat
    public let cardHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scene
    @Environment(\.hanlinActivityBranchVisible) private var visible
    @State private var presentation: HanlinPhotoCarouselPresentation

    public init(photos: [HanlinResponsePhoto], revealID: Int = 0, cardWidth: CGFloat = 220, cardHeight: CGFloat = 280,
                presentation: HanlinPhotoCarouselPresentation? = nil) {
        self.photos = photos; self.revealID = revealID
        self.cardWidth = cardWidth; self.cardHeight = cardHeight
        _presentation = State(initialValue: presentation ?? .init())
    }

    private var animates: Bool { !reduceMotion && motion.isAnimated && scene == .active && visible }

    public var body: some View {
        @Bindable var presentation = presentation
        GeometryReader { viewport in
            let width = min(max(cardWidth, 90), max(90, viewport.size.width - 30))
            let center = viewport.size.width / 2
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        GeometryReader { geo in
                            let distance = geo.frame(in: .scrollView(axis: .horizontal)).midX - center
                            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: presentation.settled || !animates)) { context in
                                let elapsed = max(0, context.date.timeIntervalSince(presentation.began))
                                let p = presentation.settled || !animates ? 1 : ml231Segment(elapsed, 0.2 * Double(index), 0.2 * Double(index) + 0.5)
                                photo.image.resizable().scaledToFill()
                                    .frame(width: max(560, width + 340), height: cardHeight)
                                    .offset(x: reduceMotion || !motion.isAnimated ? 0 : min(max(-distance * 0.65, -170), 170))
                                    .frame(width: width, height: cardHeight)
                                    .clipped()
                                    .overlay(alignment: .bottomLeading) {
                                        LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(photo.title).font(.title2.bold())
                                            if !photo.subtitle.isEmpty {
                                                Label(photo.subtitle, systemImage: "mappin.circle.fill").font(.subheadline.weight(.medium))
                                            }
                                        }.foregroundStyle(.white).padding(18)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 26))
                                    .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
                                    .opacity(p).offset(y: (1 - p) * 40)
                            }
                        }
                        .frame(width: width, height: cardHeight)
                        .id(photo.id)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel([photo.title, photo.subtitle].filter { !$0.isEmpty }.joined(separator: ", "))
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 10)
            }
            .contentMargins(.horizontal, max(0, (viewport.size.width - width) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $presentation.selectedID)
            .scrollIndicators(.hidden)
        }
        .frame(height: cardHeight + 28)
        .task(id: revealID) {
            guard presentation.begin(revealID: revealID, firstID: photos.first?.id, animated: animates) else { return }
            let generation = revealID
            try? await Task.sleep(for: .seconds(0.5 + 0.2 * Double(max(0, photos.count - 1))))
            guard !Task.isCancelled else { return }
            presentation.settle(revealID: generation)
        }
        .onDisappear { presentation.settle(revealID: revealID) }
        .onChange(of: animates) { _, allowed in if !allowed { presentation.settle(revealID: revealID) } }
    }
}
#endif
