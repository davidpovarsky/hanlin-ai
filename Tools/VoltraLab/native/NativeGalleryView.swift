import Foundation
import SwiftUI
import VoltraWidgetRuntime

/// A read-only preview of the bundled, trusted lab fixture. This uses the
/// original native Voltra View, not a screenshot, web replica or new
/// WidgetKit activity. Do not pass arbitrary agent or network content here.
@MainActor public struct HanlinVoltraLabGallery: View {
    private struct Fixture: Decodable {
        let widget: JSONValue
        let activityCompressed: String
    }

    private enum Surface: Hashable {
        case activity(VoltraRegion)
        case widget(String)

        var label: String {
            switch self {
            case .activity(let region): return region.rawValue
            case .widget(let family): return family
            }
        }
    }

    private let activity: VoltraLiveActivityPayload
    private let widgets: [String: VoltraNode]
    private static let families = [
        "systemSmall", "systemMedium", "systemLarge", "systemExtraLarge",
        "accessoryCircular", "accessoryRectangular", "accessoryInline"
    ]

    @State private var surface: Surface = .activity(.lockScreen)
    @State private var rtl = true
    @State private var dark = false

    public init(bundledFixture data: Data) throws {
        let fixture = try JSONDecoder().decode(Fixture.self, from: data)
        let decoded = try BrotliCompression.decompress(base64String: fixture.activityCompressed)
        let activity = try VoltraLiveActivityPayload(jsonString: decoded)
        guard !activity.isUnsupportedVersion, let root = fixture.widget.objectValue else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let stylesheet = root["s"]?.arrayValue?.compactMap { $0.objectValue }
        let elements = root["e"]?.arrayValue
        var widgets: [String: VoltraNode] = [:]
        for family in Self.families {
            guard let content = root[family] else { throw CocoaError(.fileReadCorruptFile) }
            widgets[family] = VoltraNode(from: content, stylesheet: stylesheet, sharedElements: elements)
        }
        self.activity = activity
        self.widgets = widgets
    }

    private var surfaces: [Surface] {
        VoltraRegion.allCases.map(Surface.activity) + Self.families.map(Surface.widget)
    }

    private var root: VoltraNode {
        switch surface {
        case .activity(let region):
            let nodes = activity.regions[region] ?? []
            return nodes.count == 1 ? nodes[0] : .array(nodes)
        case .widget(let family):
            return widgets[family] ?? .empty
        }
    }

    private var widgetEnvironment: VoltraWidgetEnvironment? {
        guard case .widget = surface else { return nil }
        return VoltraWidgetEnvironment(isHomeScreenWidget: true, renderingMode: .fullColor, showsContainerBackground: true)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Preview surface", selection: $surface) {
                    ForEach(surfaces, id: \.self) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.menu)
                Toggle("Right to left", isOn: $rtl)
                Toggle("Dark appearance", isOn: $dark)
                Voltra(root: root, activityId: "hanlin-voltra-lab-static", widget: widgetEnvironment)
                    .allowsHitTesting(false)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(dark ? Color.black : Color.white, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("hanlin-voltra-lab-preview")
                Text("Static lab preview · no Live Activity is started")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Voltra Lab")
    }
}
