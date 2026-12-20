import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import SwiftData

struct KnowledgeListView: View {
    var isPresentedInSheet = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var knowledgeRecords: [KnowledgeRecords]
    
    @State private var searchText: String = ""
    @State private var recordTemp: [KnowledgeRecords] = []
    @State private var loadHistoryMessages: Bool = false
    @State private var createdRecord: KnowledgeRecords? = nil
    
    @State private var showIconSheet: Bool = false
    @State private var editingRecord: KnowledgeRecords? = nil
    @State private var editingIcon: String = "doc.text.fill"
    @State private var editingColor: Color = .hanlinHLBlue
    @State private var editingTitle: String = "Title"
    
    var body: some View {
        if isPresentedInSheet {
            NavigationStack {
                knowledgeContent
            }
        } else {
            knowledgeContent
        }
    }

    private var knowledgeContent: some View {
        List {
            if !recordTemp.isEmpty {
                Section {
                    ForEach(recordTemp, id: \.id) { record in
                        knowledgeRecordRow(for: record)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .overlay {
            if recordTemp.isEmpty, !loadHistoryMessages {
                ContentUnavailableView {
                    VStack(spacing: 12) {
                        HanlinLivelyIconBadge(symbol: "books.vertical.fill", palette: .oceanBlue, size: 52)
                        Text(String(localized: "知识背包", bundle: HanlinLocalization.bundle))
                    }
                } actions: {
                    Button {
                        addNewKnowledge()
                    } label: {
                        Label(String(localized: "新知识", bundle: HanlinLocalization.bundle), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .searchable(text: $searchText, prompt: String(localized: "搜索知识文档", bundle: HanlinLocalization.bundle))
        .onChange(of: searchText) { searchRecords() }
        .refreshable { handleOnAppear() }
        .navigationTitle(String(localized: "知识背包", bundle: HanlinLocalization.bundle))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-knowledge-list")
        .navigationDestination(item: $createdRecord) { record in
            KnowledgeWritingView(knowledgeRecord: record)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    addNewKnowledge()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(String(localized: "新知识", bundle: HanlinLocalization.bundle))
                }
            }
            if isPresentedInSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button(hanlin: "Done") { dismiss() }
                        .accessibilityIdentifier("hanlin-library-knowledge-done")
                }
            }
            if loadHistoryMessages {
                ToolbarItem(placement: .topBarLeading) {
                    ProgressView().controlSize(.small)
                }
            }
        }
        .onAppear {
            handleOnAppear()
            searchText = ""
        }
        .sheet(isPresented: $showIconSheet) {
            IconAndColorPicker(
                selectedIcon: $editingIcon,
                selectedColor: $editingColor,
                title: $editingTitle
            )
            .onDisappear {
                if let editingRecord = editingRecord {
                    editingRecord.icon = editingIcon
                    editingRecord.color = editingColor.name
                    editingRecord.name = editingTitle
                    try? modelContext.save()
                }
            }
        }
    }
    
    struct KnowledgeViewWrapper: View {
        var KnowledgeRecord: KnowledgeRecords
        var body: some View {
            KnowledgeWritingView(knowledgeRecord: KnowledgeRecord)
        }
    }
    
    private func formattedDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let dateFormatter = DateFormatter()
        if calendar.isDateInToday(date) {
            dateFormatter.dateFormat = "HH:mm"
            return dateFormatter.string(from: date)
        } else if calendar.isDateInYesterday(date) {
            return String(localized: "昨天", bundle: HanlinLocalization.bundle)
        } else if let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: Date()),
                  calendar.isDate(date, inSameDayAs: twoDaysAgo) {
            return String(localized: "前天", bundle: HanlinLocalization.bundle)
        } else {
            dateFormatter.dateFormat = "MM-dd"
            return dateFormatter.string(from: date)
        }
    }

    private func badgeSymbol(for record: KnowledgeRecords) -> String {
        let raw = record.icon ?? ""
        if raw.isEmpty || raw == "document.circle" || raw == "doc.circle" {
            return "doc.text.fill"
        }
        return raw
    }

    private func displayName(for record: KnowledgeRecords) -> String {
        let raw = record.name
        if raw.hasPrefix("文本知识_") || raw.hasPrefix("群聊知识_") {
            let content = markdownToPlainText(record.content ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let firstLine = content.split(separator: "\n", maxSplits: 1).first {
                let snippet = String(firstLine).trimmingCharacters(in: .whitespacesAndNewlines)
                if !snippet.isEmpty {
                    return String(snippet.prefix(48))
                }
            }
        }
        return raw
    }
    
    @ViewBuilder
    private func knowledgeRecordRow(for record: KnowledgeRecords) -> some View {
        NavigationLink(destination: KnowledgeViewWrapper(KnowledgeRecord: record)) {
            HStack(spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    HanlinLivelyIconBadge(
                        symbol: badgeSymbol(for: record),
                        palette: HanlinBadgePalette.from(colorName: record.color),
                        size: 38
                    )
                    if record.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(Color.hanlinHLBlue, in: Circle())
                            .offset(x: 4, y: -4)
                    }
                }
                
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(highlightedName(for: record))
                            .font(HanlinTypography.body.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        
                        Spacer(minLength: 8)
                        
                        Text(formattedDate(record.lastEdited))
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    if let content = record.content, !content.isEmpty {
                        let processedContent = markdownToPlainText(content)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .replacingOccurrences(of: "\n", with: " ")
                            .replacingOccurrences(of: "\r", with: " ")
                            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                        
                        Text(String(processedContent.prefix(120)))
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                    }
                }
            }
            .padding(.vertical, 3)
            .contextMenu {
                Button {
                    editingRecord = record
                    editingIcon = record.icon ?? "doc.text.fill"
                    editingColor = Color.from(name: record.color ?? "hlBlue")
                    editingTitle = record.name
                    showIconSheet = true
                } label: {
                    Label(String(localized: "编辑图标", bundle: HanlinLocalization.bundle), systemImage: "paintbrush")
                }
                
                Button { togglePin(record) } label: {
                    Label(record.isPinned ? String(localized: "取消置顶", bundle: HanlinLocalization.bundle) : String(localized: "置顶知识", bundle: HanlinLocalization.bundle), systemImage: record.isPinned ? "pin.slash" : "pin")
                }
                
                Button(role: .destructive) { deleteKnowledge(record) } label: {
                    Label(String(localized: "删除知识", bundle: HanlinLocalization.bundle), systemImage: "trash")
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { deleteKnowledge(record) } label: {
                Label(String(localized: "删除知识", bundle: HanlinLocalization.bundle), systemImage: "trash")
            }
            .tint(.hanlinHLRed)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { togglePin(record) } label: {
                Label(record.isPinned ? String(localized: "取消置顶", bundle: HanlinLocalization.bundle) : String(localized: "置顶知识", bundle: HanlinLocalization.bundle), systemImage: record.isPinned ? "pin.slash" : "pin")
            }
            .tint(.hanlinHLBlue)
            
            Button {
                editingRecord = record
                editingIcon = record.icon ?? "doc.text.fill"
                editingColor = Color.from(name: record.color ?? "hlBlue")
                editingTitle = record.name
                showIconSheet = true
            } label: {
                Label(String(localized: "编辑图标", bundle: HanlinLocalization.bundle), systemImage: "paintbrush")
            }
            .tint(.hanlinHLGreen)
        }
    }
    
    private func handleOnAppear() {
        loadHistoryMessages = true
        Task {
            let records: [KnowledgeRecords] = knowledgeRecords
            let sortedRecords = sortKnowledgeRecords(records)
            await MainActor.run {
                loadHistoryMessages = false
                recordTemp = sortedRecords
            }
        }
    }
    
    private func sortKnowledgeRecords(_ records: [KnowledgeRecords]) -> [KnowledgeRecords] {
        let pinned = records.filter { $0.isPinned }.sorted { $0.lastEdited > $1.lastEdited }
        let unpinned = records.filter { !$0.isPinned }.sorted { $0.lastEdited > $1.lastEdited }
        return pinned + unpinned
    }
    
    private func searchRecords() {
        if searchText.isEmpty {
            recordTemp = sortKnowledgeRecords(knowledgeRecords)
        } else {
            let lowerSearch = searchText.lowercased()
            let filtered = knowledgeRecords.filter { record in
                let name = displayName(for: record)
                let content = record.content ?? ""
                return name.lowercased().contains(lowerSearch)
                    || record.name.lowercased().contains(lowerSearch)
                    || name.toPinyin().lowercased().contains(lowerSearch)
                    || content.lowercased().contains(lowerSearch)
                    || content.toPinyin().lowercased().contains(lowerSearch)
            }
            recordTemp = sortKnowledgeRecords(filtered)
        }
    }
    
    private func highlightedName(for record: KnowledgeRecords) -> AttributedString {
        let name = displayName(for: record)
        var attributedString = AttributedString(name)
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSearch.isEmpty else { return attributedString }
        
        let lowerSearch = trimmedSearch.lowercased()
        let lowerName = name.lowercased()
        var matchFound = false
        
        var searchRange = lowerName.startIndex..<lowerName.endIndex
        while let range = lowerName.range(of: lowerSearch, options: .caseInsensitive, range: searchRange) {
            let nsRange = NSRange(range, in: name)
            if let attrRange = Range(nsRange, in: attributedString) {
                attributedString[attrRange].foregroundColor = .hanlinHLBlue
            }
            searchRange = range.upperBound..<lowerName.endIndex
            matchFound = true
        }
        
        if !matchFound {
            let pinyin = name.toPinyin()
            let lowerPinyin = pinyin.lowercased()
            if let rangeInPinyin = lowerPinyin.range(of: lowerSearch, options: .caseInsensitive) {
                var mapping: [Range<Int>] = []
                var currentIndex = 0
                for char in name {
                    let length = String(char).toPinyin().count
                    mapping.append(currentIndex..<currentIndex+length)
                    currentIndex += length
                }
                let startOffset = lowerPinyin.distance(from: lowerPinyin.startIndex, to: rangeInPinyin.lowerBound)
                let endOffset = lowerPinyin.distance(from: lowerPinyin.startIndex, to: rangeInPinyin.upperBound)
                for (i, charRange) in mapping.enumerated() where charRange.overlaps(startOffset..<endOffset) {
                    let charIndex = name.index(name.startIndex, offsetBy: i)
                    let nsRange = NSRange(charIndex...charIndex, in: name)
                    if let attrRange = Range(nsRange, in: attributedString) {
                        attributedString[attrRange].foregroundColor = .hanlinHLBlue
                    }
                }
            }
        }
        return attributedString
    }
    
    private func togglePin(_ record: KnowledgeRecords) {
        record.isPinned.toggle()
        do {
            try modelContext.save()
            recordTemp = sortKnowledgeRecords(recordTemp)
        } catch {
            print("Error saving pin state: \(error.localizedDescription)")
        }
    }
    
    private func deleteKnowledge(_ record: KnowledgeRecords) {
        DispatchQueue.main.async {
            recordTemp.removeAll { $0.id == record.id }
            if let chunks = record.chunks {
                for chunk in chunks { modelContext.delete(chunk) }
            }
            modelContext.delete(record)
            do {
                let allMessages = try modelContext.fetch(FetchDescriptor<ChatMessages>(predicate: nil))
                for msg in allMessages {
                    if var cards = msg.knowledgeCard,
                       let idx = cards.firstIndex(where: { $0.id == record.id }) {
                        cards[idx].isWritten = false
                        msg.knowledgeCard = cards
                    }
                }
                let allChatRecords = try modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: nil))
                for recordItem in allChatRecords {
                    if let canvas = recordItem.canvas, canvas.id == record.id {
                        var modified = canvas
                        modified.saved = false
                        recordItem.canvas = modified
                    }
                }
                try modelContext.save()
            } catch {
                print("Error deleting knowledge or updating messages: \(error.localizedDescription)")
            }
        }
    }
    
    private func addNewKnowledge() {
        let newKnowledge = KnowledgeRecords(
            name: String(localized: "新知识", bundle: HanlinLocalization.bundle),
            lastEdited: Date(),
            content: ""
        )
        do {
            modelContext.insert(newKnowledge)
            try modelContext.save()
            DispatchQueue.main.async {
                recordTemp.insert(newKnowledge, at: 0)
                createdRecord = newKnowledge
            }
        } catch {
            print("Error saving new knowledge: \(error.localizedDescription)")
        }
    }
}
