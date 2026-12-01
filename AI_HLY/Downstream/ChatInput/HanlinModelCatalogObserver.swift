import Foundation
import SwiftData
import SwiftUI

/// Observe the original catalog below the transcript. Native keystrokes do not
/// query models, and unrelated saves do not refresh the mounted selection.
@MainActor
struct HanlinModelCatalogObserver: View {
    @Query(sort: \AllModels.position, order: .forward) private var models: [AllModels]
    let onChange: ([AllModels]) -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: models.map(\.id)) { _, _ in
                onChange(models)
            }
    }
}

/// Passive cache reconciliation. Explicit selection and its capability changes
/// remain with HanlinApplicationModelAccess and ChatView.selectModel.
@MainActor
enum HanlinModelCatalogSelection {
    static func refresh(
        models: inout [AllModels],
        selectedModelIndex: inout Int,
        selectedModelID: UUID?,
        from catalog: [AllModels]
    ) {
        // Capture the old row before replacing/reordering the array. A saved
        // UUID always wins, including when it no longer exists in the catalog.
        let previousID = selectedModelID ?? (models.indices.contains(selectedModelIndex)
            ? models[selectedModelIndex].id : nil)
        let nextIndex = previousID.flatMap { id in
            catalog.firstIndex(where: { $0.id == id })
        } ?? -1
        models = catalog
        selectedModelIndex = nextIndex
    }
}
