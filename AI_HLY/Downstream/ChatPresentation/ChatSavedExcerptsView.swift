import HanlinLocalization
import SwiftData
import SwiftUI

struct ChatSavedExcerptsView: View {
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
        NavigationStack {
            List {
                ForEach(filtered) { excerpt in
                    NavigationLink {
                        savedDetail(excerpt)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(excerpt.quote).lineLimit(4).accessibilityIdentifier("hanlin-saved-excerpt-text")
                            Text(excerpt.sourceTitle).font(HanlinTypography.caption).foregroundStyle(.secondary)
                            Text(excerpt.createdAt, style: .date).font(HanlinTypography.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .contextMenu {
                        Button { UIPasteboard.general.string = excerpt.quote } label: {
                            Label(hanlin: "Copy", systemImage: "doc.on.doc")
                        }
                        Button(role: .destructive) { delete(excerpt) } label: {
                            Label(hanlin: "Delete", systemImage: "trash")
                        }
                    }
                    .swipeActions { Button(hanlin: "Delete", role: .destructive) { delete(excerpt) } }
                }
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView(hanlin: query.isEmpty ? "No saved messages" : "No results", systemImage: "bookmark")
                }
            }
            .navigationTitle(Text("Saved messages", bundle: HanlinLocalization.bundle))
            .searchable(text: $query)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(hanlin: "Done") { dismiss() } } }
            .alert(Text("Could not update saved messages", bundle: HanlinLocalization.bundle), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(hanlin: "OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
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
                            .font(HanlinTypography.caption).foregroundStyle(.secondary)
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
                    .accessibilityIdentifier("hanlin-saved-open-source")
                } else {
                    Label(hanlin: "The original message is no longer available. Your saved text is kept.", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                        .foregroundStyle(.secondary)
                }
            }.padding()
        }
        .navigationTitle(excerpt.sourceTitle)
        .toolbar { ShareLink(item: excerpt.quote) }
    }
}
