import HanlinLocalization
#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinPresentationKit

public struct HanlinSourcesButton: View {
    @Environment(\.hanlinChatAppearance) private var appearance
    public let sources: [HanlinSourceReference]
    public let title: String
    public let action: @MainActor () -> Void
    public init(sources: [HanlinSourceReference], title: String, action: @escaping @MainActor () -> Void) {
        self.sources = sources; self.title = title; self.action = action
    }
    public var body: some View {
        if !sources.isEmpty {
            Button(action: action) {
                HStack(spacing: 6) {
                    ForEach(Array(sources.prefix(3))) { source in HanlinSourceIcon(url: source.iconURL) }
                    Text(title).font(appearance.sourceFont ?? HanlinTypography.caption.weight(.medium))
                    Text("\(sources.count)", bundle: HanlinLocalization.bundle).font(appearance.metadataFont ?? HanlinTypography.caption.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.quaternary, in: Capsule())
            }.buttonStyle(.plain).accessibilityIdentifier("hanlin-all-sources")
        }
    }
}

public struct HanlinSourcesList: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hanlinChatAppearance) private var appearance
    public let sources: [HanlinSourceReference]
    public let title: String
    public let open: @MainActor (HanlinSourceReference) -> Void
    public init(sources: [HanlinSourceReference], title: String, open: @escaping @MainActor (HanlinSourceReference) -> Void) {
        self.sources = sources; self.title = title; self.open = open
    }
    public var body: some View {
        NavigationStack {
            List(sources) { source in
                Button { open(source) } label: {
                    HStack(spacing: 12) {
                        HanlinSourceIcon(url: source.iconURL)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(source.title).foregroundStyle(.primary).multilineTextAlignment(.leading)
                                .transformEnvironment(\.font) { font in
                                    if let sourceFont = appearance.sourceFont { font = sourceFont }
                                }
                            if let address = source.displayAddress {
                                Text(verbatim: address)
                                    .font(appearance.metadataFont ?? HanlinTypography.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }.padding(.vertical, 4)
                }.buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("hanlin-source-\(source.id)")
            }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(hanlin: "Done") { dismiss() }
                            .accessibilityIdentifier("hanlin-sources-close")
                    }
                }
        }
        // A List has no useful intrinsic width. Content-fitted presentation
        // compressed the entire list into a tiny popover on iPad. Native form
        // sizing supplies a readable platform floor and keeps long lists scrollable.
        .presentationSizing(.form)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.regularMaterial)
        .accessibilityIdentifier("hanlin-scoped-sources")
    }
}

#endif
