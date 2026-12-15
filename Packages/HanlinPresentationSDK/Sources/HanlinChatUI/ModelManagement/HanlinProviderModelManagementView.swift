import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// An existing provider model, projected by the host for search and row identity.
public struct HanlinAddedProviderModel: Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let displayName: String

    public init(id: UUID, name: String, displayName: String) {
        self.id = id
        self.name = name
        self.displayName = displayName
    }
}

/// A provider's original discovery result and its presence in the host catalogue.
public struct HanlinDiscoveredProviderModel: Identifiable, Sendable {
    public let id: String
    public let providerTitle: String
    public let isAdded: Bool

    public init(id: String, providerTitle: String, isAdded: Bool) {
        self.id = id
        self.providerTitle = providerTitle
        self.isAdded = isAdded
    }
}

/// Original per-provider catalogue UI. The host retains discovery, matching and
/// persistence authority, and supplies the row for an already-added model.
/// The add callback receives whether the user explicitly approved a capability probe.
@MainActor
public struct HanlinProviderModelManagementView<AddedRow: View>: View {
    @Binding private var autoProbeCapabilities: Bool
    @Environment(\.hanlinHostSurface) private var hostSurface
    @ScaledMetric(relativeTo: .body) private var size_30: CGFloat = 30
    @State private var searchText = ""
    @State private var isAddedModelsExpanded = true
    @State private var pendingModel: String?
    @State private var showsProbeConfirmation = false

    private let discoveredModels: [HanlinDiscoveredProviderModel]
    private let addedModels: [HanlinAddedProviderModel]
    private let providerIcon: String
    private let isLoading: Bool
    private let willProbeOnAdd: Bool
    private let refresh: () async -> Void
    private let addModel: (String, Bool) async -> Void
    private let removeDiscoveredModel: (String) -> Void
    private let close: () -> Void
    private let addedRow: (UUID) -> AddedRow

    public init(
        autoProbeCapabilities: Binding<Bool>,
        discoveredModels: [HanlinDiscoveredProviderModel],
        addedModels: [HanlinAddedProviderModel],
        providerIcon: String,
        isLoading: Bool,
        willProbeOnAdd: Bool,
        refresh: @escaping () async -> Void,
        addModel: @escaping (String, Bool) async -> Void,
        removeDiscoveredModel: @escaping (String) -> Void,
        close: @escaping () -> Void,
        @ViewBuilder addedRow: @escaping (UUID) -> AddedRow
    ) {
        self._autoProbeCapabilities = autoProbeCapabilities
        self.discoveredModels = discoveredModels
        self.addedModels = addedModels
        self.providerIcon = providerIcon
        self.isLoading = isLoading
        self.willProbeOnAdd = willProbeOnAdd
        self.refresh = refresh
        self.addModel = addModel
        self.removeDiscoveredModel = removeDiscoveredModel
        self.close = close
        self.addedRow = addedRow
    }

