import SwiftUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit

/// Non-secret model information needed to filter and sort the original catalogue.
public struct HanlinModelsCatalogEntry: Identifiable, Sendable {
    public let id: UUID
    public let displayName: String?
    public let identity: String?
    public let position: Int?
    public let isProviderVisible: Bool

    public init(id: UUID, displayName: String?, identity: String?, position: Int?, isProviderVisible: Bool) {
        self.id = id
        self.displayName = displayName
        self.identity = identity
        self.position = position
        self.isProviderVisible = isProviderVisible
    }
}

/// The original model and agent catalogue. Hosts supply their existing
/// catalogue, persistence actions, add menu and model editor.
@MainActor
public struct HanlinModelsCatalogView<AddActions: View, Row: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var isEditing = false
    @State private var selectedIdentity = "model"
    @Binding private var showAPIKeyError: Bool

    private let entries: [HanlinModelsCatalogEntry]
    private let showsDone: Bool
    private let searchAlias: (String) -> String
    private let onAppear: () -> Void
    private let onReorder: ([UUID]) -> Void
    private let onRestoreOrder: () -> Void
    private let errorMessage: String
    private let addActions: () -> AddActions
    private let row: (HanlinModelsCatalogEntry, String) -> Row

    public init(
        entries: [HanlinModelsCatalogEntry],
        showsDone: Bool = false,
        searchAlias: @escaping (String) -> String = { _ in "" },
        onAppear: @escaping () -> Void = {},
        onReorder: @escaping ([UUID]) -> Void,
        onRestoreOrder: @escaping () -> Void,
        showAPIKeyError: Binding<Bool>,
        errorMessage: String,
        @ViewBuilder addActions: @escaping () -> AddActions,
        @ViewBuilder row: @escaping (HanlinModelsCatalogEntry, String) -> Row
    ) {
        self.entries = entries
        self.showsDone = showsDone
        self.searchAlias = searchAlias
        self.onAppear = onAppear
        self.onReorder = onReorder
        self.onRestoreOrder = onRestoreOrder
        self._showAPIKeyError = showAPIKeyError
        self.errorMessage = errorMessage
        self.addActions = addActions
        self.row = row
    }

    private var isAgentCatalogue: Bool { selectedIdentity == "agent" }

    private var filteredEntries: [HanlinModelsCatalogEntry] {
        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            guard entry.isProviderVisible,
                  let identity = entry.identity, !identity.isEmpty else { return false }
            let matchesIdentity = isAgentCatalogue ? identity.lowercased() != "model" : identity.lowercased() == "model"
            guard matchesIdentity else { return false }
            if search.isEmpty { return true }
            guard let name = entry.displayName, !name.isEmpty else { return false }
            return name.lowercased().contains(search) || searchAlias(name).lowercased().contains(search)
        }
        .sorted { ($0.position ?? 0) < ($1.position ?? 0) }
    }

    public var body: some View {
        NavigationStack {
            VStack {
                List {
                    ForEach(filteredEntries) { entry in
                        row(entry, searchText)
                    }
                    .onMove(perform: move)
                    .onAppear(perform: onAppear)
                    .alert(String(localized: "API Key 缺失", bundle: HanlinLocalization.bundle),
                           isPresented: $showAPIKeyError) {
                        Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
                    } message: {
                        Text(errorMessage)
                    }
                }
            }
            .navigationTitle(isAgentCatalogue
                ? String(localized: "智能体", bundle: HanlinLocalization.bundle)
                : String(localized: "模型", bundle: HanlinLocalization.bundle))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-models-list")
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 75)
            }
            .searchable(text: $searchText, prompt: isAgentCatalogue
                ? String(localized: "搜索智能体", bundle: HanlinLocalization.bundle)
                : String(localized: "搜索模型", bundle: HanlinLocalization.bundle))
            .toolbar {
                if showsDone {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "完成", bundle: HanlinLocalization.bundle)) {
                            dismiss()
                        }
                        .accessibilityIdentifier("hanlin-models-done")
                    }
                }
                ToolbarItem(placement: .principal) {
                    Picker(String(localized: "身份选择", bundle: HanlinLocalization.bundle), selection: $selectedIdentity) {
                        Text(String(localized: "模型", bundle: HanlinLocalization.bundle)).tag("model")
                        Text(String(localized: "智能体", bundle: HanlinLocalization.bundle)).tag("agent")
                            .accessibilityIdentifier("hanlin-models-identity-agent")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                    .accessibilityIdentifier("hanlin-models-identity-picker")
                }
                ToolbarItem(placement: editPlacement) {
                    Button {
                        isEditing.toggle()
                    } label: {
                        Image(systemName: isEditing ? "checkmark.circle" : "line.3.horizontal")
                    }
                }
                ToolbarItem(placement: addPlacement) {
                    if isEditing {
                        Button(action: onRestoreOrder) {
                            Label(String(localized: "恢复默认排序", bundle: HanlinLocalization.bundle),
                                  systemImage: "arrow.up.arrow.down")
                        }
                    } else {
                        Menu(content: addActions) {
                            Image(systemName: "plus")
                        }
                        .accessibilityIdentifier("hanlin-models-add-menu")
                    }
                }
            }
            #if os(iOS)
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            #endif
        }
    }

    private var editPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .primaryAction
        #endif
    }

    private var addPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = filteredEntries.map(\.id)
        reordered.move(fromOffsets: source, toOffset: destination)
        onReorder(reordered)
    }
}

