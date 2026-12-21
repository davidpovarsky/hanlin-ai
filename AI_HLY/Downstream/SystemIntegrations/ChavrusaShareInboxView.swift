import HanlinPresentationKit
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptStore
import HanlinScriptExtensions
import QuickLook
import SwiftUI

struct ChavrusaShareInboxView: View {
    let platform: HanlinScriptingPlatform
    var useInChat: ((UUID) async throws -> Void)? = nil
    @State private var batches: [HanlinShareBatch] = []
    @State private var legacyItems: [ChavrusaSharedItem] = []
    @State private var hasUnreadableItems = false
    @State private var loadFailed = false
    @State private var hasLoaded = false
    @State private var previewFile: URL?
    @State private var packageImport: HanlinOwnedPackageImport?
    @State private var ownedPackageImport: HanlinOwnedPackageImport?
    @State private var packageIngress = HanlinPackageIngressCoordinator.shared
    @State private var preparingPackage = false
    @State private var packagePreparationTask: Task<Void, Never>?
    @State private var receipts: [UUID: HanlinInvocationReceipt] = [:]
    @State private var commands: [UUID: HanlinScriptResumeCommand] = [:]
    @State private var submitting: Set<UUID> = []
    @State private var actionFailed = false
    @State private var draftTask: Task<Void, Never>?
    @State private var preparingDraft: UUID?
    @State private var draftFailed = false
    @State private var draftFailure = ""
    @State private var removal: Removal?
    @State private var showsRemovalConfirmation = false
    @State private var retrySelection: (batchID: UUID, target: ChavrusaShareActionTarget)?
    @State private var showsRetryConfirmation = false
    @State private var unavailableFiles: Set<UUID> = []
    @State private var removalFailed = false

    private enum Removal {
        case batch(UUID), legacy(UUID)
    }

