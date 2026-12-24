import HanlinPresentationKit
import HanlinLocalization
import Foundation
import HanlinPlatformContracts
import SwiftUI
import TorahLibraryKit

/// In-app reader for primary Torah study sources.
/// Displays authoritative source text, preceding/following context, and visual highlighting of matched excerpts.
public struct TorahSourceReaderView: View {
    public let deepLink: TorahStudyDeepLink
    @Environment(\.dismiss) private var dismiss
    @State private var source: StudySource? = nil
    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var links: [TorahLinkedSource] = []
    @State private var linksUnavailable = false
    @State private var expandedLinks: Set<String> = []

    public init(deepLink: TorahStudyDeepLink) {
        self.deepLink = deepLink
    }

    public var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(String(localized: "טוען מקור...", bundle: HanlinLocalization.bundle))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = errorMessage {
                    ContentUnavailableView(
                        String(localized: "שגיאה בטעינת המקור", bundle: HanlinLocalization.bundle),
                        systemImage: "exclamationmark.triangle",
                        description: Text(error)
                    )
                } else if let studySource = source {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            headerSection(studySource: studySource)
                            Divider()

                            if let before = studySource.contextBefore, !before.isEmpty {
                                Text(TorahDisplayText.plain(before))
                                    .font(HanlinTypography.body)
                                    .hanlinSecondaryForeground(or: .secondary)
                            }

                            highlightedText(primary: TorahDisplayText.plain(studySource.primaryText),
                                            highlight: deepLink.highlightText.map(TorahDisplayText.plain))
                                .font(HanlinTypography.title3)
                                .lineSpacing(6)

                            if let after = studySource.contextAfter, !after.isEmpty {
                                Text(TorahDisplayText.plain(after))
                                    .font(HanlinTypography.body)
                                    .hanlinSecondaryForeground(or: .secondary)
                            }

                            if !links.isEmpty {
                                linksSection(links: links)
                            } else if linksUnavailable {
                                Text(String(localized: "לא ניתן לטעון פירושים וקישורים", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.footnote)
                                    .hanlinSecondaryForeground(or: .secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        // The source is Hebrew in every interface language, so all of it reads from the right.
                        .multilineTextAlignment(.leading)
                        .environment(\.layoutDirection, .rightToLeft)
                    }
                } else {
                    ContentUnavailableView(
                        String(localized: "מקור לא נמצא", bundle: HanlinLocalization.bundle),
                        systemImage: "doc.text.magnifyingglass",
                        description: Text(String(localized: "לא נמצא תוכן עבור המזהה המבוקש.", bundle: HanlinLocalization.bundle))
                    )
                }
            }
            .navigationTitle(deepLink.workTitle ?? deepLink.locator.workKey)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "סגור", bundle: HanlinLocalization.bundle)) {
                        TorahStudyNavigationRouter.shared.closeReader()
                        dismiss()
                    }
                }
            }
            .task(id: deepLink) {
                await loadSource()
            }
        }
    }

    private func headerSection(studySource: StudySource) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(deepLink.workTitle ?? studySource.locator.workKey)
                .font(HanlinTypography.headline)
            if let reference = studySource.displayReference {
                Text(reference)
                    .font(HanlinTypography.subheadline)
                    .hanlinSecondaryForeground(or: .secondary)
            }

            let version = studySource.versionMetadata.versionTitle
            if !version.isEmpty {
                Text(version)
                    .font(HanlinTypography.caption)
                    .hanlinSecondaryForeground(or: .secondary)
            }
        }
    }

    private func highlightedText(primary: String, highlight: String?) -> Text {
        guard let highlight, !highlight.isEmpty else {
            return Text(primary)
        }

        let cleanHighlight = highlight.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = primary.range(of: cleanHighlight, options: .caseInsensitive) {
            let before = String(primary[..<range.lowerBound])
            let match = String(primary[range])
            let after = String(primary[range.upperBound...])

            return Text(before) + Text(match).bold().foregroundStyle(HanlinHostStyle.accent(or: .accentColor)) + Text(after)
        }

        // Token-based fallback highlight if exact match not found
        let tokens = cleanHighlight.components(separatedBy: .whitespacesAndNewlines).filter { $0.count >= 3 }
        if let firstToken = tokens.first, let range = primary.range(of: firstToken, options: .caseInsensitive) {
            let before = String(primary[..<range.lowerBound])
            let match = String(primary[range])
            let after = String(primary[range.upperBound...])
            return Text(before) + Text(match).bold().foregroundStyle(HanlinHostStyle.accent(or: .accentColor)) + Text(after)
        }

        return Text(primary)
    }

    private func linksSection(links: [TorahLinkedSource]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "פירושים וקישורים", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.headline)
            ForEach(links) { link in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(link.typeLabel)
                            .font(HanlinTypography.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.1))
                            .cornerRadius(4)
                        Text(link.displayReference)
                            .font(HanlinTypography.subheadline)
                            .bold()
                        Spacer()
                        if let category = link.categoryLabel {
                            Text(category)
                                .font(HanlinTypography.caption2)
                                .hanlinSecondaryForeground(or: .secondary)
                        }
                    }
                    if !link.primaryText.isEmpty {
                        Text(TorahDisplayText.plain(link.primaryText))
                            .font(HanlinTypography.footnote)
                            .hanlinSecondaryForeground(or: .secondary)
                            .lineLimit(expandedLinks.contains(link.id) ? nil : 2)
                    }
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                // A commentary is opened to its whole text, and closed again.
                .onTapGesture {
                    if expandedLinks.remove(link.id) == nil { expandedLinks.insert(link.id) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(.top, 12)
    }

    /// Runs again for every new link while the reader stays open. A load that a
    /// newer link replaced must not put its text under the newer title.
    private func loadSource() async {
        let locator = deepLink.locator
        source = nil
        links = []
        linksUnavailable = false
        expandedLinks = []
        errorMessage = nil
        isLoading = true
        do {
            let fetched = try await TorahLibraryCoordinator.shared.getSection(locator: locator)
            guard !Task.isCancelled else { return }
            source = fetched
            links = fetched.links.withoutRepeatedPassages()
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            isLoading = false
            return
        }
        guard links.isEmpty else { return }
        do {
            let fetched = try await TorahLibraryCoordinator.shared.getLinks(locator: locator)
            guard !Task.isCancelled else { return }
            links = fetched.withoutRepeatedPassages()
        } catch {
            guard !Task.isCancelled else { return }
            linksUnavailable = true
        }
    }
}
