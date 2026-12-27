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
    struct Identity: Equatable {
        let id: UUID
        let row: PersistentIdentifier
    }

    static func identities(_ models: [AllModels]) -> [Identity] {
        models.filter { !$0.isDeleted }.map { Identity(id: $0.id, row: $0.persistentModelID) }
    }

    static func refresh(
        models: inout [AllModels],
        selectedModelIndex: inout Int,
        selectedModelID: UUID?,
        from catalog: [AllModels]
    ) {
        // An invalidated SwiftData row can no longer answer even an id getter.
        // Match the cached object in the new query before reading any properties.
        let nextIndex: Int
        if let selectedModelID {
            let matches = catalog.indices.filter { catalog[$0].id == selectedModelID }
            nextIndex = matches.count == 1 ? (matches.first ?? -1) : -1
        } else if models.indices.contains(selectedModelIndex) {
            let previous = models[selectedModelIndex]
            nextIndex = catalog.firstIndex { $0 === previous } ?? -1
        } else {
            nextIndex = -1
        }
        models = catalog
        selectedModelIndex = nextIndex
    }

    /// The compact composer consumes a value snapshot of the catalog. Refresh
    /// that original endpoint even when the selected index did not move.
    static func refreshMountedEndpoint(
        in bridge: HanlinActiveComposerSessionBridge?,
        sessionID: UUID,
        registrationToken: UUID,
        catalog: [AllModels],
        isReadyToSend: Bool
    ) {
        guard let bridge,
              bridge.expectedActiveSessionID == nil || bridge.expectedActiveSessionID == sessionID,
              var endpoint = bridge.activeEndpoint,
              endpoint.sessionID == sessionID,
              endpoint.registrationToken == registrationToken else { return }
        endpoint.modelTemp = catalog
        endpoint.isReadyToSend = isReadyToSend
        // Keep the same live draft/mode bindings, callbacks and registration.
        bridge.update(endpoint: endpoint)
    }
}
