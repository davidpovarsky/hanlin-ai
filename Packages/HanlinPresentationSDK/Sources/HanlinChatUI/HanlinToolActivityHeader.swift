import HanlinLocalization
#if canImport(SwiftUI)
import SwiftUI
import HanlinPresentationKit
/// V17's live surface and compact result share one call identity. Only trusted
/// execution families select motion, and source counts contain observed URLs.
public struct HanlinToolActivityHeader: View {
    public enum Family: String, Sendable {
        case generic, webSearch, fileOperation, codeExecution, command, sourceSearch, imageGeneration, map
        case calendarSearch, calendarRead, calendarCreate, calendarUpdate, calendarDelete, calendarComplete, calendarAccess
        case memorySave, memoryRecall, memoryUpdate

        var isDomainActivity: Bool {
            switch self {
            case .calendarSearch, .calendarRead, .calendarCreate, .calendarUpdate, .calendarDelete, .calendarComplete, .calendarAccess,
                 .memorySave, .memoryRecall, .memoryUpdate: true
            default: false
            }
        }
    }
    private let title: String
    private let status: String
    private let symbol: String
    private let family: Family
    private let active: Bool
    private let shimmerActive: Bool
    private let expanded: Bool
    private let isFailure: Bool
    private let isCancelled: Bool
    private let sources: [HanlinSourceReference]
    private let completedAt: Date?
    private let presentationIconKey: String?
    private let icons: HanlinToolIconSet?

    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible
    @Environment(\.layoutDirection) private var direction
    @ScaledMetric(relativeTo: .footnote) private var liveFontSize: CGFloat = 14
    @State private var liveSurfaceMounted: Bool
    @State private var liveOpacity: Double
    @State private var startedAt: Date
    @State private var stoppedAt: Date?
    @State private var isPresented = false
    @State private var animatesTransition = false
    @State private var transitionGeneration: UInt = 0

    @Environment(\.hanlinChatAppearance) private var appearance
    private var blue: Color { appearance.toolAccent ?? Color(red: 0.28, green: 0.49, blue: 0.80) }

    public init(title: String, status: String, symbol: String, family: Family = .generic,
                isActive: Bool, showsShimmer: Bool? = nil, isExpanded: Bool = false, isFailure: Bool = false,
                isCancelled: Bool = false,
                startedAt: Date? = nil, completedAt: Date? = nil,
                sources: [HanlinSourceReference] = [], icons: HanlinToolIconSet? = nil,
                presentationIconKey: String? = nil) {
        self.title = title; self.status = status; self.symbol = symbol
        self.family = family; self.active = isActive; self.expanded = isExpanded
        self.shimmerActive = showsShimmer ?? isActive
        self.isFailure = isFailure; self.isCancelled = isCancelled
        self.sources = sources; self.completedAt = completedAt
        self.presentationIconKey = presentationIconKey
        self.icons = icons
        let hasSurface = isActive && Self.supportsLiveSurface(family)
        _liveSurfaceMounted = State(initialValue: hasSurface)
        _liveOpacity = State(initialValue: hasSurface ? 1 : 0)
        _startedAt = State(initialValue: startedAt ?? Date())
    }

    private static func supportsLiveSurface(_ family: Family) -> Bool {
        switch family {
        case .codeExecution, .command, .map,
             .calendarSearch, .calendarRead, .calendarCreate, .calendarUpdate, .calendarDelete, .calendarComplete, .calendarAccess,
             .memorySave, .memoryRecall, .memoryUpdate: true
        // A file percentage, flight path or price requires structured Host
        // progress. Never substitute a demo timer or invent those semantics.
        default: false
        }
    }

    private var showsLiveSurface: Bool { active && Self.supportsLiveSurface(family) }
    private var allowsMotion: Bool {
        isPresented && branchIsVisible && motion.isAnimated
            && !reduceMotion && !voiceOver && scenePhase == .active
    }
    private var animates: Bool { active && allowsMotion }

