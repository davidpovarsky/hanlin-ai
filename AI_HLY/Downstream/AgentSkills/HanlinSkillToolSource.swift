import HanlinChatUI
import HanlinPlatformContracts
import Foundation
import SwiftUI

/// A presentation projection of a tool that the current host actually exposes.
/// Execution and authorization remain with the original host tool owner.
public struct HanlinSkillToolReference: Identifiable, Sendable {
    public let name: String
    public let title: String
    let presentation: HanlinComposerCapabilityDescriptor
    public var id: String { name }

    public init(name: String, title: String) {
        self.init(name: name, title: title, symbol: "wrench")
    }

    public init(name: String, title: String, symbol: String, icons: HanlinToolIconSet? = nil,
                presentationIconKey: String? = nil) {
        self.name = name
        self.title = title
        self.presentation = .init(reference: .init(kind: .tool, sourceID: "host", capabilityID: name),
                                  title: title == name ? "" : title, systemImage: symbol, presentationIcons: icons,
                                  presentationIconKey: presentationIconKey)
    }
}

enum HanlinSkillToolSource {
    @MainActor static func productionTools() -> [HanlinSkillToolReference] {
#if HANLIN_ASSISTANT_CAPABILITIES_SDK
        preconditionFailure("Present the original Skill Center with its HanlinAssistantServices facade")
#else
        NativeToolCatalog.shared.ensureBuiltinsRegistered()
        return NativeToolCatalog.shared.allEntries().map {
            HanlinSkillToolReference(name: $0.name, title: $0.title, symbol: $0.systemImage)
        }
#endif
    }
}

private struct HanlinSkillToolsEnvironmentKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable () -> [HanlinSkillToolReference] = {
        HanlinSkillToolSource.productionTools()
    }
}

extension EnvironmentValues {
    var hanlinSkillTools: @MainActor @Sendable () -> [HanlinSkillToolReference] {
        get { self[HanlinSkillToolsEnvironmentKey.self] }
        set { self[HanlinSkillToolsEnvironmentKey.self] = newValue }
    }
}

struct SkillToolLabel: View {
    let tool: HanlinComposerCapabilityDescriptor

    var body: some View {
        Label {
            Text(tool.composerDisplayName)
                .font(HanlinTypography.subheadline)
                .foregroundStyle(.primary)
        } icon: {
            HanlinToolIdentityIcon(capability: tool)
        }
    }
}

struct SkillPreferredToolRows: View {
    let names: [String]
    @Environment(\.hanlinSkillTools) private var hostTools

    init(names: [String]) { self.names = names }

    static func index(host: [HanlinSkillToolReference], catalog: [HanlinComposerCapabilityDescriptor])
        -> [String: HanlinComposerCapabilityDescriptor] {
        var result = [String: HanlinComposerCapabilityDescriptor]()
        for tool in catalog where tool.reference.kind == .tool {
            result[tool.reference.capabilityID] = tool
        }
        // The picker owns its declared artwork. Embedded hosts supply their own
        // descriptors, and standalone can still display hidden native entries.
        for tool in host where result[tool.name] == nil { result[tool.name] = tool.presentation }
        return result
    }

    var body: some View {
        // This is derived presentation data, not state owned by the row. Read
        // the host inside body so observable descriptor changes invalidate the
        // mounted view, even when the preferred names and row identities stay.
        // Resolve once for the containing view, preserving the picker's artwork.
        #if HANLIN_ASSISTANT_CAPABILITIES_SDK
        let tools = Self.index(host: hostTools(), catalog: [])
        #else
        let tools = Self.index(host: hostTools(), catalog: HanlinComposerCapabilities.toolCatalog())
        #endif
        ForEach(names, id: \.self) { name in
            SkillToolLabel(tool: tools[name] ?? HanlinSkillToolReference(name: name, title: "").presentation)
        }
    }
}
