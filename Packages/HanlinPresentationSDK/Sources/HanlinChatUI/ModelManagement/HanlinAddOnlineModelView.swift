import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// A provider option projected from the host's current account and catalogue.
public struct HanlinOnlineModelProvider: Identifiable, Sendable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// Capability switches editable from the original Add Online Model screen.
public struct HanlinOnlineModelCapabilities: Equatable, Sendable {
    public var text: Bool
    public var imageInput: Bool
    public var reasoning: Bool
    public var adjustableReasoning: Bool
    public var tools: Bool
    public var imageGeneration: Bool

    public init(
        text: Bool = true,
        imageInput: Bool = false,
        reasoning: Bool = false,
        adjustableReasoning: Bool = false,
        tools: Bool = false,
        imageGeneration: Bool = false
    ) {
        self.text = text
        self.imageInput = imageInput
        self.reasoning = reasoning
        self.adjustableReasoning = adjustableReasoning
        self.tools = tools
        self.imageGeneration = imageGeneration
    }
}

/// Validated form input. The host owns durable identity, ordering and persistence.
public struct HanlinOnlineModelDraft: Equatable, Sendable {
    public let modelID: String
    public let displayName: String
    public let providerID: String
    public let price: Int16
    public let isHidden: Bool
    public let capabilities: HanlinOnlineModelCapabilities
}

/// Original Hanlin model form. A host supplies its permitted provider catalogue,
/// secure capability probe and persistence. No credentials enter this view.
@MainActor
public struct HanlinAddOnlineModelView<ProbeSheet: View>: View {
    @Binding private var isPresented: Bool
    @Environment(\.hanlinHostSurface) private var hostSurface
    @State private var name = ""
    @State private var displayName = ""
    @State private var price: Int16 = 0
    @State private var isHidden = false
    @State private var capabilities = HanlinOnlineModelCapabilities()
    @State private var selectedCompany = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var showProbeConfirmation = false
    @State private var showProbeSheet = false
    @State private var isProbing = false

    private let providers: [HanlinOnlineModelProvider]
    private let onSave: (HanlinOnlineModelDraft) throws -> Void
    private let onProbe: ((String, String) async throws -> HanlinOnlineModelCapabilities)?
    private let probeSheet: (Binding<Bool>) -> ProbeSheet

