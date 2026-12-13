import HanlinLocalization
#if targetEnvironment(simulator)
import notify
#endif
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinMiniAppCore
import HanlinPlatformContracts
import SWCompression
import SwiftData
import SwiftUI
import ZIPFoundation

enum AgentRuntimeUIAcceptanceProvider {
    static let environmentKey = "HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"
    static let skillsEnvironmentKey = "HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"
    static let dockFixturesEnvironmentKey = "HANLIN_DOCK_ACCEPTANCE_FIXTURES"
    static let webSearchPresentationEnvironmentKey = "HANLIN_WEB_SEARCH_PRESENTATION_ACCEPTANCE"

    static var isWebSearchPresentationEnabled: Bool {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        isEnabled && ProcessInfo.processInfo.environment[webSearchPresentationEnvironmentKey] == "1"
#else
        false
#endif
    }

    static let modelName = "hanlin-agent-acceptance"
    static let secondaryModelName = "hanlin-gpt4o-acceptance"
    static let chatName = "Agent Acceptance Chat"

    static var isDockFixturesEnabled: Bool {
#if targetEnvironment(simulator)
        ProcessInfo.processInfo.environment[dockFixturesEnvironmentKey] == "1"
#else
        false
#endif
    }

    static var isSkillsEnabled: Bool {
#if targetEnvironment(simulator)
        ProcessInfo.processInfo.environment[skillsEnvironmentKey] == "1"
#else
        false
#endif
    }

    static var isEnabled: Bool {
#if targetEnvironment(simulator)
        ProcessInfo.processInfo.environment[environmentKey] == "1" || ProcessInfo.processInfo.environment[skillsEnvironmentKey] == "1"
#else
        false
#endif
    }

    private static var isPresentationPreviewEnabled: Bool {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        ProcessInfo.processInfo.environment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] == "1"
#else
        false
#endif
    }

    /// A separate opt-in simulator account seed. It never enables the HTTP
    /// acceptance protocol: the canonical SDK contacts the selected live inference service.
    static var isLiveProviderEnabled: Bool {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        ProcessInfo.processInfo.environment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] == "1"
            || ProcessInfo.processInfo.environment["HANLIN_LIVE_LOCAL_ACCEPTANCE"] == "1"
#else
        false
