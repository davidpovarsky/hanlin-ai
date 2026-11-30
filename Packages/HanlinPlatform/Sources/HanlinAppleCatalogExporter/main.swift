import Foundation
import HanlinScriptDeviceServices
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

private enum ExportError: LocalizedError {
    case arguments(String)
    var errorDescription: String? {
        switch self { case .arguments(let message): return message }
    }
}

private struct ExportedFile: Codable {
    let name: String
    let bytes: Int
}

private struct ExportManifest: Codable {
    let generator: String
    let schemaRevision: Int
    let operationCount: Int
    let generatedAt: Date
    let suppliedSourceRevision: String?
    let files: [ExportedFile]
}

private func exportCatalog(arguments: [String]) throws {
    let usage = "Usage: HanlinAppleCatalogExporter --output <directory> [--source-revision <40-character-git-sha>]"
    if arguments == ["--help"] || arguments == ["-h"] {
        print(usage)
        return
    }
    var directory: String?
    var revision: String?
    var index = 0
    while index < arguments.count {
        let flag = arguments[index]
        guard index + 1 < arguments.count else { throw ExportError.arguments(usage) }
        let value = arguments[index + 1]
        switch flag {
        case "--output":
            guard directory == nil, !value.isEmpty else { throw ExportError.arguments("Provide one output directory.") }
            directory = value
        case "--source-revision":
            guard revision == nil,
                  value.range(of: "^[0-9a-fA-F]{40}$", options: .regularExpression) != nil else {
                throw ExportError.arguments("Source revision must be one complete Git SHA.")
            }
            revision = value.lowercased()
        default: throw ExportError.arguments("Unknown argument: \(flag). \(usage)")
        }
        index += 2
    }
    guard let directory else { throw ExportError.arguments(usage) }

    // All output comes directly from the production catalog implementation.
    let payloads: [(String, Data)] = [
        ("apple-capabilities.json", try HanlinAppleCapabilityCatalog.json()),
        ("apple-capabilities.md", Data(HanlinAppleCapabilityCatalog.markdown().utf8)),
        ("apple-capabilities.d.ts", Data(try HanlinAppleCapabilityCatalog.typeScriptDeclarations().utf8))
    ]
    let output = URL(fileURLWithPath: directory, isDirectory: true).standardizedFileURL
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for (name, data) in payloads {
        try data.write(to: output.appendingPathComponent(name), options: .atomic)
    }
    let manifest = ExportManifest(
        generator: "HanlinAppleCapabilityCatalog",
        schemaRevision: HanlinAppleCapabilityCatalog.schemaRevision,
        operationCount: HanlinAppleCapabilityCatalog.operations.count,
        generatedAt: Date(), suppliedSourceRevision: revision,
        files: payloads.map { ExportedFile(name: $0.0, bytes: $0.1.count) }
    )
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(manifest)
    // Written last so a manifest represents a complete export, not partial output.
    try data.write(to: output.appendingPathComponent("export-manifest.json"), options: .atomic)
    print(String(decoding: data, as: UTF8.self))
}

do {
    try exportCatalog(arguments: Array(CommandLine.arguments.dropFirst()))
} catch {
    FileHandle.standardError.write(Data("Catalog export failed: \(error.localizedDescription)\n".utf8))
    exit(EXIT_FAILURE)
}
