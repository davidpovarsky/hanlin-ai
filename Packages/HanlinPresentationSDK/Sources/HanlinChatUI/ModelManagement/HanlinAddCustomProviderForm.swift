import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// Hanlin's original custom provider form, backed by the presenting host's
/// provider repository and secure credential storage.
@MainActor
public struct HanlinAddCustomProviderForm<CredentialStorageNotice: View>: View {
    @Binding private var isPresented: Bool
    private let credentialStorageNotice: CredentialStorageNotice
    private let saveProvider: @MainActor (_ name: String, _ apiKey: String, _ requestURL: String) -> String?

    /// The host receives the trimmed fields when Save is pressed. Persist the
    /// key with the host's secure store and return a localized, credential-free
    /// error only when the operation fails. The form stays open on failure.
    public init(
        isPresented: Binding<Bool>,
        saveProvider: @escaping @MainActor (_ name: String, _ apiKey: String, _ requestURL: String) -> String?,
        @ViewBuilder credentialStorageNotice: () -> CredentialStorageNotice
    ) {
        self._isPresented = isPresented
        self.saveProvider = saveProvider
        self.credentialStorageNotice = credentialStorageNotice()
    }

    @State private var providerName: String = ""
    @State private var apiKey: String = ""
    @State private var requestURL: String = ""
    @State private var showValidationError = false
    @State private var validationMessage = ""

    public var body: some View {
        Form {
            Section {
                VStack(alignment: .center) {
                    Image(hanlinAsset: "defaultIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 50, height: 50)
                        .padding()

                    Text(String(localized: "添加自定义 API 供应商，使用兼容 OpenAI 格式的 API 服务", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.bottom)
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }

            Section(header: Text(String(localized: "供应商名称", bundle: HanlinLocalization.bundle))) {
                TextField(String(localized: "请输入供应商名称", bundle: HanlinLocalization.bundle), text: $providerName)
            }

            Section(header: Text("API Key", bundle: HanlinLocalization.bundle)) {
                SecureField(String(localized: "请输入 API 密钥", bundle: HanlinLocalization.bundle), text: $apiKey)
                credentialStorageNotice
            }

            Section(header: Text(String(localized: "请求地址（URL）", bundle: HanlinLocalization.bundle))) {
                Text(String(localized: "例如：https://api.example.com/v1/chat/completions", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption)
                    .foregroundColor(.secondary)

                TextField(String(localized: "请输入请求地址", bundle: HanlinLocalization.bundle), text: $requestURL)
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()

                if !requestURL.isEmpty && !requestURL.hasSuffix("/v1/chat/completions") {
                    Button(String(localized: "补全 /v1/chat/completions", bundle: HanlinLocalization.bundle)) {
                        completeURL()
                    }
                    .font(HanlinTypography.caption)
                    .foregroundColor(.hanlinHLBluefont)
                }
            }

            Section {
                Text(String(localized: "💡 提示：此功能适用于兼容 OpenAI API 格式的服务，如 LocalAI、Ollama 等本地部署服务，或其他第三方 API 服务", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle(String(localized: "新增自定义供应商", bundle: HanlinLocalization.bundle))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                    isPresented = false
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                    saveCustomProvider()
                }
                .disabled(!isFormValid)
            }
        }
        .alert(String(localized: "验证失败", bundle: HanlinLocalization.bundle), isPresented: $showValidationError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(validationMessage)
        }
    }

    private var isFormValid: Bool {
        !providerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !requestURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (requestURL.hasPrefix("http://") || requestURL.hasPrefix("https://"))
    }

    private func completeURL() {
        var trimmedURL = requestURL.trimmingCharacters(in: .whitespacesAndNewlines)

        // 移除末尾的斜杠
        while trimmedURL.hasSuffix("/") {
            trimmedURL.removeLast()
        }

        // 补全标准路径
        if !trimmedURL.hasSuffix("/v1/chat/completions") {
            trimmedURL += "/v1/chat/completions"
        }

        requestURL = trimmedURL
    }

    private func saveCustomProvider() {
        let trimmedName = providerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = requestURL.trimmingCharacters(in: .whitespacesAndNewlines)

        // 验证
        guard !trimmedName.isEmpty else {
            validationMessage = String(localized: "供应商名称不能为空", bundle: HanlinLocalization.bundle)
            showValidationError = true
            return
        }

        guard !trimmedKey.isEmpty else {
            validationMessage = String(localized: "API Key 不能为空", bundle: HanlinLocalization.bundle)
            showValidationError = true
            return
        }

        guard !trimmedURL.isEmpty else {
            validationMessage = String(localized: "请求地址不能为空", bundle: HanlinLocalization.bundle)
            showValidationError = true
            return
        }

        guard trimmedURL.hasPrefix("http://") || trimmedURL.hasPrefix("https://") else {
            validationMessage = String(localized: "请求地址必须以 http:// 或 https:// 开头", bundle: HanlinLocalization.bundle)
            showValidationError = true
            return
        }

        if let failure = saveProvider(trimmedName, trimmedKey, trimmedURL) {
            validationMessage = failure
            showValidationError = true
        } else {
            isPresented = false
        }
    }
}
