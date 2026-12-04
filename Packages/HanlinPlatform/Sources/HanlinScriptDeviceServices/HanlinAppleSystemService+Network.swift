import Foundation
import Synchronization
#if canImport(Network)
import Network
#endif

extension HanlinAppleSystemService {
    /// Waits for the first update of this invocation's NWPathMonitor. No
    /// currentPath value is read before an update, and no connection is opened.
    public static func networkInformation(
        _ request: HanlinAppleNetworkInformationRequest = .init()
    ) async throws -> HanlinAppleNetworkInformation {
        try Task.checkCancellation()
        try request.validate()
        #if canImport(Network)
        return try await HanlinAppleNetworkObservation().read(timeoutSeconds: request.timeoutSeconds)
        #else
        throw HanlinAppleNetworkError.unsupportedByPlatform
        #endif
    }
}

#if canImport(Network)
/// A single native invocation, following the original Motion service's checked
/// Mutex/continuation pattern. This is not a shared observer or a network cache.
final class HanlinAppleNetworkObservation: Sendable {
    enum Outcome: Sendable {
        case value(HanlinAppleNetworkInformation)
        case cancelled
        case timedOut

        func resume(_ continuation: CheckedContinuation<HanlinAppleNetworkInformation, any Error>) {
            switch self {
            case .value(let value): continuation.resume(returning: value)
            case .cancelled: continuation.resume(throwing: CancellationError())
            case .timedOut: continuation.resume(throwing: HanlinAppleNetworkError.timedOut)
            }
        }
    }

    private struct State: Sendable {
        var continuation: CheckedContinuation<HanlinAppleNetworkInformation, any Error>?
        var outcome: Outcome?
        var finishing = false
        var didStart = false
        var waiterInstalled = false
    }

    private let state = Mutex(State())
    let monitor: NWPathMonitor
    private let queue: DispatchQueue

    init(monitor: NWPathMonitor = NWPathMonitor(),
         queue: DispatchQueue = DispatchQueue(label: "Hanlin.System.Network.Observation")) {
        self.monitor = monitor
        self.queue = queue
    }

    var didStart: Bool { state.withLock { $0.didStart } }
    var isFinished: Bool { state.withLock { $0.outcome != nil } }

    func read(timeoutSeconds: Double) async throws -> HanlinAppleNetworkInformation {
        try HanlinAppleNetworkInformationRequest(timeoutSeconds: timeoutSeconds).validate()
        // This bounded companion exists only while its original native waiter
        // exists. It is cancelled AND joined on every return/throw path.
        let deadline = Task { [self] in
            do {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                finish(.timedOut)
            } catch { /* The original invocation finished or was cancelled. */ }
        }
        do {
            let value = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    install(continuation)
                }
            } onCancel: { [self] in finish(.cancelled) }
            deadline.cancel()
            await deadline.value
            try Task.checkCancellation()
            return value
        } catch {
            deadline.cancel()
            await deadline.value
            throw error
        }
    }

    private func install(_ continuation: CheckedContinuation<HanlinAppleNetworkInformation, any Error>) {
        let previous = state.withLock { value -> (Outcome?, Bool) in
            guard !value.waiterInstalled else { return (nil, true) }
            value.waiterInstalled = true
            if let outcome = value.outcome { return (outcome, false) }
            value.continuation = continuation
            return (nil, false)
        }
        if previous.1 {
            continuation.resume(throwing: HanlinAppleNetworkError.invalidRequest("observation_reused"))
        } else if let outcome = previous.0 {
            outcome.resume(continuation)
        } else {
            queue.async { [self] in startOnQueue() }
        }
    }

    private func startOnQueue() {
        let shouldStart = state.withLock { value in
            guard !value.finishing, value.outcome == nil, !value.didStart else { return false }
            value.didStart = true
            return true
        }
        guard shouldStart else { return }
        monitor.pathUpdateHandler = { [self] path in
            let value = HanlinAppleNetworkNativeValues.information(path, observedAt: Date())
            finishOnQueue(.value(value))
        }
        monitor.start(queue: queue)
    }

    /// Timer/cancellation may originate on any executor. Native configuration,
    /// callbacks and cleanup are ordered on the one invocation-owned queue.
    func finish(_ outcome: Outcome) {
        queue.async { [self] in finishOnQueue(outcome) }
    }

    private func finishOnQueue(_ outcome: Outcome) {
        let won = state.withLock { value in
            guard !value.finishing, value.outcome == nil else { return false }
            value.finishing = true
            return true
        }
        guard won else { return }
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        // Publish the outcome only AFTER native cleanup. A cancellation which
        // precedes continuation installation cannot resume before cleanup.
        let continuation = state.withLock { value in
            value.outcome = outcome
            let waiter = value.continuation
            value.continuation = nil
            return waiter
        }
        if let continuation { outcome.resume(continuation) }
    }
}

enum HanlinAppleNetworkNativeValues {
    static func information(_ path: NWPath, observedAt: Date) -> HanlinAppleNetworkInformation {
        let status = status(path.status)
        var ultraConstrained: Bool?
        var quality: HanlinAppleNetworkLinkQuality?
        // These fields were added to the public SDK in version 26. Availability
        // is queried, not fabricated from interface type, cost or link status.
        if #available(iOS 26, macOS 26, tvOS 26, watchOS 26, visionOS 26, *) {
            ultraConstrained = path.isUltraConstrained
            quality = linkQuality(path.linkQuality)
        }
        let knownInterfaces: [NWInterface.InterfaceType] = [.other, .wifi, .cellular, .wiredEthernet, .loopback]
        return .init(observedAt: observedAt, status: status,
            unsatisfiedReason: status == .unsatisfied ? unsatisfiedReason(path.unsatisfiedReason) : nil,
            isExpensive: path.isExpensive, isConstrained: path.isConstrained,
            isUltraConstrained: ultraConstrained, linkQuality: quality,
            supportsIPv4: path.supportsIPv4, supportsIPv6: path.supportsIPv6, supportsDNS: path.supportsDNS,
            availableInterfaces: path.availableInterfaces.map {
                .init(name: $0.name, index: $0.index, type: interfaceType($0.type))
            },
            usedInterfaceTypes: knownInterfaces.filter(path.usesInterfaceType).map(interfaceType))
    }

    static func status(_ value: NWPath.Status) -> HanlinAppleNetworkStatus {
        switch value {
        case .satisfied: .satisfied
        case .unsatisfied: .unsatisfied
        case .requiresConnection: .requiresConnection
        @unknown default: .unknown
        }
    }

    static func unsatisfiedReason(_ value: NWPath.UnsatisfiedReason) -> HanlinAppleNetworkUnsatisfiedReason {
        switch value {
        case .notAvailable: .notAvailable
        case .cellularDenied: .cellularDenied
        case .wifiDenied: .wifiDenied
        case .localNetworkDenied: .localNetworkDenied
        case .vpnInactive: .vpnInactive
        @unknown default: .unknown
        }
    }

    static func interfaceType(_ value: NWInterface.InterfaceType) -> HanlinAppleNetworkInterfaceType {
        switch value {
        case .other: .other
        case .wifi: .wifi
        case .cellular: .cellular
        case .wiredEthernet: .wiredEthernet
        case .loopback: .loopback
        @unknown default: .unknown
        }
    }

    @available(iOS 26, macOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    static func linkQuality(_ value: NWPath.LinkQuality) -> HanlinAppleNetworkLinkQuality {
        switch value {
        case .unknown: .unknown
        case .minimal: .minimal
        case .moderate: .moderate
        case .good: .good
        @unknown default: .unknown
        }
    }
}
#endif
