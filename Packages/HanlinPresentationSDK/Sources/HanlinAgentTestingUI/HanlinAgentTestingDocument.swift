import CoreTransferable
import Foundation
import HanlinAgentCore
import UniformTypeIdentifiers

/// Native JSON documents use the original Codable schema. Reports are export
/// only: importing a document can never manufacture execution evidence.
public struct HanlinAgentTestingDocument: Transferable, Sendable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { (document: Self) in document.data }
    }
    public let data: Data

    public init(suite: HanlinAgentTestSuite) throws {
        try suite.validate()
        data = try Self.encode(suite)
    }

    public init(report: HanlinAgentTestReport) throws {
        data = try Self.encode(report)
    }

    public static func decodeSuite(_ data: Data) throws -> HanlinAgentTestSuite {
        let suite = try JSONDecoder().decode(HanlinAgentTestSuite.self, from: data)
        try suite.validate()
        return suite
    }

    public static func encode<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    public static func jsonText<Value: Encodable>(_ value: Value) throws -> String {
        String(decoding: try encode(value), as: UTF8.self)
    }

    /// Keep the original picker URL and its security scope for the entire read.
    /// The joined worker owns the scope even if its awaiting presentation closes.
    public static func readSuite(from url: URL) async throws -> HanlinAgentTestSuite {
        let read = Task.detached(priority: .userInitiated) {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            try Task.checkCancellation()
            let data = try Data(contentsOf: url)
            try Task.checkCancellation()
            return try Self.decodeSuite(data)
        }
        return try await withTaskCancellationHandler {
            try await read.value
        } onCancel: {
            read.cancel()
        }
    }
}
