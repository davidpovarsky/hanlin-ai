import HanlinLocalization
import Foundation

public enum AgentActivityComposer {
  /// Recognize only the envelopes emitted by the original web and arXiv adapters.
  /// Never feed this display projection back into a transcript or provider request.
  public static func searchDisplayParts(_ text: String) -> (query: String, material: String)? {
    let prefix: String
    let instructions: [String]
    if text.hasPrefix("Search keywords: ") {
      prefix = "Search keywords: "
      instructions = ["Web materials", "arXiv papers"].map {
        $0 + ": cite each supported sentence after its punctuation using [source](the exact Source URL):"
      }
    } else if text.hasPrefix("搜索关键词：") {
      prefix = "搜索关键词："
      instructions = ["网络资料", "arXiv 文献资料"].map {
        $0 + "：请在完整句子后的标点后用 [source](原始来源URL) 引用对应来源："
      }
    } else { return nil }
    let rest = text.dropFirst(prefix.count)
    guard let separator = rest.range(of: "\n\n") else { return nil }
    let body = rest[separator.upperBound...]
    guard let instruction = instructions.first(where: { body.hasPrefix($0) }) else { return nil }
    let query = rest[..<separator.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    let material = body.dropFirst(instruction.count).trimmingCharacters(in: .whitespacesAndNewlines)
    return (query, material)
  }

  public static func searchDisplayOutput(_ text: String, showsSources: Bool) -> String {
    guard let parts = searchDisplayParts(text) else { return text }
    // The disclosure already renders the query and source links. For older
    // receipts without structured links retain the only copy of the references.
    return showsSources ? "" : [parts.query, parts.material].filter { !$0.isEmpty }.joined(separator: "\n\n")
  }

  public enum SearchDisplayState: Hashable, Sendable {
    case sources([AgentActivitySource])
    case empty
    case unavailable

    public var sourceItems: [AgentActivitySource] {
      if case .sources(let sources) = self { return sources }
      return []
    }
  }

  /// The compact row and its disclosure consume this same safe projection.
  /// Older decoded receipts may have no sourceItems. Recover only exact web
  /// destinations from the original recognized envelopes, never their payload.
  public static func searchDisplayState(for activity: AgentDisplayActivity, in run: AgentRun?) -> SearchDisplayState {
    guard activity.kind == .search else { return .unavailable }
    let structured = activity.sources.filter { webSourceURL($0.url) != nil }
    if !structured.isEmpty { return .sources(structured) }
    guard let run else { return .unavailable }
    let stepIDs = Set(activity.sourceStepIDs)
    let outputs = run.steps.filter { stepIDs.contains($0.id) }.sorted { $0.sequence < $1.sequence }
      .compactMap(\.output).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    let recognized = outputs.compactMap(searchDisplayParts)
    var seen = Set<String>()
    let sources = recognized.flatMap { parts in
      parts.material.components(separatedBy: .newlines).compactMap { line -> AgentActivitySource? in
        guard line.hasPrefix("Source URL: ") else { return nil }
        let raw = String(line.dropFirst("Source URL: ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = webSourceURL(raw), seen.insert(raw).inserted else { return nil }
        return AgentActivitySource(id: "legacy-source:" + raw, title: url.host ?? "",
          url: raw, domain: url.host)
      }
    }
    if !sources.isEmpty { return .sources(sources) }
    // Missing URLs, opaque payloads and partial receipts do not prove an empty
    // result. Only the original adapters' explicit terminal empty outcomes do.
    let emptyMaterials: Set<String> = ["No relevant information found.", "No relevant papers found.",
      "未找到相关信息。", "未找到相关文献。"]
    guard activity.status == .completed, activity.errorDescription == nil,
      activity.sources.isEmpty, !outputs.isEmpty, recognized.count == outputs.count,
      recognized.allSatisfy({ emptyMaterials.contains($0.material) })
    else { return .unavailable }
    return .empty
  }

  private static func webSourceURL(_ raw: String?) -> URL? {
    guard let raw, !raw.contains(where: \.isWhitespace), let url = URL(string: raw),
      ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
      let host = url.host, !host.isEmpty, host.lowercased() != "search.local",
      url.user == nil, url.password == nil
    else { return nil }
    return url
  }

  public static func compose(_ run: AgentRun) -> AgentDisplayTimeline {
    let approvals = Dictionary(run.approvals.map { ($0.callID, $0) },
      uniquingKeysWith: { _, latest in latest })
    let meaningful = run.steps
      .sorted { $0.sequence < $1.sequence }
      .compactMap { step -> AgentActivityStep? in
        if AgentActivityVisibilityPolicy.resultReader(step) != nil {
          let disposition = step.toolCallID.flatMap { approvals[$0]?.disposition }
          let hasApproval = disposition == .awaiting || disposition == .providerRequired || disposition == .notApproved
          return AgentActivityVisibilityPolicy.displayStep(step, hasApproval: hasApproval)
        }
        return AgentActivityCompositionPolicy.isVisibleActivity(step) ? step : nil
      }

    var groups: [[AgentActivityStep]] = []
    var identities: [String] = []
    var groupIndexByCallID: [String: Int] = [:]
    var transcriptCallIDs: [UUID: Set<String>] = [:]
    for item in run.transcriptItems where item.kind == .toolActivity {
      if let stepID = item.activityStepID, let callID = item.callID, !callID.isEmpty {
        transcriptCallIDs[stepID, default: []].insert(callID)
      }
    }
    let searchCallIDs = Set(meaningful.filter {
      $0.kind == .webSearch || $0.presentationProfile?.activity.kind == .search
    }.compactMap { step -> String? in
      let linkedIDs = transcriptCallIDs[step.id] ?? []
      return linkedIDs.count == 1 ? linkedIDs.first : step.toolCallID
    })
    for step in meaningful {
      // Use an explicit canonical transcript association when an adapter's
      // external event ID differs from the original call. Ambiguous links are
      // never guessed from a query, title, timestamp or source URL.
      let linkedIDs = transcriptCallIDs[step.id] ?? []
      let linkedID = linkedIDs.count == 1 ? linkedIDs.first : nil
      // Search presentation owns this association; preserve the existing
      // structured projection contract for all other execution families.
      let callID = linkedID.flatMap { searchCallIDs.contains($0) ? $0 : nil } ?? step.toolCallID
      if let callID, !callID.isEmpty, let index = groupIndexByCallID[callID] {
        groups[index].append(step)
      } else {
        if let callID, !callID.isEmpty { groupIndexByCallID[callID] = groups.count }
        identities.append(callID.flatMap { $0.isEmpty ? nil : $0 } ?? lifecycleKey(step))
        groups.append([step])
      }
    }

    var activities = groups.enumerated().compactMap { index, steps in
      makeActivity(steps, identity: identities[index], approval: approvals[identities[index]])
    }
    activities = removeNarrativeDuplicates(activities)
    activities.removeAll { activity in
      // A completed empty reasoning receipt is not historical content, regardless
      // of its latency. Keep the canonical event for diagnostics and show only
      // the temporary Thinking indicator while its real lifetime is running.
      activity.kind == .reasoning && activity.status != .running
        && reasoningDisplayText(for: activity, in: run).isEmpty
    }

    let duration = run.activityCompletedAt.map { max(0, $0.timeIntervalSince(run.startedAt)) }
    return AgentDisplayTimeline(
      summaryTitle: summaryTitle(for: run, duration: duration),
      activities: activities,
      totalDuration: duration,
      status: run.status
    )
  }

  /// Expanded reasoning has no short-title length limit. Raw provider transcript
  /// storage still does not grant permission to display internal reasoning.
  public static func reasoningDisplayText(for activity: AgentDisplayActivity, in run: AgentRun) -> String {
    let stepIDs = Set(activity.sourceStepIDs)
    let reasoning = run.transcriptItems.filter {
      $0.kind == .reasoning && $0.activityStepID.map(stepIDs.contains) == true
    }.compactMap(\.text).joined(separator: "\n")
    let storedOutput = run.steps.filter { stepIDs.contains($0.id) }
      .compactMap(\.output).joined(separator: "\n")
    let candidate = reasoning.isEmpty
      ? (storedOutput.isEmpty ? activity.outputPreview : storedOutput) : reasoning
    if let display = ProgressSummarySanitizer.sanitizeProviderReasoningDisplay(candidate) { return display }
    // A reasoning step can carry a public, attributed summary without a
    // separate reasoning-text delta. Preserve that summary in history.
    if let summary = run.steps.filter({ stepIDs.contains($0.id) })
        .sorted(by: { $0.sequence > $1.sequence })
        .lazy.compactMap(AgentActivityTitleBuilder.semanticSummary).first {
        return summary
    }
    guard activity.title != String(localized: "Thinking", bundle: HanlinLocalization.bundle),
      activity.title != String(localized: "Reasoning", bundle: HanlinLocalization.bundle)
    else { return "" }
    return ProgressSummarySanitizer.sanitizeProviderReasoningDisplay(activity.title) ?? ""
  }

  private static func lifecycleKey(_ step: AgentActivityStep) -> String {
    step.toolCallID ?? step.externalID ?? step.id.uuidString
  }

  private static func normalizedInput(_ step: AgentActivityStep) -> String? {
    AgentActivityDeduplicator.normalized(step.input)
  }

  private static func makeActivity(_ steps: [AgentActivityStep], identity: String,
                                   approval: AgentToolApproval?) -> AgentDisplayActivity? {
    guard let first = steps.first else { return nil }
    let kind: AgentDisplayActivityKind
    if steps.contains(where: { $0.kind == .webSearch || $0.presentationProfile?.activity.kind == .search }) {
      // A generic invocation can precede the search adapter's typed receipt.
      // The whole logical call still uses the compact search presentation.
      kind = .search
    } else if let presentationKind = first.presentationProfile?.activity.kind {
      kind = presentationKind.displayActivityKind
    } else if let fallbackKind = AgentActivityCompositionPolicy.displayKind(for: first.kind) {
      kind = fallbackKind
    } else {
      return nil
    }
    var status = combinedStatus(steps)
    if !steps.contains(where: \.isExecutionLifecycleStep), let approval {
      // A parsed call or an approval receipt is not a successful execution.
      // Once execution exists, its real lifecycle determines the outcome.
      switch approval.disposition {
      case .awaiting, .providerRequired, .allowedOnce, .allowedAlways: status = .pending
      case .notApproved: status = .cancelled
      }
    }
    let rawOutput = steps.compactMap(\.output).last(where: { !$0.isEmpty })
    let search = rawOutput.flatMap { searchDisplayParts($0) }
    var queries = AgentActivityDeduplicator.uniqueStrings(
      steps.flatMap(\.queryItems) + steps.compactMap { query(from: $0.input) }
    )
    let sources = AgentActivityDeduplicator.uniqueSources(steps.flatMap(\.sourceItems))
    let input = kind == .search ? nil : friendlyInput(steps.compactMap(\.input).first(where: { !$0.isEmpty }))
    if queries.isEmpty, let query = search?.query, !query.isEmpty { queries = [query] }
    // Search receipts retain their exact canonical payload for model/citation
    // consumers. Ordinary UI presents queries, sources and outcome only.
    let output = kind == .search ? nil : friendlyOutput(search?.material ?? rawOutput)
    let error = steps.compactMap(\.errorDescription).last.map(AgentDiagnosticsRedactor.sanitize)
    let title: String
    switch kind {
    case .narrative:
      title = steps.sorted(by: { $0.sequence > $1.sequence })
        .lazy.compactMap(AgentActivityTitleBuilder.semanticSummary).first
        ?? String(localized: "Working", bundle: HanlinLocalization.bundle)
    case .reasoning:
      let rawReasoning = first.title
      if ProgressSummarySanitizer.looksLikeRawChainOfThought(rawReasoning) {
        title = String(localized: "Thinking", bundle: HanlinLocalization.bundle)
      } else {
        title = ProgressSummarySanitizer.sanitize(rawReasoning) ?? String(localized: "Thinking", bundle: HanlinLocalization.bundle)
      }
    default:
      title = AgentActivityTitleBuilder.title(
        for: steps, kind: kind, queries: queries, status: status)
    }
    guard ProgressSummarySanitizer.sanitize(title) != nil || kind != .narrative else { return nil }

    let executionPresentation =
      steps.compactMap(\.canonicalExecutionPresentation).first
      ?? steps.compactMap(\.presentationProfile?.canonicalExecutionPresentation).first
      ?? steps.compactMap(\.presentationProfile).first?.resolvedExecutionPresentation
    let embeddedPresentation =
      steps.compactMap(\.canonicalEmbeddedPresentation).first
      ?? steps.compactMap(\.presentationProfile?.canonicalEmbeddedPresentation).first

    return AgentDisplayActivity(
      id: identity,
      kind: kind,
      systemImage: steps.compactMap(\.presentationProfile).first?.activity.systemImage
        ?? (kind == .search ? "magnifyingglass" : nil),
      title: title,
      subtitle: nil,
      narrativeText: kind == .narrative ? title : nil,
      status: status,
      startedAt: steps.map(\.startedAt).min(),
      completedAt: steps.compactMap(\.completedAt).max(),
      queries: queries,
      searchProviderName: steps.compactMap(\.searchProviderName).first,
      sources: sources,
      inputPreview: input,
      outputPreview: output,
      errorDescription: error,
      isExpandable: AgentActivityDetailPolicy.isExpandable(
        queries: queries, sources: sources, input: input, output: output,
        error: error
      ),
      sourceStepIDs: steps.map(\.id),
      executionPresentation: executionPresentation,
      embeddedPresentation: embeddedPresentation,
      icons: steps.compactMap(\.presentationProfile?.activity.icons).first,
      presentationIconKey: steps.compactMap(\.presentationProfile?.resolvedIconKey).first
    )
  }

  private static func query(from input: String?) -> String? {
    guard let input else { return nil }
    for line in input.components(separatedBy: .newlines) {
      let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
      if parts.count == 2, ["query", "q", "search_query"].contains(parts[0].lowercased()) {
        return parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
      }
    }
    return nil
  }

  private static func friendlyInput(_ value: String?) -> String? {
    guard let value else { return nil }
    let lines = value.components(separatedBy: .newlines).filter {
      let key = $0.split(separator: ":", maxSplits: 1).first?.lowercased() ?? ""
      return !["query", "q", "search_query"].contains(String(key))
    }
    let result = safePreview(lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    return result.isEmpty ? nil : result
  }

  private static func friendlyOutput(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !(trimmed.hasPrefix("{") && trimmed.hasSuffix("}")),
      !(trimmed.hasPrefix("[") && trimmed.hasSuffix("]"))
    else { return nil }
    guard !ProgressSummarySanitizer.looksLikeRawChainOfThought(trimmed), !trimmed.contains("### Instructions") else { return nil }
    return trimmed.isEmpty ? nil : safePreview(trimmed)
  }

  private static func safePreview(_ text: String) -> String {
    if let value = try? JSONSerialization.jsonObject(with: Data(text.utf8)) {
      return AgentDiagnosticsRedactor.sanitizedJSONString(from: value, pretty: true)
    }
    return AgentDiagnosticsRedactor.sanitize(text)
  }

  private static func combinedStatus(_ steps: [AgentActivityStep]) -> AgentActivityStatus {
    if steps.contains(where: { $0.status == .failed }) { return .failed }
    if let execution = steps.last(where: { $0.isExecutionLifecycleStep }),
      [.completed, .cancelled].contains(execution.status) { return execution.status }
    if steps.contains(where: { $0.status == .running }) { return .running }
    if steps.contains(where: { $0.status == .pending }) { return .pending }
    if steps.allSatisfy({ $0.status == .cancelled }) { return .cancelled }
    return .completed
  }

  private static func removeNarrativeDuplicates(_ activities: [AgentDisplayActivity])
    -> [AgentDisplayActivity]
  {
    var result: [AgentDisplayActivity] = []
    var seenNarratives = Set<String>()
    // Find the next real activity once, rather than scanning the remaining
    // transcript separately for every progress update.
    var nextToolTitles = Array<String?>(repeating: nil, count: activities.count)
    var nextToolTitle: String?
    for index in activities.indices.reversed() {
      nextToolTitles[index] = nextToolTitle
      if activities[index].kind != .narrative {
        nextToolTitle = AgentActivityDeduplicator.normalized(activities[index].title)
      }
    }
    for (index, activity) in activities.enumerated() {
      if activity.kind == .narrative {
        guard let key = AgentActivityDeduplicator.normalized(activity.narrativeText),
          !seenNarratives.contains(key)
        else { continue }
        if key == nextToolTitles[index] { continue }
        seenNarratives.insert(key)
      }
      result.append(activity)
    }
    return result
  }

  private static func summaryTitle(for run: AgentRun, duration: TimeInterval?) -> String {
    if run.finalAnswerStartedAt != nil, let duration {
      return String(format: String(localized: "Worked for %@", bundle: HanlinLocalization.bundle),
        AgentActivityDurationFormatter.string(duration))
    }
    switch run.status {
    case .pending, .running: return String(localized: "Working…", bundle: HanlinLocalization.bundle)
    case .completed:
      return String(
        format: String(localized: "Worked for %@", bundle: HanlinLocalization.bundle),
        AgentActivityDurationFormatter.string(duration ?? run.elapsedTime))
    case .failed:
      return String(
        format: String(localized: "Stopped after %@", bundle: HanlinLocalization.bundle),
        AgentActivityDurationFormatter.string(duration ?? run.elapsedTime))
    case .cancelled:
      return String(
        format: String(localized: "Cancelled after %@", bundle: HanlinLocalization.bundle),
        AgentActivityDurationFormatter.string(duration ?? run.elapsedTime))
    }
  }
}

public enum AgentActivityDurationFormatter {
  public static func string(_ interval: TimeInterval) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = interval < 60 ? [.second] : [.minute, .second]
    formatter.unitsStyle = .abbreviated
    formatter.maximumUnitCount = 2
    return formatter.string(from: max(0, interval)) ?? "0s"
  }
}
