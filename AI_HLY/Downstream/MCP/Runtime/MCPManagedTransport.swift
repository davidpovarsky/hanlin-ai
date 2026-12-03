import Foundation
import MCP

/// The original session's transport boundary, including its exact-schema and
/// deferred-request cancellation contracts. No tool catalog or authority lives here.
protocol MCPManagedTransport: MCP.Transport {
    nonisolated var unexpectedTerminations: AsyncStream<MCPTransportTermination> { get }
    func armRequest(_ ticket: MCPRequestCancellation) async throws
    func finishRequest(_ ticket: MCPRequestCancellation, contextCreated: Bool) async
    func retireManagedRequest(_ ticket: MCPRequestCancellation) async
    func beginSchemaObservation() async
    func finishSchemaObservation() async throws -> [String: Data]
    func discardSchemaObservation() async
    func didNegotiateProtocolVersion(_ version: String) async throws
}

extension MCPManagedTransport {
    // Embedded Node keeps its original SDK/stdio negotiation unchanged.
    func didNegotiateProtocolVersion(_ version: String) async throws {}
}
