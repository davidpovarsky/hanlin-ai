import HanlinLocalization
import HanlinPresentationKit
import SwiftData
import SwiftUI

struct ChatSavedExcerptsView: View {
    var isPresentedInSheet = true
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.chatOpenSavedSource) private var openSource
    @Query(sort: \ChatSavedExcerpt.createdAt, order: .reverse) private var excerpts: [ChatSavedExcerpt]
    @Query private var chats: [ChatRecords]
    @State private var query = ""
    @State private var error: String?

    private var filtered: [ChatSavedExcerpt] {
        excerpts.filter { query.isEmpty || $0.quote.localizedStandardContains(query) || $0.sourceTitle.localizedStandardContains(query) }
    }

    var body: some View {
        if isPresentedInSheet {
            NavigationStack {
                excerptsList
            }
        } else {
            excerptsList
        }
    }

    private var excerptsList: some View {
        List {
            ForEach(filtered) { excerpt in
                NavigationLink {
                    savedDetail(excerpt)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        HanlinLivelyIconBadge(symbol: "bookmark.fill", palette: .amber, size: 32)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(plainPreview(for: excerpt.quote))
                                .font(HanlinTypography.body)
                                .foregroundStyle(.primary)
                                .lineLimit(3)
                                .accessibilityIdentifier("hanlin-saved-excerpt-text")
                            HStack(spacing: 6) {
                                Text(excerpt.sourceTitle)
                                    .lineLimit(1)
                                Text("·")
                                Text(excerpt.createdAt, style: .date)
                            }
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
                .contextMenu {
                    Button { UIPasteboard.general.string = excerpt.quote } label: {
                        Label(hanlin: "Copy", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) { delete(excerpt) } label: {
                        Label(hanlin: "Delete", systemImage: "trash")
                    }
                }
                .swipeActions {
                    Button(hanlin: "Delete", role: .destructive) { delete(excerpt) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView {
                    VStack(spacing: 12) {
                        HanlinLivelyIconBadge(symbol: "bookmark.fill", palette: .amber, size: 52)
                        Text(query.isEmpty ? "No saved messages" : "No results", bundle: HanlinLocalization.bundle)
                    }
                }
            }
        }
        .navigationTitle(Text("Saved messages", bundle: HanlinLocalization.bundle))
        .searchable(text: $query)
        .toolbar {
            if isPresentedInSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button(hanlin: "Done") { dismiss() }
                }
            }
        }
        .alert(
            Text("Could not update saved messages", bundle: HanlinLocalization.bundle),
            isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })
        ) {
            Button(hanlin: "OK", role: .cancel) { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func plainPreview(for raw: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: #"\*\*(.*?)\*\*"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"__(.*?)__"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"`([^`]*)`"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? raw : stripped
    }

    private func delete(_ excerpt: ChatSavedExcerpt) {
        context.delete(excerpt)
        do { try context.save() } catch { self.error = error.localizedDescription }
    }

    @ViewBuilder
    private func savedDetail(_ excerpt: ChatSavedExcerpt) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if excerpt.isWholeMessage {
                    ChatMarkdownView(text: excerpt.quote, allowsRemoteImages: false)
                } else {
                    Text(excerpt.quote)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-saved-excerpt-detail-text")
                }
                if let destination = ChatSourceDestination(excerpt: excerpt),
                   let chat = chats.first(where: { $0.id == destination.chatRecordID }),
                   let message = chat.messages?.first(where: { $0.id == destination.messageID }),
                   let openSource {
                    if ChatSavedExcerpt.digest(message.text ?? "") != excerpt.sourceDigest,
                       ChatSavedExcerpt.digest(message.translatedText ?? "") != excerpt.sourceDigest {
                        Text("The source message has changed. Your saved text is kept.", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        do {
                            if try destination.openOriginalSource(
                                excerpt: excerpt, record: chat, message: message, in: context, perform: openSource
                            ) { dismiss() }
                        } catch { self.error = error.localizedDescription }
                    } label: {
                        Label(hanlin: "Open in conversation", systemImage: "bubble.left.and.text.bubble.right")
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("hanlin-saved-open-source")
                } else {
                    Label(hanlin: "The original message is no longer available. Your saved text is kept.", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .hanlinReadableSettingsLayout()
        .navigationTitle(excerpt.sourceTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: excerpt.quote) }
    }
}