#endif
    }

    /// An opt-in, task-owned disk container for authentic cold-reopen UI proof.
    /// Shipping storage and legacy fixture resets retain their existing behavior.
    static var phase2StoreID: UUID? {
#if targetEnvironment(simulator)
        // The original fixture provider is available in Release simulators too.
        // Honor its explicit store UUID in every simulator configuration so a
        // Release acceptance run cannot silently fall back to the normal store.
        if isPresentationPreviewEnabled {
            guard !isEnabled, !isLiveProviderEnabled,
                  let value = ProcessInfo.processInfo.environment["HANLIN_PHASE2_STORE_ID"],
                  let identifier = UUID(uuidString: value) else {
                preconditionFailure("Presentation preview acceptance requires its own isolated store and no provider fixture.")
            }
            return identifier
        }
        guard isEnabled || isLiveProviderEnabled,
              let value = ProcessInfo.processInfo.environment["HANLIN_PHASE2_STORE_ID"] else { return nil }
        return UUID(uuidString: value)
#else
        nil
#endif
    }

    /// Seeds only ordinary model/agent metadata in the existing isolated UI store.
    /// Preview interactions use the original screens and never require an AI provider.
    @MainActor
    private static func configurePresentationPreviewIfRequested(context: ModelContext) {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        guard isPresentationPreviewEnabled, let identifier = phase2StoreID else { return }
        do {
            let existingModels = try context.fetch(FetchDescriptor<AllModels>())
            if existingModels.contains(where: { $0.id == identifier }) { return }
            guard existingModels.isEmpty else {
                preconditionFailure("Presentation preview acceptance must use a fresh task-owned store.")
            }

            let base = AllModels(
                name: "gpt-4o",
                displayName: "Presentation Preview Base",
                position: 0,
                company: "OPENAI",
                supportsTextGen: true
            )
            context.insert(base)
            context.insert(UserInfo(
                optimizationTextModel: "gpt-4o",
                optimizationVisualModel: "gpt-4o"
            ))
            // The Models screen groups visible rows by existing account metadata.
            // Empty credentials/URL and no auto-probe do not configure a provider.
            context.insert(APIKeys(
                name: "Presentation Preview Metadata",
                company: "OPENAI",
                key: "",
                requestURL: "",
                isHidden: false,
                apiType: .openAI,
                autoProbeCapabilities: false
            ))
            var profile = HanlinAgentProfile(
                name: "Presentation Preview Agent",
                model: .init(provider: "OPENAI", modelID: "gpt-4o")
            )
            profile.id = identifier
            profile.summary = "Task-owned presentation preview fixture."
            profile.instructions = "Inspect the original chat presentation locally."
            let agent = try HanlinAgentEditorPersistence.makeRow(
                profile: profile, base: base, position: 1, context: context
            )
            context.insert(agent)
            try context.save()
        } catch {
            preconditionFailure("Presentation preview metadata fixture failed: \(error.localizedDescription)")
        }
#endif
    }

    static func sampleMCPArchiveURL(storeID: UUID) throws -> URL {
        let filename = "hanlin-echo-mcp-\(storeID.uuidString).tgz"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        let packageJSON = """
        {
          "name": "hanlin-echo-mcp",
          "version": "1.0.0",
          "type": "module",
          "main": "server.mjs"
        }
        """
        let serverMJS = """
        import { createInterface } from 'node:readline';
        createInterface({ input: process.stdin }).on('line', line => {
          if (!line.trim()) return;
          const req = JSON.parse(line);
          if (req.method === 'initialize') {
            respond(req.id, {
              protocolVersion: req.params?.protocolVersion ?? '2025-03-26',
              capabilities: { tools: {} },
              serverInfo: { name: 'hanlin-echo-mcp', version: '1.0.0' }
            });
          } else if (req.method === 'tools/list') {
            respond(req.id, {
              tools: [{
                name: 'echo_ping',
                description: 'Echoes a message back for acceptance testing.',
                inputSchema: {
                  type: 'object',
                  properties: { message: { type: 'string' } },
                  required: ['message']
                }
              }]
            });
          } else if (req.method === 'tools/call') {
            const msg = req.params?.arguments?.message ?? 'pong';
            respond(req.id, {
              content: [{ type: 'text', text: `ECHO_PONG_OK:${msg}` }],
              isError: false
            });
          }
        });
        function respond(id, result) {
          if (id === undefined || id === null) return;
          process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id, result }) + '\\n');
        }
        """
        var entries: [TarEntry] = []
        let pkgData = Data(packageJSON.utf8)
        var pkgInfo = TarEntryInfo(name: "package/package.json", type: .regular)
        pkgInfo.permissions = Permissions(rawValue: 0o644)
        entries.append(TarEntry(info: pkgInfo, data: pkgData))

        let srvData = Data(serverMJS.utf8)
        var srvInfo = TarEntryInfo(name: "package/server.mjs", type: .regular)
        srvInfo.permissions = Permissions(rawValue: 0o755)
        entries.append(TarEntry(info: srvInfo, data: srvData))

        let tarData = TarContainer.create(from: entries)
        let tgzData = try GzipArchive.archive(data: tarData)
        try tgzData.write(to: url, options: .atomic)
        return url
    }

    @MainActor
    static func configureIfRequested(context: ModelContext) {
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        if isPresentationPreviewEnabled {
            configurePresentationPreviewIfRequested(context: context)
            return
        }
        if isLiveProviderEnabled {
            configureLiveProviderIfRequested(context: context)
            return
        }
#endif
        guard isEnabled else { return }
        do {
            if phase2StoreID != nil, try !context.fetch(FetchDescriptor<ChatRecords>()).isEmpty { return }
            for chat in try context.fetch(FetchDescriptor<ChatRecords>()) {
                context.delete(chat)
            }
            for model in try context.fetch(FetchDescriptor<AllModels>()) {
                context.delete(model)
            }
            for key in try context.fetch(FetchDescriptor<APIKeys>()) {
                context.delete(key)
            }
            for info in try context.fetch(FetchDescriptor<UserInfo>()) {
                context.delete(info)
            }
            context.insert(UserInfo(
                optimizationTextModel: modelName,
                optimizationVisualModel: modelName
            ))
            if isWebSearchPresentationEnabled {
                // This runs only while seeding this scenario's fresh, isolated store.
                if let settings = try context.fetch(FetchDescriptor<UserInfo>()).first {
                    settings.useSearch = true
                    settings.bilingualSearch = false
                }
                for key in try context.fetch(FetchDescriptor<SearchKeys>()) { key.isUsing = false }
                context.insert(SearchKeys(name: "Search presentation acceptance", company: "EXA",
                    key: "acceptance-only", requestURL: "https://agent.acceptance/search", isUsing: true))
            }
            context.insert(AllModels(
                name: modelName,
                displayName: "Agent Acceptance",
                position: 0,
                company: "ACCEPTANCE",
                supportsTextGen: true,
                supportsMultimodal: true,
                supportsReasoning: true,
                supportReasoningChange: true,
                supportsToolUse: true
            ))
            context.insert(APIKeys(
                name: "Agent Acceptance",
                company: "ACCEPTANCE",
                key: "acceptance-only",
                requestURL: "https://agent.acceptance/v1/chat/completions",
                isHidden: false,
                apiType: .openAI,
                autoProbeCapabilities: phase2StoreID == nil
            ))
            let now = Date()
            let acceptanceChat = ChatRecords(
                name: chatName,
                type: "chat",
                lastEdited: now,
                useModel: 0
            )
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
            if ProcessInfo.processInfo.environment["HANLIN_CANVAS_ACCEPTANCE_FIXTURES"] == "1" {
                let code = "print('CANVAS_LOCAL_RESULT_' + str(6 * 7))"
                acceptanceChat.canvas = CanvasData(title: "Canvas runtime acceptance",
                    content: code, type: "python", history: [code], index: 0)
            }
#endif
            context.insert(acceptanceChat)
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
            if ProcessInfo.processInfo.environment["HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE"] == "1" {
                // Historical messages in the real store/view, not manufactured
                // scroll offsets or a replacement transcript/composer.
                for index in 0..<12 {
                    let paragraph = "Original transcript row \(index + 1). This historical paragraph gives the native chat real content to scroll while retaining the original message renderer."
                    let text = index == 11 ? "POST149101_SCROLL_LAST"
                        : Array(repeating: paragraph, count: 4).joined(separator: "\n\n")
                    let message = ChatMessages(role: "assistant", text: text,
                        modelDisplayName: "Agent Acceptance", record: acceptanceChat)
                    message.timestamp = now.addingTimeInterval(Double(index - 12))
                    context.insert(message)
                }
            }
            if isSkillsEnabled,
               ProcessInfo.processInfo.environment["HANLIN_EMBEDDED_FALLBACK_FIXTURE"] == "1" {
                // Historical rendering fixture only: original message/AgentRun/
                // native fallback views, no live model or invented tool effect.
                let groupID = UUID()
                let item = AgentTranscriptItem(sequence: 0, kind: .userVisibleToolResult,
                    callID: "unresolved-original-result", toolName: "fixture_unavailable_handler",
                    resultRendererKind: .modernNative, completedAt: now, status: .completed,
                    nativeUIBlocks: [NativeUIBlock(type: .text,
                        body: "UNRESOLVED_HANDLER_NATIVE_FALLBACK_CONTENT")],
                    visibilityAfterCompletion: .remainInChat,
                    canonicalEmbeddedPresentation: HanlinEmbeddedPresentationDescriptor(
                        handler: "hanlin.acceptance.missing:card",
                        expansion: HanlinExpansionDescriptor(supportedModes: [.sheet, .fullScreen],
                            expandedHandler: "hanlin.acceptance.missing:expanded")),
                    embeddedResultPayload: HanlinEmbeddedResultPayload(ownerID: "hanlin.acceptance.missing"))
                let message = ChatMessages(role: "assistant", text: "UNRESOLVED_RESULT_ORIGINAL_MESSAGE",
                    modelDisplayName: "Historical rendering fixture", groupID: groupID, record: acceptanceChat)
                message.agentRun = AgentRun(groupID: groupID, completedAt: now, status: .completed,
                    transcriptItems: [item], finalAnswer: message.text)
                context.insert(message)
            }
            if ProcessInfo.processInfo.environment["HANLIN_NATIVE_MEDIA_RESULT_FIXTURE"] == "1" {
                // Historical presentation only: no native media execution, committed
                // artifact or file authority is manufactured. Explicit Preview/Share
                // must reject this unbound reference through the original file access.
                let file = NativeUIFileReference(
                    virtualPath: "AppleOutputs/\(UUID().uuidString)/historical-partial-frame.png",
                    fileName: "historical-partial-frame.png", mimeType: "image/png",
                    byteCount: 128, sha256: String(repeating: "0", count: 64))
                let output = NativeUIBlock(type: .card, title: file.fileName,
                    body: "MEDIA_REGISTRATION_WARNING: The retained output was not added to the artifact index.",
                    systemImage: "photo",
                    keyValues: [.init(key: "MIME", value: file.mimeType)],
                    actions: [
                        .init(type: .previewFile, title: "Preview", systemImage: "doc.text.magnifyingglass", file: file),
                        .init(type: .shareFile, title: "Share", systemImage: "square.and.arrow.up", file: file)
                    ], allowsExpansion: true, file: file)
                let failedFrame = NativeUIBlock(type: .error, title: "Failed frames",
                    body: "Request index 2: MEDIA_FRAME_FAILURE",
                    systemImage: "exclamationmark.triangle", allowsExpansion: true)
                let partial = NativeUIBlock(id: "historical-partial-media", type: .error, title: "Historical partial media",
                    body: "MEDIA_PARTIAL_RESULT: Extraction completed partially.",
                    systemImage: "film.stack",
                    keyValues: [.init(key: "Status", value: "partial")],
                    actions: [.init(type: .copyText, title: "Copy response",
                        systemImage: "doc.on.doc", text: "HISTORICAL_PARTIAL_MEDIA_FIXTURE")],
                    children: [output, failedFrame], allowsExpansion: true)
                let groupID = UUID()
                let item = AgentTranscriptItem(sequence: 0, kind: .userVisibleToolResult,
                    callID: "historical-partial-media-result", toolName: "apple_media",
                    resultRendererKind: .modernNative, completedAt: now, status: .completed,
                    nativeUIBlocks: [partial], visibilityAfterCompletion: .remainInChat)
                let message = ChatMessages(role: "assistant", text: "HISTORICAL_PARTIAL_MEDIA_RESULT",
                    modelDisplayName: "Historical rendering fixture", groupID: groupID, record: acceptanceChat)
                message.agentRun = AgentRun(groupID: groupID, completedAt: now, status: .completed,
                    transcriptItems: [item], finalAnswer: message.text)
                context.insert(message)
            }
            if ProcessInfo.processInfo.environment["HANLIN_CONTEXTUAL_TEXT_ACCEPTANCE"] == "1" {
                context.insert(ChatMessages(role: "assistant", text: "CONTEXT_TEXT_ORIGINAL_428: The selected message stays in its original conversation.",
                    modelDisplayName: "Agent Acceptance", record: acceptanceChat))
            }
#endif
            #if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
            if let countText = ProcessInfo.processInfo.environment["HANLIN_SOURCES_SHEET_ACCEPTANCE_COUNT"],
               let count = Int(countText), (1...100).contains(count) {
                let resources = (1...count).map { index in
                    Resource(icon: "", title: "Source \(index): מקור לבדיקה — a readable reference title",
                             link: "https://agent.acceptance/sources/\(index)")
                }
                let message = ChatMessages(role: "assistant",
                    text: "SOURCES_SHEET_ACCEPTANCE_READY", modelDisplayName: "Agent Acceptance",
                    record: acceptanceChat)
                message.resources = resources
                context.insert(message)
            }
            #endif
            if isDockFixturesEnabled {
                for prompt in try context.fetch(FetchDescriptor<PromptRepo>()) {
                    context.delete(prompt)
                }
                context.insert(AllModels(
                    name: secondaryModelName,
                    displayName: "GPT-4o Acceptance",
                    position: 1,
                    company: "OPENAI",
                    supportsTextGen: true,
                    supportsMultimodal: true,
                    supportsReasoning: false,
                    supportReasoningChange: false,
                    supportsToolUse: true
                ))
                context.insert(APIKeys(
                    name: "OpenAI Acceptance",
                    company: "OPENAI",
                    key: "acceptance-only",
                    requestURL: "https://agent.acceptance/v1/chat/completions",
                    isHidden: false,
                    apiType: .openAI
                ))
                context.insert(ChatRecords(
                    name: "Architecture Review Notes",
                    type: "chat",
                    lastEdited: now.addingTimeInterval(-60),
                    useModel: 0
                ))
                context.insert(ChatRecords(
                    name: "MCP Server Diagnostics",
                    type: "chat",
                    lastEdited: now.addingTimeInterval(-120),
                    useModel: 0
                ))
                context.insert(ChatRecords(
                    name: "Older Archived Thread",
                    type: "chat",
                    lastEdited: now.addingTimeInterval(-3600),
                    isPinned: true,
                    useModel: 0
                ))
                context.insert(PromptRepo(
                    name: "Code Review Checklist",
                    content: "Review architecture boundaries and RTL layout parity.",
                    position: 0,
                    timestamp: now
                ))
                context.insert(PromptRepo(
                    name: "RTL Layout Audit",
                    content: "Verify leading and trailing margins in Hebrew and Arabic.",
                    position: 1,
                    timestamp: now.addingTimeInterval(-30)
                ))
            }
            if isSkillsEnabled {
                if let skillID = try? HanlinSkillID(validating: "acceptance_skill"),
                   let descriptor = try? HanlinSkillDescriptor(
                       id: skillID,
                       title: "Acceptance Skill",
                       summary: "Demonstrates agent skills and embedded result UI",
                       instructions: .inline("Always show embedded results for acceptance testing."),
                       preferredToolIDs: ["create_web_view"]
                   ) {
                    HanlinSkillCatalog.shared.register(skill: descriptor)
                }

                // Register test double for arbitrary embedded result handler in HanlinEmbeddedResultResolver
                HanlinEmbeddedResultResolver.shared.customSwiftResolver = { appID, handler, payload in
                    guard appID.rawValue == "acceptance.app" || appID.rawValue == "legacy.web" else { return nil }
                    let action = HanlinEmbeddedContentAction(
                        id: "open_acceptance_details",
                        title: "Open Details",
                        systemImage: "arrow.up.right.square",
                        launchRequest: HanlinLaunchRequest(
                            id: HanlinLaunchID(unchecked: "launch-acceptance"),
                            requestID: HanlinRequestID(unchecked: "req-acceptance"),
                            target: HanlinLaunchTarget(appID: appID),
                            presentation: .largeSheet,
                            origin: .assistantModel
                        )
                    )
                    let existingActions = payload?.actions ?? []
                    let enrichedPayload = HanlinEmbeddedResultPayload(
                        payload: payload?.payload,
                        resultReference: payload?.resultReference,
                        title: payload?.title,
                        metadata: payload?.metadata,
                        ownerID: payload?.ownerID ?? appID.rawValue,
                        actions: existingActions.isEmpty ? [action] : existingActions
                    )
                    return AnyEmbeddedResultSession(
                        engine: .swift,
                        appID: appID,
                        rootView: AnyView(
                            VStack(spacing: 8) {
                                Text("Acceptance Embedded Card Surface", bundle: HanlinLocalization.bundle)
                                    .font(HanlinTypography.headline)
                                    .accessibilityIdentifier("acceptance_embedded_surface")
                                Text("Arbitrary Mini App Result: \(handler)", bundle: HanlinLocalization.bundle)
                                    .font(HanlinTypography.caption)
                                    .accessibilityIdentifier("acceptance_embedded_detail")
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                        )
                    )
                }
            }
            try context.save()
            URLProtocol.registerClass(AgentRuntimeUIAcceptanceURLProtocol.self)
            AgentRuntimeUIAcceptanceURLProtocol.reset()
        } catch {
            NativeToolTraceLogger.shared.log(
                "agent_ui_acceptance_configuration_failed",
                ["error": error.localizedDescription]
            )
        }
    }

#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
    @MainActor
    private static func configureLiveProviderIfRequested(context: ModelContext) {
        guard isLiveProviderEnabled, !isEnabled, phase2StoreID != nil else {
            fatalError("Live acceptance requires its own store and cannot enable an HTTP fixture")
        }
        do {
            func addLocalModel(position: Int) {
                context.insert(AllModels(name: "Qwen3-4B", displayName: "Qwen3 4B", position: position,
                    company: "LOCAL_QWEN", supportsTextGen: true, supportsMultimodal: false,
                    supportsReasoning: true, supportReasoningChange: false, supportsToolUse: true))
                context.insert(APIKeys(name: "Local inference", company: "LOCAL_QWEN", key: "local-test",
                    requestURL: "http://127.0.0.1:18473/v1/chat/completions", isHidden: false,
                    apiType: .openAI, autoProbeCapabilities: false))
            }
            // Reopen the same real conversation without reseeding its account or history.
            if try !context.fetch(FetchDescriptor<ChatRecords>()).isEmpty { return }
            if ProcessInfo.processInfo.environment["HANLIN_LIVE_LOCAL_ACCEPTANCE"] == "1" {
                precondition(ProcessInfo.processInfo.environment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] != "1")
                // Fixed simulator loopback only. No owner credentials or intercepted responses.
                context.insert(UserInfo())
                addLocalModel(position: 0)
                context.insert(ChatRecords(name: chatName, type: "chat", useModel: 0, maxTokens: 4096,
                    systemMessage: "", useSystemMessage: false))
                try context.save()
                return
            }
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: false)
            let file = support.appending(path: "HanlinLiveProviderAcceptance/provider.json")
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 8192 else {
                fatalError("Live acceptance credential input is not a bounded regular file")
            }
            let data = try Data(contentsOf: file)
            guard let input = try JSONSerialization.jsonObject(with: data) as? [String: String],
                  let key = input["apiKey"], !key.isEmpty,
                  let model = input["model"],
                  ["gemini-3.8-flash", "gemini-2.5-flash"].contains(model) else {
                fatalError("Live acceptance credential input is unavailable")
            }
            // Only the existing APIKeys model receives the secret. The input is
            // consumed once; the runner removes the entire owned simulator after proof.
            try FileManager.default.removeItem(at: file)
            context.insert(UserInfo())
            let displayName = model == "gemini-2.5-flash" ? "Gemini 2.5 Flash" : "Gemini 3.8 Flash"
            context.insert(AllModels(name: model, displayName: displayName,
                position: 0, company: "GOOGLE", supportsTextGen: true, supportsMultimodal: true,
                supportsReasoning: true, supportReasoningChange: true, supportsToolUse: true))
            context.insert(APIKeys(name: "Google live acceptance", company: "GOOGLE", key: key,
                requestURL: "https://generativelanguage.googleapis.com/v1beta",
                isHidden: false, apiType: .gemini, autoProbeCapabilities: false))
            if ProcessInfo.processInfo.environment["HANLIN_LIVE_SWITCH_ACCEPTANCE"] == "1" {
                addLocalModel(position: 1)
            }
            context.insert(ChatRecords(name: chatName, type: "chat", useModel: 0,
                maxTokens: 4096, systemMessage: "Use the requested original tool with exactly the supplied arguments. Do not use remote execution, network, files, or other tools except tool_search to discover the requested tool. After its result, return the requested stdout verbatim.",
                useSystemMessage: false))
            try context.save()
        } catch {
            // Never print input, account fields, or a decoding error containing credentials.
            fatalError("Live acceptance could not configure its isolated account")
        }
    }
