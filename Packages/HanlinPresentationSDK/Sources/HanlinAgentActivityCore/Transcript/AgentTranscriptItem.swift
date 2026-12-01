import Foundation

import HanlinPlatformContracts

public enum AgentTranscriptItemKind: String, Codable, Hashable, Sendable {
  case reasoning
  case progress
  case toolActivity
  case assistantText
  case userVisibleToolResult
  case error
}
public enum AgentTranscriptTextRole: String, Codable, Hashable, Sendable {
  case provisional
  case interim
  case final
}
public enum AgentTranscriptCompletionVisibility: String, Codable, Hashable, Sendable {
  case collapseIntoThinking
  case remainInChat
}
public struct AgentTranscriptItem: Codable, Hashable, Identifiable {
  public var id: UUID
  /// Actual canonical Host result identity, independent of this presentation item's UUID.
  public var sourceResultID: UUID?
  public var externalID: String?
  public var sequence: Int
  public var kind: AgentTranscriptItemKind

  public var roundID: String?
  public var callID: String?
  public var toolName: String?
  public var resultRendererKind: ToolResultRendererKind?
  public var resultPresentationRequest: ToolResultPresentationRequest?
  public var activityStepID: UUID?

  public var startedAt: Date
  public var completedAt: Date?
  public var status: AgentActivityStatus

  public var text: String?
  public var nativeUIBlocks: [NativeUIBlock]

  public var textRole: AgentTranscriptTextRole?
  public var visibilityAfterCompletion: AgentTranscriptCompletionVisibility
  public var canonicalExecutionPresentation: HanlinToolExecutionPresentationDescriptor?
  public var canonicalEmbeddedPresentation: HanlinEmbeddedPresentationDescriptor?
  public var embeddedResultPayload: HanlinEmbeddedResultPayload?

  public init(
    id: UUID = UUID(),
    externalID: String? = nil,
    sequence: Int,
    kind: AgentTranscriptItemKind,
    roundID: String? = nil,
    callID: String? = nil,
    toolName: String? = nil,
    resultRendererKind: ToolResultRendererKind? = nil,
    resultPresentationRequest: ToolResultPresentationRequest? = nil,
    activityStepID: UUID? = nil,
    startedAt: Date = Date(),
    completedAt: Date? = nil,
    status: AgentActivityStatus = .running,
    text: String? = nil,
    nativeUIBlocks: [NativeUIBlock] = [],
    textRole: AgentTranscriptTextRole? = nil,
    visibilityAfterCompletion: AgentTranscriptCompletionVisibility,
    canonicalExecutionPresentation: HanlinToolExecutionPresentationDescriptor? = nil,
    canonicalEmbeddedPresentation: HanlinEmbeddedPresentationDescriptor? = nil,
    embeddedResultPayload: HanlinEmbeddedResultPayload? = nil,
    sourceResultID: UUID? = nil
  ) {
    self.id = id
    self.sourceResultID = sourceResultID
    self.externalID = externalID
    self.sequence = sequence
    self.kind = kind
    self.roundID = roundID
    self.callID = callID
    self.toolName = toolName
    self.resultRendererKind = resultRendererKind
    self.resultPresentationRequest = resultPresentationRequest
    self.activityStepID = activityStepID
    self.startedAt = startedAt
    self.completedAt = completedAt
    self.status = status
    self.text = text
    self.nativeUIBlocks = nativeUIBlocks
    self.textRole = textRole
    self.visibilityAfterCompletion = visibilityAfterCompletion
    self.canonicalExecutionPresentation = canonicalExecutionPresentation
    self.canonicalEmbeddedPresentation = canonicalEmbeddedPresentation
    self.embeddedResultPayload = embeddedResultPayload
  }

  private enum CodingKeys: String, CodingKey {
    case id, sourceResultID, externalID, sequence, kind, roundID, callID, toolName
    case resultRendererKind, resultPresentationRequest, activityStepID
    case startedAt, completedAt, status, text, nativeUIBlocks, textRole
    case visibilityAfterCompletion
    case canonicalExecutionPresentation, canonicalEmbeddedPresentation
    case embeddedResultPayload
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
    sourceResultID = try container.decodeIfPresent(UUID.self, forKey: .sourceResultID)
    externalID = try container.decodeIfPresent(String.self, forKey: .externalID)
    sequence = try container.decodeIfPresent(Int.self, forKey: .sequence) ?? 0
    kind = try container.decodeIfPresent(AgentTranscriptItemKind.self, forKey: .kind) ?? .progress
    roundID = try container.decodeIfPresent(String.self, forKey: .roundID)
    callID = try container.decodeIfPresent(String.self, forKey: .callID)
    toolName = try container.decodeIfPresent(String.self, forKey: .toolName)
    resultRendererKind = try container.decodeIfPresent(
      ToolResultRendererKind.self, forKey: .resultRendererKind)
    resultPresentationRequest = try container.decodeIfPresent(
      ToolResultPresentationRequest.self, forKey: .resultPresentationRequest)
    activityStepID = try container.decodeIfPresent(UUID.self, forKey: .activityStepID)
    startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
    completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
    status = try container.decodeIfPresent(AgentActivityStatus.self, forKey: .status) ?? .completed
    text = try container.decodeIfPresent(String.self, forKey: .text)
    nativeUIBlocks =
      try container.decodeIfPresent([NativeUIBlock].self, forKey: .nativeUIBlocks) ?? []
    textRole = try container.decodeIfPresent(AgentTranscriptTextRole.self, forKey: .textRole)
    visibilityAfterCompletion =
      try container.decodeIfPresent(
        AgentTranscriptCompletionVisibility.self,
        forKey: .visibilityAfterCompletion
      ) ?? .collapseIntoThinking
    canonicalExecutionPresentation = try container.decodeIfPresent(
      HanlinToolExecutionPresentationDescriptor.self,
      forKey: .canonicalExecutionPresentation
    )
    canonicalEmbeddedPresentation = try container.decodeIfPresent(
      HanlinEmbeddedPresentationDescriptor.self,
      forKey: .canonicalEmbeddedPresentation
    )
    embeddedResultPayload = try container.decodeIfPresent(
      HanlinEmbeddedResultPayload.self,
      forKey: .embeddedResultPayload
    )
  }
}
extension AgentRun {
  public var hasModernTranscript: Bool {
    schemaVersion >= 2
  }

  public var hasMeaningfulThinkingActivity: Bool {
    transcriptItems.contains {
      $0.visibilityAfterCompletion == .collapseIntoThinking
        && $0.kind != .userVisibleToolResult
        && $0.text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }
  }
}
