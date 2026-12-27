# Assistant opening handoff

Apply all five view edits together with the narrowed non-view changes on merged `e1fde3cec`. Replace older handoffs. Keep the reports untracked. Check `git apply --check --whitespace=error .reports/ui-handoff.patch` before applying. Each hunk below shows the file, original and replacement line numbers and exact changes.

Possible causes of the iPad freezes and crash are addressed. The crash in the models window was not reproduced.

Without these edits, opening lists and settings still runs blocking checks, failed reads can hide models and the chat cache can miss replacement rows. Preserve the merged provider accessibility identifiers and the existing navigation and editor. No compact workspace or ListView edit is needed. Search reconciliation and Home readiness stay synchronous.

## AI_HLY/ModelsView.swift

Replace the repeated scan with one cancellable list task. A failed read must leave visibility intact. Use persistent row IDs and valid text ranges.

```diff
--- a/AI_HLY/ModelsView.swift
+++ b/AI_HLY/ModelsView.swift
@@ -46,6 +46,9 @@
     var filteredModels: [AllModels] {
         // 1. 根据 API Key 可见性筛选
-        let visibleCompanies = Set(apiKeys.filter { !$0.isHidden }.compactMap { $0.company })
+        let visibleCompanies = Set(apiKeys.filter {
+            $0.modelContext === context && !$0.isDeleted && !$0.isHidden
+        }.compactMap { $0.company })
         var filtered = models.filter { model in
+            guard model.modelContext === context, !model.isDeleted else { return false }
             if HanlinCoreAIModelCatalogAdapter.isNative(model) { return true }
             if let company = model.company {
@@ -92,4 +95,9 @@
                 List {
                     modelsListSection
+                }
+                .task {
+                    do { try await HanlinModelVisibility.reconcileWhileMounted(in: context) }
+                    catch is CancellationError { return }
+                    catch { print("Model visibility refresh failed") }
                 }
             }
@@ -197,5 +205,5 @@
     // MARK: - 模型列表区块
     private var modelsListSection: some View {
-        ForEach(filteredModels, id: \.id) { model in
+        ForEach(filteredModels, id: \.persistentModelID) { model in
             ModelRowView(
                 model: model,
@@ -215,7 +223,4 @@
         }
         .onMove(perform: moveModel)
-        .onAppear {
-            initializeModelStates()
-        }
         .alert(String(localized: "API Key 缺失", bundle: HanlinLocalization.bundle), isPresented: $showAPIKeyError) {
             Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
@@ -244,13 +249,9 @@
         // 如果搜索词不为空，则循环查找并高亮
         if !trimmedSearch.isEmpty {
-            let lowerDisplayName = displayName.lowercased()
-            let lowerSearch = trimmedSearch.lowercased()
-            
-            // 从头到尾循环查找所有匹配区间
-            var startIndex = lowerDisplayName.startIndex
-            while let range = lowerDisplayName.range(
-                of: lowerSearch,
+            var startIndex = displayName.startIndex
+            while let range = displayName.range(
+                of: trimmedSearch,
                 options: .caseInsensitive,
-                range: startIndex..<lowerDisplayName.endIndex
+                range: startIndex..<displayName.endIndex
             ) {
                 // 将 String.Range 转成 NSRange，再映射到 AttributedString
@@ -273,16 +274,4 @@
     
     // MARK: - 数据更新方法
-    private func initializeModelStates() {
-        var hasChanges = false
-        for model in models {
-            let hasKey = hasValidAPIKey(for: model)
-            if !hasKey && !model.isHidden {
-                model.isHidden = true
-                hasChanges = true
-            }
-        }
-        if hasChanges { saveChanges() }
-    }
-    
     private func moveModel(from source: IndexSet, to destination: Int) {
         var reorderedModels = filteredModels
```

## AI_HLY/Views/Components/APISettingView.swift

Keep the first live row per company visible in query order until the matching sort completes. Each handle updates separately. The active scene task restarts after reactivation and cancels on dismissal. Keep the existing editor, typed URL, migration and toggle actions intact.

