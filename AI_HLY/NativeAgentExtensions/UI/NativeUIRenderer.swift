import HanlinAgentActivityCore
import HanlinChatUI
import HanlinLocalization
import HanlinRichUI
//
//  NativeUIRenderer.swift
//  AI_HLY
//
//  Provider-neutral compact and expanded rendering for Native UI tool results.
//

import SwiftUI
import QuickLook
import UIKit

enum NativeUIPresentationMode: String {
    case compact
    case expanded
}

struct NativeUIExpandedPayload: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let blocks: [NativeUIBlock]
}

struct NativeUIToolResultContainer: View {
    let blocks: [NativeUIBlock]
    let temporaryRecord: Bool
    var containerWidth: CGFloat = 0
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    @State private var sheetPayload: NativeUIExpandedPayload?
    @State private var fullScreenPayload: NativeUIExpandedPayload?

    private var effectiveWidth: CGFloat {
        containerWidth > 0 ? containerWidth : UIScreen.main.bounds.width
    }

    private var canExpand: Bool {
        blocks.contains { ($0.allowsExpansion ?? true) && $0.hasExpandableContent }
    }

    private var expandedPresentation: NativeUIExpandedPresentation {
        blocks.compactMap(\.preferredExpandedPresentation).first ?? .sheet
    }

