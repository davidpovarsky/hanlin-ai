import HanlinLocalization
//
//  HanlinCompactRecentChats.swift
//  AI_HLY
//
//  Source-faithful "Recent Conversations" section for the compact Home screen,
//  ported from InteriorOrganizerV3_3.swiftpm/AppModule/ContentView.swift (lines 469-578).
//  Displays the 3 most recently edited persisted ChatRecords (by `lastEdited` descending)
//  and hosts the `View All` matchedTransitionSource(id: "all-conversations", in: libraryZoom).
//

import SwiftUI
import SwiftData
import HanlinChatUI

@MainActor
struct HanlinCompactRecentChats: View {
    @Query(filter: #Predicate<AllModels> { $0.identity == "agent" }) private var agents: [AllModels]
    let chatRecords: [ChatRecords]
    let temporaryChatIDs: Set<UUID>
    let libraryZoom: Namespace.ID
    let onSelectConversation: (ChatRecords) -> Void
    let onOpenLibrary: () -> Void
    let onTogglePin: (ChatRecords) -> Void
    let onEditRecord: (ChatRecords) -> Void
    let onDeleteRecord: (ChatRecords) -> Void

    /// Returns up to 3 genuinely recent persisted chat records sorted strictly by `lastEdited` descending (§4.5 & §7A.3).
    /// Excludes non-chat records and temporary/unsaved records.
    static func recentConversations(
        from records: [ChatRecords],
        temporaryChatIDs: Set<UUID> = []
    ) -> [ChatRecords] {
        let validChats = records.filter { record in
            guard let id = record.id else { return false }
            guard !temporaryChatIDs.contains(id) else { return false }
            let kind = (record.type ?? "chat").lowercased()
            return kind == "chat"
        }
        let sortedByRecency = validChats.sorted { lhs, rhs in
            if lhs.lastEdited != rhs.lastEdited {
                return lhs.lastEdited > rhs.lastEdited
            }
            return (lhs.id?.uuidString ?? "") < (rhs.id?.uuidString ?? "")
        }
        return Array(sortedByRecency.prefix(3))
    }

    private var recentItems: [ChatRecords] {
        Self.recentConversations(from: chatRecords, temporaryChatIDs: temporaryChatIDs)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            recentHeader
            recentRowsList
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-compact-recent-section")
    }

    // MARK: - Recent Header + View All Zoom Source (ContentView.swift lines 479-495)

    private var recentHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(String(localized: "Recent Conversations", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.fixed(size: 16, weight: .regular))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-compact-recent-header")

            Spacer()

            Button(action: onOpenLibrary) {
                HStack(spacing: 4) {
                    Text(String(localized: "View All", bundle: HanlinLocalization.bundle))
                    Image(systemName: "chevron.forward")
                        .font(HanlinTypography.fixed(size: 11, weight: .semibold))
                }
                .font(HanlinTypography.fixed(size: 14, weight: .medium))
                .foregroundStyle(Color.hanlinHLBluefont)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: "all-conversations", in: libraryZoom)
            .accessibilityIdentifier("hanlin-compact-view-all-button")
        }
    }

    // MARK: - 3 Recent Rows (ContentView.swift lines 496-513)

    @ViewBuilder
    private var recentRowsList: some View {
        if recentItems.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(HanlinTypography.subheadline)
                    .foregroundStyle(Color.hanlinHLBluefont)
                Text("empty", tableName: "SharedHistory", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("hanlin-compact-recent-empty")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(recentItems.enumerated()), id: \.element.id) { index, record in
                    Button {
                        onSelectConversation(record)
                    } label: {
                        HanlinRecentConversationRow(record: record,
                            agentIcon: HanlinConversationHistory.agentIcon(for: record, models: agents))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-compact-recent-row-\(index)")
                    .contextMenu {
                        Button {
                            onEditRecord(record)
                        } label: {
                            Label(hanlin: "编辑图标", systemImage: "paintbrush")
                        }

                        Button {
                            onTogglePin(record)
                        } label: {
                            Label(
                                hanlin: record.isPinned ? "取消置顶" : "置顶消息",
                                systemImage: record.isPinned ? "pin.slash" : "pin"
                            )
                        }

                        Button(role: .destructive) {
                            onDeleteRecord(record)
                        } label: {
                            Label(hanlin: "删除消息", systemImage: "trash")
                        }
                    }

                    if index < recentItems.count - 1 {
                        Rectangle()
                            .fill(Color.primary.opacity(0.08))
                            .frame(height: 0.6)
                    }
                }
            }
        }
    }
}

// MARK: - Single-Line Fading Row (ContentView.swift lines 543-578)

struct HanlinRecentConversationRow: View {
    let record: ChatRecords
    var agentIcon: String? = nil

    private var hasDraft: Bool { HanlinConversationHistory.hasSavedDraft(for: record) }
    private var draftLabel: String { String(localized: "Draft", bundle: HanlinLocalization.bundle) }

    private var titleText: String {
        let raw = (record.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? String(localized: "Untitled Chat", bundle: HanlinLocalization.bundle) : raw
    }

    var body: some View {
        let activity = HanlinConversationHistory.activity(for: record)
        HStack(spacing: 10) {
            if let agentIcon {
                Image(systemName: agentIcon)
                    .font(HanlinTypography.fixed(size: 17, weight: .medium))
                    .foregroundStyle(Color.from(name: record.color ?? ".hlBlue"))
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }

            Text(titleText)
                .font(HanlinTypography.fixed(size: 17, weight: .regular))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.82),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

                .hanlinConversationActivity(activity)

            if record.isPinned {
                Image(systemName: "pin.fill")
                    .font(HanlinTypography.fixed(size: 11, weight: .semibold))
                    .foregroundStyle(Color.hanlinHLBluefont.opacity(0.75))
            }
            HanlinConversationDraftIndicator(hasDraft: hasDraft, label: draftLabel)
                .accessibilityHidden(true)
        }
        .frame(height: 54)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(titleText)
        .accessibilityValue(Text(verbatim: [hasDraft ? draftLabel : "", activity.accessibilityText]
            .filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityIdentifier("hanlin-chat-row-\(record.name ?? "")")
    }
}