    public init(
        isPresented: Binding<Bool>,
        providers: [HanlinOnlineModelProvider],
        onSave: @escaping (HanlinOnlineModelDraft) throws -> Void,
        onProbe: ((String, String) async throws -> HanlinOnlineModelCapabilities)? = nil,
        @ViewBuilder probeSheet: @escaping (Binding<Bool>) -> ProbeSheet
    ) {
        self._isPresented = isPresented
        self.providers = providers
        self.onSave = onSave
        self.onProbe = onProbe
        self.probeSheet = probeSheet
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "基本信息", bundle: HanlinLocalization.bundle))) {
                    TextField(String(localized: "系统名称（用于API请求，参考官方API）", bundle: HanlinLocalization.bundle), text: $name)
                    TextField(String(localized: "显示名称（自定义）", bundle: HanlinLocalization.bundle), text: $displayName)

                    HStack(spacing: 10) {
                        Image(systemName: "building.2")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(hostSurface.accent ?? .hanlinHLBluefont)

                        Picker(String(localized: "模型厂商", bundle: HanlinLocalization.bundle), selection: $selectedCompany) {
                            Text(String(localized: "Select a model vendor", bundle: HanlinLocalization.bundle)).tag("")
                            ForEach(providers) { provider in
                                Text(provider.title).tag(provider.id)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }

                Section(header: Text(String(localized: "价格", bundle: HanlinLocalization.bundle))) {
                    HStack(spacing: 10) {
                        Image(systemName: "yensign")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(hostSurface.accent ?? .hanlinHLBluefont)
                        Picker(String(localized: "价格", bundle: HanlinLocalization.bundle), selection: $price) {
                            Text(String(localized: "免费", bundle: HanlinLocalization.bundle)).tag(Int16(0))
                            Text(String(localized: "廉价 (≤0.001/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(1))
                            Text(String(localized: "适中 (0.001-0.006/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(2))
                            Text(String(localized: "昂贵 (≥0.006/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(3))
                        }
                        .pickerStyle(.menu)
                    }
                }

                Section(header: Text(String(localized: "功能支持", bundle: HanlinLocalization.bundle))) {
                    HStack(spacing: 10) {
                        Image(systemName: "eye.slash")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(hostSurface.accent ?? .hanlinHLBluefont)
                        Toggle(String(localized: "默认隐藏模型", bundle: HanlinLocalization.bundle), isOn: $isHidden)
                    }

                    if onProbe != nil {
                        Button {
                            showProbeConfirmation = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "wand.and.stars")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 20, height: 20)
                                Text(String(localized: "自动模型能力探测", bundle: HanlinLocalization.bundle))
                                Spacer()
                                if isProbing {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(HanlinTypography.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .disabled(modelID.isEmpty || !hasSelectedProvider || isProbing)

                        Text(String(localized: "注意：自动模型能力探测中可能有一定的API费用消耗", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.secondary)
                    }
                    HanlinModelCapabilityFields(capabilities: $capabilities)
                }
                .tint(hostSurface.accent ?? .hanlinHLBlue)
            }
            .navigationTitle(String(localized: "添加在线模型", bundle: HanlinLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                        isPresented = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                        saveModel()
                    }
                    .disabled(isProbing)
                }
            }
            .alert(String(localized: "错误", bundle: HanlinLocalization.bundle), isPresented: $showAlert) {
                Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
            .confirmationDialog(
                String(localized: "自动模型能力探测", bundle: HanlinLocalization.bundle),
                isPresented: $showProbeConfirmation,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Continue", bundle: HanlinLocalization.bundle)) {
                    Task { await startProbe() }
                }
                Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
            } message: {
                Text(String(localized: "注意：自动模型能力探测中可能有一定的API费用消耗", bundle: HanlinLocalization.bundle))
            }
            .sheet(isPresented: $showProbeSheet) {
                probeSheet($showProbeSheet)
            }
        }
    }

    private var modelID: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasSelectedProvider: Bool {
        !selectedCompany.isEmpty && providers.contains { $0.id == selectedCompany }
    }

    private func startProbe() async {
        let requestedModel = modelID
        let requestedProvider = selectedCompany
        guard let onProbe, !isProbing, !requestedModel.isEmpty, hasSelectedProvider else { return }

        isProbing = true
        showProbeSheet = true
        defer { isProbing = false }
        do {
            let detected = try await onProbe(requestedModel, requestedProvider)
            if modelID == requestedModel && selectedCompany == requestedProvider && hasSelectedProvider {
                capabilities = detected
            }
        } catch {
            showProbeSheet = false
            showError(String(localized: "Model capability detection failed.", bundle: HanlinLocalization.bundle))
        }
    }

    private func saveModel() {
        let label = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelID.isEmpty else {
            showError(String(localized: "Enter the system name.", bundle: HanlinLocalization.bundle))
            return
        }
        guard !label.isEmpty else {
            showError(String(localized: "Enter the display name.", bundle: HanlinLocalization.bundle))
            return
        }
        guard hasSelectedProvider else {
            showError(String(localized: "Select a model vendor", bundle: HanlinLocalization.bundle))
            return
        }

        do {
            try onSave(.init(modelID: modelID, displayName: label, providerID: selectedCompany,
                             price: price, isHidden: isHidden, capabilities: capabilities))
            isPresented = false
        } catch {
            showError(String(localized: "The model could not be saved.", bundle: HanlinLocalization.bundle))
        }
    }

    private func showError(_ message: String) {
        alertMessage = message
        showAlert = true
    }
}
