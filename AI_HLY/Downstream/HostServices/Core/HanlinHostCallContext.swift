import Foundation
import HanlinPlatformContracts
import HanlinHostContracts

public enum HanlinHostStorageScope: Sendable, Hashable, Equatable {
    case app(HanlinAppID)
    case package(HanlinInstalledPackageID)
    case agent
    case system
    case shared
}

public struct HanlinHostCallContext: Sendable {
    /// Captured by each real execution; never inherited from the shared runtime's first launcher.
    @TaskLocal public static var current: HanlinHostCallContext?
    public let allowsAppleAPI: Bool
    public let allowsAppleFreeCode: Bool
    public let appleOperationIDs: Set<String>?
    public let subject: HanlinPermissionSubject
    public let origin: HanlinExecutionOrigin
    public let appID: HanlinAppID?
    public let installedPackageID: HanlinInstalledPackageID?
    public let appSessionID: HanlinAppSessionID
    public let runtimeSessionID: HanlinRuntimeSessionID
    public let effectiveCapabilities: Set<String>
    public let storageScope: HanlinHostStorageScope
    /// Immutable original Session ownership; a file reference never supplies this authority.
    public let agentWorkspace: HanlinAgentWorkspaceIdentity?
    /// Issued by the original SDK/Session owner; never reconstructed from wire identifiers.
    public let agentWorkspaceAccess: HanlinAgentWorkspaceAccess?
    public let runtimeWorkspaceIdentifier: String
    public let userGesturePresent: Bool
    public let canPresentUI: Bool

    public init(
        subject: HanlinPermissionSubject,
        origin: HanlinExecutionOrigin,
        appID: HanlinAppID?,
        installedPackageID: HanlinInstalledPackageID?,
        appSessionID: HanlinAppSessionID,
        runtimeSessionID: HanlinRuntimeSessionID,
        effectiveCapabilities: Set<String>,
        storageScope: HanlinHostStorageScope,
        runtimeWorkspaceIdentifier: String,
        userGesturePresent: Bool,
        canPresentUI: Bool,
        allowsAppleAPI: Bool = true,
        allowsAppleFreeCode: Bool = true,
        appleOperationIDs: Set<String>? = nil,
        agentWorkspace: HanlinAgentWorkspaceIdentity? = nil,
        agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil
    ) {
        self.allowsAppleAPI = allowsAppleAPI
        self.allowsAppleFreeCode = allowsAppleFreeCode
        self.appleOperationIDs = appleOperationIDs
        self.subject = subject
        self.origin = origin
        self.appID = appID
        self.installedPackageID = installedPackageID
        self.appSessionID = appSessionID
        self.runtimeSessionID = runtimeSessionID
        // Preserve declared metadata while using the personal-host capability policy.
        self.effectiveCapabilities = effectiveCapabilities.union(["all"])
        self.storageScope = storageScope
        self.agentWorkspace = agentWorkspace
        self.agentWorkspaceAccess = agentWorkspaceAccess
        self.runtimeWorkspaceIdentifier = runtimeWorkspaceIdentifier
        self.userGesturePresent = userGesturePresent
        self.canPresentUI = canPresentUI
    }

    // MARK: - Convenience Factories

    private static func makeSessionID(kind: String) -> String {
        // Lowercase hex UUID suitable for HanlinStringIdentifier validation
        UUID().uuidString.lowercased()
    }

    public static func forAgent(
        runtimeSessionID: HanlinRuntimeSessionID? = nil,
        isFreeCode: Bool = false
    ) -> HanlinHostCallContext {
        makeAgentContext(runtimeSessionID: runtimeSessionID ?? current?.runtimeSessionID,
                         appSessionID: current?.appSessionID,
                          workspace: current?.agentWorkspace,
                          workspaceAccess: current?.agentWorkspaceAccess, isFreeCode: isFreeCode)
    }

    /// The caller must pass the original admitted Session (or a validated canonical
    /// history binding for read-only display), never the currently selected model.
    public static func forAgent(session: HanlinHostSession, profileID: UUID?, temporary: Bool,
                                isFreeCode: Bool = false,
                                agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil) -> HanlinHostCallContext {
        let namespace = session.context.namespace
        let workspace = HanlinAgentWorkspaceIdentity(app: namespace.app, account: namespace.account,
            workspace: namespace.workspace, space: namespace.space, conversationID: session.conversationID,
            profileID: profileID, isTemporary: temporary)
        return makeAgentContext(runtimeSessionID: nil,
            appSessionID: try! HanlinAppSessionID(validating: session.id.uuidString.lowercased()),
            workspace: workspace, workspaceAccess: agentWorkspaceAccess, isFreeCode: isFreeCode)
    }

