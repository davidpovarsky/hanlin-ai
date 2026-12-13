import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// Route data selects native options only. The original NativeAppSession supplies authority.
enum HanlinAppleVisionKitRoute {
    static let appID = "hanlin.apple.visionkit"
    static let screen = "scan"

    enum Request: Sendable {
        case document(HanlinAppleVisionKitDocumentRequest)
        case data(HanlinAppleVisionKitDataRequest)

        var operationID: String {
            switch self {
            case .document: "visionkit.scan_document"
            case .data: "visionkit.scan_data"
            }
        }

        func encodedJSON() throws -> String {
            let encoded: Data
            switch self {
            case .document(let value):
                try value.validate()
                encoded = try JSONEncoder().encode(value)
            case .data(let value):
                try value.validate()
                encoded = try JSONEncoder().encode(value)
            }
            guard encoded.count <= HanlinAppleVisionKitBudget.standard.maximumRequestBytes else {
                throw Failure.invalidRoute
            }
            return String(decoding: encoded, as: UTF8.self)
        }

        static func decode(_ json: String) throws -> Self {
            // The original trusted SDK bound is checked before allocating/parsing JSON.
            guard json.utf8.count <= HanlinAppleVisionKitBudget.standard.maximumRequestBytes else {
                throw Failure.invalidRoute
            }
            guard let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                  let operation = object["operation"] as? String else { throw Failure.invalidRoute }
            switch operation {
            case "scan_document": return .document(try HanlinAppleVisionKitDocumentRequest.decode(json))
            case "scan_data": return .data(try HanlinAppleVisionKitDataRequest.decode(json))
            default: throw Failure.invalidRoute
            }
        }
    }

    static func route(request: Request) throws -> NativeAppRoute {
        .init(appID: appID, screen: screen,
              payload: .dictionary(["requestJSON": try request.encodedJSON()]))
    }

    static func request(from route: NativeAppRoute?) throws -> Request? {
        guard let route else { return nil }
        guard route.appID == appID, route.screen == screen,
              Set(route.payload.values.keys) == ["requestJSON"],
              let json = route.payload.string("requestJSON") else { throw Failure.invalidRoute }
        do { return try Request.decode(json) }
        catch { throw Failure.invalidRoute }
    }

    enum Failure: LocalizedError, Equatable {
        case invalidRoute, invalidSession, unavailable, outputNotOwned
        var errorDescription: String? {
            let key: String = switch self {
            case .invalidRoute: "invalidRoute"
            case .invalidSession: "sessionEnded"
            case .unavailable: "operationFailed"
            case .outputNotOwned: "outputUnavailable"
            }
            return RuntimeL10n.appleNative("visionKitNative." + key)
        }
    }
}
