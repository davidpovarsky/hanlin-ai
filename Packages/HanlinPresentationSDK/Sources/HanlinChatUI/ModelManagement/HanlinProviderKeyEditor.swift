import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// Hanlin's original provider key editor. The host owns the transient draft,
/// secure storage, provider test and balance requests, and model refresh.
@MainActor
public struct HanlinProviderKeyEditor<CredentialStorageNotice: View>: View {
    public struct APITest {
        public struct Model: Identifiable {
            public let id: String?
            public let displayName: String

            public init(id: String?, displayName: String) {
                self.id = id
                self.displayName = displayName
            }
        }

        let models: [Model]
        let selection: Binding<String>
        let isRunning: Bool
        let result: Bool?
        let message: String?
        let perform: @MainActor () -> Void

        /// Supply a localized, credential-free message for any reported failure.
        public init(
            models: [Model],
            selection: Binding<String>,
            isRunning: Bool,
            result: Bool?,
            message: String?,
            perform: @escaping @MainActor () -> Void
        ) {
            self.models = models
            self.selection = selection
            self.isRunning = isRunning
            self.result = result
            self.message = message
            self.perform = perform
        }
    }

    public struct BalanceInquiry {
        let isRunning: Bool
        let result: Double?
        let perform: @MainActor () -> Void

        public init(isRunning: Bool, result: Double?, perform: @escaping @MainActor () -> Void) {
            self.isRunning = isRunning
            self.result = result
            self.perform = perform
        }
    }

    private let providerName: String
    private let iconAssetName: String?
    private let helpURL: URL?
    @Binding private var credential: String
    private let requestURL: Binding<String>?
    private let apiTest: APITest?
    private let balanceInquiry: BalanceInquiry?
    private let canSave: Bool
    private let needsPublicationRetry: Bool
    private let onCancel: @MainActor () -> Void
    private let onSave: @MainActor () -> Void
    private let onManageModels: (@MainActor () -> Void)?
    private let credentialStorageNotice: CredentialStorageNotice
    @State private var showTestConfirmation = false

    /// Use the original fallback icon and suppress the provider help link by
    /// passing nil for a custom provider's icon. Omit operations unsupported by
    /// the provider or host. Keep the credential in the host's transient draft.
    public init(
        providerName: String,
        iconAssetName: String?,
        helpURL: URL?,
        credential: Binding<String>,
        requestURL: Binding<String>? = nil,
        apiTest: APITest? = nil,
        balanceInquiry: BalanceInquiry? = nil,
        canSave: Bool,
        needsPublicationRetry: Bool = false,
        onCancel: @escaping @MainActor () -> Void,
        onSave: @escaping @MainActor () -> Void,
        onManageModels: (@MainActor () -> Void)? = nil,
        @ViewBuilder credentialStorageNotice: () -> CredentialStorageNotice
    ) {
        self.providerName = providerName
        self.iconAssetName = iconAssetName
        self.helpURL = helpURL
        self._credential = credential
        self.requestURL = requestURL
        self.apiTest = apiTest
        self.balanceInquiry = balanceInquiry
        self.canSave = canSave
        self.needsPublicationRetry = needsPublicationRetry
        self.onCancel = onCancel
        self.onSave = onSave
        self.onManageModels = onManageModels
        self.credentialStorageNotice = credentialStorageNotice()
    }

