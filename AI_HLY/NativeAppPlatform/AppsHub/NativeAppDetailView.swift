import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

struct NativeAppDetailView: View {
    let module: NativeAppModule
    let context: NativeAppContext

    var body: some View {
        NavigationStack {
            HanlinHostList {
                Section {
                    HStack(spacing: 16) {
                        ZStack {
                            LinearGradient(
                                colors: [
                                    Color(nativeAppHex: module.manifest.appearance.startHex),
                                    Color(nativeAppHex: module.manifest.appearance.endHex)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: module.manifest.systemImage)
                                .font(HanlinTypography.title)
                                .foregroundStyle(Color(nativeAppHex: module.manifest.appearance.foregroundHex))
                        }
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(module.manifest.title).font(HanlinTypography.title3.weight(.semibold))
                            Text(module.manifest.subtitle).hanlinSecondaryForeground()
                        }
                    }
                    Text(module.manifest.description)
                        .hanlinSecondaryForeground()
                }

                Section(header: Text("Entry Points", bundle: HanlinLocalization.bundle).hanlinHostSecondaryText()) {
                    ForEach(module.manifest.entryPoints.sorted { $0.rawValue < $1.rawValue }, id: \.self) { entry in
                        LabeledContent(entry.title, value: entry.rawValue)
                    }
                }

                let capabilities = module.capabilities(context: context)
                if !capabilities.isEmpty {
                    Section(header: Text("Capabilities", bundle: HanlinLocalization.bundle).hanlinHostSecondaryText()) {
                        ForEach(capabilities) { request in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(request.capability.title)
                                    Spacer()
                                    Text(context.capabilityRegistry.userFacingStatus(for: request))
                                        .hanlinSecondaryForeground()
                                }
                                if let domain = request.domain {
                                    Text(domain).font(HanlinTypography.caption).hanlinSecondaryForeground()
                                }
                                Text(request.reason).font(HanlinTypography.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }

                Section(header: Text("Assistant Tools", bundle: HanlinLocalization.bundle).hanlinHostSecondaryText()) {
                    let tools = module.assistantTools(context: context)
                    if tools.isEmpty {
                        Text("No Assistant entry points", bundle: HanlinLocalization.bundle)
                            .hanlinSecondaryForeground()
                    } else {
                        ForEach(Array(tools.enumerated()), id: \.offset) { _, tool in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tool.catalogEntry.title)
                                Text(tool.name)
                                    .font(HanlinTypography.caption.monospaced())
                                    .hanlinSecondaryForeground()
                            }
                        }
                    }
                }

            }
            .navigationTitle(module.manifest.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
