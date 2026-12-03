import Foundation

enum MCPRemoteTransportError: String, Error, LocalizedError, Sendable {
    case invalidEndpoint, invalidResponse, unsupportedProtocol, responseTooLarge
    case unauthenticated, denied, sessionExpired, transportFailed, capacityExceeded
    case redirectRefused

    var errorDescription: String? { "Remote MCP connection failed (" + rawValue + ")." }
}

/// Incremental POST-response framing only; JSON-RPC semantics remain in MCP.Client.
/// No GET subscription, resume ID, reconnect or original-request replay is introduced.
struct MCPRemoteHTTPFraming {
    enum Mode: Sendable { case json, eventStream, empty }
    static let maximumBytes = 1_048_576
    static let maximumMessages = 128

    let mode: Mode
    private var count = 0
    private var buffer = Data()
    private var eventData = Data()
    private var hasData = false
    private var previousCR = false
    private var firstLine = true
    private var messages = 0

    mutating func append(_ bytes: Data) throws -> [Data] {
        guard bytes.count <= Self.maximumBytes - count else { throw MCPRemoteTransportError.responseTooLarge }
        count += bytes.count
        switch mode {
        case .empty:
            guard bytes.isEmpty else { throw MCPRemoteTransportError.invalidResponse }
            return []
        case .json:
            buffer.append(bytes)
            return []
        case .eventStream:
            var output: [Data] = []
            for byte in bytes {
                if byte == 13 {
                    if let message = try finishLine() { output.append(message) }
                    previousCR = true
                } else if byte == 10 {
                    if previousCR { previousCR = false }
                    else if let message = try finishLine() { output.append(message) }
                } else {
                    previousCR = false
                    buffer.append(byte)
                }
            }
            return output
        }
    }

    mutating func finish() throws -> [Data] {
        switch mode {
        case .empty: return []
        case .json:
            guard !buffer.isEmpty else { throw MCPRemoteTransportError.invalidResponse }
            let result = buffer
            buffer.removeAll(keepingCapacity: false)
            return [result]
        case .eventStream:
            // A data event is dispatched only at its terminating empty line.
            guard buffer.isEmpty, !hasData else { throw MCPRemoteTransportError.invalidResponse }
            return []
        }
    }

    private mutating func finishLine() throws -> Data? {
        var line = buffer
        buffer.removeAll(keepingCapacity: true)
        if firstLine {
            firstLine = false
            if line.starts(with: [0xef, 0xbb, 0xbf]) { line.removeFirst(3) }
        }
        guard String(data: line, encoding: .utf8) != nil else { throw MCPRemoteTransportError.invalidResponse }
        if line.isEmpty {
            guard hasData else { return nil }
            guard messages < Self.maximumMessages else { throw MCPRemoteTransportError.responseTooLarge }
            messages += 1
            let message = eventData
            eventData.removeAll(keepingCapacity: false)
            hasData = false
            return message
        }
        guard line.starts(with: Data("data".utf8)) else { return nil }
        if line.count == 4 { line.removeAll() }
        else {
            guard line[line.startIndex + 4] == 58 else { return nil }
            line.removeFirst(5)
            if line.first == 32 { line.removeFirst() }
        }
        if hasData { eventData.append(10) }
        eventData.append(line)
        hasData = true
        return nil
    }
}
