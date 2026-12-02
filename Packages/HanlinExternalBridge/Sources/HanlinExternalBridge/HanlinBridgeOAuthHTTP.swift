import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct HanlinBridgeOAuthHTTPResponse: Sendable {
    let status: Int
    let contentType: String?
    let data: Data
}

/// Dedicated ephemeral HTTP client: no cookie/credential persistence, redirects,
/// unbounded response buffering, or raw server errors in logs.
struct HanlinBridgeOAuthHTTP: Sendable {
    func post(to endpoint: URL, fields: [String: String]) async throws -> HanlinBridgeOAuthHTTPResponse {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = HanlinBridgeOAuthForm.data(fields)
        guard (request.httpBody?.count ?? 0) <= 65_536 else { throw HanlinBridgeOAuthError.invalidConfiguration }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 30
        let delegate = HanlinBridgeOAuthHTTPDelegate(endpoint: endpoint, maximumBytes: 65_536)
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request)
                if delegate.install(continuation, task: task) { task.resume() }
            }
        } onCancel: {
            delegate.cancel()
        }
    }
}

private final class HanlinBridgeOAuthHTTPDelegate: NSObject, URLSessionDataDelegate, Sendable {
    private struct State {
        var continuation: CheckedContinuation<HanlinBridgeOAuthHTTPResponse, any Error>?
        var task: URLSessionDataTask?
        var data = Data()
        var status: Int?
        var contentType: String?
        var finished = false
    }

    private let state = Mutex(State())
    private let endpoint: URL
    private let maximumBytes: Int

    init(endpoint: URL, maximumBytes: Int) {
        self.endpoint = endpoint
        self.maximumBytes = maximumBytes
    }

    func install(
        _ continuation: CheckedContinuation<HanlinBridgeOAuthHTTPResponse, any Error>,
        task: URLSessionDataTask
    ) -> Bool {
        let installed = state.withLock { state in
            guard !state.finished else { return false }
            state.continuation = continuation
            state.task = task
            return true
        }
        if !installed {
            task.cancel()
            continuation.resume(throwing: HanlinBridgeOAuthError.cancelled)
        }
        return installed
    }

    func cancel() { finish(.failure(HanlinBridgeOAuthError.cancelled), cancelTask: true) }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
        finish(.failure(HanlinBridgeOAuthError.redirectRejected), cancelTask: true)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse,
              http.url?.absoluteString == endpoint.absoluteString else {
            completionHandler(.cancel)
            finish(.failure(HanlinBridgeOAuthError.transportFailure), cancelTask: true)
            return
        }
        guard response.expectedContentLength <= Int64(maximumBytes) else {
            completionHandler(.cancel)
            finish(.failure(HanlinBridgeOAuthError.responseTooLarge), cancelTask: true)
            return
        }
        let accepted = state.withLock { state in
            guard !state.finished else { return false }
            state.status = http.statusCode
            state.contentType = http.value(forHTTPHeaderField: "Content-Type")
            return true
        }
        completionHandler(accepted ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let overflow = state.withLock { state in
            guard !state.finished else { return false }
            guard data.count <= maximumBytes - state.data.count else { return true }
            state.data.append(data)
            return false
        }
        if overflow { finish(.failure(HanlinBridgeOAuthError.responseTooLarge), cancelTask: true) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if error != nil {
            finish(.failure(HanlinBridgeOAuthError.transportFailure), cancelTask: false)
            return
        }
        let response = state.withLock { state -> HanlinBridgeOAuthHTTPResponse? in
            guard !state.finished, let status = state.status else { return nil }
            return HanlinBridgeOAuthHTTPResponse(status: status, contentType: state.contentType, data: state.data)
        }
        if let response { finish(.success(response), cancelTask: false) }
        else { finish(.failure(HanlinBridgeOAuthError.transportFailure), cancelTask: false) }
    }

    private func finish(_ result: Result<HanlinBridgeOAuthHTTPResponse, any Error>, cancelTask: Bool) {
        let completion = state.withLock { state -> (
            CheckedContinuation<HanlinBridgeOAuthHTTPResponse, any Error>?, URLSessionDataTask?
        ) in
            guard !state.finished else { return (nil, nil) }
            state.finished = true
            let continuation = state.continuation
            let task = state.task
            state.continuation = nil
            state.task = nil
            state.data.removeAll(keepingCapacity: false)
            return (continuation, task)
        }
        if cancelTask { completion.1?.cancel() }
        completion.0?.resume(with: result)
    }
}
