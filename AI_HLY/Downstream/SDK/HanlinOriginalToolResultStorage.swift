import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinPlatformContracts

@MainActor
enum HanlinOriginalToolResultStorage {
    struct Prepared {
        let modelText: String
        let userText: String
        let resultReference: String?
        let embeddedPayload: HanlinEmbeddedResultPayload?
        func output(isError: Bool) -> HanlinAISDKToolExecutionOutput {
            .init(modelText: modelText, resultReference: resultReference, isError: isError)
        }
    }
    static func prepare(_ result: NativeToolResult, session: AssistantCapabilitySession,
                        alias: String, callID: String) async -> Prepared {
        var modelText = result.modelText
        let userText = result.userText ?? result.modelText
        var resultRef: String? = nil
        var embeddedPayload = result.embeddedPayload
        let artifactProvenance = HanlinAgentArtifactDescriptor.Provenance(call: session.hostCallIdentities[callID])
        var artifactIndexErrors: [String] = []
        if result.isStoreEligible, let originalContext = session.originalHostCallContext() {
            var blocks = result.uiBlocks, files = Set<NativeUIFileReference>()
            while let block = blocks.popLast() {
                blocks.append(contentsOf: block.children)
                if let file = block.file { files.insert(file) }
                if let file = block.imageAnalysis?.sourceFile { files.insert(file) }
                for action in block.actions + block.items.flatMap(\.actions) {
                    if let file = action.file { files.insert(file) }
                }
            }
            for file in files where file.agentWorkspace != nil {
                do {
                    _ = try await session.resultStore.registerRetainedFile(file, context: originalContext,
                        provenance: artifactProvenance)
                } catch {
                    // The actual native output is already retained and its outcome was
                    // observed above. Index failure must not turn it into a replay request.
                    artifactIndexErrors.append(AgentDiagnosticsRedactor.sanitize(error.localizedDescription))
                }
            }
        }

        // Large result store handling
        let shouldStore = result.fullResultPayload != nil
            || (result.isStoreEligible && result.modelText.utf8.count > 1024)
        if shouldStore {
            let payloadToStore = result.fullResultPayload ?? result.modelText
            let mimeType = result.fullResultMIMEType ?? "text/plain"
            if let ref = session.resultStore.store(payloadToStore, mimeType: mimeType,
                metadata: ["tool": alias, "toolCallID": callID], provenance: artifactProvenance) {
                resultRef = ref
                if let currentPayload = embeddedPayload {
                    embeddedPayload = HanlinEmbeddedResultPayload(
                        payload: currentPayload.payload,
                        resultReference: ref,
                        title: currentPayload.title,
                        metadata: currentPayload.metadata,
                        ownerID: currentPayload.ownerID,
                        actions: currentPayload.actions
                    )
                }
                modelText = """
                [Large result stored behind reference: \(ref) (\(payloadToStore.utf8.count) bytes)]
                Summary: \(String(result.modelText.prefix(200)))
                To inspect or paginate this result, call `read_tool_result(reference: "\(ref)", offset: 0, limit: 4096)`.
                """
            } else {
                // A storage resource error must not silently replace the full result with a summary.
                modelText = "[Full result could not be persisted: \(session.resultStore.lastStorageError ?? "explicit storage budget exceeded")]\n" + payloadToStore
            }
        }

        if !artifactIndexErrors.isEmpty {
            modelText += "\n[The original native output remains retained. Artifact index update failed: "
                + artifactIndexErrors.joined(separator: "; ")
                + ". Inspect the retained output; do not repeat the native operation to repair metadata.]"
        }
        return .init(modelText: modelText, userText: userText,
                     resultReference: resultRef, embeddedPayload: embeddedPayload)
    }
}
