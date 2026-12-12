import CoreFoundation
import Foundation
import HanlinScriptingApplicationRuntime
import UIKit

extension HanlinScriptingPlatform {
    func performSystemOperation(
        _ operation: String,
        payloadJSON: String
    ) async throws -> HanlinScriptingSystemResult {
        if operation.hasPrefix("miniapps."), let externalMiniAppOperation {
            return .string(try await externalMiniAppOperation(operation, payloadJSON))
        }
        guard payloadJSON.utf8.count <= 24 * 1_024 * 1_024,
              let data = payloadJSON.data(using: .utf8),
              let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        let pasteboard = UIPasteboard.general
        switch operation {
        case "pasteboard.changeCount": return .integer(pasteboard.changeCount)
        case "pasteboard.hasStrings": return .bool(pasteboard.hasStrings)
        case "pasteboard.hasImages": return .bool(pasteboard.hasImages)
        case "pasteboard.hasURLs": return .bool(pasteboard.hasURLs)
        case "pasteboard.numberOfItems": return .integer(pasteboard.numberOfItems)
        case "pasteboard.getString": return .string(pasteboard.string)
        case "pasteboard.getStrings": return .strings(pasteboard.strings)
        case "pasteboard.getURL": return .string(pasteboard.url?.absoluteString)
        case "pasteboard.getURLs": return .strings(pasteboard.urls?.map(\.absoluteString))
        case "pasteboard.getImage":
            return .string(try pasteboard.image.map(Self.encodedPasteboardImage)?.base64EncodedString())
        case "pasteboard.getImages":
            return .strings(try pasteboard.images?.prefix(16).map {
                try Self.encodedPasteboardImage($0).base64EncodedString()
            })
        case "pasteboard.setString":
            pasteboard.string = try Self.optionalBoundedString(payload["value"], limit: 1_048_576)
            return .null
        case "pasteboard.setStrings":
            pasteboard.strings = try Self.optionalBoundedStrings(payload["value"])
            return .null
        case "pasteboard.setURL":
            pasteboard.url = try Self.optionalURL(payload["value"])
            return .null
        case "pasteboard.setURLs":
            pasteboard.urls = try Self.optionalURLs(payload["value"])
            return .null
        case "pasteboard.setImage":
            pasteboard.image = try Self.optionalPasteboardImage(payload["value"])
            return .null
        case "pasteboard.setImages":
            guard let values = payload["values"] else {
                pasteboard.images = nil
                return .null
            }
            guard let values = values as? [Any], values.count <= 16 else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            var totalBytes = 0
            pasteboard.images = try values.map { value in
                guard let encoded = value as? String,
                      encoded.utf8.count <= 24 * 1_024 * 1_024,
                      let data = Data(base64Encoded: encoded) else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                totalBytes += data.count
                guard totalBytes <= 16 * 1_024 * 1_024, let image = UIImage(data: data) else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                return image
            }
            return .null
        case "pasteboard.addItems":
            pasteboard.addItems(try Self.pasteboardItems(from: payload["items"]))
            return .null
        case "pasteboard.setItems":
            let items = try Self.pasteboardItems(from: payload["items"])
            var options: [UIPasteboard.OptionsKey: Any] = [:]
            if let localOnly = try Self.optionalBoolean(payload["localOnly"]) {
                options[.localOnly] = localOnly
            }
            if let milliseconds = try Self.optionalFiniteNumber(payload["expirationMilliseconds"]) {
                options[.expirationDate] = Date(timeIntervalSince1970: milliseconds / 1_000)
            }
            pasteboard.setItems(items, options: options)
            return .null
        case "pasteboard.getItems":
            return .pasteboardItems(try Self.encodedPasteboardItems(pasteboard.items))
        case "safari.openURL":
            guard let urlString = try Self.optionalBoundedString(payload["url"], limit: 8_192),
                  let url = URL(string: urlString), url.scheme != nil else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            return .bool(await UIApplication.shared.open(url, options: [:]))
        default:
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
    }

    private static func encodedPasteboardImage(_ image: UIImage) throws -> Data {
        guard let data = image.pngData(), data.count <= 16 * 1_024 * 1_024 else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return data
    }

    private static func optionalPasteboardImage(_ value: Any?) throws -> UIImage? {
        guard let value, !(value is NSNull) else { return nil }
        guard let encoded = value as? String,
              encoded.utf8.count <= 24 * 1_024 * 1_024,
              let data = Data(base64Encoded: encoded), data.count <= 16 * 1_024 * 1_024,
              let image = UIImage(data: data) else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return image
    }

    private static func pasteboardItems(from value: Any?) throws -> [[String: Any]] {
        guard let wireItems = value as? [Any], wireItems.count <= 64 else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        var totalBytes = 0
        return try wireItems.map { wireItem in
            guard let representations = wireItem as? [String: Any], representations.count <= 64 else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            return try representations.reduce(into: [String: Any]()) { item, entry in
                let identifier = entry.key
                guard !identifier.isEmpty, identifier.utf8.count <= 512, !identifier.contains("\0"),
                      let wireValue = entry.value as? [String: Any],
                      let kind = wireValue["kind"] as? String,
                      let encodedValue = wireValue["value"] as? String else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                switch kind {
                case "string":
                    let byteCount = encodedValue.utf8.count
                    guard byteCount <= 1_048_576 else {
                        throw HanlinScriptingPlatformError.invalidSystemServicePayload
                    }
                    totalBytes += byteCount
                    item[identifier] = encodedValue
                case "data", "image":
                    guard encodedValue.utf8.count <= 24 * 1_024 * 1_024,
                          let data = Data(base64Encoded: encodedValue) else {
                        throw HanlinScriptingPlatformError.invalidSystemServicePayload
                    }
                    totalBytes += data.count
                    if kind == "image" {
                        guard let image = UIImage(data: data) else {
                            throw HanlinScriptingPlatformError.invalidSystemServicePayload
                        }
                        item[identifier] = image
                    } else {
                        item[identifier] = data
                    }
                default:
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                guard totalBytes <= 16 * 1_024 * 1_024 else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
            }
        }
    }

    private static func encodedPasteboardItems(
        _ items: [[String: Any]]
    ) throws -> [HanlinScriptingPasteboardItem] {
        guard items.count <= 64 else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        var totalBytes = 0
        return try items.map { item in
            guard item.count <= 64 else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            var representations: [String: HanlinScriptingPasteboardItem.Representation] = [:]
            for (identifier, value) in item {
                guard !identifier.isEmpty, identifier.utf8.count <= 512, !identifier.contains("\0") else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                let representation: HanlinScriptingPasteboardItem.Representation?
                if let string = value as? String {
                    let byteCount = string.utf8.count
                    guard byteCount <= 1_048_576 else {
                        throw HanlinScriptingPlatformError.invalidSystemServicePayload
                    }
                    totalBytes += byteCount
                    representation = .string(string)
                } else if let image = value as? UIImage {
                    let data = try encodedPasteboardImage(image)
                    totalBytes += data.count
                    representation = .image(data)
                } else if let data = value as? Data {
                    totalBytes += data.count
                    representation = .data(data)
                } else if let url = value as? URL {
                    let string = url.absoluteString
                    totalBytes += string.utf8.count
                    representation = .string(string)
                } else {
                    representation = nil
                }
                guard totalBytes <= 16 * 1_024 * 1_024 else {
                    throw HanlinScriptingPlatformError.invalidSystemServicePayload
                }
                if let representation { representations[identifier] = representation }
            }
            return HanlinScriptingPasteboardItem(representations: representations)
        }
    }

    private static func optionalBoolean(_ value: Any?) throws -> Bool? {
        if value == nil || value is NSNull { return nil }
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return number.boolValue
    }

    private static func optionalFiniteNumber(_ value: Any?) throws -> Double? {
        if value == nil || value is NSNull { return nil }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return number.doubleValue
    }

    nonisolated private static func optionalBoundedString(_ value: Any?, limit: Int) throws -> String? {
        if value == nil || value is NSNull { return nil }
        guard let value = value as? String, value.utf8.count <= limit, !value.contains("\0") else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return value
    }

    nonisolated private static func optionalBoundedStrings(_ value: Any?) throws -> [String]? {
        if value == nil || value is NSNull { return nil }
        guard let values = value as? [Any], values.count <= 128 else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return try values.map {
            guard let value = try optionalBoundedString($0, limit: 1_048_576) else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            return value
        }
    }

    nonisolated private static func optionalURL(_ value: Any?) throws -> URL? {
        guard let string = try optionalBoundedString(value, limit: 8_192) else { return nil }
        guard let url = URL(string: string), url.scheme != nil else {
            throw HanlinScriptingPlatformError.invalidSystemServicePayload
        }
        return url
    }

    nonisolated private static func optionalURLs(_ value: Any?) throws -> [URL]? {
        guard let strings = try optionalBoundedStrings(value) else { return nil }
        return try strings.map {
            guard $0.utf8.count <= 8_192, let url = URL(string: $0), url.scheme != nil else {
                throw HanlinScriptingPlatformError.invalidSystemServicePayload
            }
            return url
        }
    }
}
