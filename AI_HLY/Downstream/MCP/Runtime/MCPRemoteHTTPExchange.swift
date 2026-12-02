import Foundation

struct MCPRemoteHTTPResponse: Sendable {
    let status: Int
    let url: URL
    let contentType: String?
    let sessionID: String?
    let expectedLength: Int64
}

enum MCPRemoteHTTPEvent: Sendable {
    case response(MCPRemoteHTTPResponse)
    case bytes(Data)
}

/// An exchange starts synchronously before a cancellation frame can be scheduled.
/// Starting establishes possible submission, never proof that a remote write committed.
protocol MCPRemoteHTTPExchanging: AnyObject, Sendable {
    var events: AsyncThrowingStream<MCPRemoteHTTPEvent, Error> { get }
    func start(request: URLRequest, body: Data)
    func cancel()
}

/// Ephemeral per-request URLSession, with explicit redirect refusal and bounded delivery.
/// Delegate callbacks and lifecycle state are protected independently of transport actors.
final class MCPRemoteHTTPExchange: NSObject, MCPRemoteHTTPExchanging,
    URLSessionDataDelegate, @unchecked Sendable {
    let events: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>
    private let continuation: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.Continuation
    private let lock = NSLock()
    private var session: URLSession?
    private var task: URLSessionUploadTask?
    private var received = 0
    private var finished = false

    override init() {
        let (stream, continuation) = AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.makeStream(
            bufferingPolicy: .bufferingOldest(32))
        events = stream
        self.continuation = continuation
        super.init()
    }

    func start(request: URLRequest, body: Data) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 35
        configuration.timeoutIntervalForResource = 40
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
        let task = session.uploadTask(with: request, from: body)
        let mayStart = lock.withLock {
            guard !finished, self.session == nil else { return false }
            self.session = session
            self.task = task
            return true
        }
        guard mayStart else { session.invalidateAndCancel(); return }
        task.resume()
    }

    func cancel() { finish(CancellationError()) }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
        finish(MCPRemoteTransportError.redirectRefused)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, let url = http.url,
              response.expectedContentLength <= MCPRemoteHTTPFraming.maximumBytes else {
            completionHandler(.cancel)
            finish(MCPRemoteTransportError.responseTooLarge)
            return
        }
        let event = MCPRemoteHTTPResponse(status: http.statusCode, url: url,
            contentType: http.value(forHTTPHeaderField: "Content-Type"),
            sessionID: http.value(forHTTPHeaderField: "Mcp-Session-Id"),
            expectedLength: response.expectedContentLength)
        guard deliver(.response(event)) else { completionHandler(.cancel); return }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let allowed = lock.withLock {
            guard !finished, data.count <= MCPRemoteHTTPFraming.maximumBytes - received else { return false }
            received += data.count
            return true
        }
        guard allowed else { finish(MCPRemoteTransportError.responseTooLarge); return }
        _ = deliver(.bytes(data))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error as? URLError, error.code == .cancelled { finish(CancellationError()) }
        else if error != nil { finish(MCPRemoteTransportError.transportFailed) }
        else { finish(nil) }
    }

    private func deliver(_ event: MCPRemoteHTTPEvent) -> Bool {
        guard !lock.withLock({ finished }) else { return false }
        switch continuation.yield(event) {
        case .enqueued: return true
        case .dropped:
            finish(MCPRemoteTransportError.responseTooLarge)
        case .terminated:
            finish(CancellationError())
        @unknown default:
            finish(MCPRemoteTransportError.transportFailed)
        }
        return false
    }

    private func finish(_ error: (any Error)?) {
        let ownedSession: URLSession? = lock.withLock {
            guard !finished else { return nil }
            finished = true
            let owned = session
            session = nil
            task = nil
            return owned
        }
        if let error { continuation.finish(throwing: error) }
        else { continuation.finish() }
        ownedSession?.invalidateAndCancel()
    }
}