    public var body: some View {
        HanlinToolActivityCrossfade(progress: liveOpacity,
            usesAnimatedProgress: allowsMotion && animatesTransition,
            showsLiveSurface: showsLiveSurface, liveSurfaceMounted: liveSurfaceMounted,
            compactTitle: compactTitle, liveSurface: liveSurface)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            isPresented = true
            settle()
        }
        .onDisappear {
            isPresented = false
            settle()
        }
        .onChange(of: showsLiveSurface) { _, _ in transition() }
        .onChange(of: allowsMotion) { _, allowed in
            if !allowed { settle() }
        }
        .onChange(of: motion) { _, _ in settle() }
        .onChange(of: animates) { _, running in
            if running { stoppedAt = nil }
            else if stoppedAt == nil { stoppedAt = completedAt ?? Date() }
        }
    }

    private func settle() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            transitionGeneration &+= 1
            animatesTransition = false
            liveSurfaceMounted = showsLiveSurface
            liveOpacity = showsLiveSurface ? 1 : 0
            if animates { stoppedAt = nil }
            else if stoppedAt == nil { stoppedAt = completedAt ?? Date() }
        }
    }

    private func transition() {
        guard allowsMotion, motion.resultDuration > 0 else { settle(); return }
        let presentsLiveSurface = showsLiveSurface
        guard presentsLiveSurface || liveSurfaceMounted else { settle(); return }
        transitionGeneration &+= 1
        let generation = transitionGeneration
        animatesTransition = true
        if presentsLiveSurface {
            liveSurfaceMounted = true
            stoppedAt = nil
        } else {
            // Freeze the existing activity clock while its actual result fades
            // in. The native completion owns unmounting; there is no sleep timer.
            stoppedAt = completedAt ?? Date()
        }
        withAnimation(motion.resultAnimation, completionCriteria: .removed) {
            liveOpacity = presentsLiveSurface ? 1 : 0
        } completion: {
            // Reversal, policy changes and disappearance retire this completion.
            guard transitionGeneration == generation else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                animatesTransition = false
                liveSurfaceMounted = presentsLiveSurface
                liveOpacity = presentsLiveSurface ? 1 : 0
            }
        }
    }

    private var compactTitle: some View {
        HStack(spacing: 8) {
            toolIcon(width: 20)
            HanlinActivityTitle(title, font: appearance.headlineFont ?? HanlinTypography.subheadline,
                baseColor: Color.primary.opacity(0.71),
                isActive: active && shimmerActive && !Self.supportsLiveSurface(family),
                revealsOnCompletion: false)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            HanlinActivityDisclosureArrow(isExpanded: expanded)
            Spacer(minLength: 2)
            if !sources.isEmpty {
                sourceIcons(compact: true)
                sourceCount
            }
            if !status.isEmpty {
                if isFailure {
                    Image(systemName: "exclamationmark.circle")
                        .font(HanlinTypography.footnote.weight(.medium))
                        .foregroundStyle(Color(red: 0.69, green: 0.40, blue: 0.26))
                        .accessibilityHidden(true)
                } else if isCancelled {
                    Image(systemName: "minus.circle")
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(Color.secondary.opacity(0.70))
                        .accessibilityHidden(true)
                }
                Text(status).font(appearance.metadataFont ?? HanlinTypography.caption.weight(.medium))
                    .foregroundStyle(isFailure
                        ? Color(red: 0.60, green: 0.39, blue: 0.31) : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: 41)
    }

    private func toolIcon(width: CGFloat) -> some View {
        HanlinToolIdentityIcon(key: presentationIconKey ?? HanlinToolIdentityKey.tool(symbol),
                               symbol: symbol, icons: icons, size: width)
            .frame(width: width, height: 22)
            .accessibilityHidden(true)
    }

    private var liveSurface: some View {
        HStack(spacing: 8) {
            toolIcon(width: 19)
            HanlinActivityTitle(title,
                font: appearance.headlineFont ?? HanlinTypography.fixed(size: liveFontSize, weight: .medium),
                baseColor: Color(red: 0.25, green: 0.37, blue: 0.54),
                isActive: active && shimmerActive, startedAt: startedAt, stoppedAt: stoppedAt,
                revealsOnCompletion: false)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            HanlinActivityDisclosureArrow(isExpanded: expanded)
            Spacer(minLength: 3)
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !animates)) { context in
                let seconds = max(0, (stoppedAt ?? context.date).timeIntervalSince(startedAt))
                if family == .webSearch || family == .sourceSearch {
                    webScanner(seconds: seconds)
                        .frame(minWidth: 32, idealWidth: 168, maxWidth: 168)
                } else if family.isDomainActivity {
                    HanlinToolDomainActivityGlyph(family: family, seconds: seconds, color: blue)
                        .frame(width: 76, height: 34)
                } else {
                    networkPulse(seconds: seconds)
                        .frame(width: 68, height: 27)
                }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .frame(minHeight: 47)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(appearance.toolSurface ?? Color(red: 0.952, green: 0.971, blue: 0.990)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .stroke(blue.opacity(0.12), lineWidth: 0.8))
        .accessibilityElement(children: .combine)
    }

    private var sourceCount: some View {
        Text("\(sources.count)", bundle: HanlinLocalization.bundle)
            .font(appearance.metadataFont ?? HanlinTypography.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(active ? blue : .secondary)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)
            .contentTransition(motion.numericCounts ? .numericText(value: Double(sources.count)) : .opacity)
            .animation(motion.updateAnimation, value: sources.count)
            .accessibilityLabel(Text("Sources: \(sources.count)", bundle: HanlinLocalization.bundle))
    }

    private func sourceIcons(compact: Bool) -> some View {
        // A small bounded stack preserves the screenshot's overlapping icons
        // without mounting another ScrollView inside an animated disclosure.
        // The adjacent real count and the details retain the complete list.
        HStack(spacing: -7) {
            ForEach(compact ? Array(sources.prefix(8)) : Array(sources.suffix(6))) { source in
                HanlinSourceIcon(url: source.iconURL)
                .frame(width: 17, height: 17)
                .padding(3)
                .background(.white, in: Circle())
                .overlay(Circle().stroke(.white, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.10), radius: 1.5, y: 1)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 2)
        .frame(minWidth: 0, idealWidth: min(CGFloat(sources.count) * 16 + 11, compact ? 146 : 120),
            maxWidth: compact ? 146 : 120, alignment: .leading)
        .frame(height: 29)
        .clipped()
    }

    private func webScanner(seconds: Double) -> some View {
        HStack(spacing: 5) {
            sourceIcons(compact: false)
            sourceCount
        }
        .padding(.horizontal, 5)
        .frame(height: 31)
        .background {
            GeometryReader { geometry in
                let cycle = seconds.truncatingRemainder(dividingBy: 2.6) / 2.6
                let progress = direction == .rightToLeft ? 1 - cycle : cycle
                let width = geometry.size.width.isFinite ? max(0, geometry.size.width) : 0
                let height = geometry.size.height.isFinite ? max(0, geometry.size.height) : 0
                LinearGradient(colors: [.clear, blue.opacity(0.10), .clear],
                    startPoint: .leading, endPoint: .trailing)
                    .frame(width: 44, height: height)
                    .offset(x: CGFloat(progress) * (width + 44) - 44)
            }
        }
        .clipShape(Capsule())
    }

    private func networkPulse(seconds: Double) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { index in
                let wave = 0.4 + 0.6 * abs(sin(seconds * 2.7 + Double(index) * 0.75))
                Capsule().fill(blue.opacity(0.20 + wave * 0.6))
                    .frame(width: 5, height: CGFloat(6 + wave * 12))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Preserve the original two surfaces in one stable native interpolation. The
/// lifecycle gate is nonanimatable, so even an already-targeted fade settles in
/// the next committed frame without replacing the call's content identity.
private nonisolated struct HanlinToolActivityCrossfade<CompactTitle: View, LiveSurface: View>: View, Animatable {
    var progress: Double
    let usesAnimatedProgress: Bool
    let showsLiveSurface: Bool
    let liveSurfaceMounted: Bool
    let compactTitle: CompactTitle
    let liveSurface: LiveSurface

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let fraction = usesAnimatedProgress ? min(1, max(0, progress)) : (showsLiveSurface ? 1.0 : 0.0)
        ZStack(alignment: .leading) {
            compactTitle
                .opacity(1 - fraction)
                .accessibilityHidden(liveSurfaceMounted && showsLiveSurface)
            if liveSurfaceMounted {
                liveSurface
                    .opacity(fraction)
                    .accessibilityHidden(!showsLiveSurface)
            }
        }
    }
}

/// Compact, adaptive source controls shared by the original activity renderer.
/// A native grid wraps domains; links and menus retain exact returned URLs.
public struct HanlinSearchSourceDomains: View {
    public let sources: [HanlinSourceReference]
    @State private var availableWidth: CGFloat = 0
    @State private var showsAll = false
    @ScaledMetric(relativeTo: .caption) private var chipWidth: CGFloat = 140

    public init(sources: [HanlinSourceReference]) { self.sources = sources }

    public var body: some View {
        let groups = HanlinSourceDomainGroup.make(from: sources)
        let columns = max(1, Int((max(availableWidth, chipWidth) + 6) / (chipWidth + 6)))
        let capacity = max(2, columns * 2)
        let visibleCount = showsAll || groups.count <= capacity ? groups.count : capacity - 1
        let hiddenCount = groups.count - visibleCount
        if !groups.isEmpty {
            LazyVGrid(columns: [.init(.adaptive(minimum: availableWidth > 0 ? min(availableWidth, chipWidth) : chipWidth),
                                    spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(groups.prefix(visibleCount)) { group in
                    domainControl(group)
                }
                if hiddenCount > 0 {
                    Button { showsAll = true } label: {
                        HStack(spacing: 4) {
                            Text(hiddenCount, format: .number)
                            Text("More", bundle: HanlinLocalization.bundle)
                        }
                        .font(HanlinTypography.caption)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-search-more-domains")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { availableWidth = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-search-source-domains")
        }
    }

    @ViewBuilder
    private func domainControl(_ group: HanlinSourceDomainGroup) -> some View {
        if group.sources.count == 1, let source = group.sources.first, let url = source.url {
            Link(destination: url) { domainLabel(group) }
                .buttonStyle(.plain)
                .accessibilityLabel(source.title + ", " + (source.displayAddress ?? group.id))
        } else {
            Menu {
                ForEach(group.sources) { source in
                    if let url = source.url {
                        Link(destination: url) {
                            Text(source.title)
                            if let address = source.displayAddress { Text(verbatim: address) }
                        }
                        .accessibilityLabel(Text(verbatim: source.title))
                        .accessibilityValue(Text(verbatim: source.displayAddress ?? group.id))
                    }
                }
            } label: { domainLabel(group) }
                .buttonStyle(.plain)
                .accessibilityLabel(group.id)
                .accessibilityValue(Text("Sources: \(group.sources.count)", bundle: HanlinLocalization.bundle))
        }
    }

    private func domainLabel(_ group: HanlinSourceDomainGroup) -> some View {
        HStack(spacing: 5) {
            HanlinSourceIcon(url: group.sources.first?.iconURL)
            Text(group.id)
                .font(HanlinTypography.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.10), in: Capsule())
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
#endif