    var body: some View {
        List {
            if !hasLoaded && !loadFailed {
                Section {
                    ProgressView {
                        Text("Loading shared items…", bundle: HanlinLocalization.bundle)
                    }
                }
            }
            if hasLoaded && batches.isEmpty && legacyItems.isEmpty && !loadFailed && !hasUnreadableItems {
                Section {
                    Text("No shared items yet", bundle: HanlinLocalization.bundle)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-share-empty")
                }
            }
            if loadFailed || hasUnreadableItems {
                Section {
                    Label(hanlin: "Some shared items are unavailable.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            if !platform.resumeCommandRejections.isEmpty {
                Section {
                    Label(hanlin: "Some saved actions couldn’t be read.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("hanlin-pending-action-warning")
                }
            }
            ForEach(batches) { batch in
                Section {
                    ForEach(batch.items) { item in
                        sharedItem(item, in: batch)
                    }
                    if let useInChat {
                        Button {
                            preparingDraft = batch.id
                            draftTask = Task {
                                defer { preparingDraft = nil; draftTask = nil }
                                do { try await useInChat(batch.id) }
                                catch is CancellationError { }
                                catch {
                                    draftFailure = (error as? ChavrusaShareDraftError)?.errorDescription
                                        ?? String(localized: "The shared items could not be added. Your draft and the original items were kept.", bundle: HanlinLocalization.bundle)
                                    draftFailed = true
                                }
                            }
                        } label: {
                            Label(hanlin: "Add to draft", systemImage: "text.badge.plus")
                        }
                        .disabled(preparingDraft != nil)
                        .accessibilityIdentifier("hanlin-share-add-draft-" + batch.id.uuidString.lowercased())
                    } else {
                        deliveryControls(for: batch)
                    }
                } header: {
                    HStack {
                        Text(batch.createdAt, style: .date)
                        Spacer()
                        Menu {
                            Button(hanlin: "Remove from Shared Items", role: .destructive) {
                                removal = .batch(batch.id)
                                showsRemovalConfirmation = true
                            }
                            .disabled(!canRemove(batch.id))
                        } label: {
                            Label(hanlin: "Shared item actions", systemImage: "ellipsis")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityIdentifier("hanlin-share-options-" + batch.id.uuidString.lowercased())
                        .accessibilityValue(batchAccessibilitySummary(batch))
                    }
                }
            }
            if !legacyItems.isEmpty {
                Section {
                    ForEach(legacyItems) { item in
                        legacyItem(item)
                            .swipeActions(allowsFullSwipe: false) {
                                Button(hanlin: "Remove", role: .destructive) {
                                    removal = .legacy(item.id)
                                    showsRemovalConfirmation = true
                                }
                            }
                            .contextMenu {
                                Button(hanlin: "Remove from Shared Items", role: .destructive) {
                                    removal = .legacy(item.id)
                                    showsRemovalConfirmation = true
                                }
                            }
                    }
                }
            }
        }
        .navigationTitle(Text("Shared Items", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier(hasLoaded ? "hanlin-share-inbox" : "hanlin-share-inbox-loading")
        .task {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
            if let raw = ProcessInfo.processInfo.environment["HANLIN_SHARE_DRAFT_ACCEPTANCE_ID"],
               let nonce = UUID(uuidString: raw) {
                do { try await ChavrusaShareInbox.shared.seedDraftAcceptanceIfRequested(nonce) }
                catch { loadFailed = true; return }
            }
#endif
            await reload()
        }
        .onDisappear {
            draftTask?.cancel()
            packagePreparationTask?.cancel()
        }
        .confirmationDialog(Text("Shared Items removal confirmation", bundle: HanlinLocalization.bundle),
                            isPresented: $showsRemovalConfirmation, titleVisibility: .visible) {
            Button(hanlin: "Remove", role: .destructive) {
                guard let selected = removal else { return }
                removal = nil
                Task { await remove(selected) }
            }
            Button(hanlin: "Cancel", role: .cancel) { removal = nil }
        } message: {
            Text("Original files and completed action results are kept.", bundle: HanlinLocalization.bundle)
        }
        .confirmationDialog(Text("Run this action again?", bundle: HanlinLocalization.bundle),
                            isPresented: $showsRetryConfirmation, titleVisibility: .visible) {
            Button(hanlin: "Try again") {
                guard let selected = retrySelection else { return }
                retrySelection = nil
                retry(selected.batchID, target: selected.target)
            }
            Button(hanlin: "Cancel", role: .cancel) { retrySelection = nil }
        }
        .alert(Text("Couldn’t remove shared item", bundle: HanlinLocalization.bundle), isPresented: $removalFailed) {
            Button(hanlin: "OK", role: .cancel) {}
        } message: {
            Text("The item was kept. Try again after its action has stopped.", bundle: HanlinLocalization.bundle)
        }
        .alert(Text("Couldn’t add shared items", bundle: HanlinLocalization.bundle), isPresented: $draftFailed) {
            Button(hanlin: "OK", role: .cancel) {}
        } message: { Text(draftFailure) }
        .task(id: observedInvocationIDs) {
            guard !observedInvocationIDs.isEmpty else { return }
            // Observe durable receipts only while this screen is visible. A
            // running receipt is never presented as successful completion.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                refreshReceipts()
            }
        }
        .refreshable { await reload() }
        .quickLookPreview($previewFile)
        .sheet(item: $packageImport, onDismiss: {
            if let selection = ownedPackageImport {
                ownedPackageImport = nil
                packageIngress.finish(selection)
            }
            Task { await reload() }
        }) { selection in
            NavigationStack {
                ScriptingPackageImportView(platform: platform, initialImportURL: selection.archive,
                    onInstalled: { packageImport = nil })
            }
        }
        .alert(Text("The action could not be submitted", bundle: HanlinLocalization.bundle), isPresented: $actionFailed) {
            Button(hanlin: "OK", role: .cancel) {}
        } message: {
            Text("The saved items were kept. Refresh to check the original action’s status before trying again.", bundle: HanlinLocalization.bundle)
        }
    }

    private var observedInvocationIDs: [UUID] {
        receipts.values.filter { !$0.status.isTerminal }.map(\.invocationID)
            .sorted { $0.uuidString < $1.uuidString }
    }

    @ViewBuilder private func sharedItem(_ item: HanlinShareItem, in batch: HanlinShareBatch) -> some View {
        switch item.content {
        case .text, .url:
            Label {
                Text(item.text ?? "").textSelection(.enabled)
            } icon: {
                Image(systemName: item.content == .url ? "link" : "text.alignleading")
            }
        case .file:
            Button {
                let isPackage = HanlinSharedPackageAdmission.isCandidate(item)
                if isPackage {
                    guard !preparingPackage else { return }
                    preparingPackage = true
                }
                let task = Task { @MainActor in
                    defer {
                        if isPackage {
                            preparingPackage = false
                            packagePreparationTask = nil
                        }
                    }
                    do {
                        if isPackage {
                            try Task.checkCancellation()
                            if let selection = try await packageIngress.claim(batchID: batch.id, itemID: item.id, platform: platform) {
                                ownedPackageImport = selection
                                packageImport = selection
                                unavailableFiles.remove(item.id)
                                return
                            }
                            try Task.checkCancellation()
                        }
                        let file = try await ChavrusaShareInbox.shared.ownedFile(batchID: batch.id, itemID: item.id)
                        if isPackage { try Task.checkCancellation() }
                        previewFile = file
                        unavailableFiles.remove(item.id)
                    } catch {
                        if !isPackage || !Task.isCancelled { unavailableFiles.insert(item.id) }
                    }
                }
                if isPackage { packagePreparationTask = task }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name ?? String(localized: "Shared file", bundle: HanlinLocalization.bundle))
                        if unavailableFiles.contains(item.id) {
                            Text("File unavailable", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.caption).foregroundStyle(.secondary)
                        } else if let bytes = item.bytes {
                            Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                                .font(HanlinTypography.caption).foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: HanlinSharedPackageAdmission.isCandidate(item) ? "shippingbox" : "doc")
                }
            }
            .disabled(preparingPackage)
            .accessibilityIdentifier("hanlin-share-file-\(item.id.uuidString.lowercased())")
        case .rejected:
            Label(hanlin: "Item unavailable", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
        }
    }

    private func legacyItem(_ item: ChavrusaSharedItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let text = item.text, !text.isEmpty {
                Label { Text(text).textSelection(.enabled) } icon: { Image(systemName: "text.alignleading") }
            } else if let url = item.url, !url.isFileURL {
                Label { Text(url.absoluteString).textSelection(.enabled) } icon: { Image(systemName: "link") }
            } else {
                Label(item.fileName.map { ($0 as NSString).lastPathComponent }
                      ?? String(localized: "Shared file", bundle: HanlinLocalization.bundle), systemImage: "doc")
                Text("File unavailable", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.caption).foregroundStyle(.secondary)
            }
            Text(item.createdAt, style: .date)
                .font(HanlinTypography.caption).foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("hanlin-share-legacy-" + item.id.uuidString.lowercased())
    }

    private func batchAccessibilitySummary(_ batch: HanlinShareBatch) -> String {
        let summary = batch.items.compactMap { $0.text ?? $0.name }.first { !$0.isEmpty }
            ?? String(localized: "Shared Items", bundle: HanlinLocalization.bundle)
        return String(summary.prefix(120))
    }

    private func canRemove(_ id: UUID) -> Bool {
        !loadFailed && preparingDraft != id && !submitting.contains(id)
            && (receipts[id]?.status.isTerminal ?? true)
    }

    private func remove(_ selected: Removal) async {
        do {
            switch selected {
            case let .batch(id):
                guard canRemove(id), try platform.resumeReceipt(id)?.status.isTerminal != false else {
                    removalFailed = true
                    return
                }
                try await ChavrusaShareInbox.shared.removeBatchFromInbox(id)
            case let .legacy(id):
                try await ChavrusaShareInbox.shared.removeLegacyItemFromInbox(id)
            }
            await reload()
        } catch { removalFailed = true }
    }

    private func permitsRetry(_ receipt: HanlinInvocationReceipt) -> Bool {
        guard receipt.failure != .interruptedOutcomeUnknown else { return false }
        return [.failed, .cancelled, .expired, .stale].contains(receipt.status)
    }

    private func retry(_ batchID: UUID, target: ChavrusaShareActionTarget) {
        guard !submitting.contains(batchID) else { return }
        submitting.insert(batchID)
        Task {
            defer { submitting.remove(batchID) }
            do {
                guard let receipt = try platform.resumeReceipt(batchID), permitsRetry(receipt),
                      platform.shareActionTargets.contains(target) else {
                    throw HanlinInvocationQueueError.invalidTransition
                }
                let successor = try await ChavrusaShareInbox.shared.retryBatch(batchID)
                // Retries re-enter the original dispatcher; its immutable ID and
                // generation checks prevent a second execution from repeated taps.
                try await platform.submitShareBatch(successor.id, to: target)
                await reload()
            } catch {
                actionFailed = true
                await reload()
            }
        }
    }

    @ViewBuilder private func deliveryControls(for batch: HanlinShareBatch) -> some View {
        if let receipt = receipts[batch.id] {
            LabeledContent(hanlin: "Action status", value: statusText(receipt))
                .accessibilityIdentifier("hanlin-share-status-\(batch.id.uuidString.lowercased())")
            if let command = commands[batch.id], let target = platform.shareActionTargets.first(where: {
                $0.identity == command.invocation.identity && $0.actionID.rawValue == command.invocation.entityID
            }) {
                Text(target.title)
                    .font(HanlinTypography.caption).textSelection(.enabled)
            }
            if let value = receipt.value, let text = resultText(value) {
                DisclosureGroup {
                    Text(text).textSelection(.enabled)
                } label: {
                    Text("Result", bundle: HanlinLocalization.bundle)
                }
            }
            if !receipt.status.isTerminal && !receipt.cancellationRequested {
                Button(hanlin: "Cancel action", role: .destructive) {
                    do { try platform.cancelResumeCommand(batch.id); refreshReceipts() }
                    catch { actionFailed = true }
                }
            }
            if permitsRetry(receipt) && !platform.shareActionTargets.isEmpty {
                Menu(hanlin: "Try again") {
                    ForEach(platform.shareActionTargets) { target in
                        Button(target.title) {
                            retrySelection = (batch.id, target)
                            showsRetryConfirmation = true
                        }
                    }
                }
                .disabled(submitting.contains(batch.id))
                .accessibilityIdentifier("hanlin-share-retry-" + batch.id.uuidString.lowercased())
            }
        } else if !platform.shareActionTargets.isEmpty {
            Menu(hanlin: "Choose MiniApp action") {
                ForEach(platform.shareActionTargets) { target in
                    Button(target.title) {
                        submitting.insert(batch.id)
                        Task {
                            defer { submitting.remove(batch.id); refreshReceipts() }
                            do { try await platform.submitShareBatch(batch.id, to: target) }
                            catch { actionFailed = true }
                        }
                    }
                }
            }
            .disabled(submitting.contains(batch.id))
            .accessibilityIdentifier("hanlin-share-choose-\(batch.id.uuidString.lowercased())")
        }
    }

    private func resultText(_ value: HanlinValue) -> String? {
        switch value {
        case .null: return nil
        case let .string(text): return text
        case let .data(data): return ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
        default:
            guard let data = try? value.jsonValue().canonicalJSONData() else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }

    private func statusText(_ receipt: HanlinInvocationReceipt) -> String {
        if receipt.cancellationRequested && !receipt.status.isTerminal { return String(localized: "Cancelling…", bundle: HanlinLocalization.bundle) }
        switch receipt.status {
        case .queued: return String(localized: "Waiting", bundle: HanlinLocalization.bundle)
        case .running: return String(localized: "Running", bundle: HanlinLocalization.bundle)
        case .succeeded: return String(localized: "Completed", bundle: HanlinLocalization.bundle)
        case .cancelled: return String(localized: "Cancelled", bundle: HanlinLocalization.bundle)
        case .expired: return String(localized: "Expired", bundle: HanlinLocalization.bundle)
        case .stale: return String(localized: "MiniApp changed", bundle: HanlinLocalization.bundle)
        case .needsForeground: return String(localized: "Open the target app to continue", bundle: HanlinLocalization.bundle)
        case .deferred: return String(localized: "Action interrupted", bundle: HanlinLocalization.bundle)
        case .failed: return String(localized: "Action failed", bundle: HanlinLocalization.bundle)
        case .acknowledged: return String(localized: "Acknowledged", bundle: HanlinLocalization.bundle)
        }
    }

    private func refreshReceipts() {
        do {
            var updatedReceipts: [UUID: HanlinInvocationReceipt] = [:]
            var updatedCommands: [UUID: HanlinScriptResumeCommand] = [:]
            for batch in batches {
                updatedReceipts[batch.id] = try platform.resumeReceipt(batch.id)
                updatedCommands[batch.id] = try platform.submittedResumeCommand(batch.id)
            }
            receipts = updatedReceipts
            commands = updatedCommands
        } catch { loadFailed = true }
    }

    private func reload() async {
        defer { hasLoaded = true }
        do {
            let scan = try await ChavrusaShareInbox.shared.pendingBatches()
            batches = scan.batches.sorted { $0.createdAt > $1.createdAt }
            hasUnreadableItems = !scan.rejected.isEmpty
            legacyItems = try await ChavrusaShareInbox.shared.pendingItems().sorted { $0.createdAt > $1.createdAt }
            loadFailed = false
            refreshReceipts()
        } catch { loadFailed = true }
    }
}
