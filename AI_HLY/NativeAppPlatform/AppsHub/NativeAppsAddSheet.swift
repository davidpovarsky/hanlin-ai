import HanlinPresentationKit
import HanlinLocalization
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptStore
import SwiftUI

/// Visibility management is separate from import and never repeats the
/// already installed, visible Swift catalog.
struct NativeAppsHiddenAppsView: View {
    let items: [HanlinMiniAppCatalogItem]
    let packages: [HanlinStoredPackageSnapshot]
    let host: HanlinMiniAppHost
    @Environment(\.dismiss) private var dismiss

    private var hiddenEntries: [(id: HanlinAppID, name: String)] {
        var entries = items.filter { host.isHidden($0.id) }.map {
            (id: $0.id, name: $0.descriptor.name.preferredValue(forLocale: Locale.current.identifier))
        }
        let catalogIDs = Set(items.map(\.id))
        entries += packages.filter {
            !catalogIDs.contains($0.appID) && host.isHidden($0.appID)
        }.map { (id: $0.appID, name: $0.manifest?.name ?? $0.record.packageID.rawValue) }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                if hiddenEntries.isEmpty {
                    ContentUnavailableView(hanlin: "No Hidden Apps", systemImage: "eye")
                }
                ForEach(hiddenEntries, id: \.id) { entry in
                    Button { host.setHidden(false, appID: entry.id) } label: {
                        Label(entry.name, systemImage: "eye")
                    }
                    .accessibilityIdentifier("hanlin-unhide-app-\(entry.id.rawValue)")
                }
            }
            .navigationTitle(Text("Hidden Apps", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-hidden-apps-list")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(hanlin: "Done") { dismiss() }
                        .accessibilityIdentifier("hanlin-hidden-apps-done")
                }
            }
        }
    }
}
