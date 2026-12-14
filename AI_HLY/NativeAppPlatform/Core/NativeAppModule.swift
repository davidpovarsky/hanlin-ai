import Foundation
import HanlinPlatformContracts
import SwiftUI
#if canImport(UIKit)
import HanlinChatUI
import HanlinMiniAppShareUI
import HanlinScriptExtensions
#endif

@MainActor
protocol NativeAppModule {
    var manifest: NativeAppManifest { get }

    /// Optional canonical registration providing package-safe descriptor and identity.
    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { get }

    /// Full, user-facing app screen shown directly from the Apps grid.
    func makeRootView(context: NativeAppContext) -> AnyView

    func makeRootView(context: NativeAppContext, route: NativeAppRoute?) -> AnyView

    /// Thin AI adapters. These must reuse the same Core services as the full app.
    func assistantTools(context: NativeAppContext) -> [NativeTool]

    /// Compact UI providers that can render app data inside chat.
    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider]

    /// Full capability projection preserving both supported requests and diagnostics.
    func capabilityProjection(context: NativeAppContext) -> NativeCapabilityProjection

    /// Declared system capabilities required by this app.
    func capabilities(context: NativeAppContext) -> [NativeCapabilityRequest]
}

extension NativeAppModule {
    #if canImport(UIKit)
    /// A result surface owned by this existing native factory and its scene.
    /// The caller supplies live claim/context/consent validation and real window
    /// presentation. Delivery provenance and Host result mapping stay upstream.
    func presentNativePresentation(
        request: HanlinNativePresentationRequest,
        store: HanlinScriptExtensionStore,
        context: NativeAppContext,
        mountObserver: @escaping @MainActor () throws -> HanlinHostNativeUIMountObserver,
        validateCurrent: @escaping @MainActor () throws -> Void,
        presenting: @escaping @MainActor (AnyView) throws -> Void,
        endingInput: @escaping @MainActor () throws -> Void
    ) async throws -> HanlinValue {
        guard let owner = context.session, !owner.isClosed,
              owner.appID == manifest.id,
              context.initialRoute.map({ $0.appID == manifest.id }) ?? true,
              let actionName = request.actionName,
              let snapshot = try store.loadReadOnly(),
              let record = snapshot.intentEntities.first(where: {
                  $0.identity == request.identity && $0.id == actionName
              }), record.appID?.rawValue == manifest.id else {
            throw HanlinNativePresentationError.unavailable
        }
        let requireCurrent: @MainActor () throws -> Void = {
            guard !owner.isClosed else { throw CancellationError() }
            try validateCurrent()
        }
        try requireCurrent()

        let operation = Task { @MainActor in
            try requireCurrent()
            let observer = try mountObserver()
            return try await HanlinMiniAppSharePresentation.present(
                request: request, store: store,
                presenting: { content in
                    try requireCurrent()
                    try presenting(AnyView(content.environment(\.nativeAppSession, owner)))
                },
                endingInput: endingInput,
                validateCurrent: requireCurrent,
                mountAcknowledgement: AnyView(observer)
            )
        }
        // NativeAppSession owns Void tasks. This one only joins/cancels the
        // same awaited operation; the original Share session owns its outcome.
        let lifetime = Task<Void, Never> {
            await withTaskCancellationHandler {
                _ = await operation.result
            } onCancel: { operation.cancel() }
        }
        let token = owner.track(lifetime)
        let result = await withTaskCancellationHandler {
            await operation.result
        } onCancel: { operation.cancel() }
        await lifetime.value
        owner.finishTask(token)
        // Do not reject an already committed winner merely because cancellation
        // arrived while its original session and owner were draining.
        return try result.get()
    }
    #endif

    func makeRootView(context: NativeAppContext, route: NativeAppRoute?) -> AnyView {
        var routedContext = context
        routedContext.initialRoute = route ?? context.initialRoute
        return makeRootView(context: routedContext)
    }

    func assistantTools(context: NativeAppContext) -> [NativeTool] { [] }
    func chatCards(context: NativeAppContext) -> [NativeChatCardProvider] { [] }

    func capabilityProjection(context: NativeAppContext) -> NativeCapabilityProjection {
        if let canonical = canonicalRegistration {
            return NativeCapabilityProjection(declarations: canonical.descriptor.capabilities)
        }
        return NativeCapabilityProjection(supportedRequests: [])
    }

    func capabilities(context: NativeAppContext) -> [NativeCapabilityRequest] {
        capabilityProjection(context: context).supportedRequests
    }

    var canonicalRegistration: (any HanlinStaticMiniAppRegistration)? { nil }
}

@MainActor
protocol NativeChatCardProvider {
    var id: String { get }
    var title: String { get }
}