/// The original model title and search-result highlighting.
@MainActor
public struct HanlinModelsCatalogName: View {
    @Environment(\.hanlinHostSurface) private var hostSurface
    private let displayName: String?
    private let searchText: String

    public init(displayName: String?, searchText: String) {
        self.displayName = displayName
        self.searchText = searchText
    }

    public var body: some View {
        if let displayName, !displayName.isEmpty {
            Text(highlighted(displayName))
                .font(HanlinTypography.headline)
        } else {
            Text("Unknown", bundle: HanlinLocalization.bundle)
                .font(HanlinTypography.headline)
                .foregroundStyle(.primary)
        }
    }

    private func highlighted(_ name: String) -> AttributedString {
        var result = AttributedString(name)
        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return result }

        var start = name.startIndex
        while let match = name.range(of: search, options: .caseInsensitive, range: start..<name.endIndex) {
            if let range = Range<AttributedString.Index>(NSRange(match, in: name), in: result) {
                result[range].foregroundColor = hostSurface.accent ?? .hanlinHLBlue
            }
            start = match.upperBound
        }
        return result
    }
}

@MainActor
public enum HanlinModelsCatalogPrice {
    public static func label(_ tier: Int16) -> String {
        switch tier {
        case ..<0: String(localized: "Price unknown", bundle: HanlinLocalization.bundle)
        case 0: String(localized: "免费", bundle: HanlinLocalization.bundle)
        case 1: String(localized: "廉价", bundle: HanlinLocalization.bundle)
        case 2: String(localized: "适中", bundle: HanlinLocalization.bundle)
        case 4: String(localized: "Paid", bundle: HanlinLocalization.bundle)
        default: String(localized: "昂贵", bundle: HanlinLocalization.bundle)
        }
    }

    public static func color(_ tier: Int16) -> Color {
        switch tier {
        case ..<0: .secondary
        case 0: .green
        case 1: .yellow
        case 2: .orange
        default: .red
        }
    }
}

public enum HanlinModelsCatalogIcon: Equatable, Sendable {
    case coreAI
    case providerAsset(String)
    case agent(symbol: String)
}

public struct HanlinModelsCatalogBadges: Equatable, Sendable {
    public var tools: Bool
    public var vision: Bool
    public var text: Bool
    public var imageGeneration: Bool
    public var voice: Bool
    public var reasoning: Bool
    public var local: Bool

    public init(tools: Bool = false, vision: Bool = false, text: Bool = false,
                imageGeneration: Bool = false, voice: Bool = false, reasoning: Bool = false, local: Bool = false) {
        self.tools = tools
        self.vision = vision
        self.text = text
        self.imageGeneration = imageGeneration
        self.voice = voice
        self.reasoning = reasoning
        self.local = local
    }
}

/// The original catalogue row, including visibility, swipe actions and editing.
@MainActor
public struct HanlinModelsCatalogRow<Title: View, Editor: View>: View {
    @Environment(\.hanlinHostSurface) private var hostSurface
    @State private var showsEditor = false

