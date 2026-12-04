import HanlinAgentActivityCore
import HanlinPresentationKit
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// Display-only conversion of an already returned original native result.
    /// No query, identifier lookup, action, permission or receipt is produced.
    nonisolated static func mapPresentationContent(
        from result: HanlinMapOperationResult
    ) -> HanlinMapContent? {
        do {
            let points = try result.items.enumerated().map { sourceIndex, item in
                HanlinMapPoint(
                    id: "apple-map-point-\(sourceIndex)",
                    sourceIndex: sourceIndex,
                    providerIdentifier: item.identifier,
                    name: item.name ?? "",
                    coordinate: try HanlinMapCoordinate(
                        latitude: item.coordinate.latitude,
                        longitude: item.coordinate.longitude
                    )
                )
            }
            let routes = try result.routes.enumerated().map { sourceIndex, route in
                HanlinMapRoute(
                    id: "apple-map-route-\(sourceIndex)",
                    sourceIndex: sourceIndex,
                    name: route.name,
                    distance: route.distanceMeters,
                    expectedTravelTime: route.expectedTravelTimeSeconds,
                    geometry: try route.geometry.map { coordinates in
                        try coordinates.map { coordinate in
                            try HanlinMapCoordinate(latitude: coordinate.latitude,
                                                    longitude: coordinate.longitude)
                        }
                    }
                )
            }
            // Categories, URL-only and empty results have no native geometry
            // to display. Endpoint items never imply a connecting polyline.
            guard !points.isEmpty || routes.contains(where: { $0.geometry != nil }) else {
                return nil
            }
            return try HanlinMapContent(points: points, routes: routes)
        } catch {
            // A display-validation failure cannot change a completed native
            // operation into a new result, error, route or success receipt.
            return nil
        }
    }

    /// The original producer supplies its existing card, text and exact actions.
    /// Only the optional display field changes, including clearing stale display
    /// data when a later result has no valid map. The caller keeps the original
    /// model/user text and receipt outside this value unchanged as well.
    nonisolated static func attachingMapPresentation(
        to block: NativeUIBlock,
        from result: HanlinMapOperationResult
    ) -> NativeUIBlock {
        guard block.type == .card else { return block }
        var updated = block
        updated.mapPresentation = mapPresentationContent(from: result)
        return updated
    }
}