#endif

    static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        if isEnabled {
            configuration.protocolClasses = [AgentRuntimeUIAcceptanceURLProtocol.self]
        }
        return configuration
    }

    static func makeChatEngine() -> HanlinChatEngine {
        guard isEnabled else { return HanlinChatEngine() }
        let configuration = makeSessionConfiguration()
        return HanlinChatEngine(sessionConfiguration: configuration)
    }
}

final class AgentRuntimeUIAcceptanceURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var responseIndex = 0
    private nonisolated(unsafe) static var ui07FailCount = 0
    private nonisolated(unsafe) static var phase2Requests = 0
    private let cancellationLock = NSLock()
    private var stopped = false
    private var isStopped: Bool {
        get {
            cancellationLock.lock(); defer { cancellationLock.unlock() }
            return stopped
        }
        set {
            cancellationLock.lock(); defer { cancellationLock.unlock() }
            stopped = newValue
        }
    }
    private var activityLifecycleTask: Task<Void, Never>?

    static var observedRetryFixtureRequests: Int {
        lock.lock(); defer { lock.unlock() }
        return ui07FailCount
    }

    static var observedPhase2Requests: Int {
        lock.lock(); defer { lock.unlock() }
        return phase2Requests
    }

    static func reset() {
        lock.lock()
        responseIndex = 0
        ui07FailCount = 0
        phase2Requests = 0
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard AgentRuntimeUIAcceptanceProvider.isEnabled,
              let host = request.url?.host else { return false }
        if isWebSearchPresentationIcon(request) { return true }
        return host == "agent.acceptance" || host == "skills.acceptance" || host == "emkc.org"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if AgentRuntimeUIAcceptanceProvider.phase2StoreID != nil {
            Self.lock.lock(); Self.phase2Requests += 1; Self.lock.unlock()
        }
        if handleWebSearchPresentationRequest() { return }
        if request.url?.host == "skills.acceptance" {
            handleSkillsDownload()
            return
        }
        if request.url?.host == "emkc.org" {
            handlePistonExecute()
            return
        }
        if request.url?.host == "agent.acceptance",
           request.url?.path.hasPrefix("/wiki/") == true {
            handleWikiPage()
            return
        }

        let bodyData = Self.extractBodyData(from: request)
        let bodyString = String(decoding: bodyData, as: UTF8.self)

        // Match only the current user turn; old markers can remain in history.
        let body = (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any]
        let messages = body?["messages"] as? [[String: Any]]
        let content = messages?.last(where: { $0["role"] as? String == "user" })?["content"]
        let currentText = (content as? String) ?? (content as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined(separator: "\n") ?? ""
        func toolResult(_ callID: String) -> String? {
            guard let message = (messages ?? []).last(where: {
                $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == callID
            }) else { return nil }
            if let text = message["content"] as? String { return text }
            return (message["content"] as? [[String: Any]])?
                .compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["HANLIN_MINIAPP_AUTHORING_ACCEPTANCE"] == "1",
           currentText.contains("[MiniApp repair "),
           currentText.contains("MiniAppTypeError.hanlinNativeScript") {
            var objects: [String: [String: Any]] = [:]
            func object(_ id: String) -> [String: Any]? { objects[id] }
            func call(_ id: String, _ name: String, _ arguments: [String: Any], after delay: TimeInterval = 0) {
                var payload = arguments
                if name != "tool_search" && name != "read_tool_result" {
                    payload["progress_summary"] = "Run the requested MiniApp authoring step and inspect its actual result."
                }
                guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else {
                    emitFinalAnswer("MINIAPP_AUTHORING_ARGUMENT_ERROR"); return
                }
                let encodedArguments = String(decoding: data, as: UTF8.self)
                if delay > 0 {
                    DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [weak self] in
                        guard let self, !self.isStopped else { return }
                        self.emitToolCall(id: id, name: name, arguments: encodedArguments)
                    }
                } else {
                    emitToolCall(id: id, name: name, arguments: encodedArguments)
                }
            }
            let project = currentText.components(separatedBy: "\n")
                .first(where: { $0.hasPrefix("Working project: ") })?
                .replacingOccurrences(of: "Working project: ", with: "")
            guard let project, !project.isEmpty else {
                emitFinalAnswer("MINIAPP_AUTHORING_PROJECT_MISSING"); return
            }
            let statusIDs = (messages ?? []).compactMap { message -> String? in
                guard message["role"] as? String == "tool",
                      let id = message["tool_call_id"] as? String else { return nil }
                if id == "miniapp-status" { return id }
                let prefix = "miniapp-status-"
                return id.hasPrefix(prefix) && Int(id.dropFirst(prefix.count)) != nil ? id : nil
            }
            let ids = ["miniapp-find", "miniapp-sdk", "miniapp-invalid", "miniapp-write",
                       "miniapp-valid", "miniapp-build", "miniapp-import"] + statusIDs
            // Follow the same stored-result references as a real model. Only
            // actual read_tool_result responses supply the JSON; byte offsets
            // preserve Unicode and exclude the tool's pagination footer.
            for id in ids.dropFirst() {
                guard let text = toolResult(id) else { continue }
                var data = Data(text.utf8)
                let storedPrefix = "[Large result stored behind reference: "
                if text.hasPrefix(storedPrefix) {
                    let header = String(text.prefix { $0 != "\n" })
                    let storedSuffix = " bytes)]"
                    guard header.hasSuffix(storedSuffix),
                          let countStart = header.range(of: " (", options: .backwards) else {
                        emitFinalAnswer("MINIAPP_AUTHORING_INVALID_REFERENCE_" + id); return
                    }
                    let reference = String(header[header.index(header.startIndex, offsetBy: storedPrefix.count)..<countStart.lowerBound])
                    let countText = header[countStart.upperBound...].dropLast(storedSuffix.count)
                    guard !reference.isEmpty, let total = Int(countText), total > 0 else {
                        emitFinalAnswer("MINIAPP_AUTHORING_INVALID_REFERENCE_" + id); return
                    }
                    data = Data()
                    var offset = 0
                    while offset < total {
                        let readID = "\(id)-read-\(offset)"
                        guard let slice = toolResult(readID) else {
                            call(readID, "read_tool_result",
                                 ["reference": reference, "offset": offset, "limit": 4096])
                            return
                        }
                        guard let separator = slice.range(of: "\n\n") else {
                            emitFinalAnswer("MINIAPP_AUTHORING_RESULT_READ_FAILED_" + id); return
                        }
                        let sliceHeader = String(slice[..<separator.lowerBound])
                        let slicePrefix = "Result slice for `\(reference)` [offset: \(offset), bytes: "
                        guard sliceHeader.hasPrefix(slicePrefix), sliceHeader.hasSuffix("]:") else {
                            emitFinalAnswer("MINIAPP_AUTHORING_INVALID_SLICE_" + id); return
                        }
                        let sizes = sliceHeader.dropFirst(slicePrefix.count).dropLast(2)
                            .split(separator: "/", omittingEmptySubsequences: false)
                        guard sizes.count == 2, let count = Int(sizes[0]),
                              let actualTotal = Int(sizes[1]), actualTotal == total,
                              count > 0, count <= total - offset else {
                            emitFinalAnswer("MINIAPP_AUTHORING_INVALID_SLICE_" + id); return
                        }
                        let body = Data(slice[separator.upperBound...].utf8)
                        guard body.count >= count,
                              String(data: Data(body.prefix(count)), encoding: .utf8) != nil else {
                            emitFinalAnswer("MINIAPP_AUTHORING_INVALID_SLICE_" + id); return
                        }
                        let nextOffset = offset + count
                        let footer = nextOffset < total
                            ? "\n\n[... \(total - nextOffset) more bytes available. Call `read_tool_result(reference: \"\(reference)\", offset: \(nextOffset))` to read more.]"
                            : ""
                        guard Data(body.dropFirst(count)) == Data(footer.utf8) else {
                            emitFinalAnswer("MINIAPP_AUTHORING_INVALID_SLICE_" + id); return
                        }
                        data.append(contentsOf: body.prefix(count))
                        offset = nextOffset
                    }
                }
                // Fail on genuine tool errors. Never synthesize a compiler
                // report, edited file, built package, or installation result.
                guard let value = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    emitFinalAnswer("MINIAPP_AUTHORING_NONJSON_RESULT_" + id); return
                }
                objects[id] = value
            }
            if let statusID = statusIDs.last, let receipt = object(statusID) {
                guard let id = object("miniapp-import")?["transfer_id"] as? String,
                      let expectedID = UUID(uuidString: id),
                      let actualID = receipt["transferID"] as? String,
                      UUID(uuidString: actualID) == expectedID else {
                    emitFinalAnswer("MINIAPP_AUTHORING_TRANSFER_MISMATCH"); return
                }
                let status = receipt["status"] as? String ?? "unknown"
                if ["queued", "received", "submitted"].contains(status) {
                    // The original receiver can still be validating or publishing.
                    // Observe it again through the real tool; unique call IDs retain
                    // every actual receipt. Cancellation and the whole XCTest case
                    // bound this fixture's wait without manufacturing completion.
                    call("miniapp-status-\(statusIDs.count)", "import_miniapp",
                         ["transfer_id": id], after: 2)
                } else {
                    let installed = status == "installed"
                        && !(receipt["installedPackageID"] as? String ?? "").isEmpty
                    emitFinalAnswer(installed ? "MINIAPP_AUTHORING_INSTALLED_VERIFIED"
                        : "MINIAPP_AUTHORING_INSTALL_NOT_VERIFIED_" + status)
                }
            } else if let queued = object("miniapp-import") {
                guard let id = queued["transfer_id"] as? String else {
                    emitFinalAnswer("MINIAPP_AUTHORING_TRANSFER_MISSING"); return
                }
                call("miniapp-status", "import_miniapp", ["transfer_id": id])
            } else if let built = object("miniapp-build") {
                guard built["succeeded"] as? Bool == true, let archive = built["archivePath"] as? String else {
                    emitFinalAnswer("MINIAPP_AUTHORING_BUILD_FAILED"); return
                }
                call("miniapp-import", "import_miniapp", ["archive_path": archive])
            } else if let valid = object("miniapp-valid") {
                guard valid["succeeded"] as? Bool == true, let root = valid["sourceRoot"] as? String else {
                    emitFinalAnswer("MINIAPP_AUTHORING_REVALIDATION_FAILED"); return
                }
                call("miniapp-build", "build_miniapp", ["engine": "nativescript", "project_path": root])
            } else if let written = object("miniapp-write") {
                guard let root = written["sourceRoot"] as? String else {
                    emitFinalAnswer("MINIAPP_AUTHORING_WRITE_FAILED"); return
                }
                call("miniapp-valid", "validate_miniapp", ["engine": "nativescript", "project_path": root])
            } else if let invalid = object("miniapp-invalid") {
                guard invalid["succeeded"] as? Bool == false,
                      let diagnostics = invalid["diagnostics"] as? [[String: Any]],
                      diagnostics.contains(where: { $0["code"] as? String == "TS2322" }),
                      let root = invalid["sourceRoot"] as? String else {
                    emitFinalAnswer("MINIAPP_AUTHORING_ORIGINAL_ERROR_MISSING"); return
                }
                let source = """
                export const answer: number = 42;
                import {Application, Page, Label} from "@nativescript/core";
                Application.run({create: () => {
                  const page = new Page();
                  page.actionBar.title = "MiniApp Authoring Acceptance";
                  const label = new Label();
                  label.text = "MiniApp repair result " + answer;
                  label.accessibilityIdentifier = "miniapp-authoring-result";
                  page.content = label;
                  return page;
                }});

                """
                call("miniapp-write", "write_miniapp", ["project_path": root,
                    "files": [["path": "index.ts", "content": source]]])
            } else if let sdk = object("miniapp-sdk") {
                guard sdk["selectedEngine"] != nil, sdk["manifestSHA256"] != nil else {
                    emitFinalAnswer("MINIAPP_AUTHORING_ORIGINAL_SDK_MISSING"); return
                }
                call("miniapp-invalid", "validate_miniapp", ["engine": "nativescript", "project_path": project])
            } else if toolResult("miniapp-find") != nil {
                call("miniapp-sdk", "get_miniapp_sdk", ["engine": "nativescript"])
            } else {
                call("miniapp-find", "tool_search", ["query": "miniapp"])
            }
            return
        }
#endif
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        if let marker = currentText.range(of: "SHARE_DRAFT_[0-9A-F-]{36}", options: .regularExpression) {
            let nonce = String(currentText[marker].suffix(36))
            let verified = currentText.contains("UNSENT_PREEXISTING_" + nonce)
                && bodyString.contains("SHARED_FILE_" + nonce)
                && currentText.contains("https://example.org/hanlin-share?case=" + nonce)
            emitFinalAnswer(verified ? "SHARED_DRAFT_DELIVERED_" + nonce : "SHARED_DRAFT_CONTENT_MISSING")
            return
        }
#endif
#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
        if AgentRuntimeUIAcceptanceProvider.isSkillsEnabled,
           ProcessInfo.processInfo.environment["HANLIN_EMBEDDED_RESULT_STRICT_ACCEPTANCE"] == "1",
           currentText.contains("EMBEDDED_FLOW_ACCEPTANCE") {
            func result(_ callID: String) -> String? {
                guard let output = (messages ?? []).last(where: {
                    $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == callID
                }) else { return nil }
                if let text = output["content"] as? String { return text }
                return (output["content"] as? [[String: Any]])?
                    .compactMap { $0["text"] as? String }.joined(separator: "\n")
            }
            if let web = result("ui-web-call") {
                let valid = web.lowercased().contains("successfully") && web.lowercased().contains("render")
                emitFinalAnswer(valid ? "AGENT_SKILLS_EMBEDDED_ACCEPTANCE_COMPLETE" : "EMBEDDED_WEB_RESULT_NOT_VERIFIED")
            } else if let search = result("ui-tool-search-call") {
                guard search.contains("create_web_view") else {
                    emitFinalAnswer("EMBEDDED_TOOL_DISCOVERY_NOT_VERIFIED"); return
                }
                // The original advertised schema requires progress_summary for
                // this tool-capable model. Keep the Host's pre-consent validation.
                emitToolCall(id: "ui-web-call", name: "create_web_view",
                    arguments: #"{"code":"<h1>Acceptance Web Surface</h1><p>Embedded result rendered</p>","result_presentation":"card","progress_summary":"Render the requested web preview."}"#)
            } else if let skill = result("ui-load-skill-call") {
                let names = ((body?["tools"] as? [[String: Any]]) ?? []).compactMap {
                    ($0["function"] as? [String: Any])?["name"] as? String
                }
                guard skill.contains("loaded successfully"), names.contains("create_web_view") else {
                    emitFinalAnswer("EMBEDDED_SKILL_EXPOSURE_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui-tool-search-call", name: "tool_search", arguments: #"{"query":"web"}"#)
            } else {
                emitToolCall(id: "ui-load-skill-call", name: "load_skill", arguments: #"{"skill_id":"acceptance_skill"}"#)
            }
            return
        }
#endif
        // Only the HTTP model response is controlled. The real Host, consent,
        // OS URL delivery, App Group, MiniApps process and canonical broker run.
        if let marker = currentText.range(of: "PAIRED_(?:OPEN|CANCEL)_[0-9A-F-]{36}", options: .regularExpression) {
            let command = String(currentText[marker])
            let nonce = String(command.suffix(36))
            let cancel = command.hasPrefix("PAIRED_CANCEL_")
            let callID = "paired-original-" + nonce
            if let output = (messages ?? []).last(where: {
                $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == callID
            }) {
                let content = output["content"] as? String ?? ""
                let verified = cancel
                    ? content.contains("did not provide a successful operation receipt")
                    : content.contains("PAIRED_VALUE_" + nonce)
                if !verified {
                    let reason = Self.classifyPairedFailure(content: content)
                    let mode = cancel ? "cancel" : "open"
                    print("[AgentRuntimeUIAcceptanceProvider] paired_return_diagnostic mode=\(mode) reason=\(reason)")
                }
                emitFinalAnswer(verified
                    ? (cancel ? "PAIRED_CANCEL_RETURN_" : "PAIRED_RETURN_VERIFIED_") + nonce
                    : "PAIRED_RESULT_NOT_VERIFIED")
            } else {
                emitToolCall(id: callID, name: "open_mini_app",
                    arguments: #"{"target":"hanlin.demo.swift-parity","action":"share.value","payload":null}"#)
            }
            return
        }

        if let marker = bodyString.range(of: "PHASE2_TOOL_A2UI_[0-9A-F-]{36}", options: .regularExpression) {
            let nonce = String(bodyString[marker]).replacingOccurrences(of: "PHASE2_TOOL_A2UI_", with: "")
            let callID = "phase2-a2ui-" + nonce
            let searchID = "phase2-a2ui-search-" + nonce
            if currentText.contains("phase2-tool-submit"), currentText.contains("Grace"),
               !currentText.contains("UNSENT_TOOL_A2UI_") {
                emitFinalAnswer("PHASE2_TOOL_ACTION_VERIFIED_" + nonce)
            } else if (messages ?? []).contains(where: { $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == callID }) {
                emitFinalAnswer("PHASE2_TOOL_SURFACE_READY_" + nonce)
            } else if !(messages ?? []).contains(where: { $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == searchID }) {
                // Follow the real deferred-tool contract before calling the native
                // presenter. The fixture must not bypass canonical discovery.
                emitToolCall(id: searchID, name: "tool_search", arguments: #"{"query":"present_a2ui","limit":1}"#)
            } else {
                let frames = [
                    #"{"version":"1.0","createSurface":{"surfaceId":"tool-form","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}"#,
                    #"{"version":"1.0","updateDataModel":{"surfaceId":"tool-form","path":"/","value":{"name":"Ada"}}}"#,
                    #"{"version":"1.0","updateComponents":{"surfaceId":"tool-form","components":[{"id":"root","component":"Column","children":["name","submit"]},{"id":"name","component":"TextField","label":"Tool name","value":{"@path":"/name"}},{"id":"submit","component":"Button","child":"submitLabel","action":{"event":{"name":"phase2-tool-submit","context":{"name":{"@path":"/name"}}}}},{"id":"submitLabel","component":"Text","text":"Submit tool form"}]}}"#
                ]
                let arguments: [String: Any] = ["messages": frames, "result_presentation": "card",
                    "progress_summary": "Present the native tool form for review."]
                guard let data = try? JSONSerialization.data(withJSONObject: arguments) else {
                    client?.urlProtocol(self, didFailWithError: URLError(.cannotDecodeContentData)); return
                }
                emitToolCall(id: callID, name: "present_a2ui", arguments: String(decoding: data, as: UTF8.self))
            }
            return
        }
        if let marker = currentText.range(of: "PHASE2_REAL_PYTHON_[0-9A-F-]{36}", options: .regularExpression) {
            let nonce = String(currentText[marker]).replacingOccurrences(of: "PHASE2_REAL_PYTHON_", with: "")
            let resultMarker = "PHASE2_RESULT_" + nonce + ":3.14.6:42"
            let toolID = "phase2-python-" + nonce, loadID = "phase2-code-" + nonce
            let outputs = (messages ?? []).filter { $0["role"] as? String == "tool" }
            if let output = outputs.last(where: { $0["tool_call_id"] as? String == toolID }) {
                let text = (output["content"] as? String) ?? ""
                emitFinalAnswer(text.contains(resultMarker) ? "PHASE2_VERIFIED_" + nonce + ":3.14.6:42" : "PHASE2_EXECUTION_NOT_VERIFIED")
            } else if outputs.contains(where: { $0["tool_call_id"] as? String == loadID }) {
                let source = "import sys; print('PHASE2_RESULT_\(nonce):' + sys.version.split()[0] + ':' + str(6*7))"
                let arguments = try? JSONSerialization.data(withJSONObject: ["source": source,
                    "progress_summary": "Run the reviewed Python calculation."])
                emitToolCall(id: toolID, name: "execute_local_python_code", arguments: String(decoding: arguments ?? Data(), as: UTF8.self))
            } else { emitToolCall(id: loadID, name: "load_skill", arguments: #"{"skill_id":"code"}"#) }
            return
        }

        if let marker = currentText.range(of: "DIAGNOSTIC_CAPTURE_[0-9A-F-]{36}", options: .regularExpression) {
            emitFinalAnswer("CAPTURED_" + String(currentText[marker]))
            return
        }

        if bodyString.contains("RENDER_CODE_FENCES") {
            emitFinalAnswer("""
            Local renderer acceptance

            ```mermaid
            flowchart LR
            A["שלום🙂"] --> B["OAuth"]
            ```

            ```diff
            --- a/auth.ts
            +++ b/auth.ts
            @@ -1 +1 @@
            -old("שלום")
            +updated("שלום🙂")
            ```
            """)
            return
        }

        // Match the current user turn; cancelled and completed prompts remain in history.
        if currentText.contains("START_RUN_B") {
            emitFinalAnswer("RUN_B_COMPLETE")
            return
        }

        // 2. Delayed Run A for stop cancellation test
        if currentText.contains("START_DELAYED_RUN_A") {
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            DispatchQueue.global().async { [weak self] in
                // Keep the cancellable request alive through XCTest's real
                // accessibility/idle round trips; completion is not a fake stop.
                for _ in 0..<1200 {
                    guard let self, !self.isStopped else { return }
                    Thread.sleep(forTimeInterval: 0.1)
                }
                guard let self, !self.isStopped else { return }
                let payload: [String: Any] = [
                    "choices": [[
                        "delta": ["content": "RUN_A_LATE_GHOST"],
                        "finish_reason": "stop"
                    ]]
                ]
                if let data = try? JSONSerialization.data(withJSONObject: payload),
                   let json = String(data: data, encoding: .utf8) {
                    let sse = "data: \(json)\n\ndata: [DONE]\n\n"
                    self.client?.urlProtocol(self, didLoad: Data(sse.utf8))
                    self.client?.urlProtocolDidFinishLoading(self)
                }
            }
            return
        }

        // 3. Next turn skill loading test
        if bodyString.contains("ui-next-turn-skill") || bodyString.contains("NEXT_TURN_SKILL") {
            let isContinuation = bodyString.contains("\"role\":\"tool\"") || bodyString.contains("\"role\": \"tool\"")
            if isContinuation {
                if bodyString.contains("NEXT_TURN_SKILL_MARKER") {
                    emitFinalAnswer("NEXT_TURN_SKILL_MARKER: Skill loaded successfully!")
                } else {
                    emitFinalAnswer("NEXT_TURN_SKILL_LOAD_FAILED")
                }
            } else {
                emitToolCall(id: "ui-next-turn-load", name: "load_skill", arguments: #"{"skill_id":"ui-next-turn-skill"}"#)
            }
            return
        }

        if bodyString.contains("PROMPT_CHAT_PRESENTATION") {
            emitFinalAnswer("alpha beta gamma\n\nשלום 👋🏽 **bold** and \\(E=mc^2\\).\n\n[Example](https://example.com)\n\nCHAT_PRESENTATION_READY")
            return
        }

        if currentText.contains("PROMPT_ACTIVITY_LIFECYCLE") {
            emitActivityLifecycleStream()
            return
        }

        // 4. UI-04 Collapsed progress and inspector without raw CoT (must precede 6*7 check)
        if bodyString.contains("PROMPT_UI04_REASONING_INSPECTOR") {
            if bodyString.contains("ui04-progress-1") {
                emitFinalAnswer("Calculation verified: 42. UI04_REASONING_COMPLETE")
            } else {
                let payload: [String: Any] = [
                    "choices": [[
                        "delta": [
                            "reasoning_content": "<think>Step 1: Let me think privately about internal CoT</think>\nVerifying arithmetic expression 6 * 7",
                            "tool_calls": [[
                                "index": 0,
                                "id": "ui04-progress-1",
                                "type": "function",
                                "function": [
                                    "name": "execute_local_python_code",
                                    "arguments": #"{"source":"print(6 * 7)","progress_summary":"<think>Let me think</think>"}"#
                                ]
                            ]]
                        ],
                        "finish_reason": "tool_calls"
                    ]]
                ]
                emitPayload(payload)
            }
            return
        }

        // The controlled model must verify a fresh original tool result. Merely
        // finding "42" in loaded Skill instructions never proves Python ran.
        if currentText.contains("6*7") || currentText.contains("6 * 7") {
            if let output = toolResult("ui-python-call") {
                emitFinalAnswer(output.contains("HANLIN_LOCAL_PYTHON_RESULT:42")
                    ? "42 / LOCAL_PYTHON_COMPLETE" : "LOCAL_PYTHON_EXECUTION_NOT_VERIFIED")
            } else if let loaded = toolResult("ui-load-code-call") {
                guard loaded.contains("loaded successfully") else {
                    emitFinalAnswer("LOCAL_PYTHON_SKILL_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui-python-call", name: "execute_local_python_code",
                    arguments: #"{"source":"print('HANLIN_LOCAL_PYTHON_RESULT:' + str(6 * 7))","progress_summary":"Calculate the requested result using local Python."}"#)
            } else {
                emitToolCall(id: "ui-load-code-call", name: "load_skill", arguments: #"{"skill_id":"code"}"#)
            }
            return
        }

        if currentText == "Run the local Python acceptance tool and report the result." {
            if let output = toolResult("ui-python-recovery-call") {
                emitFinalAnswer(output.contains("ui-tool-ok")
                    ? "AGENT_UI_ACCEPTANCE_COMPLETE" : "LOCAL_PYTHON_RECOVERY_NOT_VERIFIED")
            } else if toolResult("ui-python-invalid-call") != nil {
                emitToolCall(id: "ui-python-recovery-call", name: "execute_local_python_code",
                    arguments: #"{"source":"print('ui-' + 'tool-ok')","progress_summary":"Run the corrected local Python request."}"#)
            } else if let loaded = toolResult("ui-load-code-call") {
                guard loaded.contains("loaded successfully") else {
                    emitFinalAnswer("LOCAL_PYTHON_SKILL_NOT_VERIFIED"); return
                }
                // Deliberately invalid extra argument; the valid recovery keeps
                // the same advertised progress schema and original tool.
                emitToolCall(id: "ui-python-invalid-call", name: "execute_local_python_code",
                    arguments: #"{"source":"print('should-not-run')","unexpected":true,"progress_summary":"Validate the requested Python arguments."}"#)
            } else {
                emitToolCall(id: "ui-load-code-call", name: "load_skill", arguments: #"{"skill_id":"code"}"#)
            }
            return
        }

        // 6. UI-02 Classic user and assistant bubbles with direct action buttons
        if bodyString.contains("PROMPT_UI02_CLASSIC_BUBBLES") {
            emitFinalAnswer("### Classic Bubble Heading\nHere is **bold** markdown and inline math $E=mc^2$. UI02_CLASSIC_COMPLETE")
            return
        }

        if bodyString.contains("PROMPT_FIRST_TURN_HOME") {
            emitFinalAnswer("FIRST_TURN_HOME_COMPLETE")
            return
        }

        if bodyString.contains("PROMPT_OBSERVE_ACCEPTANCE") {
            emitFinalAnswer("OBSERVE_TURN_COMPLETE")
            return
        }

        if AgentRuntimeUIAcceptanceProvider.isWebSearchPresentationEnabled,
           currentText.contains("PROMPT_WEB_SEARCH_IDENTITY") {
            let sourceMarker = "SEARCH_IDENTITY_SOURCE_VERIFIED"
            let sourceURL = "https://agent.acceptance/wiki/hanlin"
            if let result = toolResult("search-identity-two") {
                guard result.contains(sourceMarker), result.contains(sourceURL) else {
                    emitFinalAnswer("SEARCH_IDENTITY_SECOND_CALL_FAILED"); return
                }
                emitFinalAnswer("""
                מקורות מאומתים:

                1. **YIVO Encyclopedia** — “The Mir yeshiva was founded in 1815 by a wealthy householder, Shemu’el Tiktinski” [source](https://agent.acceptance/wiki/hanlin)

                סיכום מאומת בעברית. SEARCH_IDENTITY_COMPLETE
                """)
            } else if let result = toolResult("search-identity-one") {
                guard result.contains(sourceMarker), result.contains(sourceURL) else {
                    emitFinalAnswer("SEARCH_IDENTITY_FIRST_CALL_FAILED"); return
                }
                emitToolCall(id: "search-identity-two", name: "search_online",
                    arguments: #"{"query":"Mir Yeshiva founded 1815","progress_summary":"Search the web for the requested founding sources."}"#)
            } else {
                emitToolCall(id: "search-identity-one", name: "search_online",
                    arguments: #"{"query":"Mir Yeshiva founded 1815","progress_summary":"Search the web for the requested founding sources."}"#)
            }
            return
        }

        // 7. UI-03 Search message and deduplicated citations
        if bodyString.contains("PROMPT_UI03_SEARCH_CITATIONS") {
            let hebrew = bodyString.contains("PROMPT_UI03_SEARCH_CITATIONS_HE")
            if bodyString.contains("ui03-read-2") {
                emitFinalAnswer(hebrew
                    ? """
                    מקורות מאומתים — המקורות משולבים בתוך ההודעה:

                    1. **YIVO Encyclopedia** — “The Mir yeshiva was founded in 1815 by a wealthy householder, Shemu’el Tiktinski” [source](https://agent.acceptance/wiki/hanlin#section)

                    סיכום מאומת: תשובה בעברית. UI03_SEARCH_COMPLETE
                    """
                    : "According to the Hanlin reference, classic search rows and citations are restored. [source](https://agent.acceptance/wiki/hanlin#section) UI03_SEARCH_COMPLETE")
            } else if bodyString.contains("ui03-read-1") {
                emitToolCall(
                    id: "ui03-read-2",
                    name: "read_web_page",
                    arguments: #"{"url":"https://agent.acceptance/wiki/hanlin#section","progress_summary":"Read the referenced section."}"#
                )
            } else if let output = toolResult("ui03-python-consent") {
                guard output.contains("UI03_LOCAL_RESULT_42") else {
                    emitFinalAnswer("UI03_LOCAL_PYTHON_NOT_VERIFIED"); return
                }
                emitToolCall(
                    id: "ui03-read-1",
                    name: "read_web_page",
                    arguments: #"{"url":"https://agent.acceptance/wiki/hanlin","progress_summary":"Read the requested reference page."}"#
                )
            } else if let loaded = toolResult("ui03-load-code") {
                guard loaded.contains("loaded successfully") else {
                    emitFinalAnswer("UI03_CODE_SKILL_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui03-python-consent", name: "execute_local_python_code",
                    arguments: #"{"source":"print('UI03_LOCAL_RESULT_' + str(6 * 7))","progress_summary":"Verify the requested local calculation before reading the sources."}"#)
            } else {
                emitToolCall(id: "ui03-load-code", name: "load_skill", arguments: #"{"skill_id":"code"}"#)
            }
            return
        }

        // UI-05 follows the real Skill/discovery/schema contracts, and only
        // reports completion after both original execution results arrive.
        if currentText.contains("PROMPT_UI05_RICH_CONTENT") {
            if let html = toolResult("ui05-html-1") {
                let verified = html.lowercased().contains("successfully") && html.lowercased().contains("render")
                    && toolResult("ui05-code-1")?.contains("Code output: 42") == true
                emitFinalAnswer(verified ? "Rich content and attachments verified. UI05_RICH_COMPLETE"
                    : "UI05_RENDER_RESULT_NOT_VERIFIED")
            } else if let discovery = toolResult("ui05-web-discovery") {
                guard discovery.contains("create_web_view") else {
                    emitFinalAnswer("UI05_WEB_DISCOVERY_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui05-html-1", name: "create_web_view",
                    arguments: #"{"code":"<h1>UI05 Interactive Card</h1><p>Rendered HTML surface</p>","result_presentation":"card","progress_summary":"Render the requested interactive HTML card."}"#)
            } else if let code = toolResult("ui05-code-1") {
                guard code.contains("Code output: 42") else {
                    emitFinalAnswer("UI05_PYTHON_RESULT_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui05-web-discovery", name: "tool_search",
                    arguments: #"{"query":"create_web_view","limit":1}"#)
            } else if let loaded = toolResult("ui05-load-code") {
                guard loaded.contains("loaded successfully") else {
                    emitFinalAnswer("UI05_SKILL_NOT_VERIFIED"); return
                }
                emitToolCall(id: "ui05-code-1", name: "execute_local_python_code",
                    arguments: #"{"source":"print('Code output: ' + str(6 * 7))","result_presentation":"card","progress_summary":"Run local Python and present its code result."}"#)
            } else {
                emitToolCall(id: "ui05-load-code", name: "load_skill", arguments: #"{"skill_id":"code"}"#)
            }
            return
        }

        // 9. UI-07 Fail once then succeed on retry (status 400 avoids SwiftAISDK internal retry)
        if bodyString.contains("PROMPT_UI07_FAIL_ONCE") {
            Self.lock.lock()
            let currentFailCount = Self.ui07FailCount
            Self.ui07FailCount += 1
            Self.lock.unlock()
            if currentFailCount == 0 {
                let errorJSON = Data(#"{"error":{"message":"Simulated transient upstream failure","type":"invalid_request_error"}}"#.utf8)
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 400,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: errorJSON)
                client?.urlProtocolDidFinishLoading(self)
            } else {
                emitFinalAnswer("UI07_RETRY_RECOVERY_COMPLETE")
            }
            return
        }

        // 10. UI-08 Conversational MCP lifecycle Turn 1 & Turn 2
        if currentText == "PROMPT_UI08_MCP_TURN_1" || currentText == "PROMPT_UI08_MCP_TURN_2" {
            let first = currentText == "PROMPT_UI08_MCP_TURN_1"
            let turn = first ? "1" : "2"
            let callID = "ui08-mcp-call-" + turn
            let alias = "mcp__hanlin_echo_mcp__echo_ping"
            let expected = "ECHO_PONG_OK:turn" + turn
            let tools = body?["tools"] as? [[String: Any]] ?? []
            let advertised = Set(tools.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
            func discover(_ name: String) {
                let id = "ui08-find-" + name + "-" + turn
                guard toolResult(id) == nil else {
                    emitFinalAnswer("UI08_TOOL_NOT_ADVERTISED_" + name)
                    return
                }
                emitToolCall(id: id, name: "tool_search", arguments: #"{"query":"\#(name)","limit":1}"#)
            }

            // A call ID also appears on failed calls. Only the matching worker
            // result can complete a turn, including the second turn without reinstall.
            if let result = toolResult(callID) {
                guard let match = result.range(of: expected) else {
                    emitFinalAnswer("UI08_WORKER_RESULT_NOT_VERIFIED")
                    return
                }
                emitFinalAnswer("UI08_MCP_TURN_" + turn + "_COMPLETE: " + String(result[match]))
            } else if first && toolResult("ui08-mcp-install") == nil {
                guard advertised.contains("manage_mcp_servers") else { discover("manage_mcp_servers"); return }
                guard let storeID = AgentRuntimeUIAcceptanceProvider.phase2StoreID,
                      let archive = try? AgentRuntimeUIAcceptanceProvider.sampleMCPArchiveURL(storeID: storeID),
                      let data = try? JSONSerialization.data(withJSONObject: [
                        "action": "install", "package_spec": archive.path, "entry_point": "server.mjs",
                        "progress_summary": "Install the local acceptance echo server."
                      ]) else {
                    emitFinalAnswer("UI08_PACKAGE_NOT_PREPARED")
                    return
                }
                emitToolCall(id: "ui08-mcp-install", name: "manage_mcp_servers",
                             arguments: String(decoding: data, as: UTF8.self))
            } else {
                if first {
                    guard let install = toolResult("ui08-mcp-install"),
                          install.contains("server_installed: true"),
                          install.contains("selected_for_current_chat: true"),
                          install.contains("worker_running: true"), install.contains(alias) else {
                        emitFinalAnswer("UI08_INSTALL_NOT_VERIFIED")
                        return
                    }
                }
                guard advertised.contains(alias) else { discover(alias); return }
                emitToolCall(id: callID, name: alias,
                             arguments: #"{"message":"turn\#(turn)","progress_summary":"Echo the acceptance message."}"#)
            }
            return
        }

        Self.lock.lock()
        let index = Self.responseIndex
        Self.responseIndex += 1
        Self.lock.unlock()

        let payload: [String: Any]
        if AgentRuntimeUIAcceptanceProvider.isSkillsEnabled {
            if index == 0 {
                let arguments = #"{"skill_id":"acceptance_skill"}"#
                payload = [
                    "choices": [[
                        "delta": [
                            "tool_calls": [[
                                "index": 0,
                                "id": "ui-load-skill-call",
                                "type": "function",
                                "function": [
                                    "name": "load_skill",
                                    "arguments": arguments
                                ]
                            ]]
                        ],
                        "finish_reason": "tool_calls"
                    ]]
                ]
            } else if index == 1 {
                let arguments = #"{"query":"web"}"#
                payload = [
                    "choices": [[
                        "delta": [
                            "tool_calls": [[
                                "index": 0,
                                "id": "ui-tool-search-call",
                                "type": "function",
                                "function": [
                                    "name": "tool_search",
                                    "arguments": arguments
                                ]
                            ]]
                        ],
                        "finish_reason": "tool_calls"
                    ]]
                ]
            } else if index == 2 {
                let arguments = #"{"code":"<h1>Acceptance Web Surface</h1><p>Embedded result rendered</p>","result_presentation":"card","progress_summary":"Render the requested web preview."}"#
                payload = [
                    "choices": [[
                        "delta": [
                            "tool_calls": [[
                                "index": 0,
                                "id": "ui-web-call",
                                "type": "function",
                                "function": [
                                    "name": "create_web_view",
                                    "arguments": arguments
                                ]
                            ]]
                        ],
                        "finish_reason": "tool_calls"
                    ]]
                ]
            } else {
                payload = [
                    "choices": [[
                        "delta": ["content": "AGENT_SKILLS_EMBEDDED_ACCEPTANCE_COMPLETE"],
                        "finish_reason": "stop"
                    ]]
                ]
            }
        } else if index == 0 {
            let arguments = #"{"source":"print('should-not-run')","unexpected":true}"#
            payload = [
                "choices": [[
                    "delta": [
                        "tool_calls": [[
                            "index": 0,
                            "id": "ui-python-invalid-call",
                            "type": "function",
                            "function": [
                                "name": "execute_local_python_code",
                                "arguments": arguments
                            ]
                        ]]
                    ],
                    "finish_reason": "tool_calls"
                ]]
            ]
        } else if index == 1 {
            let arguments = #"{"source":"print('ui-tool-ok')","progress_summary":"Run the corrected local Python request."}"#
            payload = [
                "choices": [[
                    "delta": [
                        "tool_calls": [[
                            "index": 0,
                            "id": "ui-python-recovery-call",
                            "type": "function",
                            "function": [
                                "name": "execute_local_python_code",
                                "arguments": arguments
                            ]
                        ]]
                    ],
                    "finish_reason": "tool_calls"
                ]]
            ]
        } else {
            payload = [
                "choices": [[
                    "delta": ["content": "AGENT_UI_ACCEPTANCE_COMPLETE"],
                    "finish_reason": "stop"
                ]]
            ]
        }

        emitPayload(payload)
    }

    override func stopLoading() {
        cancellationLock.lock()
        stopped = true
        let task = activityLifecycleTask
        activityLifecycleTask = nil
        cancellationLock.unlock()
        task?.cancel()
    }

    private func installActivityLifecycleTask(_ task: Task<Void, Never>) {
        cancellationLock.lock()
        let shouldCancel = stopped
        if !shouldCancel { activityLifecycleTask = task }
        cancellationLock.unlock()
        // stopLoading may have run before the new task could be installed.
        // Cancellation stays outside the lock to avoid reentrant deadlocks.
        if shouldCancel { task.cancel() }
    }

    /// Controlled provider traffic through the original chat projection. This
    /// fixture supplies no tool effect and installs no replacement activity view.
    private func emitActivityLifecycleStream() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let task = Task { @Sendable [weak self] in
            guard let self else { return }
            func emit(_ delta: [String: Any], final: Bool = false) {
                guard !self.isStopped else { return }
                var choice: [String: Any] = ["delta": delta]
                if final { choice["finish_reason"] = "stop" }
                else { choice["finish_reason"] = NSNull() }
                let payload: [String: Any] = ["choices": [choice]]
                guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
                let suffix = final ? "data: [DONE]\n\n" : ""
                self.client?.urlProtocol(self, didLoad:
                    Data(("data: " + String(decoding: data, as: UTF8.self) + "\n\n" + suffix).utf8))
                if final { self.client?.urlProtocolDidFinishLoading(self) }
            }
            #if targetEnvironment(simulator)
            // The UI test owns this unique channel and advances it only after
            // asserting the preceding real UI state. No product state is changed.
            let checkpointToken: Int32?
            if let nonce = ProcessInfo.processInfo.environment["HANLIN_ACTIVITY_FIXTURE_CHECKPOINT"] {
                guard let identifier = UUID(uuidString: nonce) else {
                    self.client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                    return
                }
                var token: Int32 = 0
                let name = "com.itorah.hanlin.ui-acceptance.activity." + identifier.uuidString
                guard notify_register_check(name, &token) == UInt32(NOTIFY_STATUS_OK) else {
                    self.client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
                    return
                }
                checkpointToken = token
            } else {
                checkpointToken = nil
            }
            defer {
                if let checkpointToken { notify_cancel(checkpointToken) }
            }
            let clock = ContinuousClock()
            let checkpointDeadline = clock.now.advanced(by: .seconds(420))
            #endif
            func waitForCheckpoint(_ phase: UInt64) async throws {
                #if targetEnvironment(simulator)
                if let checkpointToken {
                    while true {
                        try Task.checkCancellation()
                        guard !self.isStopped else { throw CancellationError() }
                        var acknowledged: UInt64 = 0
                        guard notify_get_state(checkpointToken, &acknowledged) == UInt32(NOTIFY_STATUS_OK) else {
                            throw URLError(.cannotParseResponse)
                        }
                        if acknowledged >= phase { return }
                        guard clock.now < checkpointDeadline else { throw URLError(.timedOut) }
                        try await Task.sleep(for: .milliseconds(100))
                    }
                }
                #endif
                try await Task.sleep(for: .seconds(10))
            }
            let first = "ACTIVITY_FIRST_CHECKPOINT. "
                + String(repeating: "Checking the requested calendar dates and comparing the available appointments. ", count: 3)
            emit(["reasoning_content": first])
            do {
                try await waitForCheckpoint(1)
                emit(["content": "ACTIVITY_INTERIM_CHECKPOINT"])
                try await waitForCheckpoint(2)
                emit(["reasoning_content": "ACTIVITY_SECOND_CHECKPOINT. I need to check the remaining appointment details."])
                try await waitForCheckpoint(3)
                emit(["content": "ACTIVITY_FINAL_COMPLETE"], final: true)
            } catch {
                #if targetEnvironment(simulator)
                // The same opt-in checkpoint channel records actual cancellation,
                // not a test acknowledgment or a general task-join guarantee.
                if error is CancellationError, self.isStopped, let checkpointToken {
                    _ = notify_set_state(checkpointToken, UInt64.max)
                }
                #endif
                guard !self.isStopped, !(error is CancellationError) else { return }
                self.client?.urlProtocol(self, didFailWithError: error)
            }
        }
        installActivityLifecycleTask(task)
    }

    private func emitToolCall(id: String, name: String, arguments: String) {
        let payload: [String: Any] = [
            "choices": [[
                "delta": [
                    "tool_calls": [[
                        "index": 0,
                        "id": id,
                        "type": "function",
                        "function": [
                            "name": name,
                            "arguments": arguments
                        ]
                    ]]
                ],
                "finish_reason": "tool_calls"
            ]]
        ]
        emitPayload(payload)
    }

    private func emitFinalAnswer(_ text: String) {
        let payload: [String: Any] = [
            "choices": [[
                "delta": ["content": text],
                "finish_reason": "stop"
            ]]
        ]
        emitPayload(payload)
    }

    private func emitPayload(_ payload: [String: Any]) {
        guard let encoded = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else { return }
        let body = Data("data: \(String(decoding: encoded, as: UTF8.self))\n\ndata: [DONE]\n\n".utf8)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream", "x-request-id": "ui-acceptance"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func handlePistonExecute() {
        let body = Data(#"{"run":{"stdout":"Code output: 42\n","stderr":""}}"#.utf8)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func isWebSearchPresentationIcon(_ request: URLRequest) -> Bool {
        guard AgentRuntimeUIAcceptanceProvider.isWebSearchPresentationEnabled,
              request.httpMethod == "GET", let url = request.url?.absoluteString else { return false }
        // The activity renderer derives this exact favicon URL for our synthetic
        // source. No other Google URL or real website request is intercepted.
        return url == "https://agent.acceptance/acceptance-icons/search-source.png"
            || url == "https://www.google.com/s2/favicons?domain=agent.acceptance&sz=64"
    }

    private func handleWebSearchPresentationRequest() -> Bool {
        guard AgentRuntimeUIAcceptanceProvider.isWebSearchPresentationEnabled else { return false }
        if Self.isWebSearchPresentationIcon(request) {
            // A real 16x16 PNG travels through the original URLSession decoder
            // and HanlinSourceIcon. Magenta/mint pixels identify it in native captures.
            guard let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAJUlEQVR4nGO4q7sKjrQvNcERLnGGQaiBGEXI4oNRwyAM1pEYDwAhzZmQNtNd2AAAAABJRU5ErkJggg==") else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotDecodeContentData))
                return true
            }
            emitWebSearchPresentationResponse(png, contentType: "image/png")
            return true
        }
        guard request.url?.absoluteString == "https://agent.acceptance/search" else { return false }
        let body = (try? JSONSerialization.jsonObject(with: Self.extractBodyData(from: request))) as? [String: Any]
        guard request.httpMethod == "POST", body?["query"] as? String == "Mir Yeshiva founded 1815" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return true
        }
        // Both real calls receive identical provider results. Identity must come
        // from their canonical call IDs, never from query/result inequality.
        let response = Data(#"{"results":[{"title":"Hanlin Search Fixture Source","url":"https://agent.acceptance/wiki/hanlin","summary":"SEARCH_IDENTITY_SOURCE_VERIFIED: a deterministic returned result for the original web search pipeline.","favicon":"https://agent.acceptance/acceptance-icons/search-source.png"}]}"#.utf8)
        emitWebSearchPresentationResponse(response, contentType: "application/json")
        return true
    }

    private func emitWebSearchPresentationResponse(_ data: Data, contentType: String) {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": contentType]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func handleWikiPage() {
        let html = """
        <!doctype html>
        <html>
        <head><title>Hanlin Reference Source</title></head>
        <body>
        <article>Hanlin is an iOS and iPadOS native AI client supporting classic chat bubbles, web search citations, and MCP tools. Detailed citation paragraph for extraction with more than one hundred characters of content so SwiftSoup extracts the article tag cleanly.</article>
        </body>
        </html>
        """
        let body = Data(html.utf8)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/html; charset=utf-8"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func handleSkillsDownload() {
        let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("url-skill-\(UUID().uuidString).zip")
        if let archive = try? Archive(url: tempZip, accessMode: .create) {
            let skillMD = """
            ---
            name: ui-url-skill
            description: Deterministic skill downloaded from URL.
            ---

            # URL Skill Instructions
            Loaded from URL.
            """
            let skillMDData = Data(skillMD.utf8)
            try? archive.addEntry(with: "SKILL.md", type: .file, uncompressedSize: UInt32(skillMDData.count), provider: { position, size in
                skillMDData.subdata(in: position..<(position + size))
            })
            let refData = Data("URL Guide Content\n".utf8)
            try? archive.addEntry(with: "references/url-guide.md", type: .file, uncompressedSize: UInt32(refData.count), provider: { position, size in
                refData.subdata(in: position..<(position + size))
            })
        }
        let zipData = (try? Data(contentsOf: tempZip)) ?? Data()
        try? FileManager.default.removeItem(at: tempZip)

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "application/zip",
                "Content-Length": "\(zipData.count)"
            ]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: zipData)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func classifyPairedFailure(content: String) -> String {
        if content.isEmpty { return "empty_tool_output" }
        if content.contains("outcome is uncertain") { return "uncertain_outcome" }
        if content.contains("was not dispatched") { return "not_dispatched" }
        if content.contains("did not provide a successful operation receipt") { return "missing_operation_receipt" }
        if content.contains("PAIRED_VALUE_") { return "mismatched_value_nonce" }
        return "unexpected_tool_output"
    }

    private static func extractBodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}