```diff
--- a/AI_HLY/Views/Components/APISettingView.swift
+++ b/AI_HLY/Views/Components/APISettingView.swift
@@ -51,13 +51,18 @@
     }
 
-    // 获取唯一厂商，并按完整拼音排序
+    @Environment(\.scenePhase) private var scenePhase
+    @State private var providerIDs: (order: HanlinProviderOrder, ids: [PersistentIdentifier])?
+    @State private var keyPresence: HanlinCredentialProbe.Result?
+
+    private var providerOrder: HanlinProviderOrder {
+        HanlinProviderOrder(apiKeys, in: modelContext)
+    }
+
+    private var keyProbe: HanlinCredentialProbe? {
+        scenePhase == .active ? HanlinCredentialProbe(apiKeys, in: modelContext) : nil
+    }
+
     private var sortedCompanies: [(company: String, key: APIKeys)] {
-        let uniqueCompanies = Dictionary(grouping: apiKeys, by: { $0.company })
-            .compactMapValues { $0.first } // 每个厂商只取一条数据
-        return uniqueCompanies.values.sorted { key1, key2 in
-            let pinyin1 = getPinyin(for: getCompanyName(for: key1))
-            let pinyin2 = getPinyin(for: getCompanyName(for: key2))
-            return pinyin1 < pinyin2
-        }.map { ( ($0.company ?? "Unknown"), $0) }
+        HanlinProviderOrder.rows(providerOrder.displayIDs(providerIDs), from: apiKeys, in: modelContext)
     }
     
@@ -79,5 +84,5 @@
                 .frame(maxWidth: .infinity, alignment: .center)
             }
-            ForEach(sortedCompanies, id: \.company) { company, key in
+            ForEach(sortedCompanies, id: \.key.persistentModelID) { company, key in
                 HStack {
                     // 按钮部分：只有允许配置 API 的才可点击进入编辑界面
@@ -131,8 +136,17 @@
                         .tint(.hanlinHLBlue)
                         // 当 API Key 无效时，不允许通过 Toggle 开启厂商
-                        .disabled(!hasValidAPIKey(for: key))
-                    }
-                }
-            }
+                        .disabled(!HanlinCredentialProbe.toggleEnabled(key, result: keyPresence, in: modelContext))
+                    }
+                }
+            }
+        }
+        .task(id: providerOrder) {
+            let order = providerOrder
+            guard let ids = try? await order.sortedIDs(), !Task.isCancelled else { return }
+            providerIDs = (order, ids)
+        }
+        .task(id: keyProbe) {
+            guard let probe = keyProbe else { keyPresence = nil; return }
+            await probe.observeAvailability { keyPresence = $0 }
         }
         .navigationTitle(String(localized: "模型厂商", bundle: HanlinLocalization.bundle))
```

## AI_HLY/ChatView.swift

Avoid duplicate model and user fetches, measure hydration and guard invalid rows. Keep the original legacy fallback even with pending edits.

```diff
--- a/AI_HLY/ChatView.swift
+++ b/AI_HLY/ChatView.swift
@@ -409,4 +409,7 @@
     
     private func handleOnAppear() {
+        let interval = HanlinOpeningMetrics.begin("ChatHydration")
+        defer { interval.end() }
+        guard !chatRecord.isDeleted else { return }
         hasLoadedModelCatalog = false
         loadHistoryMessages = true
@@ -415,15 +418,5 @@
         let messages: [ChatMessages] = chatRecord.messages ?? []
         
-        do {
-            let fetchDesc = FetchDescriptor<AllModels>(
-                sortBy: [ SortDescriptor(\AllModels.position, order: .forward) ]
-            )
-            self.modelTemp = try context.fetch(fetchDesc)
-        } catch {
-            print("Failed to fetch AllModels:", error)
-            self.modelTemp = []
-        }
-        
-        let feedbackEnabled = (try? context.fetch(FetchDescriptor<UserInfo>()).first?.outPutFeedBack) ?? true
+        let feedbackEnabled = userInfos.first?.outPutFeedBack ?? true
         
         // 同步参数设置
@@ -445,5 +438,4 @@
         // 对聊天记录和模型数据排序
         let sortedMessages = messages.sorted { $0.timestamp < $1.timestamp }
-        let firstVisibleModelIndex = HanlinDefaultChatPolicy.defaultModelIndex(in: modelTemp) ?? 0
         
         // 根据匹配消息决定加载数量
@@ -468,9 +460,10 @@
             synchronizeModelSelection()
         } else {
+            modelTemp = (try? HanlinApplicationModelAccess(context: context).orderedModels()) ?? []
             selectedModelIndex = chatRecord.useModel ?? -1
             if selectedModelIndex >= 0 && selectedModelIndex < modelTemp.count && modelTemp[selectedModelIndex].isHidden == false {
                 selectModel(at: selectedModelIndex)
             } else {
-                selectedModelIndex = firstVisibleModelIndex
+                selectedModelIndex = HanlinDefaultChatPolicy.defaultModelIndex(in: modelTemp) ?? 0
                 selectModel(at: selectedModelIndex)
             }
@@ -638,5 +631,6 @@
             readCurrentSelectedModelID: {
                 let models = currentModels.wrappedValue, index = currentModelIndex.wrappedValue
-                return models.indices.contains(index) ? models[index].id : nil
+                return models.indices.contains(index) && models[index].modelContext != nil && !models[index].isDeleted
+                    ? models[index].id : nil
             },
             onInputPreparationFailure: { error in
@@ -3283,5 +3277,6 @@
             return
         }
-        guard modelTemp.indices.contains(index) else { return }
+        guard modelTemp.indices.contains(index), modelTemp[index].modelContext === context,
+              !modelTemp[index].isDeleted else { return }
         do {
             let access = HanlinApplicationModelAccess(context: context)
```

