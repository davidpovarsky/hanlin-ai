import HanlinLocalization
import Foundation
import HanlinExternalBridgeUI
import Observation
import SwiftUI
import UIKit

/// Supplies the original P3 installation for the actual receiving window.
/// The host must issue and validate its verified account/session, revoke that
/// authority before account replacement, and drain the original native workers.
/// A local Hanlin storage namespace is never a remote authentication identity.
public typealias HanlinApplicationBridgeInstallationFactory =
    @MainActor @Sendable (_ receivingWindowID: UUID) async throws -> HanlinBridgeHostInstallation

/// Explicit, host-owned setup for Hanlin's existing bridge chrome. Changing
/// account, authority callbacks or displayed scope requires a new generation.
/// Configuration alone never connects, obtains credentials or opens OAuth.
@MainActor
public struct HanlinApplicationBridgeConfiguration {
    public let generation: UUID
    public let deviceDisplayName: String
    public let scope: HanlinBridgeScopeDisplay
    public let appearance: HanlinBridgeAppearance
    public let makeInstallation: HanlinApplicationBridgeInstallationFactory

    public init(generation: UUID, deviceDisplayName: String,
                scope: HanlinBridgeScopeDisplay = .init(),
                appearance: HanlinBridgeAppearance = .init(),
                makeInstallation: @escaping HanlinApplicationBridgeInstallationFactory) {
        self.generation = generation
        self.deviceDisplayName = deviceDisplayName
        self.scope = scope
        self.appearance = appearance
        self.makeInstallation = makeInstallation
    }
}

struct HanlinApplicationBridgeMountKey: Hashable {
    let application: ObjectIdentifier
    let receivingWindowID: UUID
    let generation: UUID?
}

/// Retained by one real window, above settings presentation. A successor never
/// owns the UI until the previous P3 scene's CHECKED native retirement succeeds.
/// Tasks are retained across SwiftUI disappearance so cleanup is actually joined.
@MainActor @Observable
final class HanlinApplicationBridgeOwner {
    private(set) var scene: HanlinBridgeHostScene
    @ObservationIgnored private let defaultDeviceDisplayName: String
    @ObservationIgnored private var requested: HanlinApplicationBridgeMountKey?
    @ObservationIgnored private var epoch = UUID()
    @ObservationIgnored private var transition: Task<Void, any Error>?

    init(deviceDisplayName: String) {
        defaultDeviceDisplayName = deviceDisplayName
        scene = .init(appDisplayName: HanlinHostNames.current.application, deviceDisplayName: deviceDisplayName)
    }

    @discardableResult
    func mount(application: ObjectIdentifier, receivingWindowID: UUID,
               configuration: HanlinApplicationBridgeConfiguration?) -> Task<Void, any Error> {
        let key = HanlinApplicationBridgeMountKey(application: application,
            receivingWindowID: receivingWindowID, generation: configuration?.generation)
        if requested == key {
            return transition ?? Task { }
        }
        requested = key
        let ticket = UUID()
        epoch = ticket
        transition?.cancel()

        // retire() invalidates authority synchronously, before its first await.
        // Native invalidation may reenter this owner with a newer mount request.
        let retiring = scene.retire()
        guard epoch == ticket, requested == key else {
            return Task {
                try await retiring.value
                throw CancellationError()
            }
        }
        let task = Task { @MainActor in
            try await retiring.value
            try Task.checkCancellation()
            guard self.epoch == ticket, self.requested == key else {
                throw CancellationError()
            }
            if let configuration {
                self.scene = HanlinBridgeHostScene(appDisplayName: HanlinHostNames.current.application,
                    deviceDisplayName: configuration.deviceDisplayName, scope: configuration.scope,
                    makeInstallation: { try await configuration.makeInstallation(receivingWindowID) })
            } else {
                self.scene = HanlinBridgeHostScene(appDisplayName: HanlinHostNames.current.application,
                    deviceDisplayName: self.defaultDeviceDisplayName)
            }
            self.transition = nil
        }
        transition = task
        return task
    }

    /// A disappearing old SwiftUI value must not retire a successor mounted
    /// into the same retained State owner after an account/window replacement.
    @discardableResult
    func retire(matching key: HanlinApplicationBridgeMountKey) -> Task<Void, any Error>? {
        guard requested == key else { return nil }
        return retire()
    }

    @discardableResult
    func retire() -> Task<Void, any Error> {
        epoch = UUID()
        requested = nil
        transition?.cancel()
        transition = nil
        // P3 retains any failed drain. A later mount cannot clear it by making
        // another scene, and cancellation of our waiter never cancels that drain.
        return scene.retire()
    }
}

extension View {
    /// Branch before constructing the stateful modifier. A client window never creates
    /// a host scene, observes host availability or installs settings and status chrome.
    @MainActor @ViewBuilder
    func hanlinApplicationBridge(application: HanlinApplicationContext, receivingWindowID: UUID,
                                 configuration: HanlinApplicationBridgeConfiguration?) -> some View {
        switch application.configuration.externalAIRole {
        case .client:
            self
        case .host:
            modifier(HanlinApplicationBridgeInstallationModifier(application: application,
                receivingWindowID: receivingWindowID, configuration: configuration))
        }
    }
}

@MainActor
private struct HanlinApplicationBridgeInstallationModifier: ViewModifier {
    let application: HanlinApplicationContext
    let receivingWindowID: UUID
    let configuration: HanlinApplicationBridgeConfiguration?
    @State private var owner = HanlinApplicationBridgeOwner(deviceDisplayName: UIDevice.current.localizedModel)

    private var key: HanlinApplicationBridgeMountKey {
        .init(application: ObjectIdentifier(application), receivingWindowID: receivingWindowID,
              generation: configuration?.generation)
    }

    func body(content: Content) -> some View {
        content
            .hanlinBridgeHost(owner.scene, appearance: configuration?.appearance ?? .init(),
                settingsPlacement: .topInset)
            .onChange(of: key, initial: true) { _, _ in mount() }
            .onAppear { mount() }
            .onDisappear { _ = owner.retire(matching: key) }
    }

    private func mount() {
        // Only installs the original scene and its explicit settings actions.
        // The original HostScene invokes the factory after the user connects.
        _ = owner.mount(application: ObjectIdentifier(application),
            receivingWindowID: receivingWindowID, configuration: configuration)
    }
}
