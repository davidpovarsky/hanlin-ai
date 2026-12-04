import HanlinPlatformContracts
import SwiftUI

struct AgentTranscriptToolResultView: View {
  let item: AgentTranscriptItem
  let temporaryRecord: Bool
  let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?
  #if HANLIN_A2UI_POC
  var a2uiProjection: HanlinA2UIResultProjection? = nil
  #endif

  @Environment(\.nativeUIRetainedFileAccess) private var fileAccess
  @State private var embeddedLifetime = HanlinEmbeddedResultLifetime()
  @State private var activeRenderKey: EmbeddedRenderKey?
  @State private var activeWorkspaceReceipt: NativeUIRetainedFileAccess.WorkspaceReceipt?
  @State private var awaitingReceipt = false

  private struct ResolutionRequest: Hashable, Sendable {
    let render: EmbeddedRenderKey
    let refresh: NativeUIRetainedFileAccess.RefreshSignal?
  }

  private struct EmbeddedRenderKey: Hashable, Sendable {
    let resultID: UUID
    let sourceResultID: UUID?
    let callID: String?
    let presentation: HanlinEmbeddedPresentationDescriptor?
    let payload: HanlinEmbeddedResultPayload?
    let authority: NativeUIRetainedFileAccess.Identity?
    let rendererRevision: HanlinEmbeddedResultResolver.RendererRevision
    let usesA2UI: Bool
  }

  private var selectedFileAccess: NativeUIRetainedFileAccess? {
    fileAccess?.selecting(resultID: item.id, callID: item.callID, sourceResultID: item.sourceResultID)
  }

  private var effectiveEmbedded: HanlinEmbeddedPresentationDescriptor? {
    item.canonicalEmbeddedPresentation ?? item.embeddedResultPayload?.ownerID.map { ownerID in
      HanlinEmbeddedPresentationDescriptor(handler: ownerID,
        sizing: HanlinEmbeddedSizingPreference(preset: .regular),
        expansion: HanlinExpansionDescriptor(supportedModes: [.sheet, .fullScreen]))
    }
  }

  private var usesA2UI: Bool {
    #if HANLIN_A2UI_POC
    if let projection = a2uiProjection, !projection.isClosed,
       case .tool = projection.key.origin,
       item.kind == .userVisibleToolResult,
       projection.key.resultID == item.id, projection.key.callID == item.callID { return true }
    #endif
    return false
  }

  private var renderKey: EmbeddedRenderKey {
    let embedded = effectiveEmbedded
    let revision = (embedded?.handler).map {
      HanlinEmbeddedResultResolver.shared.rendererRevision(handler: $0,
        ownerID: item.embeddedResultPayload?.ownerID, payload: item.embeddedResultPayload)
    } ?? .unavailable
    return .init(resultID: item.id, sourceResultID: item.sourceResultID, callID: item.callID, presentation: embedded,
      payload: item.embeddedResultPayload, authority: fileAccess?.identity,
      rendererRevision: revision, usesA2UI: usesA2UI)
  }

  var body: some View {
    let key = renderKey
    let request = ResolutionRequest(render: key, refresh: selectedFileAccess?.refreshSignal)
    resultBody
      .environment(\.nativeUIRetainedFileAccess, selectedFileAccess)
      .task(id: request) {
        guard !Task.isCancelled else { return }
        // The observed commit marker only schedules this read. Unrelated receipts
        // do not replace a renderer whose exact source binding is unchanged.
        let receipt = try? selectedFileAccess?.workspaceReceipt()
        if activeRenderKey == key, activeWorkspaceReceipt == receipt,
           embeddedLifetime.hasResolvedCurrentLifetime { return }
        embeddedLifetime.close(); activeRenderKey = nil; activeWorkspaceReceipt = nil
        awaitingReceipt = false
        #if HANLIN_A2UI_POC
        // An explicit official envelope cannot fall through to another runtime
        // when its exact saved catalog or live receipt is unavailable.
        guard item.embeddedResultPayload?.isOfficialA2UIResult != true else { return }
        #endif
        guard !key.usesA2UI, let handler = key.presentation?.handler else { return }
        // Adapter output can reach chat before the original Session commits its
        // Host receipt. Wait on that original owner's observed callback, not a
        // timer or a new admission, before starting a workspace-enabled renderer.
        if key.sourceResultID != nil, receipt == nil, request.refresh?.isCurrentRequest == true {
          awaitingReceipt = true
          return
        }
        embeddedLifetime.open { resolveEmbedded(handler: handler) }
        activeRenderKey = key; activeWorkspaceReceipt = receipt
      }
      .onDisappear { embeddedLifetime.close(keepingPresentation: true) }
  }

  @MainActor
  private func resolveEmbedded(handler: String) -> (any HanlinEmbeddedResultSession)? {
    let workspace = try? selectedFileAccess?.agentWorkspaceAccess()
    return HanlinEmbeddedResultResolver.shared.resolve(handler: handler,
      ownerID: item.embeddedResultPayload?.ownerID, toolName: item.toolName,
      payload: item.embeddedResultPayload, agentWorkspaceAccess: workspace)
  }