    private let id: UUID
    private let name: String?
    private let icon: HanlinModelsCatalogIcon
    private let iconSize: CGFloat
    private let baseModelName: String?
    private let badges: HanlinModelsCatalogBadges
    private let priceLabel: String
    private let priceColor: Color
    private let deviceRuntimeAvailable: Bool
    private let isVisible: Bool
    private let onVisibilityChange: (Bool) -> Void
    private let onDelete: (() -> Void)?
    private let title: () -> Title
    private let editor: () -> Editor

    public init(
        id: UUID,
        name: String?,
        icon: HanlinModelsCatalogIcon,
        iconSize: CGFloat,
        baseModelName: String? = nil,
        badges: HanlinModelsCatalogBadges,
        priceLabel: String,
        priceColor: Color,
        deviceRuntimeAvailable: Bool = true,
        isVisible: Bool,
        onVisibilityChange: @escaping (Bool) -> Void,
        onDelete: (() -> Void)? = nil,
        @ViewBuilder title: @escaping () -> Title,
        @ViewBuilder editor: @escaping () -> Editor
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.iconSize = iconSize
        self.baseModelName = baseModelName
        self.badges = badges
        self.priceLabel = priceLabel
        self.priceColor = priceColor
        self.deviceRuntimeAvailable = deviceRuntimeAvailable
        self.isVisible = isVisible
        self.onVisibilityChange = onVisibilityChange
        self.onDelete = onDelete
        self.title = title
        self.editor = editor
    }

    private var isCoreAI: Bool { icon == .coreAI }
    private var accessibilityID: String { id.uuidString.lowercased() }

    public var body: some View {
        HStack {
            rowIcon
            VStack(alignment: .leading) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        title()
                        if let baseModelName {
                            Text("基于\(baseModelName)模型", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.gray)
                        }
                    }
                }
                HStack {
                    capabilityBadges
                    Text(priceLabel)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(priceColor)
                }
                if isCoreAI && !deviceRuntimeAvailable {
                    Text(String(localized: "CoreAI is unavailable on this device.",
                                table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Toggle(hanlin: "", isOn: Binding(get: { isVisible }, set: onVisibilityChange))
                .labelsHidden()
                .accessibilityLabel(Text(name ?? String(localized: "Model", bundle: HanlinLocalization.bundle)))
                .accessibilityIdentifier("hanlin-model-visibility-\(accessibilityID)")
                .tint(hostSurface.accent ?? .hanlinHLBlue)
        }
        .padding(5)
        .accessibilityIdentifier("hanlin-model-row-\(accessibilityID)")
        .swipeActions(edge: .trailing) {
            if let onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label(String(localized: "删除", bundle: HanlinLocalization.bundle), systemImage: "trash")
                }
                .tint(.hanlinHLRed)
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                showsEditor = true
            } label: {
                Label(String(localized: "编辑", bundle: HanlinLocalization.bundle), systemImage: "square.and.pencil")
            }
            .tint(hostSurface.accent ?? .hanlinHLBlue)
            .accessibilityIdentifier("hanlin-model-edit-\(accessibilityID)")
        }
        .sheet(isPresented: $showsEditor, content: editor)
    }

    @ViewBuilder
    private var rowIcon: some View {
        switch icon {
        case .coreAI:
            Image(systemName: "cpu")
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .accessibilityHidden(true)
        case let .providerAsset(asset):
            Image(hanlinAsset: asset)
                .resizable()
                .frame(width: iconSize, height: iconSize)
        case let .agent(symbol):
            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.agent(accessibilityID), symbol: symbol, size: iconSize)
        }
    }

    @ViewBuilder
    private var capabilityBadges: some View {
        if badges.tools {
            Text(String(localized: "工具", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLBrown)
        }
        if badges.vision {
            Text(String(localized: "视觉", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLTeal)
        } else if badges.text {
            Text(String(localized: "文本", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(.gray)
        }
        if badges.imageGeneration {
            Text(String(localized: "生图", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLGreen)
        }
        if badges.voice {
            Text(String(localized: "语音", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLPink)
        }
        if badges.reasoning {
            Text(String(localized: "思考", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLPurple)
        }
        if isCoreAI || badges.local {
            Text(isCoreAI
                 ? String(localized: "On-Device", table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle)
                 : String(localized: "本地", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundStyle(Color.hanlinHLOrange)
        }
    }
}
