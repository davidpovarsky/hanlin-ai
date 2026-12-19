import Foundation

/// The activity tree represents real reasoning phases and tool invocations.
/// Transport, capability discovery and skill-loading prose stay in the audit.
public enum AgentActivityVisibilityPolicy {
    public static let internalToolNames: Set<String> = [
        "load_skill", "read_skill_resource", "tool_search", "read_tool_result", "report_progress"
    ]

    public static func isInternalTool(_ name: String, profile: ToolPresentationProfile? = nil) -> Bool {
        isMetaTool(name, profile: profile) || isBuiltInMemory(name, profile: profile)
    }

    static func isMetaTool(_ name: String, profile: ToolPresentationProfile?) -> Bool {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard internalToolNames.contains(normalized) else { return false }
        guard let profile else { return true }
        if normalized == "read_tool_result" {
            return name == normalized && profile.identity == "hanlin.meta.read_tool_result"
        }

        // Existing helpers and older snapshots carry the original registry fallback.
        // An explicit provider profile takes precedence over the helper's name.
        let identity = profile.identity
        return identity.isEmpty
            || identity == "semantic.\(name.lowercased())"
            || identity == "semantic.\(normalized)"
            || identity == "generic.\(name)"
            || identity == "generic.\(normalized)"
    }

    private static func isBuiltInMemory(_ name: String, profile: ToolPresentationProfile?) -> Bool {
        // Only the original legacy adapter owns this identity. External tools
        // can share both the alias and the visual family.
        guard let profile, profile.identity == "legacy.\(name)" else { return false }
        switch (name, profile.canonicalExecutionPresentation?.familyID) {
        case ("save_memory", .memorySave), ("retrieve_memory", .memoryRecall),
             ("update_memory", .memoryUpdate): return true
        default: return false
        }
    }

    public static func hidesRoutineMemory(_ step: AgentActivityStep) -> Bool {
        (step.kind == .toolCall || step.isExecutionLifecycleStep)
            && (step.status == .running || step.status == .completed)
            && step.errorDescription == nil
            && isBuiltInMemory(step.subtitle ?? "", profile: step.presentationProfile)
    }

    // Old snapshots have no producer receipt. Keep their existing display
    // boundary without treating a registry fallback as trusted provenance.
    enum ResultReader { case builtIn, historical, external }

    static func resultReader(_ step: AgentActivityStep) -> ResultReader? {
        guard step.kind == .toolCall || step.isExecutionLifecycleStep,
              let name = step.subtitle,
              name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "read_tool_result"
        else { return nil }
        guard let identity = step.presentationProfile?.identity, !identity.isEmpty else { return .historical }
        if identity == "hanlin.meta.read_tool_result" {
            return name == "read_tool_result" ? .builtIn : .external
        }
        // Older registry snapshots lowercased the supplied alias without
        // necessarily trimming it. Only match the known fallback identities.
        if identity == "semantic.\(name.lowercased())" || identity == "semantic.read_tool_result" {
            return .historical
        }
        if name == "read_tool_result", identity == "generic.read_tool_result" || identity == "legacy.read_tool_result" {
            return .historical
        }
        return .external
    }

    public static func showsInvocation(_ step: AgentActivityStep) -> Bool {
        guard step.externalID?.isEmpty == false, !hidesRoutineMemory(step) else { return false }
        switch resultReader(step) {
        case .builtIn:
            return step.status == .pending || step.status == .failed || step.status == .cancelled
                || step.errorDescription != nil
        case .historical: return false
        case .external: return true
        case nil:
            return !isMetaTool(step.subtitle ?? "", profile: step.presentationProfile)
                && isInvocationKind(step.kind.rawValue)
        }
    }

    // Only the presentation copy is reduced. Even a failed receipt can carry
    // model-only arguments, slices or references in the original run.
    static func displayStep(_ step: AgentActivityStep, hasApproval: Bool = false) -> AgentActivityStep? {
        guard let reader = resultReader(step), reader != .external else { return step }
        guard showsInvocation(step) || (hasApproval && step.kind == .toolCall) else { return nil }
        let profile = ToolPresentationProfile.generic(toolName: "read_tool_result")
        let failed = step.status == .failed || step.errorDescription != nil
        return AgentActivityStep(id: step.id, externalID: step.externalID, sequence: step.sequence,
            kind: step.kind, presentationProfile: step.presentationProfile,
            title: failed ? profile.activity.failedTitle : profile.activity.runningTitle,
            subtitle: step.subtitle, status: failed ? .failed : step.status,
            startedAt: step.startedAt, completedAt: step.completedAt,
            errorDescription: failed ? profile.activity.failedTitle : nil)
    }

    public static func showsActivity(kind: String, toolName: String?, hasIdentity: Bool) -> Bool {
        if kind == "reasoning" { return hasIdentity }
        return showsInvocation(kind: kind, toolName: toolName, hasIdentity: hasIdentity)
    }

    /// Input is the projected activity kind, not a transport status string.
    /// A real reasoning event stops owning motion at the first answer text;
    /// an independently running tool can continue alongside that answer.
    public static func animatesActivity(kind: String, status: String, isRunActive: Bool,
                                 hasAnswerText: Bool, isAwaitingApproval: Bool) -> Bool {
        guard isRunActive, status == "running", !isAwaitingApproval else { return false }
        if kind == "reasoning" { return !hasAnswerText }
        return ["tool", "search", "source", "document", "code", "map", "calendar", "health"].contains(kind)
    }

    public static func showsInvocation(kind: String, toolName: String?, hasIdentity: Bool) -> Bool {
        hasIdentity && !isInternalTool(toolName ?? "") && isInvocationKind(kind)
    }

    private static func isInvocationKind(_ kind: String) -> Bool {
        switch kind {
        case "toolCall", "toolExecution", "webSearch", "sourceRead", "documentRead",
             "codeExecution", "map", "calendar", "health", "nativeApp":
            return true
        default:
            return false
        }
    }
}