    public var body: some View {
        Form {
            providerIntroduction
            Section(header: Text("API Key", bundle: HanlinLocalization.bundle)) {
                SecureField(String(localized: "请输入密钥", bundle: HanlinLocalization.bundle), text: $credential)
                credentialStorageNotice
            }
            if let requestURL {
                Section(header: Text("请求地址（URL）", bundle: HanlinLocalization.bundle)) {
                    Text(verbatim: String(localized: "例如：http://127.0.0.1:1234/v1/chat/completions", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                    TextField(String(localized: "请输入请求地址", bundle: HanlinLocalization.bundle), text: requestURL)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                }
            }
            if let apiTest {
                apiTestSection(apiTest)
            }
            if let balanceInquiry {
                balanceSection(balanceInquiry)
            }
            if let onManageModels {
                Section(header: Text("模型管理", bundle: HanlinLocalization.bundle)) {
                    Button(action: onManageModels) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .foregroundColor(.hanlinHLBluefont)
                            Text("刷新模型列表", bundle: HanlinLocalization.bundle)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                Text("⚠️ 注意：配置API后，厂商将自动开启，如需修改，可以在菜单中关闭厂商", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.footnote)
            }
        }
        .navigationTitle(Text("编辑密钥", bundle: HanlinLocalization.bundle))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(needsPublicationRetry
                    ? String(localized: "Close", bundle: HanlinLocalization.bundle)
                    : String(localized: "取消", bundle: HanlinLocalization.bundle), action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(needsPublicationRetry
                    ? String(localized: "Retry extension update", bundle: HanlinLocalization.bundle)
                    : String(localized: "保存", bundle: HanlinLocalization.bundle), action: onSave)
                    .disabled(!canSave)
            }
        }
        .confirmationDialog(
            String(localized: "测试 API", bundle: HanlinLocalization.bundle),
            isPresented: $showTestConfirmation,
            titleVisibility: .visible
        ) {
            Button(hanlin: "测试 API") {
                guard let apiTest, !apiTest.isRunning, !apiTest.models.isEmpty else { return }
                apiTest.perform()
            }
            Button(hanlin: "取消", role: .cancel) {}
        } message: {
            Text("Testing sends a request to the selected provider and may incur charges.", bundle: HanlinLocalization.bundle)
        }
    }

    private var providerIntroduction: some View {
        Section {
            VStack(alignment: .center) {
                Image(hanlinAsset: iconAssetName ?? "defaultIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 50, height: 50)
                    .padding()

                Text("设置 \(providerName) API密钥，以启用该厂商的模型", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.footnote)
                    .multilineTextAlignment(.center)

                if iconAssetName != nil {
                    if let helpURL {
                        Link(String(format: String(localized: "🔗 点此获取 %@ API密钥", bundle: HanlinLocalization.bundle), providerName), destination: helpURL)
                            .font(HanlinTypography.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.bottom)
                    } else {
                        Text("建议进入其开放平台获取API密钥", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func apiTestSection(_ apiTest: APITest) -> some View {
        Section(header: Text("API 测试", bundle: HanlinLocalization.bundle)) {
            if !apiTest.models.isEmpty {
                Picker(hanlin: "测试模型", selection: apiTest.selection) {
                    ForEach(apiTest.models) { model in
                        Text(model.displayName).tag(model.id ?? "")
                    }
                }
            }

            HStack {
                Button(hanlin: "测试 API") { showTestConfirmation = true }
                    .disabled(apiTest.isRunning || apiTest.models.isEmpty)
                Spacer()
                if apiTest.isRunning {
                    ProgressView()
                } else if let result = apiTest.result {
                    Text(result
                        ? String(localized: "测试通过", bundle: HanlinLocalization.bundle)
                        : String(localized: "测试失败", bundle: HanlinLocalization.bundle))
                        .foregroundColor(result ? .green : .red)
                } else if apiTest.models.isEmpty {
                    Text("无可用模型", bundle: HanlinLocalization.bundle)
                        .font(HanlinTypography.caption)
                        .foregroundColor(.secondary)
                }
            }
            if let message = apiTest.message, !message.isEmpty {
                Text(message)
                    .font(HanlinTypography.caption)
                    .foregroundColor(.hanlinHLOrange)
            }
        }
    }

    private func balanceSection(_ inquiry: BalanceInquiry) -> some View {
        Section {
            HStack {
                Button(hanlin: "查询 API 余额", action: inquiry.perform)
                    .disabled(inquiry.isRunning)
                Spacer()
                if inquiry.isRunning {
                    ProgressView()
                } else if let result = inquiry.result {
                    Text(result == -999 ? String(localized: "该厂商暂未支持", bundle: HanlinLocalization.bundle) : "¥\(result)")
                        .foregroundColor(result < 10 ? .red : .green)
                }
            }
        }
    }
}
