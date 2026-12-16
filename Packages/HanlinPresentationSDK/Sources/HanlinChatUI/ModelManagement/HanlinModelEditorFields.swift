import SwiftUI
import HanlinLocalization

/// The name and editable capabilities sections of Hanlin's model editor.
/// Hosts decide whether the selected model exposes editable capabilities.
@MainActor
public struct HanlinModelEditorFields: View {
    @Binding private var displayName: String
    @Environment(\.hanlinHostSurface) private var hostSurface
    private let isAgent: Bool
    private let capabilities: Binding<HanlinOnlineModelCapabilities>?

    public init(
        displayName: Binding<String>,
        isAgent: Bool = false,
        capabilities: Binding<HanlinOnlineModelCapabilities>? = nil
    ) {
        self._displayName = displayName
        self.isAgent = isAgent
        self.capabilities = capabilities
    }

    public var body: some View {
        Section {
            TextField(isAgent
                      ? String(localized: "智能体名称", bundle: HanlinLocalization.bundle)
                      : String(localized: "模型名称", bundle: HanlinLocalization.bundle),
                      text: $displayName)
        } header: {
            Text(isAgent
                 ? String(localized: "编辑智能体名称", bundle: HanlinLocalization.bundle)
                 : String(localized: "编辑模型名称", bundle: HanlinLocalization.bundle))
        }

        if let capabilities {
            Section {
                HanlinModelCapabilityFields(capabilities: capabilities)
            } header: {
                Text(String(localized: "功能支持", bundle: HanlinLocalization.bundle))
            }
            .tint(hostSurface.accent ?? .hanlinHLBlue)
        }
    }
}

@MainActor
struct HanlinModelCapabilityFields: View {
    @Binding var capabilities: HanlinOnlineModelCapabilities
    @Environment(\.hanlinHostSurface) private var hostSurface

    var body: some View {
        field(String(localized: "支持文本生成", bundle: HanlinLocalization.bundle),
              icon: "character", isOn: $capabilities.text)
        field(String(localized: "支持视觉理解", bundle: HanlinLocalization.bundle),
              icon: "photo.on.rectangle.angled", isOn: $capabilities.imageInput)
        field(String(localized: "支持深度思考", bundle: HanlinLocalization.bundle),
              icon: "atom", isOn: $capabilities.reasoning)
        field(String(localized: "思考模式可控", bundle: HanlinLocalization.bundle),
              icon: "lightbulb", isOn: $capabilities.adjustableReasoning)
        field(String(localized: "支持工具使用", bundle: HanlinLocalization.bundle),
              icon: "hammer", isOn: $capabilities.tools)
        field(String(localized: "图像生成模型", bundle: HanlinLocalization.bundle),
              icon: "camera.aperture", isOn: $capabilities.imageGeneration)
    }

    private func field(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundStyle(hostSurface.accent ?? .hanlinHLBluefont)
                .accessibilityHidden(true)
            Toggle(title, isOn: isOn)
        }
    }
}
