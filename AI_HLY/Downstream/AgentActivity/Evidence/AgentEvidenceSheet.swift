import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

struct AgentEvidenceSheet: View {
    let items: [AgentEvidenceItem]

    @Environment(\.dismiss) private var dismiss

    private var groups: [EvidenceGroup] {
        let visibleItems = items.filter(\.wasReturnedToModel)
        return EvidenceSection.all.compactMap { section in
            let values = visibleItems.filter { section.kinds.contains($0.kind) }
            return values.isEmpty ? nil : EvidenceGroup(
                id: section.id,
                title: section.title,
                items: values
            )
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if groups.isEmpty {
                        ContentUnavailableView(
                            String(localized: "No sources available", bundle: HanlinLocalization.bundle),
                            systemImage: "doc.text.magnifyingglass"
                        )
                    } else {
                        ForEach(groups) { group in
                            Section {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                                        AgentEvidenceRow(item: item)
                                        if index < group.items.count - 1 {
                                            Divider().padding(.leading, 44)
                                        }
                                    }
                                }
                            } header: {
                                Text(group.title)
                                    .font(HanlinTypography.headline).hanlinHostSecondaryText()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle(String(localized: "Sources and items", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Label(String(localized: "Close", bundle: HanlinLocalization.bundle), systemImage: "xmark")
                    }
                }
            }
        }
    }
}

private struct EvidenceGroup: Identifiable {
    var id: String
    var title: String
    var items: [AgentEvidenceItem]
}

private struct EvidenceSection {
    var id: String
    var title: String
    var kinds: Set<AgentEvidenceKind>

    static var all: [EvidenceSection] {
        [
            EvidenceSection(id: "web", title: String(localized: "Web sources", bundle: HanlinLocalization.bundle), kinds: [.webPage]),
            EvidenceSection(id: "wikipedia", title: String(localized: "Wikipedia", bundle: HanlinLocalization.bundle), kinds: [.wikipediaArticle]),
            EvidenceSection(id: "sefaria", title: String(localized: "Sefaria", bundle: HanlinLocalization.bundle), kinds: [.sefariaSource]),
            EvidenceSection(id: "github", title: String(localized: "GitHub", bundle: HanlinLocalization.bundle), kinds: [.githubRepository, .githubFile, .githubCommit]),
            EvidenceSection(id: "documents", title: String(localized: "Documents", bundle: HanlinLocalization.bundle), kinds: [.document, .file]),
            EvidenceSection(id: "reminders", title: String(localized: "Reminders used", bundle: HanlinLocalization.bundle), kinds: [.reminder]),
            EvidenceSection(id: "calendar", title: String(localized: "Calendar items", bundle: HanlinLocalization.bundle), kinds: [.calendarEvent]),
            EvidenceSection(id: "emails", title: String(localized: "Emails", bundle: HanlinLocalization.bundle), kinds: [.email]),
            EvidenceSection(id: "contacts", title: String(localized: "Contacts", bundle: HanlinLocalization.bundle), kinds: [.contact]),
            EvidenceSection(id: "other", title: String(localized: "Other items", bundle: HanlinLocalization.bundle), kinds: [.genericItem])
        ]
    }
}