  @ViewBuilder
  private var resultBody: some View {
    #if HANLIN_A2UI_POC
    if let projection = a2uiProjection, !projection.isClosed,
       case .tool = projection.key.origin,
       item.kind == .userVisibleToolResult,
       projection.key.resultID == item.id, projection.key.callID == item.callID {
      let title = item.embeddedResultPayload?.title ?? item.nativeUIBlocks.compactMap(\.title).first ?? item.toolName
      let expansion = item.canonicalEmbeddedPresentation?.expansion
      // A different handler/window is not authority to resolve another session for this owner.
      let expansions = expansion?.expandedHandler == nil
        ? ChatPresentationBridge.resolveExpansions(descriptor: expansion, title: title)
            .filter { $0.mode == .sheet || $0.mode == .fullScreen }
        : []
      ChatEmbeddedResultHost(
        title: title,
        sizingPreference: item.canonicalEmbeddedPresentation?.sizing ?? HanlinEmbeddedSizingPreference(),
        expansions: expansions,
        contentActions: item.embeddedResultPayload?.actions ?? [],
        containerStyle: .neutral,
        onLaunchRequest: onLaunchRequest
      ) {
        HanlinA2UIProjectedResultView(projection: projection)
      } expandedContent: {
        HanlinA2UIProjectedResultView(projection: projection)
      }
      .accessibilityIdentifier("hanlin-a2ui-host")
    } else if item.embeddedResultPayload?.isOfficialA2UIResult == true {
      HanlinEmbeddedResultStatusView(isLoading: false)
    } else {
      existingResult
    }
    #else
    existingResult
    #endif
  }

  @ViewBuilder
  private var existingResult: some View {
    // 1. The lifecycle resolves the canonical handler once; reading body only
    // consumes its retained session and never starts an engine.
    if let embedded = effectiveEmbedded, let handler = embedded.handler,
       activeRenderKey == renderKey, let session = embeddedLifetime.session {
      let sizing = embedded.sizing
      let title = item.embeddedResultPayload?.title ?? item.nativeUIBlocks.compactMap(\.title).first ?? item.toolName

      // Resolve all valid expansion modes, validating expandedHandler if specified
      let expansions = ChatPresentationBridge.resolveExpansions(
        descriptor: embedded,
        title: title,
        handler: handler,
        canResolveHandler: { expHandler in
          HanlinEmbeddedResultResolver.shared.canResolve(handler: expHandler,
            ownerID: item.embeddedResultPayload?.ownerID, payload: item.embeddedResultPayload)
        }
      )

      let contentActions = item.embeddedResultPayload?.actions ?? []

      ChatEmbeddedResultHost(
        title: title,
        sizingPreference: sizing,
        expansions: expansions,
        contentActions: contentActions,
        containerStyle: .neutral,
        onLaunchRequest: onLaunchRequest
      ) {
        if embeddedLifetime.isActive {
          HanlinEmbeddedResultSurface(session: session, ownsSession: false)
        } else {
          ProgressView()
        }
      } expandedContent: {
        // Expansion owns another native surface only after it appears. Reusing
        // one UIViewController simultaneously in two hosts is not supported.
        HanlinEmbeddedResultSurface(resolve: {
          resolveEmbedded(handler: embedded.expansion?.expandedHandler ?? handler)
        })
        .id(renderKey)
      }
    }
    // 2. Else if modern NativeUIBlocks exist -> existing ModernNativeToolResultRenderer fallback
    else if !item.nativeUIBlocks.isEmpty && item.resultRendererKind == .modernNative {
      let sizing = ChatPresentationBridge.sizingPreference(
        explicit: item.canonicalEmbeddedPresentation,
        for: item.nativeUIBlocks,
        toolName: item.toolName
      )
      let title = item.nativeUIBlocks.compactMap(\.title).first ?? item.toolName
      let expansions = ChatPresentationBridge.resolveExpansions(
        descriptor: item.canonicalEmbeddedPresentation,
        title: title
      )

      ChatEmbeddedResultHost(
        title: title,
        sizingPreference: sizing,
        expansions: expansions,
        contentActions: item.embeddedResultPayload?.actions ?? [],
        containerStyle: .neutral,
        onLaunchRequest: onLaunchRequest
      ) {
        ModernNativeToolResultRenderer(
          blocks: item.nativeUIBlocks,
          onLaunchRequest: onLaunchRequest
        )
      }
    }
    // 3. Else if legacyExisting -> preserve legacy rendering path exactly
    else if !item.nativeUIBlocks.isEmpty && (item.resultRendererKind == .legacyExisting || item.resultRendererKind == nil) {
      NativeUIToolResultContainer(
        blocks: item.nativeUIBlocks,
        temporaryRecord: temporaryRecord,
        onLaunchRequest: onLaunchRequest
      )
    }
    else if effectiveEmbedded != nil {
      HanlinEmbeddedResultStatusView(isLoading: awaitingReceipt || activeRenderKey == nil)
    }
  }
}
