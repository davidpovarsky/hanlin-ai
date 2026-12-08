#if canImport(UIKit) && canImport(WebKit)
import Combine
import Foundation
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinScriptExtensions
import SwiftUI

/// The original OpenUI state and input acknowledgement, mounted in a Share host.
/// Durable revisions, output, cancellation and completion remain in the original
/// NativePresentation executor and HanlinMiniAppShareSession.
@MainActor
final class HanlinMiniAppOpenUIPresentation: ObservableObject {
    private(set) var prepared: HanlinPreparedRichPresentation
    let store: HanlinScriptExtensionStore
    let state: MessageOpenUIStateStore
    let part: MessageRichPart
    let inputScope = OpenUICommitScope()
    @Published private(set) var renderer: PresentationRendererGeneration?
    @Published private(set) var isAcknowledging = false
    private var mountLease: UUID?
    private var isRetired = false
    private var latestRenderer: PresentationRendererGeneration?

    init(prepared: HanlinPreparedRichPresentation,
         store: HanlinScriptExtensionStore, appID: String) throws {
        guard prepared.request.kind == .share,
              prepared.descriptor.allowedKinds.contains(.share),
              !appID.isEmpty else { throw HanlinNativePresentationError.unavailable }
        try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
        let identity = PresentationMessageIdentity(
            appID: appID, conversationID: prepared.request.sessionID,
            messageID: prepared.request.sessionID
        )
        let profile = try Self.resolveProfile(
            .init(prepared.descriptor.profileID, version: prepared.descriptor.profileVersion),
            appID: appID, sessionID: prepared.request.sessionID
        )
        self.prepared = prepared
        self.store = store
        self.state = MessageOpenUIStateStore(snapshot: .init(
            identity: identity, profile: profile,
            values: try HanlinMiniAppOpenUIValues.presentationState(prepared.values)
        ))
        self.part = MessageRichPart(
            id: "miniapp-share-" + prepared.request.sessionID.uuidString
                + "-" + prepared.descriptor.programSHA256,
            identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: prepared.program, target: .swiftui),
            isComplete: true
        )
    }

    /// Selection consumes the original host registry without registering a
    /// second catalog or changing its defaults. Capabilities do not grant actions.
    static func resolveProfile(_ reference: PresentationReference, appID: String,
                               sessionID: UUID) throws -> ResolvedPresentationProfile {
        let original = try OpenUICatalogs.host(appID: appID)
        let host = HostPresentationDescriptor(
            appID: original.appID, defaultProfile: original.defaultProfile,
            availableProfiles: original.availableProfiles,
            catalogProviders: original.catalogProviders, shells: original.shells,
            hostCapabilities: [], renderTargets: [.swiftui],
            surface: original.surface, contentProfiles: original.contentProfiles
        )
        let resolved = try ProfileResolver.resolve(
            host: host, conversationID: sessionID,
            assignment: .init(conversationID: sessionID, profile: reference)
        )
        guard resolved.renderTargets.contains(.swiftui) else {
            throw PresentationResolutionError.unsupportedRenderTarget
        }
        return resolved
    }

    var canAcknowledge: Bool { mountLease != nil && renderer != nil && !isAcknowledging }

    /// A new interval never reauthorizes callbacks retained by a previous mount,
    /// even when the same presentation object and invocation are displayed again.
    func beginMount() -> UUID {
        let lease = UUID()
        // A discarded host cannot acquire a fresh lease through a late onAppear.
        guard !isRetired else { return lease }
        mountLease = lease
        renderer = nil
        latestRenderer = nil
        return lease
    }

    func endMount(_ lease: UUID) {
        guard mountLease == lease else { return }
        invalidateMount()
    }

    /// The original Share session retires this owner synchronously before a
    /// refresh, cancellation or terminal finish. No durable outcome is written.
    /// Unlike ordinary disappearance, a discarded owner can never mount again.
    func retireMount() {
        isRetired = true
        invalidateMount()
    }

    private func invalidateMount() {
        mountLease = nil
        renderer = nil
        latestRenderer = nil
    }

    func receiveLifecycle(_ event: PresentationRendererLifecycleEvent, lease: UUID) {
        guard mountLease == lease else { return }
        switch event {
        case .mounted(let next):
            guard next.identity == state.identity, next.partID == part.id else { return }
            if let latestRenderer {
                // One original OpenUIBlock owns this mount interval. Its reload
                // advances generation without reviving a retired generation.
                guard next.rendererID == latestRenderer.rendererID,
                      next.generation > latestRenderer.generation
                        || (next == latestRenderer && renderer == next) else { return }
            }
            latestRenderer = next
            renderer = next
        case .invalidated(let previous):
            guard previous.identity == state.identity, previous.partID == part.id else { return }
            if let latestRenderer {
                guard previous.rendererID == latestRenderer.rendererID,
                      previous.generation >= latestRenderer.generation else { return }
            }
            // An invalidation can arrive before its skipped/delayed mount.
            // Retain that generation as retired rather than reviving it later.
            latestRenderer = previous
            renderer = nil
        }
    }

    func validateRendererState(_ snapshot: MessagePresentationSnapshot, lease: UUID) throws {
        try requireCurrent(lease)
        guard snapshot.identity == state.identity, snapshot.profile == state.profile else {
            throw HanlinNativePresentationError.staleAction
        }
        let values = try HanlinMiniAppOpenUIValues.platformState(snapshot.values)
        // The original state store calls this synchronously before replacing its
        // values or acknowledging renderer input. A failed CAS/write leaves both
        // its accepted state and our current prepared revision unchanged.
        prepared = try HanlinNativePresentationExecutor.stageRich(prepared, values: values, store: store)
    }

    func rejectHostAction(_ action: PresentationAction, lease: UUID) throws -> PresentationValue {
        try requireCurrent(lease)
        guard action.identity == state.identity, action.partID == part.id else {
            throw HanlinNativePresentationError.staleAction
        }
        // In v1, ToAssistant (including default buttons), URLs and tools have no
        // host route. Original local Set/Reset never enters this callback.
        throw HanlinNativePresentationError.invalidAction
    }

    /// Called by the existing Share session's explicit Done path. The host ends
    /// marked/native input on its own mounted view before the original transport
    /// freezes its frontier. This returns values only; it cannot mark success.
    ///
    /// Accepted input has already been durably staged by validateRendererState.
    /// The caller still stages these final values with the latest prepared CAS,
    /// then confirms its returned revision. It owns the terminal winner.
    func acknowledgedValues(
        endingInput: @MainActor () throws -> Void
    ) async throws -> [String: HanlinValue] {
        guard !isAcknowledging else { throw HanlinNativePresentationError.staleAction }
        guard let lease = mountLease, let expectedRenderer = renderer else {
            throw HanlinNativePresentationError.staleAction
        }
        isAcknowledging = true
        defer { isAcknowledging = false }
        try Task.checkCancellation()
        try requireCurrent(lease, renderer: expectedRenderer)
        try endingInput()
        try await inputScope.commitPendingChanges(for: [part], validatingFormRules: true) { [weak self] in
            guard let self else { throw HanlinNativePresentationError.staleAction }
            try self.requireCurrent(lease, renderer: expectedRenderer)
        }
        try Task.checkCancellation()
        try requireCurrent(lease, renderer: expectedRenderer)
        let snapshot = state.snapshot
        _ = try HanlinMiniAppOpenUIValues.output(
            from: snapshot.values, resultStateKey: prepared.descriptor.resultStateKey
        )
        return try HanlinMiniAppOpenUIValues.platformState(snapshot.values)
    }

    private func requireCurrent(_ lease: UUID,
                                renderer expected: PresentationRendererGeneration? = nil) throws {
        guard mountLease == lease else { throw HanlinNativePresentationError.staleAction }
        if let expected, renderer != expected { throw HanlinNativePresentationError.staleAction }
        try HanlinNativePresentationExecutor.validateRich(prepared, store: store)
    }
}

@MainActor
struct HanlinMiniAppOpenUIContent: View {
    let presentation: HanlinMiniAppOpenUIPresentation

    var body: some View {
        MountedContent(presentation: presentation)
            .id(ObjectIdentifier(presentation))
    }

    @MainActor
    private struct MountedContent: View {
        @ObservedObject var presentation: HanlinMiniAppOpenUIPresentation
        @State private var lease: UUID?

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if let lease {
                    OpenUIBlock(
                        part: presentation.part, state: presentation.state,
                        configuration: .bundled, commitScope: presentation.inputScope,
                        onRendererLifecycle: { presentation.receiveLifecycle($0, lease: lease) },
                        validateState: { try presentation.validateRendererState($0, lease: lease) },
                        perform: { try presentation.rejectHostAction($0, lease: lease) }
                    )
                } else {
                    ProgressView()
                }
            }
            .environment(\.openURL, OpenURLAction { _ in .discarded })
            .allowsHitTesting(!presentation.isAcknowledging)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin.miniapp.share.openui")
            .onAppear {
                if lease == nil { lease = presentation.beginMount() }
            }
            .onDisappear {
                if let lease { presentation.endMount(lease) }
                lease = nil
            }
        }
    }
}
#endif
