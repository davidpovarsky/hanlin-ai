import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import SwiftData

struct MemoryArchiveView: View {
    @Query(sort: [SortDescriptor(\MemoryArchive.timestamp, order: .reverse)]) private var memories: [MemoryArchive]
    @Query private var userInfos: [UserInfo]
    @Environment(\.modelContext) private var modelContext

    @State private var searchText: String = ""
    @State private var showClearAllAlert = false
    @State private var isFeedBack: Bool = false
    @State private var showMemorySheet = false
    @State private var memoryContent = ""
    @State private var memoryToEdit: MemoryArchive? = nil
    @State private var saveError: String? = nil
    @State private var deletionError: String? = nil
    @State private var preferenceError: String? = nil

    private var memoryEnabledBinding: Binding<Bool> {
        Binding(
            get: { userInfos.first?.useMemory ?? true },
            set: { newValue in
                if let userInfo = userInfos.first {
                    preferenceError = nil
                    userInfo.useMemory = newValue
                    do {
                        try modelContext.save()
                    } catch {
                        preferenceError = error.localizedDescription
                    }
                }
            }
        )
    }

    var body: some View {
        List {
            if let preferenceError {
                Section {
                    Label(preferenceError, systemImage: "exclamationmark.circle.fill")
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-memory-preference-error")
                }
            }
            if let deletionError {
                Section {
                    Label(deletionError, systemImage: "exclamationmark.circle.fill")
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-memory-deletion-error")
                }
            }

            if searchText.isEmpty {
                Section {
                    Toggle(isOn: memoryEnabledBinding) {
                        Label {
                            Text(String(localized: "启用记忆功能", bundle: HanlinLocalization.bundle))
                        } icon: {
                            HanlinLivelyIconBadge(symbol: "brain.head.profile.fill", palette: .royalPurple, size: 30)
                        }
                    }
                    .tint(.hanlinHLBlue)
                } footer: {
                    Text(String(localized: "记忆档案功能用于聊天，受支持的模型会自动在聊天时记住你的喜好并在需要的时候主动回忆这些喜好。", bundle: HanlinLocalization.bundle))
                }
            }

            if memoryEnabledBinding.wrappedValue {
                let visibleMemories = filteredMemories
                Section {
                    if visibleMemories.isEmpty {
                        ContentUnavailableView {
                            VStack(spacing: 10) {
                                HanlinLivelyIconBadge(symbol: "brain.head.profile.fill", palette: .royalPurple, size: 46)
                                Text(
                                    searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? String(localized: "No memories to display", table: "MemoryArchiveStates", bundle: HanlinLocalization.bundle)
                                        : String(localized: "No matching memories", table: "MemoryArchiveStates", bundle: HanlinLocalization.bundle)
                                )
                            }
                        } actions: {
                            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button {
                                    openMemoryEditor(for: nil)
                                } label: {
                                    Label(String(localized: "灌输新记忆", bundle: HanlinLocalization.bundle), systemImage: "plus")
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .accessibilityIdentifier("hanlin-memory-empty-state")
                    } else {
                        ForEach(visibleMemories, id: \.id) { memory in
                            Button {
                                openMemoryEditor(for: memory)
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    HanlinLivelyIconBadge(symbol: "sparkles", palette: .royalPurple, size: 28)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(highlightedContent(for: memory))
                                            .font(HanlinTypography.body)
                                            .foregroundStyle(.primary)
                                            .multilineTextAlignment(.leading)
                                        Text(formattedDate(memory.timestamp))
                                            .font(HanlinTypography.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteMemory(memory)
                                } label: {
                                    Label(String(localized: "忘记", bundle: HanlinLocalization.bundle), systemImage: "trash")
                                }
                                .tint(.hanlinHLRed)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    openMemoryEditor(for: memory)
                                } label: {
                                    Label(String(localized: "更新", bundle: HanlinLocalization.bundle), systemImage: "pencil")
                                }
                                .tint(.hanlinHLBlue)
                            }
                        }
                    }
                } header: {
                    if !visibleMemories.isEmpty {
                        Text("\(visibleMemories.count)")
                    }
                }
            } else {
                Section {
                    Label {
                        Text(String(localized: "记忆功能已关闭", bundle: HanlinLocalization.bundle))
                            .foregroundStyle(.secondary)
                    } icon: {
                        HanlinLivelyIconBadge(symbol: "brain.head.profile", palette: .slate, size: 28, isDimmed: true)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "记忆档案", bundle: HanlinLocalization.bundle))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-memory-archive")
        .searchable(text: $searchText, prompt: String(localized: "搜索记忆", bundle: HanlinLocalization.bundle))
        .toolbar {
            if memoryEnabledBinding.wrappedValue {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        openMemoryEditor(for: nil)
                    } label: {
                        Image(systemName: "plus")
                            .accessibilityLabel(String(localized: "灌输新记忆", bundle: HanlinLocalization.bundle))
                    }
                }
            }
            if !memories.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            showClearAllAlert = true
                        } label: {
                            Label(String(localized: "清空所有", bundle: HanlinLocalization.bundle), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .alert(String(localized: "确定要清除所有记忆吗？", bundle: HanlinLocalization.bundle), isPresented: $showClearAllAlert) {
            Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
            Button(String(localized: "清除", bundle: HanlinLocalization.bundle), role: .destructive, action: clearAllMemories)
        }
        .sheet(isPresented: $showMemorySheet) {
            NavigationStack {
                Form {
                    Section {
                        TextEditor(text: $memoryContent)
                            .frame(minHeight: 160)
                    }
                    if let saveError {
                        Section {
                            Text(saveError)
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                                .accessibilityIdentifier("hanlin-memory-save-error")
                        }
                    }
                }
                .navigationTitle(String(localized: "记忆编辑", bundle: HanlinLocalization.bundle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                            closeMemoryEditor()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                            saveMemoryEditor()
                        }
                        .disabled(memoryContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func openMemoryEditor(for memory: MemoryArchive?) {
        saveError = nil
        memoryToEdit = memory
        memoryContent = memory?.content ?? ""
        showMemorySheet = true
    }

    private func closeMemoryEditor() {
        showMemorySheet = false
        saveError = nil
        memoryToEdit = nil
        memoryContent = ""
    }

    private func saveMemoryEditor() {
        isFeedBack.toggle()
        saveError = nil
        if let mem = memoryToEdit {
            mem.content = memoryContent
        } else {
            let newMem = MemoryArchive(content: memoryContent, timestamp: Date())
            modelContext.insert(newMem)
            memoryToEdit = newMem
        }
        do {
            try modelContext.save()
            closeMemoryEditor()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private var filteredMemories: [MemoryArchive] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return memories }
        let lowerSearch = trimmed.lowercased()
        return memories.filter {
            let content = $0.content ?? ""
            return content.lowercased().contains(lowerSearch)
                || content.toPinyin().lowercased().contains(lowerSearch)
        }
    }

    private func highlightedContent(for memory: MemoryArchive) -> AttributedString {
        let content = memory.content ?? ""
        var attributed = AttributedString(content)
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSearch.isEmpty else { return attributed }

        let lowerSearch = trimmedSearch.lowercased()
        let lowerContent = content.lowercased()
        let pinyin = content.toPinyin().lowercased()

        var matchFound = false
        var range = lowerContent.startIndex..<lowerContent.endIndex
        while let found = lowerContent.range(of: lowerSearch, options: .caseInsensitive, range: range) {
            let nsRange = NSRange(found, in: content)
            if let attrRange = Range(nsRange, in: attributed) {
                attributed[attrRange].foregroundColor = .hanlinHLBlue
            }
            range = found.upperBound..<lowerContent.endIndex
            matchFound = true
        }

        if !matchFound, let pinyinRange = pinyin.range(of: lowerSearch, options: .caseInsensitive) {
            var mapping: [Range<Int>] = []
            var current = 0
            for char in content {
                let length = String(char).toPinyin().count
                mapping.append(current..<current+length)
                current += length
            }
            let startOffset = pinyin.distance(from: pinyin.startIndex, to: pinyinRange.lowerBound)
            let endOffset = pinyin.distance(from: pinyin.startIndex, to: pinyinRange.upperBound)
            for (i, mapRange) in mapping.enumerated() where mapRange.overlaps(startOffset..<endOffset) {
                let idx = content.index(content.startIndex, offsetBy: i)
                let nsRange = NSRange(idx...idx, in: content)
                if let attrRange = Range(nsRange, in: attributed) {
                    attributed[attrRange].foregroundColor = .hanlinHLBluefont
                }
            }
        }
        return attributed
    }

    private func deleteMemory(_ memory: MemoryArchive) {
        deletionError = nil
        modelContext.delete(memory)
        do {
            try modelContext.save()
        } catch {
            deletionError = error.localizedDescription
        }
    }

    private func clearAllMemories() {
        deletionError = nil
        for memory in memories {
            modelContext.delete(memory)
        }
        do {
            try modelContext.save()
        } catch {
            deletionError = error.localizedDescription
        }
    }
}
