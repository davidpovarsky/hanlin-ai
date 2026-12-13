import HanlinLocalization
#if canImport(SwiftUI)
import SwiftUI
import HanlinPresentationKit

/// One original Host request, in the same V17 surface as its actions. Neither
/// disclosure nor dismissal grants permission or synthesizes execution success.
public struct HanlinInlineToolApproval: View {
    public let requestID: String
    public let toolName: String
    public let reviewText: String
    public let remembersDecision: Bool
    public let displayTitle: String?
    public let systemImage: String
    public let scopeSummary: String?
    public let requiresDetailedReview: Bool
    private let answer: (Bool) -> Void
    @State private var detailsExpanded = false
    @State private var detailsReviewed = false
    @State private var decisionSubmitted = false
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .footnote) private var titleSize: CGFloat = 14

    @Environment(\.hanlinChatAppearance) private var appearance
    private var blue: Color { appearance.toolAccent ?? Color(red: 0.28, green: 0.49, blue: 0.80) }
    private var ink: Color {
        appearance.toolInk ?? (colorScheme == .dark
            ? Color(red: 0.66, green: 0.79, blue: 0.98)
            : Color(red: 0.27, green: 0.43, blue: 0.65))
    }
    private var surfaceFill: Color {
        appearance.toolSurface ?? (colorScheme == .dark
            ? Color(red: 0.11, green: 0.15, blue: 0.21)
            : Color(red: 0.952, green: 0.971, blue: 0.990))
    }
    private var allowButtonFill: Color {
        colorScheme == .dark
            ? Color(red: 0.18, green: 0.25, blue: 0.35)
            : Color.white.opacity(0.82)
    }

    public init(requestID: String, toolName: String, reviewText: String, remembersDecision: Bool = false,
                displayTitle: String? = nil, systemImage: String = "hand.raised",
                scopeSummary: String? = nil, requiresDetailedReview: Bool = true,
                answer: @escaping (Bool) -> Void) {
        self.requestID = requestID; self.toolName = toolName
        self.reviewText = reviewText; self.answer = answer
        self.remembersDecision = remembersDecision
        self.displayTitle = displayTitle; self.systemImage = systemImage
        self.scopeSummary = scopeSummary; self.requiresDetailedReview = requiresDetailedReview
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Button {
                    detailsExpanded.toggle()
                    if detailsExpanded { detailsReviewed = true }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: systemImage)
                            .font(HanlinTypography.body.weight(.medium)).foregroundStyle(ink)
                            .frame(width: 19, height: 22).accessibilityHidden(true)
                        Text(displayTitle ?? String(localized: "Review request details", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.fixed(size: titleSize, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                        HanlinActivityDisclosureArrow(isExpanded: detailsExpanded)
                        Spacer(minLength: 2)
                        Image(systemName: "lock.shield")
                            .font(HanlinTypography.caption2.weight(.medium))
                            .foregroundStyle(ink.opacity(0.85)).accessibilityHidden(true)
                        Text("Awaiting approval", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.caption2.weight(.medium))
                            .foregroundStyle(ink.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                           minHeight: HanlinControlMetrics.minimumHitTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-tool-consent-review-toggle")
                .accessibilityValue(detailsExpanded ? Text("Expanded", bundle: HanlinLocalization.bundle) : Text("Collapsed", bundle: HanlinLocalization.bundle))

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 10) {
                        requestDescription.frame(minWidth: 180, alignment: .leading)
                        Spacer(minLength: 0)
                        actions
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        requestDescription
                        HStack { Spacer(minLength: 0); actions }
                    }
                }
                .padding(.leading, 27)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(surfaceFill))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(blue.opacity(0.16), lineWidth: 0.8))

            HanlinAnimatedDisclosure(isExpanded: detailsExpanded, spacing: 0) {
                Text(toolName)
                    .font(HanlinTypography.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(.leading, 27)
                HanlinToolDetailsText(reviewText,
                    accessibilityIdentifier: "hanlin-tool-consent-original-request")
                .padding(.leading, 27).padding(.top, 3).padding(.bottom, 8)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.10))
                        .frame(width: 1).padding(.leading, 10).accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-tool-approval-\(requestID)")
        .onChange(of: requestID) { _, _ in
            decisionSubmitted = false
            detailsExpanded = false
            detailsReviewed = false
        }
    }

    private var hasReviewText: Bool {
        !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var requestDescription: some View {
        VStack(alignment: .leading, spacing: 2) {
            if hasReviewText {
                if requiresDetailedReview {
                    Button {
                        detailsExpanded = true
                        detailsReviewed = true
                    } label: {
                        Text(scopeSummary ?? String(localized: "Review request details", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption.weight(.medium))
                            .foregroundStyle(ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                                   minHeight: HanlinControlMetrics.minimumHitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-tool-consent-visible-request")
                } else {
                    Text(scopeSummary ?? String(localized: "Review request details", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption.weight(.medium))
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("hanlin-tool-consent-visible-request")
                }
            } else {
                Text("Request details are unavailable.", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(LocalizedStringKey(remembersDecision
                ? "This permission will also apply in your other conversations."
                : "Review this operation before allowing it once."), bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) { actionButtons }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .trailing, spacing: 7) { actionButtons }
        }
        .disabled(decisionSubmitted)
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button(role: .cancel) { submit(false) } label: {
            Text("Deny", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 9)
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                       minHeight: HanlinControlMetrics.minimumHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hanlin-tool-consent-deny")
        Button { submit(true) } label: {
            Text(LocalizedStringKey(remembersDecision ? "Allow and remember" : "Allow once"), bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.caption.weight(.semibold))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 13)
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                       minHeight: HanlinControlMetrics.minimumHitTarget)
                .background(allowButtonFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(blue.opacity(0.14), lineWidth: 0.7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canAllow)
        .accessibilityIdentifier(remembersDecision ? "hanlin-tool-consent-allow-remember" : "hanlin-tool-consent-allow-once")
    }

    private func submit(_ allowed: Bool) {
        guard !decisionSubmitted, !allowed || canAllow else { return }
        decisionSubmitted = true
        answer(allowed)
    }

    private var canAllow: Bool {
        hasReviewText && (!requiresDetailedReview || detailsReviewed)
    }
}

/// Inline activity details use their natural height and the parent chat's
/// scrolling. A bounded viewport remains an explicit opt-in for other hosts.
/// Natural measurement has no nested ScrollView to receive an unspecified
/// viewport during the original animated disclosure's layout probes.
public struct HanlinToolDetailsText: View {
    private let text: String
    private let maximumHeight: CGFloat?
    private let identifier: String
    @ScaledMetric(relativeTo: .caption) private var lineHeight: CGFloat = 18

    public init(_ text: String, maximumHeight: CGFloat = .infinity,
                accessibilityIdentifier: String = "hanlin-tool-content-expanded-text") {
        self.text = text
        self.maximumHeight = maximumHeight == .infinity ? nil
            : (maximumHeight.isFinite ? min(480, max(52, maximumHeight)) : 280)
        self.identifier = accessibilityIdentifier
    }

    private func viewportHeight(maximumHeight: CGFloat) -> CGFloat {
        let lineCount = text.split(separator: "\n", omittingEmptySubsequences: false).count
        let estimatedLines = max(lineCount, Int(ceil(Double(text.count) / 52)))
        let safeLineHeight = lineHeight.isFinite ? min(160, max(1, lineHeight)) : 18
        let estimatedHeight = CGFloat(estimatedLines) * safeLineHeight + 16
        return min(maximumHeight, max(52, estimatedHeight.isFinite ? estimatedHeight : maximumHeight))
    }

    public var body: some View {
        Group {
            if let maximumHeight {
                ScrollView(.vertical) { fullText }
                    .frame(height: viewportHeight(maximumHeight: maximumHeight))
            } else {
                fullText
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fullText: some View {
        Text(text)
            .font(HanlinTypography.caption.monospaced())
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .accessibilityIdentifier(identifier)
    }
}
#endif