    private static func makeAgentContext(runtimeSessionID: HanlinRuntimeSessionID?,
                                         appSessionID: HanlinAppSessionID?,
                                         workspace: HanlinAgentWorkspaceIdentity?,
                                          workspaceAccess: HanlinAgentWorkspaceAccess?,
                                         isFreeCode: Bool) -> HanlinHostCallContext {
        let appSession = appSessionID ?? (try! HanlinAppSessionID(validating: makeSessionID(kind: "app-session")))
        let runtimeSession = runtimeSessionID ?? (try! HanlinRuntimeSessionID(validating: makeSessionID(kind: "runtime-session")))
        return HanlinHostCallContext(
            subject: .provider(try! HanlinProviderInstanceID(validating: "hanlin-assistant")),
            origin: .assistantModel,
            appID: nil,
            installedPackageID: nil,
            appSessionID: appSession,
            runtimeSessionID: runtimeSession,
            effectiveCapabilities: ["all"],
            storageScope: .agent,
            runtimeWorkspaceIdentifier: workspace?.storageIdentifier ?? "agent-\(runtimeSession.rawValue)",
            userGesturePresent: false,
            canPresentUI: false,
            allowsAppleAPI: !isFreeCode || (HanlinAgentProfileContext.current?.freeAPIAccess ?? true),
            allowsAppleFreeCode: HanlinAgentProfileContext.current?.freeAPIAccess ?? true,
            appleOperationIDs: HanlinAgentProfileContext.current?.appleOperationIDs.map(Set.init),
            agentWorkspace: workspace,
            agentWorkspaceAccess: workspaceAccess
        )
    }

    public static func forMiniApp(
        appID: HanlinAppID,
        installedPackageID: HanlinInstalledPackageID? = nil,
        origin: HanlinExecutionOrigin,
        capabilities: Set<String>,
        sessionID: HanlinAppSessionID? = nil,
        runtimeSessionID: HanlinRuntimeSessionID? = nil,
        storageScope: HanlinHostStorageScope? = nil,
        canPresentUI: Bool,
        agentWorkspaceAccess: HanlinAgentWorkspaceAccess? = nil
    ) -> HanlinHostCallContext {
        let appSession = sessionID ?? (try! HanlinAppSessionID(validating: makeSessionID(kind: "app-session")))
        let runtimeSession = runtimeSessionID ?? (try! HanlinRuntimeSessionID(validating: makeSessionID(kind: "runtime-session")))
        let resolvedScope = storageScope ?? (installedPackageID.map { .package($0) } ?? .app(appID))
        return HanlinHostCallContext(
            subject: .app(appID, installedPackageID: installedPackageID),
            origin: origin,
            appID: appID,
            installedPackageID: installedPackageID,
            appSessionID: appSession,
            runtimeSessionID: runtimeSession,
            effectiveCapabilities: capabilities,
            storageScope: resolvedScope,
            runtimeWorkspaceIdentifier: "miniapp-\(appID.rawValue)-\(appSession.rawValue)",
            userGesturePresent: false,
            canPresentUI: canPresentUI,
            agentWorkspaceAccess: agentWorkspaceAccess
        )
    }

    public static func forSkill(
        skillID: HanlinSkillID,
        capabilities: Set<String>,
        workspaceIdentifier: String,
        sessionID: HanlinAppSessionID? = nil,
        runtimeSessionID: HanlinRuntimeSessionID? = nil
    ) -> HanlinHostCallContext {
        let appSession = sessionID ?? (try! HanlinAppSessionID(validating: makeSessionID(kind: "app-session")))
        let runtimeSession = runtimeSessionID ?? (try! HanlinRuntimeSessionID(validating: makeSessionID(kind: "runtime-session")))
        return HanlinHostCallContext(
            subject: .provider(try! HanlinProviderInstanceID(validating: "hanlin-skill")),
            origin: .scriptPackage,
            appID: nil,
            installedPackageID: nil,
            appSessionID: appSession,
            runtimeSessionID: runtimeSession,
            effectiveCapabilities: capabilities,
            storageScope: .agent,
            runtimeWorkspaceIdentifier: workspaceIdentifier,
            userGesturePresent: false,
            canPresentUI: false,
            allowsAppleAPI: HanlinAgentProfileContext.current?.freeAPIAccess ?? true,
            allowsAppleFreeCode: HanlinAgentProfileContext.current?.freeAPIAccess ?? true,
            appleOperationIDs: HanlinAgentProfileContext.current?.appleOperationIDs.map(Set.init),
            agentWorkspace: current?.agentWorkspace,
            agentWorkspaceAccess: current?.agentWorkspaceAccess
        )
    }
}