## AI_HLY/SettingsView.swift

Use asynchronous presence results in the settings parent to avoid synchronous reads before the panels appear.

```diff
--- a/AI_HLY/SettingsView.swift
+++ b/AI_HLY/SettingsView.swift
@@ -28,13 +28,24 @@
     @Query var searchKeys: [SearchKeys]
     @Query var userInfos: [UserInfo]
+    @Environment(\.modelContext) private var modelContext
+    @Environment(\.scenePhase) private var scenePhase
+    @State private var modelPresence: HanlinCredentialProbe.Result?
+    @State private var searchPresence: HanlinCredentialProbe.Result?
     
     var body: some View {
         
-        let noAPIKeys = apiKeys
-            .filter { $0.company != "LOCAL" }
-            .allSatisfy { $0.isHidden || ($0.resolvedKey?.isEmpty ?? true) }
-        
-        let noSearchKeys = !searchKeys.contains {
-            $0.isUsing && ($0.company == "AUTOMATIC_KEYLESS" || !($0.resolvedKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true))
+        let enabled = apiKeys.filter {
+            $0.modelContext === modelContext && !$0.isDeleted && $0.company != "LOCAL" && !$0.isHidden
+        }
+        let active = searchKeys.filter {
+            $0.modelContext === modelContext && !$0.isDeleted && $0.isUsing
+        }
+        let modelProbe = scenePhase == .active ? HanlinCredentialProbe(enabled, in: modelContext) : nil
+        let searchProbe = scenePhase == .active ? HanlinCredentialProbe(active, in: modelContext) : nil
+        let noAPIKeys = modelPresence != nil && !enabled.contains {
+            modelPresence?.presence(of: $0, in: modelContext).isNonempty == true
+        }
+        let noSearchKeys = searchPresence != nil && !active.contains {
+            $0.company == "AUTOMATIC_KEYLESS" || searchPresence?.presence(of: $0, in: modelContext) == .present
         }
 
@@ -292,4 +303,12 @@
             }
             .sheet(isPresented: $showsModels) { ModelsView(isPresentedInSheet: true) }
+            .task(id: modelProbe) {
+                guard let modelProbe, let result = try? await modelProbe.resolve(), !Task.isCancelled else { return }
+                modelPresence = result
+            }
+            .task(id: searchProbe) {
+                guard let searchProbe, let result = try? await searchProbe.resolve(), !Task.isCancelled else { return }
+                searchPresence = result
+            }
             .onAppear {
                 nativeAssistantToolGroups = NativeToolCatalog.shared.settingsGroups()
```

## AI_HLY/Downstream/ChatInput/HanlinModelCatalogObserver.swift

Observe persistent identity too. Otherwise replacing a row with the same UUID can leave an invalid object in the chat cache.

```diff
--- a/AI_HLY/Downstream/ChatInput/HanlinModelCatalogObserver.swift
+++ b/AI_HLY/Downstream/ChatInput/HanlinModelCatalogObserver.swift
@@ -14,5 +14,5 @@
             .frame(width: 0, height: 0)
             .accessibilityHidden(true)
-            .onChange(of: models.map(\.id)) { _, _ in
+            .onChange(of: HanlinModelCatalogSelection.identities(models)) { _, _ in
                 onChange(models)
             }
```

## Description only

Image thumbnails are deferred. A later change would pass stored image data from `ChatView.swift:2368` to the bubble in `Views/Components/ChatViewComponents.swift:74,167,218`. Near line 330, prepare bounded thumbnails off main, cancel stale work on reuse and retain original bytes for open, copy and save at line 2029. This patch uses the existing initializer.

## Mac checks

Build the SDK, patch and tests under Swift 6 with SwiftData and PDFKit. Run the owner’s `originalSecuredSearchSelectionSurvivesUnavailableKeychain`, the automatic search migration tests, the existing creation and first-turn tests and the retained opening tests.

Compare cold and warm opens against `12b298f4e` using the same seeded simulator. Measure the host tap to the first accessible transcript, model row and provider button. Record sample counts, timeouts, medians and maxima. In Instruments, use `com.hanlin.ai` / `AssistantOpening`. Measure `SearchCredentialSelection` during preload and `ChatModelReadiness` at first Home appearance separately from any later Send. See `.reports/followups.md` for scope and remaining risks.

Hold a protected read open and verify local, plaintext and other protected toggles settle independently. Check that rows remain visible before sorting finishes, a typed URL survives migration, and unavailable handles retry after five seconds and on activation. Dismiss during retry. Cancel picker decoding and immediately reopen. Exercise locked credentials, rotation, first launch, save and rollback, deletion and replacement with the same UUID.