    private var title: String {
        blocks.compactMap(\.title).first ?? String(localized: "Tool Result", bundle: HanlinLocalization.bundle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NativeUIRenderer(
                blocks: blocks,
                presentationMode: .compact,
                onLaunchRequest: onLaunchRequest
            )
            .frame(maxHeight: 220, alignment: .top)
            .clipped()

            if canExpand {
                HStack {
                    Spacer()
                    Button {
                        openExpandedPresentation()
                    } label: {
                        Image(systemName: "arrow.down.backward.and.arrow.up.forward")
                            .font(HanlinTypography.fixed(size: 16, weight: .medium))
                            .foregroundColor(temporaryRecord ? .primary : .hanlinHLBluefont)
                            .padding(8)
                            .background(BlurView(style: .systemUltraThinMaterial))
                            .clipShape(Circle())
                            .shadow(color: temporaryRecord ? .primary : .hanlinHLBlue, radius: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .cornerRadius(20)
        .background(
            BlurView(style: .systemThinMaterial)
                .cornerRadius(20)
                .shadow(color: temporaryRecord ? .primary : .hanlinHLBlue, radius: 1)
        )
        .frame(maxWidth: effectiveWidth * 0.95, alignment: .leading)
        .foregroundColor(temporaryRecord ? .primary : .hanlinHLBluefont)
        .sheet(item: $sheetPayload) { payload in
            NativeUIExpandedView(payload: payload, onLaunchRequest: onLaunchRequest)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $fullScreenPayload) { payload in
            NativeUIExpandedView(payload: payload, onLaunchRequest: onLaunchRequest)
        }
        .onAppear {
            logPresentation("native_ui_compact_displayed", mode: .compact)
        }
    }

    private func openExpandedPresentation() {
        let payload = NativeUIExpandedPayload(title: title, blocks: blocks)
        switch expandedPresentation {
        case .sheet:
            sheetPayload = payload
        case .fullScreen:
            fullScreenPayload = payload
        }
        NativeToolTraceLogger.shared.log(
            "native_ui_expanded_opened",
            presentationFields(mode: .expanded).merging(
                ["presentation": expandedPresentation.rawValue],
                uniquingKeysWith: { _, new in new }
            )
        )
    }

    private func logPresentation(_ event: String, mode: NativeUIPresentationMode) {
        NativeToolTraceLogger.shared.log(event, presentationFields(mode: mode))
    }

    private func presentationFields(mode: NativeUIPresentationMode) -> [String: Any] {
        [
            "presentationMode": mode.rawValue,
            "blockCount": blocks.count,
            "blockTypes": blocks.map { $0.type.rawValue },
            "itemCount": blocks.reduce(0) { $0 + $1.recursiveItemCount },
            "compactItemCount": blocks.reduce(0) {
                $0 + min($1.items.count, $1.compactItemLimit ?? 4)
            }
        ]
    }
}

private struct NativeUIExpandedView: View {
    let payload: NativeUIExpandedPayload
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                NativeUIRenderer(
                    blocks: payload.blocks,
                    presentationMode: .expanded,
                    onLaunchRequest: onLaunchRequest
                )
                .padding()
            }
            .navigationTitle(payload.title)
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
        .onDisappear {
            NativeToolTraceLogger.shared.log(
                "native_ui_expanded_closed",
                [
                    "blockCount": payload.blocks.count,
                    "blockTypes": payload.blocks.map { $0.type.rawValue },
                    "itemCount": payload.blocks.reduce(0) { $0 + $1.recursiveItemCount }
                ]
            )
        }
    }
}

struct NativeUIRenderer: View {
    let blocks: [NativeUIBlock]
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    init(
        blocks: [NativeUIBlock],
        presentationMode: NativeUIPresentationMode,
        onLaunchRequest: ((NativeAppLaunchRequest) -> Void)? = nil
    ) {
        self.blocks = blocks
        self.presentationMode = presentationMode
        self.onLaunchRequest = onLaunchRequest
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks) { block in
                NativeUIBlockView(
                    block: block,
                    presentationMode: presentationMode,
                    onLaunchRequest: onLaunchRequest
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NativeUIBlockView: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var body: some View {
        switch block.type {
        case .text:
            if let body = block.body {
                Text(body)
                    .lineLimit(presentationMode == .compact ? block.compactLineLimit ?? 8 : nil)
                    .nativeTextSelection(presentationMode == .expanded)
            }
        case .markdown:
            NativeMarkdownText(
                block.body ?? "",
                lineLimit: presentationMode == .compact ? block.compactLineLimit ?? 8 : nil,
                isSelectable: presentationMode == .expanded
            )
        case .card, .source, .wikipediaSummary, .calculation, .error:
            NativeCardView(
                block: block,
                presentationMode: presentationMode,
                onLaunchRequest: onLaunchRequest
            )
        case .searchResults:
            NativeSearchResultsView(
                block: block,
                presentationMode: presentationMode,
                onLaunchRequest: onLaunchRequest
            )
        case .keyValueList:
            NativeKeyValueListView(
                block: block,
                presentationMode: presentationMode,
                onLaunchRequest: onLaunchRequest
            )
        }
    }
}

extension EnvironmentValues {
    @Entry var hanlinResultProfile: ToolPresentationProfile? = nil
}

struct HanlinResultIcon: View {
    @Environment(\.hanlinResultProfile) private var profile
    let fallback: String

    var body: some View {
        if let profile {
            HanlinToolIdentityIcon(key: profile.resolvedIconKey, symbol: profile.activity.systemImage,
                                   icons: profile.activity.icons, size: 22)
        } else {
            Image(systemName: fallback)
        }
    }
}

private struct NativeCardView: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                NativeUIEmbeddedMap(block: block, presentationMode: presentationMode)
                if let subtitle = block.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(presentationMode == .compact ? 2 : nil)
                        .nativeTextSelection(presentationMode == .expanded)
                }
                if let body = block.body, !body.isEmpty {
                    NativeMarkdownText(
                        body,
                        lineLimit: presentationMode == .compact ? block.compactLineLimit ?? 8 : nil,
                        isSelectable: presentationMode == .expanded
                    )
                }
                NativeUIEmbeddedImage(block: block, presentationMode: presentationMode)
                if let file = block.file {
                    NativeRetainedFileRow(reference: file, onLaunchRequest: onLaunchRequest)
                }
                if !block.keyValues.isEmpty {
                    NativeKeyValueRows(block: block, presentationMode: presentationMode)
                }
                if !block.items.isEmpty {
                    NativeUIItemRows(block: block, presentationMode: presentationMode,
                        onLaunchRequest: onLaunchRequest)
                }
                NativeActionControlGroup(actions: block.actions, onLaunchRequest: onLaunchRequest)
                if !block.children.isEmpty {
                    NativeUIRenderer(
                        blocks: presentationMode == .compact
                            ? Array(block.children.prefix(max(0, block.compactItemLimit ?? 4)))
                            : block.children,
                        presentationMode: presentationMode,
                        onLaunchRequest: onLaunchRequest
                    )
                }
                if let footnote = block.footnote, !footnote.isEmpty {
                    Text(footnote)
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(presentationMode == .compact ? 2 : nil)
                        .nativeTextSelection(presentationMode == .expanded)
                }
            }
        } label: {
            Label {
                Text(block.title ?? defaultTitle(for: block.type))
            } icon: {
                HanlinResultIcon(fallback: block.systemImage ?? defaultSystemImage(for: block.type))
            }
        }
    }

