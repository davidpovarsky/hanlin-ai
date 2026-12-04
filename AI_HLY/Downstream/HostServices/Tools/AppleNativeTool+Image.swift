import Foundation
import HanlinLocalization
import UniformTypeIdentifiers
import HanlinScriptDeviceServices

extension AppleNativeTool {
    func imageEditingResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        let result = try JSONDecoder().decode(HanlinImageOperationResult.self, from: Data(json.utf8))
        let title = RuntimeL10n.appleNative("Image editing")
        var children: [NativeUIBlock] = []
        if let capabilities = result.capabilities {
            for (label, values) in [
                (RuntimeL10n.appleNative("Readable image formats"), capabilities.readableTypeIdentifiers),
                (RuntimeL10n.appleNative("Writable image formats"), capabilities.writableTypeIdentifiers),
                (RuntimeL10n.appleNative("Available image edits"), capabilities.edits.map(\.rawValue)),
                (RuntimeL10n.appleNative("Available fonts"), capabilities.availablePostScriptFonts)
            ] {
                children.append(.init(type: .card, title: label,
                    items: values.map { .init(id: $0, title: $0) },
                    compactItemLimit: 4, allowsExpansion: true))
            }
        }
        var values: [NativeUIKeyValue] = []
        if let info = result.input {
            values += [
                .init(key: RuntimeL10n.appleNative("Original dimensions"), value: "\(info.pixelWidth) × \(info.pixelHeight)"),
                .init(key: RuntimeL10n.appleNative("Image format"), value: info.typeIdentifier),
                .init(key: RuntimeL10n.appleNative("Image count"), value: String(info.imageCount))
            ]
        }
        var file: NativeUIFileReference?
        var preview: String?
        var mime: String?
        if let output = result.output {
            let type = UTType(output.typeIdentifier)
            mime = output.mimeType ?? type?.preferredMIMEType
            // Native output is retained through the original authorized Host
            // file service. No new cache, file grant or image processor is used.
            if let encoded = output.dataBase64 {
                var artifact: [String: Any] = ["dataBase64": encoded]
                if let mime { artifact["mimeType"] = mime }
                file = try await retainArtifact(artifact,
                    fallbackFileName: "image-output." + (type?.preferredFilenameExtension ?? "image"))
                preview = encoded
            }
            values += [
                .init(key: RuntimeL10n.appleNative("Output dimensions"), value: "\(output.pixelWidth) × \(output.pixelHeight)"),
                .init(key: RuntimeL10n.appleNative("File size"), value: ByteCountFormatter.string(fromByteCount: Int64(output.byteCount), countStyle: .file))
            ]
        }
        return [.init(type: .card, title: title,
            footnote: result.warnings.isEmpty ? nil : result.warnings.joined(separator: "\n"),
            systemImage: "photo.badge.checkmark", embeddedImageBase64: preview, embeddedImageMIMEType: mime,
            keyValues: values, children: children, compactItemLimit: 4,
            preferredExpandedPresentation: .fullScreen, allowsExpansion: true, file: file)]
    }
}