    private var filteredAddedModels: [HanlinAddedProviderModel] {
        guard !searchText.isEmpty else { return addedModels }
        return addedModels.filter {
            $0.displayName.localizedCaseInsensitiveContains(searchText) ||
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var filteredDiscoveredModels: [HanlinDiscoveredProviderModel] {
        guard !searchText.isEmpty else { return discoveredModels }
        return discoveredModels.filter { $0.id.localizedCaseInsensitiveContains(searchText) }
    }

    public var body: some View {
        NavigationStack {
            VStack {
                if isLoading {
                    // 加载状态
                    VStack(spacing: 20) {
                        ProgressView()
                            .scaleEffect(1.5)
                        Text(String(localized: "正在获取模型列表...", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.headline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if discoveredModels.isEmpty {
                    // 空状态
                    VStack(spacing: 20) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(HanlinTypography.fixed(size: 60))
                            .foregroundColor(.secondary)
                        Text(String(localized: "暂无可用模型", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.headline)
                            .foregroundColor(.secondary)
                        Button(String(localized: "刷新模型列表", bundle: HanlinLocalization.bundle)) {
                            Task {
                                await refresh()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(hostSurface.accent ?? .hanlinHLBlue)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // 模型列表
                    List {
                        Section(footer: Text(String(localized: "注意：自动模型能力探测中可能有一定的API费用消耗", bundle: HanlinLocalization.bundle))) {
                            Toggle(String(localized: "自动模型能力探测", bundle: HanlinLocalization.bundle), isOn: $autoProbeCapabilities)
                            .tint(hostSurface.accent ?? .hanlinHLBlue)
                        }

                        // 已添加的模型（支持折叠）
                        if !filteredAddedModels.isEmpty || (!searchText.isEmpty && !addedModels.isEmpty) {
                            Section(header:
                                HStack {
                                    Text("已添加的模型 (\(filteredAddedModels.count))", bundle: HanlinLocalization.bundle)
                                    Spacer()
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            isAddedModelsExpanded.toggle()
                                        }
                                    } label: {
                                        Image(systemName: isAddedModelsExpanded ? "chevron.up" : "chevron.down")
                                            .foregroundColor(.secondary)
                                            .font(HanlinTypography.caption)
                                    }
                                    .buttonStyle(.plain)
                                }
                            ) {
                                if isAddedModelsExpanded {
                                    ForEach(filteredAddedModels, id: \.id) { model in
                                        addedRow(model.id)
                                    }
                                }
                            }
                        }

                        // 可添加的模型
                        Section(header: Text("可用模型 (\(filteredDiscoveredModels.count))", bundle: HanlinLocalization.bundle)) {
                            ForEach(filteredDiscoveredModels, id: \.id) { model in
                                HStack(spacing: 12) {
                                    Image(hanlinAsset: providerIcon)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: size_30, height: size_30)

                                    VStack(alignment: .leading, spacing: 4) {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            Text(model.id)
                                                .font(HanlinTypography.subheadline)
                                        }
                                        Text("提供者: \(model.providerTitle)", bundle: HanlinLocalization.bundle)
                                            .font(HanlinTypography.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()

                                    if model.isAdded {
                                        // 已添加状态
                                        HStack(spacing: 8) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(.green)
                                            Button {
                                                removeDiscoveredModel(model.id)
                                            } label: {
                                                Text(String(localized: "删除", bundle: HanlinLocalization.bundle))
                                                    .foregroundColor(.red)
                                                    .font(HanlinTypography.caption)
                                            }
                                            .buttonStyle(.bordered)
                                        }
                                    } else {
                                        // 可添加状态
                                        Button {
                                            if willProbeOnAdd {
                                                pendingModel = model.id
                                                showsProbeConfirmation = true
                                            } else {
                                                Task { await addModel(model.id, false) }
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "plus.circle")
                                                Text(String(localized: "添加", bundle: HanlinLocalization.bundle))
                                            }
                                            .font(HanlinTypography.caption)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(hostSurface.accent ?? .hanlinHLBlue)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
#if canImport(UIKit)
                    .listStyle(.insetGrouped)
#endif
                }
            }
            .searchable(text: $searchText, prompt: String(localized: "搜索模型...", bundle: HanlinLocalization.bundle))
            .navigationTitle(String(localized: "模型管理", bundle: HanlinLocalization.bundle))
#if canImport(UIKit)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "关闭", bundle: HanlinLocalization.bundle)) {
                        close()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task {
                            await refresh()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
            }
        }
        .confirmationDialog(
            String(localized: "自动模型能力探测", bundle: HanlinLocalization.bundle),
            isPresented: $showsProbeConfirmation,
            titleVisibility: .visible,
            presenting: pendingModel
        ) { identifier in
            Button(String(localized: "Continue", bundle: HanlinLocalization.bundle)) {
                Task { await addModel(identifier, true) }
            }
            Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "注意：自动模型能力探测中可能有一定的API费用消耗", bundle: HanlinLocalization.bundle))
        }
    }
}