    private func defaultTitle(for type: NativeUIBlockType) -> String {
        switch type {
        case .source: return String(localized: "Source", bundle: HanlinLocalization.bundle)
        case .wikipediaSummary: return "Wikipedia"
        case .calculation: return String(localized: "Calculation", bundle: HanlinLocalization.bundle)
        case .error: return String(localized: "Error", bundle: HanlinLocalization.bundle)
        default: return String(localized: "Result", bundle: HanlinLocalization.bundle)
        }
    }

    private func defaultSystemImage(for type: NativeUIBlockType) -> String {
        switch type {
        case .source: return "book.closed"
        case .wikipediaSummary: return "globe"
        case .calculation: return "function"
        case .error: return "exclamationmark.triangle"
        default: return "sparkles"
        }
    }
}

private struct NativeSearchResultsView: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if let subtitle = block.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(presentationMode == .compact ? 1 : nil)
                }

                NativeUIItemRows(block: block, presentationMode: presentationMode,
                    onLaunchRequest: onLaunchRequest)

                NativeActionControlGroup(actions: block.actions, onLaunchRequest: onLaunchRequest)
            }
        } label: {
            Label(
                block.title ?? String(localized: "Search Results", bundle: HanlinLocalization.bundle),
                systemImage: block.systemImage ?? "magnifyingglass"
            )
        }
    }
}

/// Both original card presentations share the same native map component.
/// A result ID is the lifetime boundary; changing geometry within that result
/// uses HanlinMapView's original snapshot reconciliation. This surface has no
/// launch callback, location request, provider lookup or automatic Open action.
struct NativeUIEmbeddedMap: View {
    let block: NativeUIBlock
    var presentationMode: NativeUIPresentationMode = .expanded

    var body: some View {
        if let content = block.mapPresentation {
            HanlinMapView(content: content)
                .frame(maxWidth: .infinity)
                .frame(height: presentationMode == .compact ? 160 : 420)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .id(block.id)
        }
    }
}

/// The same image surface serves legacy, modern and expanded native cards.
struct NativeUIEmbeddedImage: View {
    let block: NativeUIBlock
    var presentationMode: NativeUIPresentationMode = .expanded

    private struct LegacyRequest: Equatable {
        let blockID: String
        let dataURI: String
    }

    private struct LegacyPreview {
        let request: LegacyRequest
        let generation: UUID
        let image: UIImage
    }

    @State private var legacyPreview: LegacyPreview?
    @State private var legacyGeneration = UUID()

    private var legacyRequest: LegacyRequest? {
        guard let value = block.legacyInlineImageDataURI else { return nil }
        return LegacyRequest(blockID: block.id, dataURI: value)
    }

    var body: some View {
        Group {
            if let analysis = block.imageAnalysis {
                NativeUIImageAnalysisView(analysis: analysis, presentationMode: presentationMode)
            } else if let base64 = block.embeddedImageBase64,
               let data = Data(base64Encoded: base64), let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable().scaledToFit()
                    .accessibilityLabel(block.title ?? String(localized: "Image", bundle: HanlinLocalization.bundle))
            } else if let request = legacyRequest {
                if let preview = legacyPreview, preview.request == request,
                   preview.generation == legacyGeneration {
                    Image(uiImage: preview.image)
                        .resizable().scaledToFit()
                        .accessibilityLabel(block.title ?? String(localized: "Image", bundle: HanlinLocalization.bundle))
                } else {
                    // Keep the original task mounted while its off-main decoder
                    // prepares this source; unavailable input contributes no image.
                    Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
                }
            }
        }
        .task(id: legacyRequest) {
            let request = legacyRequest
            let generation = UUID()
            legacyGeneration = generation
            legacyPreview = nil
            guard let request else { return }
            do {
                let preview = try await NativeUIImagePreviewDecoder.readLegacyDataURI(request.dataURI)
                try Task.checkCancellation()
                guard legacyGeneration == generation else { return }
                let image = try preview.image()
                try Task.checkCancellation()
                guard legacyGeneration == generation else { return }
                legacyPreview = LegacyPreview(request: request, generation: generation, image: image)
            } catch {
                // Invalid, denied or cancelled historical input stays unavailable.
                // It must not borrow another source, acquire a file or start a fetch.
            }
        }
        .onDisappear {
            legacyGeneration = UUID()
            legacyPreview = nil
        }
    }
}

struct NativeUIItemRows: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    private var visibleItems: [NativeUIListItem] {
        presentationMode == .compact
            ? Array(block.items.prefix(max(0, block.compactItemLimit ?? 4)))
            : block.items
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(visibleItems) { item in
                if presentationMode == .compact {
                    compactItem(item)
                } else {
                    expandedItem(item)
                }
            }
            if presentationMode == .compact, block.items.count > visibleItems.count {
                Text(String(format: String(localized: "%lld more results", bundle: HanlinLocalization.bundle),
                    Int64(block.items.count - visibleItems.count)))
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func compactItem(_ item: NativeUIListItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(item.title).lineLimit(2)
            } icon: {
                Image(systemName: block.systemImage ?? "magnifyingglass")
            }
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let body = item.body, !body.isEmpty {
                NativeMarkdownText(body, lineLimit: 3, isSelectable: false)
                    .font(HanlinTypography.subheadline)
            }
            NativeActionControlGroup(
                actions: item.actions + defaultActions(for: item),
                onLaunchRequest: onLaunchRequest
            )
        }
        .padding(.vertical, 4)
    }

    private func expandedItem(_ item: NativeUIListItem) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if let body = item.body, !body.isEmpty {
                    NativeMarkdownText(body, lineLimit: nil, isSelectable: true)
                }
                NativeActionControlGroup(
                    actions: item.actions + defaultActions(for: item),
                    onLaunchRequest: onLaunchRequest
                )
            }
        } label: {
            Label(item.title, systemImage: block.systemImage ?? "magnifyingglass")
        }
    }

    private func defaultActions(for item: NativeUIListItem) -> [NativeUIAction] {
        guard let url = item.url,
              !item.actions.contains(where: { $0.type == .openURL }) else { return [] }
        return [
            NativeUIAction(
                type: .openURL,
                title: String(localized: "Open", bundle: HanlinLocalization.bundle),
                systemImage: "safari",
                url: url
            )
        ]
    }
}

private struct NativeKeyValueListView: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                NativeKeyValueRows(block: block, presentationMode: presentationMode)
                NativeActionControlGroup(actions: block.actions, onLaunchRequest: onLaunchRequest)
            }
        } label: {
            if let title = block.title {
                Label(title, systemImage: block.systemImage ?? "list.bullet.rectangle")
            }
        }
    }
}

private struct NativeKeyValueRows: View {
    let block: NativeUIBlock
    let presentationMode: NativeUIPresentationMode

    private var values: [NativeUIKeyValue] {
        presentationMode == .compact
            ? Array(block.keyValues.prefix(max(0, block.compactItemLimit ?? 4)))
            : block.keyValues
    }

    var body: some View {
        ForEach(values) { pair in
            LabeledContent(pair.key) {
                Text(pair.value)
                    .multilineTextAlignment(.leading)
                    .lineLimit(presentationMode == .compact ? 2 : nil)
                    .nativeTextSelection(presentationMode == .expanded)
            }
        }
    }
}

struct NativeActionControlGroup: View {
    let actions: [NativeUIAction]
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var body: some View {
        if !actions.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(actions) { action in
                        NativeActionButton(action: action, onLaunchRequest: onLaunchRequest)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct NativeRetainedFileRow: View {
    let reference: NativeUIFileReference
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    var showsMetadata = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsMetadata {
                Label(reference.fileName, systemImage: "doc")
                    .font(HanlinTypography.headline)
                    .textSelection(.enabled)
                Text(reference.mimeType + " · " + ByteCountFormatter.string(
                    fromByteCount: Int64(reference.byteCount), countStyle: .file))
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
            }
            NativeActionControlGroup(actions: [
                NativeUIAction(id: "preview-" + reference.sha256, type: .previewFile,
                    title: NativeResultText.value("nativeResults.previewFile"), file: reference),
                NativeUIAction(id: "share-" + reference.sha256, type: .shareFile,
                    title: NativeResultText.value("nativeResults.shareFile"), file: reference)
            ], onLaunchRequest: onLaunchRequest)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-retained-file-" + reference.sha256)
    }
}

private struct NativeFileSharePayload: Identifiable {
    let id = UUID()
    let url: URL
}

struct NativeActionButton: View {
    let action: NativeUIAction
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?

    @Environment(\.openURL) private var openURL
    @Environment(\.nativeUIRetainedFileAccess) private var fileAccess
    @State private var fileTask: Task<Void, Never>?
    @State private var resolvingFile = false
    @State private var previewFile: URL?
    @State private var sharingFile: NativeFileSharePayload?
    @State private var fileError = ""
    @State private var showsFileError = false
    @State private var showsURLError = false
    @State private var nativeActionError: String?

    var body: some View {
        Button {
            perform(action)
        } label: {
            HStack(spacing: 6) {
                if resolvingFile { ProgressView().controlSize(.mini) }
                Label(action.title, systemImage: action.systemImage ?? defaultSystemImage)
            }
        }
        .disabled(resolvingFile)
        .quickLookPreview($previewFile)
        .sheet(item: $sharingFile) { payload in
            ActivityViewController(activityItems: [payload.url])
        }
        .alert(Text(NativeResultText.value(showsURLError
            ? "nativeResults.openURLFailureTitle"
            : nativeActionError != nil ? "nativeResults.nativeActionFailureTitle" : "nativeResults.fileUnavailable")), isPresented: showsActionError) {
            Button(String(localized: "OK", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(showsURLError ? NativeResultText.value("nativeResults.openURLFailureMessage") : nativeActionError ?? fileError)
        }
        .onDisappear { fileTask?.cancel() }
    }

    private var showsActionError: Binding<Bool> {
        Binding(
            get: { showsFileError || showsURLError || nativeActionError != nil },
            set: { isPresented in
                if !isPresented {
                    showsFileError = false
                    showsURLError = false
                    nativeActionError = nil
                }
            }
        )
    }

    private var defaultSystemImage: String {
        switch action.type {
        case .openURL: return "arrow.up.right.square"
        case .copyText: return "doc.on.doc"
        case .nativeAppAction, .openAppRoute: return "arrow.up.forward.app"
        case .previewFile: return "doc.text.magnifyingglass"
        case .shareFile: return "square.and.arrow.up"
        }
    }

    private func perform(_ action: NativeUIAction) {
        switch action.type {
        case .openURL:
            guard let urlString = action.url, let url = URL(string: urlString) else { return }
            openURL(url) { accepted in
                if !accepted { showsURLError = true }
            }
        case .copyText:
            UIPasteboard.general.string = action.text ?? action.url ?? ""
        case .openAppRoute:
            guard let route = action.route else { return }
            onLaunchRequest?(
                NativeAppRouter().launchRequest(
                    route: route,
                    presentationStyle: action.presentationStyle ?? .fullScreen
                )
            )
        case .nativeAppAction:
            guard let nativeAction = action.nativeAction else { return }
            Task {
                let platform = NativeAppPlatformServices.default(
                    appID: nativeAction.appID ?? nativeAction.route?.appID,
                    modelContext: nil,
                    openURL: { url in openURL(url) },
                    capabilityRegistry: .shared
                )
                switch await platform.actionBus.perform(nativeAction) {
                case .completed:
                    break
                case .launchRequested(let request):
                    onLaunchRequest?(request)
                case .denied(let reason), .unsupported(let reason), .failed(let reason):
                    nativeActionError = reason
                }
            }
        case .previewFile, .shareFile:
            guard let reference = action.file else {
                fileError = NativeResultText.value("nativeResults.invalidReference")
                showsFileError = true
                return
            }
            resolvingFile = true
            fileTask?.cancel()
            fileTask = Task {
                defer { resolvingFile = false; fileTask = nil }
                do {
                    guard let fileAccess else { throw NativeUIRetainedFileResolver.Failure.untrustedReference }
                    let url = try await fileAccess.resolve(reference)
                    try Task.checkCancellation()
                    if action.type == .previewFile { previewFile = url }
                    else { sharingFile = NativeFileSharePayload(url: url) }
                } catch is CancellationError {
                    // Dismissal cancels preparation; no success or system sheet is fabricated.
                } catch {
                    if error as? NativeUIRetainedFileResolver.Failure == .untrustedReference {
                        fileError = NativeResultText.value("nativeResults.invalidReference")
                    } else if error is NativeUIRetainedFileResolver.Failure {
                        fileError = NativeResultText.value("nativeResults.changedArtifact")
                    } else {
                        fileError = NativeResultText.value("nativeResults.cannotReadArtifact")
                    }
                    showsFileError = true
                }
            }
        }
    }
}

private struct NativeMarkdownText: View {
    let raw: String
    let lineLimit: Int?
    let isSelectable: Bool

    init(_ raw: String, lineLimit: Int?, isSelectable: Bool) {
        self.raw = raw
        self.lineLimit = lineLimit
        self.isSelectable = isSelectable
    }

    var body: some View {
        Group {
            if let attributed = try? AttributedString(markdown: raw) {
                Text(attributed)
            } else {
                Text(raw)
            }
        }
        .lineLimit(lineLimit)
        .nativeTextSelection(isSelectable)
    }
}

private extension View {
    @ViewBuilder
    func nativeTextSelection(_ isEnabled: Bool) -> some View {
        if isEnabled {
            textSelection(.enabled)
        } else {
            self
        }
    }
}

extension NativeUIBlock {
    // Route eligibility only. The original decoder still validates the bounded
    // envelope and raster payload when this shared image surface is mounted.
    fileprivate var legacyInlineImageDataURI: String? {
        guard imageAnalysis == nil, embeddedImageBase64 == nil,
              let value = imageURL, value.hasPrefix("data:image/") else { return nil }
        return value
    }

    fileprivate var recursiveItemCount: Int {
        items.count + children.reduce(0) { $0 + $1.recursiveItemCount }
    }

    var hasExpandableContent: Bool {
        let itemLimit = compactItemLimit ?? 4
        let lineLimit = compactLineLimit ?? 8
        return items.count > itemLimit
            || keyValues.count > itemLimit
            || !children.isEmpty
            || (body?.count ?? 0) > lineLimit * 24
            || !items.isEmpty
            || file != nil
            || imageAnalysis != nil
            || mapPresentation != nil
            || legacyInlineImageDataURI != nil
    }
}
