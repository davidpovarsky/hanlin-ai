import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers
import PhotosUI
import ZIPFoundation
import HanlinChatPresentation
import HanlinPresentationKit
import HanlinChatUI
import HanlinPlatformContracts
import HanlinAgentActivityCore
import HanlinAgentActivityUI
import HanlinRichUI
import SwiftStreamingMarkdown
import HanlinA2UI

enum LabShimmerStyle: String, CaseIterable, Sendable {
    case neutral, host, custom
}

struct LabMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    var text: String
    var quotes: [HanlinMessageQuote] = []
    var selections: [LabPluginSelection] = []
    var selectedConfigurations: [HanlinCapabilityAttachment] = []
    var inferenceSettings: LabInferenceSnapshot? = nil
    var imageAttachments: [LabImageAttachment] = []
    var fileAttachments: [LabFileAttachment] = []
    var responseStartedAt: Date? = nil
    var isThinking = false
    var showsResponsePhotos = false
    var photoReplay = 0
    var photoPresentation = HanlinPhotoCarouselPresentation()
    var responseNotice: String? = nil
    var usesEditorialStyle = false
    var agentRun: AgentRun? = nil
    var activityState: MessageOpenUIStateStore? = nil
    var a2uiSession: HanlinA2UISession? = nil
    let messageCopyFeedback = HanlinMessageCopyFeedback()
    @MainActor var isCopied: Bool { messageCopyFeedback.isCopied }
    @MainActor var copyFeedback: Bool { messageCopyFeedback.feedbackPulse }
}

enum LabQuoteDestination: Equatable {
    case message
    case part(String)
    case selectionSheet

    init?(_ quote: HanlinMessageQuote, conversationID: UUID, messageID: UUID) {
        guard quote.conversationID == conversationID, quote.messageID == messageID else { return nil }
        guard quote.sourceBlockID != nil, quote.hasExactRenderedRange else {
            self = .message
            return
        }
        if let partID = quote.sourcePartID {
            self = .part(partID)
        } else {
            self = .selectionSheet
        }
    }
}

struct LabQuoteNavigation: Identifiable {
    let id = UUID()
    let quote: HanlinMessageQuote
}

/// Deliberately offline, deterministic fixture. All visible chat chrome is
/// the original Hanlin SDK; this host only owns transcript, draft and replies.
@MainActor @Observable
final class LabSession {
    let draft = HanlinComposerDraft()
    var quoteNavigation: LabQuoteNavigation?
    let plugins = LabPluginStore()
    static let photoLimit = 10
    var images: [LabImageAttachment] = []
    var files: [LabFileAttachment] = []
    private(set) var draftGeneration = UUID()
    var activeCount: Int { images.count + files.count + plugins.selected.count + plugins.modeCount }

    func removeImage(_ id: UUID) { images.removeAll { $0.id == id } }
    func removeFile(_ id: UUID) {
        if let file = files.first(where: { $0.id == id }) { file.retire() }
        files.removeAll { $0.id == id }
    }
    func clearMedia(retireFiles: Bool = true) {
        draftGeneration = UUID()
        images.removeAll()
        if retireFiles { files.forEach { $0.retire() } }
        files.removeAll()
    }
    var canSendDraft: Bool {
        !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !images.isEmpty || !files.isEmpty || !draft.quotes.isEmpty
    }

    func retireTranscriptAttachments() {
        for message in messages { message.fileAttachments.forEach { $0.retire() } }
    }

    func addImage(_ image: UIImage) {
        guard images.count < Self.photoLimit else { return }
        images.append(.init(image: image))
    }

    #if targetEnvironment(simulator)
    func loadScrollStabilityFixture() {
        guard ProcessInfo.processInfo.arguments.contains("-LabScrollStabilityFixture"),
              messages.count == 1 else { return }
        messages = [LabMessage(isUser: false, text: "Scroll stability history start")]
        for index in 0..<6 {
            messages.append(.init(isUser: true, text: "Earlier message \(index)"))
            messages.append(.init(isUser: false, text: String(repeating: "Earlier retained transcript content. ", count: 36)))
        }
        var rich = LabMessage(isUser: false, text: "Scroll retention anchor\n\n" + ResponseFixture.code.text)
        rich.showsResponsePhotos = true
        rich.photoReplay = 1
        // A historical photo is already revealed before the first mount.
        _ = rich.photoPresentation.begin(revealID: 1, firstID: "city", animated: false)
        messages.append(rich)
        for index in 0..<6 {
            messages.append(.init(isUser: true, text: "Later message \(index)"))
            messages.append(.init(isUser: false, text: String(repeating: "Later transcript content remains scrollable. ", count: 42)))
        }
    }

    func loadDrawerFixture() {
        let args = ProcessInfo.processInfo.arguments
        if let arg = args.first(where: { $0.hasPrefix("-LabSendPolishFixture=") }) {
            guard draft.text.isEmpty, plugins.selected.isEmpty else { return }
            let kind = arg.split(separator: "=").last ?? ""
            draft.text = kind == "short" ? "מדוע?" : kind == "english" ? "Why?" :
                "שלום, זו הודעה ארוכה עם כמה שורות כדי לבדוק את היציבות של הטקסט בזמן השליחה, בלי שינוי של הפריסה או קפיצה של השורות ברגע שבו הבועה מגיעה ליעד שלה. כל הטקסט צריך להישאר קריא."
            for id in ["sentinel", "asana"] {
                if let plugin = plugins.catalog.first(where: { $0.id == id }) { _ = plugins.toggle(plugin) }
            }
            return
        }
        let gridFixture = args.contains("-LabSentNinePhotosFixture") || args.contains("-LabSentFivePhotosFixture")
        let sentFixture = args.contains("-LabSentMediaFixture") || args.contains("-LabSentSinglePhotoFixture") || gridFixture
        let fileOnly = args.contains("-LabDrawerFileOnlyFixture") || args.contains("-LabDrawerIPAFixture")
        guard args.contains("-LabDrawerFixture") || fileOnly || sentFixture,
              images.isEmpty, files.isEmpty, plugins.selected.isEmpty else { return }
        let colors: [UIColor]
        if fileOnly { colors = [] }
        else if gridFixture {
            let count = args.contains("-LabSentFivePhotosFixture") ? 5 : 9
            colors = (0..<count).map { UIColor(hue: CGFloat($0) / 9, saturation: 0.65, brightness: 0.75, alpha: 1) }
        } else { colors = args.contains("-LabSentSinglePhotoFixture") ? [.systemTeal] : [.systemTeal, .systemIndigo] }
        for (index, color) in colors.enumerated() {
            let size = sentFixture ? (index == 0 ? CGSize(width: 240, height: 400) : CGSize(width: 400, height: 200)) : CGSize(width: 280, height: 220)
            let rendered = UIGraphicsImageRenderer(size: size).image { context in
                color.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor.white.withAlphaComponent(0.7).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 175, y: 20, width: 58, height: 58))
                UIColor.black.withAlphaComponent(0.17).setFill()
                context.fill(CGRect(x: 0, y: 128, width: 280, height: 92))
                let text = "Sample " + String(index + 1)
                text.draw(at: CGPoint(x: 22, y: 156), withAttributes: [.font: UIFont.systemFont(ofSize: 25, weight: .semibold), .foregroundColor: UIColor.white])
            }
            addImage(rendered)
        }
        if args.contains("-LabSentSinglePhotoFixture") || gridFixture { return }
        let id = UUID()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("Report.pdf")
            let bounds = CGRect(x: 0, y: 0, width: 400, height: 540)
            let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
                context.beginPage()
                "Hanlin • local preview".draw(at: CGPoint(x: 32, y: 32), withAttributes: [.font: UIFont.systemFont(ofSize: 22, weight: .semibold)])
            }
            try data.write(to: url)
            files.append(.init(id: id, url: url, name: "Report.pdf", directory: folder))
        } catch { try? FileManager.default.removeItem(at: folder) }
        if !fileOnly {
            let jsID = UUID()
            let jsFolder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(jsID.uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: jsFolder, withIntermediateDirectories: true)
                let jsURL = jsFolder.appendingPathComponent("Script.js")
                try Data("const greeting = 'Hanlin';".utf8).write(to: jsURL)
                files.append(.init(id: jsID, url: jsURL, name: "Script.js", directory: jsFolder))
            } catch { try? FileManager.default.removeItem(at: jsFolder) }
        }
        if args.contains("-LabSentMediaFixture"), let image = images.first?.image,
           let data = image.jpegData(compressionQuality: 0.9) {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let source = folder.appendingPathComponent("ImportedPhoto.jpg")
                try data.write(to: source)
                files.append(try LabFileAttachment.localCopy(source))
            } catch {}
            try? FileManager.default.removeItem(at: folder)
        }
        if args.contains("-LabDrawerIPAFixture") {
            let id = UUID()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appendingPathComponent("AppIconTest.ipa")
                let info: [String: Any] = [
                    "CFBundleIdentifier": "test.hanlin.icon",
                    "CFBundleIcons": ["CFBundlePrimaryIcon": ["CFBundleIconFiles": ["ExactIcon"]]]
                ]
                let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
                let icon = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { c in
                    UIColor.systemPurple.setFill()
                    c.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
                    UIColor.white.setFill()
                    c.cgContext.fillEllipse(in: CGRect(x: 20, y: 20, width: 80, height: 80))
                }
                guard let png = icon.pngData() else { throw CocoaError(.fileWriteUnknown) }
                let archive = try Archive(url: url, accessMode: .create)
                for (path, data) in [("Payload/Fixture.app/Info.plist", plist), ("Payload/Fixture.app/ExactIcon@2x.png", png)] {
                    try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) { position, size in
                        let offset = Int(position)
                        return data.subdata(in: offset..<min(offset + size, data.count))
                    }
                }
                files.append(.init(id: id, url: url, name: url.lastPathComponent, directory: folder))
            } catch { try? FileManager.default.removeItem(at: folder) }
        }
        if args.contains("-LabDrawerIPAFixture") {
            // This reproduces the actual lab IPA's missing-icon metadata.
            let id = UUID()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLabAttachments", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appendingPathComponent("IconlessBuild.ipa")
                let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "test.hanlin.iconless"], format: .binary, options: 0)
                let archive = try Archive(url: url, accessMode: .create)
                try archive.addEntry(with: "Payload/Fixture.app/Info.plist", type: .file, uncompressedSize: Int64(info.count), compressionMethod: .deflate) { position, size in
                    let offset = Int(position)
                    return info.subdata(in: offset..<min(offset + size, info.count))
                }
                files.append(.init(id: id, url: url, name: url.lastPathComponent, directory: folder))
            } catch { try? FileManager.default.removeItem(at: folder) }
        }
        if fileOnly || sentFixture { return }
        if let plugin = plugins.catalog.first(where: { $0.id == "sentinel" }),
           let skill = plugin.components.first(where: { $0.id == "cleanup" }) {
            _ = plugins.toggle(plugin, skill)
        }
        plugins.searchEnabled = true
        plugins.thinkingEnabled = true
        plugins.creationEnabled = true
        plugins.temperature = 0.9
    }
    #endif
    var messages: [LabMessage] = [
        .init(isUser: false, text: "שלום! איך אפשר לעזור?")
    ]
    var isStreaming = false
    var responseMotion = HanlinResponseMotion(
        thinking: HanlinThinkingAnimation(rawValue: UserDefaults.standard.string(forKey: "lab.responseMotion.thinking") ?? "") ?? .original,
        streaming: HanlinStreamingAnimation(rawValue: UserDefaults.standard.string(forKey: "lab.responseMotion.streaming") ?? "") ?? .original
    ) {
        didSet {
            UserDefaults.standard.set(responseMotion.thinking.rawValue, forKey: "lab.responseMotion.thinking")
            UserDefaults.standard.set(responseMotion.streaming.rawValue, forKey: "lab.responseMotion.streaming")
        }
    }
    private var streamTask: Task<Void, Never>?
    private var generation = UUID()
    private var activeResponseID: UUID?
    private(set) var pendingSendUserID: UUID?
    private var lastDemoPair: (UUID, UUID)?
    private var isDemoResponse = false
    private var responseFixture: ResponseFixture?
    private var responsePhaseIndex = 0
    private var activityCursor = 0
    private var activityInterval: Double = 1.4
    private var activityEvents: [LabActivityEvent] = []
    private(set) var conversationID = UUID()

    var waitingForApproval: Bool {
        guard let index = responseIndex else { return false }
        return messages[index].agentRun?.approvals.contains { $0.disposition == .awaiting } == true
    }
    var canStepResponse: Bool {
        pendingSendUserID == nil && !(responseFixture?.activityScenario != nil && isResponseActive) && fixture.activityScenario == nil
    }

    func copyMessage(_ id: UUID, payload: HanlinRenderedClipboardPayload) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
              HanlinRenderedMessageClipboard.copy(payload) else { return }
        messages[index].messageCopyFeedback.recordCopy()
    }

    func addQuote(_ quote: HanlinMessageQuote) {
        guard quote.conversationID == conversationID, messages.contains(where: { $0.id == quote.messageID && !$0.isUser }) else { return }
        draft.attachQuote(quote)
    }

    func deleteMessage(_ id: UUID) {
        if isCurrent(id) || pendingSendUserID == id || isPendingResponse(id) { stop() }
        if let message = messages.first(where: { $0.id == id }) {
            message.messageCopyFeedback.reset()
            message.a2uiSession?.close()
            message.fileAttachments.forEach { $0.retire() }
        }
        messages.removeAll { $0.id == id }
    }

    /// The shipping local-preview boundary admits only continue_conversation.
    /// Preserve existing unsent input and never send a provider request.
    func receiveLocalOpenUIAction(_ action: PresentationAction) throws {
        guard let index = messages.firstIndex(where: { $0.id == action.identity.messageID }),
              let state = messages[index].activityState, state.identity == action.identity,
              action.identity.conversationID == conversationID,
              action.name == "action", action.toolInvocation == nil,
              let event = action.parameters["event"]?.object,
              event["type"] == .string("continue_conversation"),
              let prompt = event["humanFriendlyMessage"]?.string,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              OpenUIInlineParts.split(messages[index].text, identity: state.identity,
                catalogs: state.profile.catalogs.map(\.reference), isStreaming: isCurrent(messages[index].id))
                .contains(where: { part in
                    guard part.id == action.partID, part.isComplete else { return false }
                    if case .openUI(_, .swiftui) = part.payload { return true }
                    return false
                }) else { throw LabRichFixtureError.externalActionDisabled }
        var continuation = prompt
        if let formState = event["formState"], let fields = formState.object, !fields.isEmpty {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
            continuation += "\n" + String(decoding: try encoder.encode(formState), as: UTF8.self)
        }
        if !draft.text.isEmpty { continuation = draft.text + "\n\n" + continuation }
        draft.text = continuation
        messages[index].responseNotice = "OpenUI · טיוטת המשך מקומית מוכנה / Local follow-up draft ready"
    }

    private func installLocalForm(for index: Int) {
        let id = messages[index].id
        let form = HanlinA2UISession { [weak self] event in
            guard case .action = event else { return }
            Task { @MainActor [weak self] in
                guard let self, let target = self.messages.firstIndex(where: { $0.id == id }),
                      self.messages[target].a2uiSession?.isClosed == false else { return }
                self.messages[target].responseNotice = "Local A2UI action received"
            }
        }
        do {
            for frame in LabRichFixtures.formFrames { try form.receive(frame).get() }
            try form.validateCompleteGraphs()
            messages[index].a2uiSession = form
        } catch {
            form.close()
            messages[index].responseNotice = "Local A2UI fixture rejected: \(error)"
        }
    }

    private func updateRun(_ index: Int, _ update: (inout AgentRun) -> Void) {
        guard var run = messages[index].agentRun else { return }
        update(&run)
        messages[index].agentRun = run
    }

    private func newActivityState(for messageID: UUID, motion: Bool = false) -> MessageOpenUIStateStore? {
        // This is the original catalog, profile resolution and per-message state
        // store. It survives Sheet/Inspector remounts with the session.
        guard let host = try? OpenUICatalogs.host(appID: "hanlin.launcher.lab", motion: motion),
              let profile = try? ProfileResolver.resolve(host: host, conversationID: conversationID) else { return nil }
        return MessageOpenUIStateStore(snapshot: .init(identity: .init(
            appID: host.appID, conversationID: conversationID, messageID: messageID), profile: profile))
    }

    func approval(for id: UUID) -> ChatToolApprovalPresentation? {
        guard isCurrent(id), let index = responseIndex,
              let approval = messages[index].agentRun?.approvals.first(where: { $0.disposition == .awaiting }) else { return nil }
        return .init(requestID: approval.id, callID: approval.callID, toolName: approval.toolName,
            reviewText: approval.reviewText) { [weak self] allow in
                self?.answerLocalApproval(messageID: id, approvalID: approval.id, allow: allow)
            }
    }

    private func answerLocalApproval(messageID: UUID, approvalID: String, allow: Bool) {
        guard isCurrent(messageID), let index = responseIndex,
              var run = messages[index].agentRun,
              LabActivityReceipts.answerApproval(approvalID, allow: allow, in: &run) else { return }
        messages[index].agentRun = run
        continueStream()
    }
    private var remainingThinking = 0.0
    private var thinkingDeadline: Date?
    private var runInterval = 45.0

    var showDemoControls = true
    var fixture: ResponseFixture = .shortHebrew
    var demoChunkStyle: ChunkStyle = .words
    var demoCustom = ResponseFixture.custom.text
    var demoInterval = 75.0
    var demoWait = 2.0
    // Local lab preference only. It does not change the SDK's production
    // default until the owner chooses the desired speed.
    var demoSendMilliseconds: Double = {
        let stored = UserDefaults.standard.object(forKey: "lab.sendDurationMilliseconds") as? Double ?? 800
        return HanlinSendGeometry.duration(milliseconds: stored) * 1000
    }() {
        didSet {
            UserDefaults.standard.set(demoSendMilliseconds, forKey: "lab.sendDurationMilliseconds")
        }
    }
    var demoChunks: [String] = []
    var demoCursor = 0
    var demoPaused = false
    var demoPausedAt: Date?
    var demoStepping = false
    var demoStatus = "Ready"
    // This is a readout of the SDK policy, not a second animation owner.
    var demoPhase: HanlinOrbPhase? {
        guard isResponseActive, !waitingForApproval, let index = responseIndex,
              let run = messages[index].agentRun, run.finalAnswerStartedAt == nil else { return nil }
        return HanlinOrbActivityPolicy.resolve(run: run, activities: AgentActivityComposer.compose(run).activities,
            headerPhase: .working)
    }
    var canSelectDemoPhase: Bool { isResponseActive && responseFixture == .activityPhases }

    #if targetEnvironment(simulator)
    func loadPresentationAcceptanceFixture(reasoningOnly: Bool, durationOnly: Bool = false) {
        responseMotion.thinking = .dotOrb
        selectFixture(durationOnly ? .timingOnly : reasoningOnly ? .reasoningOnly : .activityTerminal)
        demoWait = 1
        demoInterval = 15
        activityInterval = 0.5
    }

    func loadOrbAcceptanceFixture(original: Bool) {
        responseMotion.thinking = original ? .original : .dotOrb
        selectFixture(.activityWebSearch)
        demoWait = 6
        activityInterval = 5
    }
    #endif
    var demoOrbSize = 72.0
    var demoParticles = 170.0
    var demoScheme: ColorScheme? = nil
    var demoReduce = false
    var demoShimmerStyle: LabShimmerStyle = .neutral
    var demoShimmerColor: Color = .purple
    var demoAppearance: HanlinChatAppearance {
        var appearance = HanlinChatAppearance()
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-LabParentAccentFixture") {
            appearance.composerAccent = .purple
            return appearance
        }
        #endif
        if demoShimmerStyle == .host {
            // The lab's actual brand accent; the shared SDK also inherits the
            // accent from its existing typed host-surface descriptor.
            appearance.composerAccent = HanlinMorphStyle.azure
        } else if demoShimmerStyle == .custom {
            appearance.shimmerColor = demoShimmerColor
        }
        return appearance
    }
    var isResponseActive: Bool { pendingSendUserID != nil || isStreaming || demoPaused || demoStepping }

    func isPendingResponse(_ id: UUID) -> Bool { pendingSendUserID != nil && activeResponseID == id }
    func isCurrent(_ id: UUID) -> Bool { !isPendingResponse(id) && activeResponseID == id && isResponseActive }
    var toolbarActivitySnapshot: HanlinAgentActivitySnapshot {
        guard let index = responseIndex, isCurrent(messages[index].id) else { return .init() }
        let run = messages[index].agentRun
        return .init(run: run, isActive: true, hasAnswerText: run?.finalAnswerStartedAt != nil)
    }

    private var responseIndex: Int? {
        guard let activeResponseID else { return nil }
        return messages.firstIndex(where: { $0.id == activeResponseID })
    }

    func selectFixture(_ value: ResponseFixture) {
        fixture = value
        (demoChunkStyle, demoInterval, demoWait) = value.defaults
    }

    func sendDraft(deferResponse: Bool = false) { send(draft.text, deferResponse: deferResponse) }
    func send(_ raw: String, deferResponse: Bool = false) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!value.isEmpty || !images.isEmpty || !files.isEmpty || !draft.quotes.isEmpty), !isResponseActive else { return }
        let chosen = plugins.selected
        let configurations = plugins.attachments
        let inference = plugins.inferenceSnapshot
        let sentImages = images
        let sentFiles = files
        let sentQuotes = draft.quoteSnapshot.filter { $0.conversationID == conversationID }
        let pluginNames = chosen.map { $0.title + " — " + $0.mode(true) }.joined(separator: "\n- ")
        let answer = chosen.isEmpty
            ? "זוהי תשובת הדגמה מקומית של Hanlin SDK. אפשר לבחור Plugin, Skill או כלי באמצעות הכפתור בתחתית הצ׳אט או באמצעות @."
            : "### היכולות שצירפת\n\n- " + pluginNames + "\n\nהבחירה נשמרה בהודעה. זוהי הדגמת ממשק בלבד; לא הופעלו כלים או חיבורים חיצוניים."
        draft.text = ""
        draft.clearQuotes()
        plugins.clear()
        // Ownership transfers to the sent message. Clearing the draft must
        // NOT delete the local copies or evict their thumbnail cache.
        clearMedia(retireFiles: false)
        begin(user: .init(isUser: true, text: value, quotes: sentQuotes, selections: chosen,
                         selectedConfigurations: configurations, inferenceSettings: inference,
                         imageAttachments: sentImages, fileAttachments: sentFiles),
              answer: answer, fixture: nil, chunks: .words, interval: 45,
              wait: 1.8, deferResponse: deferResponse)
        if !deferResponse { continueStream() }
    }

    func runDemo() {
        guard pendingSendUserID == nil else { return }
        stop()
        let selected = fixture
        begin(user: .init(isUser: true, text: selected.userPrompt),
              answer: selected == .custom ? demoCustom : selected.text,
              fixture: selected, chunks: demoChunkStyle, interval: demoInterval, wait: demoWait)
        if selected == .history {
            if let index = responseIndex {
                messages[index].text = selected.text
                messages[index].responseStartedAt = nil
                messages[index].agentRun = nil
            }
            demoCursor = demoChunks.count
            finish()
        } else { continueStream() }
    }

    private var currentPlanRequested = false
    private var currentPlanHebrew = true

    private func begin(user: LabMessage, answer: String, fixture: ResponseFixture?,
                       chunks: ChunkStyle, interval: Double, wait: Double, deferResponse: Bool = false) {
        generation = UUID()
        streamTask?.cancel()
        responseFixture = fixture
        currentPlanRequested = fixture == .workPlan || (fixture == nil && user.inferenceSettings?.thinkingEnabled == true)
        currentPlanHebrew = HanlinMessageDirection.isRightToLeft(user.text,fallback: true)
        activityEvents = fixture?.activityScenario?.events ?? []
        activityCursor = 0
        isDemoResponse = fixture != nil
        demoChunks = chunks.chunks(answer)
        demoCursor = 0
        demoPaused = false; demoPausedAt = nil; demoStepping = false
        isStreaming = false
        responsePhaseIndex = 0
        remainingThinking = max(0, wait)
        thinkingDeadline = nil
        runInterval = interval
        // A pending response reserves its stable identity without constructing
        // an agent run or showing an assistant header. The local demo engine
        // starts only after the actual send-presentation completion.
        var response = LabMessage(isUser: false, text: "")
        if !deferResponse { prepareResponse(&response, fixture: fixture, started: Date()) }
        messages.append(user); messages.append(response)
        activeResponseID = response.id
        pendingSendUserID = deferResponse ? user.id : nil
        if isDemoResponse { lastDemoPair = (user.id, response.id) }
        demoStatus = deferResponse ? "Sending" : (wait > 0 ? "Thinking" : "Streaming")
    }

    private func prepareResponse(_ response: inout LabMessage, fixture: ResponseFixture?, started: Date) {
        response.responseStartedAt = started
        response.usesEditorialStyle = fixture.map { ResponseFixture.editorialCases.contains($0) } ?? false
        response.isThinking = (remainingThinking > 0 || !activityEvents.isEmpty) && fixture != .history
        if fixture != .history {
            var run = LabActivityReceipts.begin(groupID: response.id, startedAt: started)
            if fixture == .reasoningOnly || fixture == .longThinking {
                LabActivityReceipts.publicReasoning(in: &run, now: started)
            }
            if currentPlanRequested { LabActivityReceipts.publishSamplePlan(in: &run,hebrew: currentPlanHebrew,now: started) }
            response.agentRun = run
            response.activityState = newActivityState(for: response.id, motion: fixture == .openUIMotionOriginal)
        }
    }

    /// Idempotent, identity-checked completion of the visible send. A stale
    /// animation callback can never start a cancelled or different response.
    func startPendingSend(for userID: UUID) {
        guard pendingSendUserID == userID, let index = responseIndex,
              messages.contains(where: { $0.id == userID && $0.isUser }) else { return }
        var response = messages[index]
        prepareResponse(&response, fixture: responseFixture, started: Date())
        pendingSendUserID = nil
        messages[index] = response
        demoStatus = remainingThinking > 0 ? "Thinking" : "Streaming"
        continueStream()
    }

    private func continueStream() {
        guard pendingSendUserID == nil else { return }
        guard responseIndex != nil else { stop(); return }
        let token = UUID()
        generation = token
        demoPaused = false; demoPausedAt = nil; demoStepping = false
        isStreaming = true
        streamTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if self.remainingThinking > 0 {
                self.demoStatus = "Thinking"
                let stages = self.responseFixture == .activityPhases ? HanlinOrbPhase.allCases : [.scanning]
                while self.responsePhaseIndex < stages.count && self.remainingThinking > 0 {
                    guard !Task.isCancelled, self.generation == token else { return }
                    if self.responseFixture == .activityPhases { self.setDemoPhase(stages[self.responsePhaseIndex]) }
                    let duration = self.remainingThinking / Double(stages.count - self.responsePhaseIndex)
                    self.thinkingDeadline = Date().addingTimeInterval(duration)
                    try? await Task.sleep(for: .seconds(duration))
                    guard !Task.isCancelled, self.generation == token else { return }
                    self.thinkingDeadline = nil
                    self.remainingThinking = max(0, self.remainingThinking - duration)
                    self.responsePhaseIndex += 1
                }
            }
            while self.activityCursor < self.activityEvents.count {
                guard !Task.isCancelled, self.generation == token, let index = self.responseIndex else { return }
                let event = self.activityEvents[self.activityCursor]
                self.activityCursor += 1
                self.demoStatus = "Activity"
                switch event {
                case .start(let tool):
                    self.updateRun(index) { LabActivityReceipts.start(tool, in: &$0) }
                case .complete(let tool):
                    self.updateRun(index) { LabActivityReceipts.complete(tool, in: &$0) }
                case .fail(let tool):
                    self.updateRun(index) { LabActivityReceipts.complete(tool, status: .failed, in: &$0) }
                case .delegate:
                    self.updateRun(index) { LabActivityReceipts.delegate(in: &$0) }
                case .completeDelegate:
                    self.updateRun(index) { LabActivityReceipts.completeDelegate(in: &$0) }
                case .requestApproval:
                    self.updateRun(index) { LabActivityReceipts.requestApproval(in: &$0) }
                    self.demoStatus = "Awaiting approval"
                    self.streamTask = nil
                    return
                case .cancel:
                    self.stop()
                    return
                }
                try? await Task.sleep(for: .seconds(self.activityInterval))
            }
            guard !Task.isCancelled, self.generation == token, let index = self.responseIndex else { return }
            self.messages[index].isThinking = false
            self.demoStatus = "Streaming"
            while self.demoCursor < self.demoChunks.count {
                guard !Task.isCancelled, self.generation == token else { return }
                self.appendOne()
                if self.responseFixture == .cancellation && self.demoCursor >= max(1, self.demoChunks.count / 2) {
                    self.stop(); return
                }
                try? await Task.sleep(for: .milliseconds(Int(self.isDemoResponse ? self.demoInterval : self.runInterval)))
            }
            // Allow the last word to settle before retiring the streaming state.
            if self.responseMotion.streaming == .wordReveal && !self.demoChunks.isEmpty {
                try? await Task.sleep(for: .milliseconds(450))
            }
            guard !Task.isCancelled, self.generation == token else { return }
            self.finish()
        }
    }

    private func appendOne() {
        guard let index = responseIndex, demoCursor < demoChunks.count else { return }
        messages[index].text += demoChunks[demoCursor]
        if messages[index].text.contains(where: { !$0.isWhitespace }) {
            updateRun(index) {
                LabActivityReceipts.advanceSamplePlan(to: 1,in: &$0)
                LabActivityReceipts.answerStarted(in: &$0)
            }
        }
        demoCursor += 1
        if demoCursor == demoChunks.count { updateRun(index) { LabActivityReceipts.advanceSamplePlan(to: 2,in: &$0) } }
    }

    private func finish() {
        if let index = responseIndex {
            messages[index].isThinking = false
            updateRun(index) {
                LabActivityReceipts.advanceSamplePlan(to: 3,in: &$0)
                LabActivityReceipts.finish(.completed, in: &$0)
            }
            if responseFixture == .a2uiForm { installLocalForm(for: index) }
            if responseFixture?.includesImages == true {
                messages[index].showsResponsePhotos = true
                messages[index].photoReplay += 1
            } else if messages[index].text.isEmpty {
                messages[index].responseNotice = "No text in this response."
            }
        }
        isStreaming = false; demoPaused = false; demoPausedAt = nil; demoStepping = false
        remainingThinking = 0; thinkingDeadline = nil
        streamTask = nil
        demoStatus = "Finished"
    }

    func pauseOrResume() {
        guard !waitingForApproval else { return }
        if demoPaused {
            if let index = responseIndex, let pause = demoPausedAt, let start = messages[index].responseStartedAt {
                messages[index].responseStartedAt = start.addingTimeInterval(Date().timeIntervalSince(pause))
            }
            generation = UUID(); streamTask?.cancel(); streamTask = nil
            continueStream()
        } else if isStreaming {
            if let deadline = thinkingDeadline {
                let originalSlice = remainingThinking / Double(max(1, (responseFixture == .activityPhases ? 9 : 1) - responsePhaseIndex))
                remainingThinking = max(0, remainingThinking - max(0, originalSlice - max(0, deadline.timeIntervalSinceNow)))
            }
            thinkingDeadline = nil
            generation = UUID(); streamTask?.cancel(); streamTask = nil
            isStreaming = false; demoPaused = true; demoPausedAt = .now; demoStepping = false
            demoStatus = "Paused"
        }
    }

    func stepDemo() {
        guard canStepResponse else { return }
        if !isDemoResponse || !isResponseActive || responseIndex == nil {
            stop()
            begin(user: .init(isUser: true, text: fixture.userPrompt),
                  answer: fixture == .custom ? demoCustom : fixture.text, fixture: fixture,
                  chunks: demoChunkStyle, interval: demoInterval, wait: 0)
        }
        generation = UUID(); streamTask?.cancel(); streamTask = nil
        remainingThinking = 0; thinkingDeadline = nil
        if let index = responseIndex { messages[index].isThinking = false }
        isStreaming = false; demoPaused = true; demoPausedAt = .now
        demoStatus = "Paused"
        guard demoCursor < demoChunks.count else { finish(); return }
        demoStepping = true
        appendOne()
        let token = generation
        streamTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled, self.generation == token else { return }
            self.demoStepping = false; self.streamTask = nil
            if self.demoCursor >= self.demoChunks.count { self.finish() }
        }
    }

    func setDemoPhase(_ phase: HanlinOrbPhase) {
        guard canSelectDemoPhase, let index = responseIndex, messages[index].isThinking else { return }
        // The dedicated motion fixture emits attributed, typed current-round
        // receipts. Normal tool scenarios derive their phase from execution.
        updateRun(index) { LabActivityReceipts.progress(
            "Local fixture: " + String(describing: phase).capitalized,
            family: HanlinOrbActivityPolicy.semanticFamily(for: phase), in: &$0) }
    }

    func revealDemoPhotos() {
        guard pendingSendUserID == nil else { return }
        if responseIndex == nil {
            begin(user: .init(isUser: true, text: ResponseFixture.imagesOnly.title),
                  answer: "", fixture: .imagesOnly, chunks: .words, interval: 75, wait: 0)
            finish()
        }
        if let index = responseIndex {
            messages[index].showsResponsePhotos = true; messages[index].photoReplay += 1
            messages[index].responseNotice = nil
        }
    }

    func hideDemoPhotos() {
        if let index = responseIndex { messages[index].showsResponsePhotos = false }
    }

    func resetDemo() {
        stop()
        if let (user, response) = lastDemoPair {
            deleteMessage(user); deleteMessage(response)
        }
        lastDemoPair = nil; activeResponseID = nil; isDemoResponse = false
        responseFixture = nil; demoChunks = []; demoCursor = 0
        activityEvents = []; activityCursor = 0
        demoStatus = "Ready"
    }

    func stop() {
        let wasActive = isResponseActive
        generation = UUID(); streamTask?.cancel(); streamTask = nil
        if pendingSendUserID != nil {
            // No run was ever started. Remove only the empty response slot.
            if let responseID = activeResponseID { messages.removeAll { $0.id == responseID } }
            pendingSendUserID = nil
            activeResponseID = nil
            isStreaming = false; demoPaused = false; demoPausedAt = nil; demoStepping = false
            remainingThinking = 0; thinkingDeadline = nil
            demoStatus = "Stopped"
            return
        }
        if wasActive, let index = responseIndex {
            messages[index].isThinking = false
            updateRun(index) { LabActivityReceipts.finish(.cancelled, in: &$0) }
            messages[index].responseNotice = "Stopped"
        }
        isStreaming = false; demoPaused = false; demoPausedAt = nil; demoStepping = false
        remainingThinking = 0; thinkingDeadline = nil
        if wasActive { demoStatus = "Stopped" }
    }

}

private enum LabModes: String, CaseIterable, Identifiable {
    case both, sheet, inspector
    var id: String { rawValue }
    var title: String {
        switch self {
        case .both: "שני המצבים"
        case .sheet: "Sheet בלבד"
        case .inspector: "Inspector בלבד"
        }
    }
    var modes: Set<HanlinChatPresentationMode> {
        switch self {
        case .both: [.sheet, .inspector]
        case .sheet: [.sheet]
        case .inspector: [.inspector]
        }
    }
}

@main
struct HanlinLauncherLabApp: App {
    var body: some Scene {
        WindowGroup { LabExperimentRoot() }
    }
}

@MainActor
private struct LabReader: View {
    @State private var session = LabSession()
    @State private var presentation = HanlinChatPresentationController()
    @State private var style = HanlinLauncherStyle.toolbarCapsule
    @State private var modes = LabModes.both
    @State private var initialMode = HanlinChatPresentationMode.sheet
    @State private var zoom = false
    @State private var page = 1
    @State private var hebrew = true
    @Namespace private var launcherNamespace

    private var labels: HanlinLauncherLabels {
        hebrew ? .init(title: "Hanlin", ask: "שאל את Hanlin", placeholder: "מה תרצה לשאול?",
                       send: "שלח", close: "סגור", sheet: "חזור לחלונית", inspector: "פתח כחלונית צד") : .init()
    }
    private var transition: HanlinLauncherTransition? {
        zoom ? .init(namespace: launcherNamespace) : nil
    }
    private var draft: Binding<String> {
        Binding(get: { session.draft.text }, set: { session.draft.text = $0 })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("מעבדת Hanlin").font(.largeTitle.bold())
                        Text("שלוש כניסות Liquid Glass • חלונית מערכת ו־Inspector")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Picker("סגנון כניסה", selection: $style) {
                            Text("סרגל כלים").tag(HanlinLauncherStyle.toolbarCapsule)
                            Text("קפסולה צפה").tag(HanlinLauncherStyle.floatingCapsule)
                            Text("שאלה מהירה").tag(HanlinLauncherStyle.quickComposer)
                        }
                        .pickerStyle(.segmented)
                        .disabled(presentation.isPresented)
                        Picker("מצבי הצגה", selection: $modes) {
                            ForEach(LabModes.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .disabled(presentation.isPresented)
                        if modes == .both {
                            Picker("פתיחה ראשונית", selection: $initialMode) {
                                Text("Sheet").tag(HanlinChatPresentationMode.sheet)
                                Text("Inspector").tag(HanlinChatPresentationMode.inspector)
                            }
                            .pickerStyle(.segmented)
                            .disabled(presentation.isPresented)
                        }
                        Toggle("מעבר Zoom מערכתי (ניסוי)", isOn: $zoom)
                            .disabled(presentation.isPresented)
                        Toggle("עברית ו־RTL", isOn: $hebrew)
                        Text("הדגמה מקומית, ללא חיבור לספק מודלים.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))

                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ספר הלימוד").font(.title.bold())
                            Text("פרק \(page)").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { page += 1 } label: { Label("הבא", systemImage: "arrow.left") }
                            .buttonStyle(.glass)
                    }
                    ForEach(0..<10) { i in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(["לימוד ועיון", "מקור והסבר", "הרחבה ומחשבה"][i % 3])
                                .font(.headline)
                            Text("הטקסט נשאר פעיל גם כאשר עוזר הלימוד פתוח. אפשר לגלול, לעבור לפרק הבא, לשאול שאלה או להצמיד את Hanlin לצד הספר. החלפת צורת ההצגה אינה יוצרת שיחה חדשה.")
                                .font(.title3).lineSpacing(7)
                        }
                    }
                }
                .padding(24)
                .padding(.bottom, 100)
                .frame(maxWidth: 880)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Hanlin SDK")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if style == .toolbarCapsule {
                    ToolbarItem(placement: .topBarTrailing) {
                        launcher
                    }
                    .sharedBackgroundVisibility(
                        presentation.state.launcherIsVisible(usesZoom: zoom) ? .automatic : .hidden
                    )
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if style != .toolbarCapsule {
                    launcher
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                }
            }
        }
        .hanlinChatPresentation(controller: presentation, labels: labels, transition: transition) { _ in
            HanlinToolbarActivityTitle(snapshot: session.toolbarActivitySnapshot, showsIdleOrb: true) {
                Label(labels.title, systemImage: "sparkles").font(.headline).lineLimit(1)
            } idle: {
                Image(systemName: "sparkles")
            }
            .hanlinResponseMotion(session.responseMotion)
            .hanlinOrbDisplayConfiguration(.init(stoppedAt: session.demoPausedAt))
        } chat: { _ in
            LabChat(session: session, labels: labels)
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
        .onChange(of: modes) { _, _ in reconfigure() }
        .onChange(of: initialMode) { _, _ in reconfigure() }
    }

    private var launcher: some View {
        HanlinLauncher(style: style, controller: presentation, draft: draft,
                       labels: labels, transition: transition, onQuickSubmit: { session.send($0) })
    }

    private func reconfigure() {
        presentation.configure(.init(modes: modes.modes, initialMode: initialMode,
                                     sheetAppearance: .clearGlass, placement: .leading))
    }
}

@MainActor
private struct LabExperimentRoot: View {
    @State private var session = LabSession()
    @State private var savedSessions: [LabSession] = []
    @State private var remoteHistory = LabRemoteHistory()
    @State private var remotePreview: LabRemoteConversation?
    @State private var hebrew = true
    @State private var showsLauncherLab = false
    @State private var showsPluginCenter = false
    @State private var showsMotionCatalog = false
    @State private var externalAIActivity: HanlinExternalAIActivityState = .active
    @State private var externalAIUsesPurple = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var compactColumn: NavigationSplitViewColumn = .detail

    private func startNewChat() {
        // Preserve the original conversation, draft and attachment ownership.
        session.stop()
        let previous = session
        let motion = previous.responseMotion
        savedSessions.append(previous)
        session = LabSession()
        session.responseMotion = motion
        session.messages = [.init(isUser: false, text: hebrew ? "שלום! איך אפשר לעזור?" : "Hi! How can I help?")]
        compactColumn = .detail
    }

    private func openSavedChat(_ saved: LabSession) {
        guard let index = savedSessions.firstIndex(where: { $0.conversationID == saved.conversationID }) else { return }
        session.stop()
        savedSessions.remove(at: index)
        savedSessions.append(session)
        session = saved
        compactColumn = .detail
    }

    private var labels: HanlinLauncherLabels {
        hebrew ? .init(title: "Hanlin", ask: "שאל את Hanlin", placeholder: "אפשר לשאול כל שאלה",
                       send: "שלח", close: "סגור", sheet: "חלונית", inspector: "חלונית צד") : .init()
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            List {
                Section {
                    Button {
                        startNewChat()
                    } label: { Label(hebrew ? "צ׳אט חדש" : "New chat", systemImage: "square.and.pencil") }
                    .accessibilityIdentifier("lab-new-chat")
                    Label(hebrew ? "השיחה הנוכחית" : "Current chat", systemImage: "bubble.left")
                        .foregroundStyle(.secondary)
                    ForEach(savedSessions, id: \.conversationID) { saved in
                        Button {
                            openSavedChat(saved)
                        } label: {
                            Label(saved.messages.first(where: { $0.isUser })?.text
                                ?? (hebrew ? "שיחה קודמת" : "Previous chat"), systemImage: "bubble.left")
                                .lineLimit(1)
                        }
                        .accessibilityIdentifier("lab-saved-chat")
                    }
                }
                LabRemoteHistorySection(history: remoteHistory,hebrew: hebrew) { remotePreview = $0 }
                Section {
                    Button {
                        guard !session.isResponseActive else { return }
                        for i in 1...8 {
                            session.messages.append(.init(isUser: true,text: hebrew ? "הודעת ניווט לדוגמה \(i)" : "Navigation sample \(i)"))
                            session.messages.append(.init(isUser: false,text: hebrew ? "תשובת הדגמה מקומית. בחר בסרגל הניווט כדי לחזור להודעה." : "Local sample response. Use the index rail to return to this message."))
                        }
                        compactColumn = .detail
                    } label: {
                        Label(hebrew ? "הוסף הודעות לבדיקת ניווט" : "Add messages for navigation",systemImage: "list.bullet")
                    }
                    .disabled(session.isResponseActive)
                    .accessibilityIdentifier("lab-navigation-fixture")
                    Button { showsPluginCenter = true } label: {
                        Label("Plugin Center", systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("lab-plugin-center")
                    Button { showsLauncherLab = true } label: {
                        Label(hebrew ? "מעבדת חלוניות" : "Launcher lab", systemImage: "rectangle.on.rectangle")
                    }
                    Button {
                        session.showDemoControls = true
                        compactColumn = .detail
                    } label: {
                        Label(hebrew ? "מעבדת אנימציות ותשובות" : "Response animation lab", systemImage: "sparkles.rectangle.stack")
                    }
                    .accessibilityIdentifier("lab-response-motion")
                    Picker(hebrew ? "חשיבה" : "Thinking", selection: Binding(get: { session.responseMotion.thinking }, set: { session.responseMotion.thinking = $0 })) {
                        Text("Hanlin Original").tag(HanlinThinkingAnimation.original)
                        Text("Dot Orb").tag(HanlinThinkingAnimation.dotOrb)
                        Text(hebrew ? "Dot Orb בסרגל העליון" : "Dot Orb in toolbar").tag(HanlinThinkingAnimation.toolbarOrb)
                    }
                    Picker(hebrew ? "סטרימינג" : "Streaming", selection: Binding(get: { session.responseMotion.streaming }, set: { session.responseMotion.streaming = $0 })) {
                        Text("Hanlin Original").tag(HanlinStreamingAnimation.original)
                        Text("ML-231 Original").tag(HanlinStreamingAnimation.wordReveal)
                    }
                    Toggle(hebrew ? "עברית ו־RTL" : "Hebrew / RTL", isOn: $hebrew)
                    Picker(hebrew ? "AI חיצוני — הדגמה" : "External AI — demo", selection: $externalAIActivity) {
                        Text(hebrew ? "מנותק" : "Disconnected").tag(HanlinExternalAIActivityState.disconnected)
                        Text(hebrew ? "מחובר" : "Connected").tag(HanlinExternalAIActivityState.connected)
                        Text(hebrew ? "פעיל" : "Active").tag(HanlinExternalAIActivityState.active)
                    }
                    .accessibilityIdentifier("lab-external-ai-state")
                    Toggle(hebrew ? "צבע מארח סגול" : "Purple host accent", isOn: $externalAIUsesPurple)
                        .accessibilityIdentifier("lab-external-ai-host-accent")
                }
                Section {
                    Text(hebrew ? "סביבת ניסוי של Hanlin SDK. נתוני דוגמה בלבד." : "Hanlin SDK experiment. Local sample data only.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Hanlin")
            .navigationSplitViewColumnWidth(min: 230, ideal: 275, max: 340)
        } detail: {
            LabChat(session: session, labels: labels, showsResponseControls: true)
                .id(session.conversationID)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    HanlinChatNavigationToolbar(onNewChat: startNewChat) {
                        HanlinToolbarActivityTitle(snapshot: session.toolbarActivitySnapshot, showsIdleOrb: true) {
                            Text(hebrew ? "צ׳אט חדש" : "New chat")
                                .font(.headline).lineLimit(1)
                        } idle: {
                            Image(systemName: "sparkles")
                        }
                        .hanlinOrbDisplayConfiguration(.init(stoppedAt: session.demoPausedAt))
                    } actions: {
                        Button { session.showDemoControls.toggle() } label: {
                            Label(hebrew ? "הדגמות" : "Demos", systemImage: "sparkles.rectangle.stack")
                        }
                        .accessibilityIdentifier("motion-toggle-controls")
                        Button { showsMotionCatalog = true } label: {
                            Label(hebrew ? "קטלוג SwiftUI מקורי" : "Original SwiftUI catalog", systemImage: "square.grid.3x3")
                        }
                        .accessibilityIdentifier("lab-motion-catalog")
                        Button { showsPluginCenter = true } label: {
                            Label("Plugin Center", systemImage: "square.grid.2x2")
                        }
                        .accessibilityIdentifier("lab-top-plugin-center")
                        Picker(hebrew ? "אנימציית חשיבה" : "Thinking animation",
                               selection: $session.responseMotion.thinking) {
                            Text(hebrew ? "חשיבה מקורית" : "Original thinking").tag(HanlinThinkingAnimation.original)
                            Text(hebrew ? "Dot Orb בשיחה" : "Dot Orb in chat").tag(HanlinThinkingAnimation.dotOrb)
                            Text(hebrew ? "Dot Orb בסרגל העליון" : "Dot Orb in toolbar").tag(HanlinThinkingAnimation.toolbarOrb)
                        }
                        .accessibilityIdentifier("lab-thinking-placement-menu")
                    }
                }
        }
        .environment(\.layoutDirection, hebrew ? .rightToLeft : .leftToRight)
        .hanlinResponseMotion(session.responseMotion)
        .hanlinChatAppearance(session.demoAppearance)
        .hanlinChatMotion(session.demoReduce ? .none : .relaxed)
        .preferredColorScheme(session.demoScheme)
        .tint(externalAIUsesPurple ? .purple : .accentColor)
        .hanlinExternalAIActivityGlow(
            externalAIActivity,
            tint: externalAIUsesPurple ? .purple : session.demoAppearance.resolvedComposerControlAccent()
        )
        .task {
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-LabSentLTR") { hebrew = false }
            session.loadDrawerFixture()
            session.loadScrollStabilityFixture()
            if let argument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-LabOpenUIFixture=") }),
               let fixture = ResponseFixture(rawValue: String(argument.dropFirst("-LabOpenUIFixture=".count))),
               (ResponseFixture.richOpenUICases + ResponseFixture.editorialCases).contains(fixture) {
                session.selectFixture(fixture)
            }
            if ProcessInfo.processInfo.arguments.contains("-LabToolbarOrbFixture") {
                session.loadOrbAcceptanceFixture(original: false)
                session.responseMotion.thinking = .toolbarOrb
            }
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-LabModelControlFixture") {
                session.plugins.selectModel(.reasoning)
                session.plugins.thinkingEnabled = false
                session.plugins.thinkingLength = 0
                if ProcessInfo.processInfo.arguments.contains("-LabThinkingOverlayFixture") {
                    session.draft.text = hebrew ? "טקסט לדוגמה נשאר בשדה ההקלדה גם בזמן בחירת עומק החשיבה." :
                        "Sample text stays in the composer while selecting thinking depth."
                }
            }
            #endif
            if ProcessInfo.processInfo.arguments.contains("-LabHistoryLoadFixture") {
                columnVisibility = .all
                remoteHistory.request(clearCache: true)
            }
            if ProcessInfo.processInfo.arguments.contains("-LabWorkPlanFixture") {
                session.selectFixture(.workPlan)
                session.runDemo()
            }
            if ProcessInfo.processInfo.arguments.contains("-LabReasoningOnlyFixture") {
                session.loadPresentationAcceptanceFixture(reasoningOnly: true)
            } else if ProcessInfo.processInfo.arguments.contains("-LabTimingOnlyFixture") {
                session.loadPresentationAcceptanceFixture(reasoningOnly: false, durationOnly: true)
            } else if ProcessInfo.processInfo.arguments.contains("-LabLongToolDetailsFixture") {
                session.loadPresentationAcceptanceFixture(reasoningOnly: false)
            }
            if ProcessInfo.processInfo.arguments.contains("-LabOrbActivityFixture") {
                session.loadOrbAcceptanceFixture(original: ProcessInfo.processInfo.arguments.contains("-LabOrbOriginal"))
            }
            if ProcessInfo.processInfo.arguments.contains("-LabML231OriginalFixture") {
                session.responseMotion.streaming = .wordReveal
                session.selectFixture(ProcessInfo.processInfo.arguments.contains("-LabML231English") ? .shortEnglish : .shortHebrew)
                session.demoInterval = 500
                session.demoWait = 0.5
                // Simulator-only acceptance entry point. Normal app launches
                // still require the user to press Run in the main transcript.
                if ProcessInfo.processInfo.arguments.contains("-LabML231AutoRun") {
                    try? await Task.sleep(for: .seconds(3))
                    if !Task.isCancelled { session.runDemo() }
                }
            }
            #endif
        }
        .task(id: remoteHistory.requestID) {
            if let id = remoteHistory.requestID { await remoteHistory.load(id,hebrew: hebrew,delay: .seconds(5)) }
        }
        .sheet(item: $remotePreview) { record in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading,spacing: 16) {
                        Text(record.snippet).font(.caption).foregroundStyle(.secondary)
                        HanlinAssistantMessageBubble(isResponding: false) { Text(record.answer) }
                    }.padding(20)
                }
                .navigationTitle(record.title)
                .toolbar { ToolbarItem(placement: .confirmationAction) {
                    Button(hebrew ? "סגור" : "Done") { remotePreview = nil }
                } }
            }
        }
        .sheet(isPresented: $showsMotionCatalog) {
            NavigationStack {
                LabMotionCatalog(hebrew: hebrew)
                    .toolbar { ToolbarItem(placement: .confirmationAction) {
                        Button(hebrew ? "סגור" : "Done") { showsMotionCatalog = false }
                    } }
            }
        }
        .fullScreenCover(isPresented: $showsPluginCenter) {
            LabPluginLibrary(store: session.plugins, hebrew: hebrew)
        }
        .sheet(isPresented: $showsLauncherLab) {
            NavigationStack {
                LabReader()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(hebrew ? "סיום" : "Done") { showsLauncherLab = false }
                        }
                    }
            }
        }
    }
}

@MainActor
private struct LabChat: View {
    let session: LabSession
    let labels: HanlinLauncherLabels
    var showsResponseControls = false
    @Environment(\.layoutDirection) private var direction
    @State private var isExpanded = false
    @State private var activePage: String?
    @State private var editorHeight: CGFloat = 38
    @State private var toolbarHeight: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pickerQuery = ""
    @State private var pluginFilter: LabPluginKind?
    @State private var focusedPlugin: LabPlugin?
    @State private var query: HanlinComposerCapabilityQuery?
    @State private var selectionRequest: NativeMultilineTextEditor.SelectionRequest?
    @State private var showsFiles = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showsPhotoPicker = false
    @State private var attachmentPreview: LabAttachmentPreview?
    @State private var filePreview: LabFileAttachment?
    @State private var attachmentError: String?
    @State private var drawerNaturalHeight: CGFloat = 0
    @State private var drawerManualHeight: CGFloat?
    @State private var measuredChromeHeight: CGFloat = 0
    @State private var editingAttachmentID: UUID?
    @State private var showsCamera = false
    @State private var cameraUnavailable = false
    @State private var modelPopup = HanlinComposerPopupCoordinator(fixedModelPopoverSize: HanlinNativeModelPopoverGeometry.preferredSize)
    @State private var thinkingOverlay = HanlinThinkingOverlayController()
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var showsMessageIndex = false
    @State private var indexSelection: UUID?
    @State private var indexAllMessages = false
    @State private var transcriptPosition = ScrollPosition(edge: .bottom)
    @State private var transcriptFollow = ChatAutoFollowController()
    @State private var sendFrames = HanlinSendFrameStore()
    @State private var sendAnchorID: UUID?
    @State private var sendReplyID: UUID?
    @State private var holdSendAnchor = false
    @State private var sendUserHeight: CGFloat = 0
    @State private var sendReplyHeight: CGFloat = 0
    @State private var flightID: UUID?
    @State private var flightParts: [HanlinSendFlightPart] = []
    @State private var flightProgress: CGFloat = 0
    @State private var flightMilliseconds: Double = 800
    @State private var flightComposerFrame: CGRect?
    @State private var flightLiveComposerFrame: CGRect?

    private var messageIndexEntries: [HanlinMessageIndexEntry] {
        session.messages.compactMap { message in
            guard (indexAllMessages || message.isUser), !session.isPendingResponse(message.id) else { return nil }
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return .init(id: message.id,preview: text.isEmpty ? (hebrew ? "קבצים מצורפים" : "Attachments") : String(text.prefix(140)))
        }
    }

    private func navigateToQuote(_ quote: HanlinMessageQuote) {
        guard flightID == nil, quote.conversationID == session.conversationID,
              session.messages.contains(where: { $0.id == quote.messageID && !$0.isUser }) else { return }
        session.quoteNavigation = LabQuoteNavigation(quote: quote)
        navigateToMessage(quote.messageID)
    }

    private func navigateToMessage(_ id: UUID) {
        guard flightID == nil,session.messages.contains(where: { $0.id == id }) else { return }
        holdSendAnchor = false
        transcriptFollow.pauseFollowing(reason: "message-index")
        transcriptPosition.scrollTo(id: id,anchor: .top)
    }

    private var liquidFrameDiagnostic: String {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-LabLiquidFrame=") }),
           liquidFlightPart != nil, session.pendingSendUserID != nil {
            let sample = "liquid-sample-" + String(Int((flightProgress*100).rounded()))
            if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-LabSendPolishFixture=") }) {
                return sample + "-chips-" + String(flightParts.filter { if case .capability = $0.visual { return true }; return false }.count)
            }
            return sample
        }
        #endif
        return ""
    }

    private var liquidFlightPart: HanlinSendFlightPart? {
        guard flightID != nil, flightComposerFrame != nil else { return nil }
        return flightParts.first { if case .text = $0.visual { return true }; return false }
    }

    private var hebrew: Bool { direction == .rightToLeft }
    private var draft: Binding<String> {
        Binding(get: { session.draft.text }, set: { session.draft.text = $0 })
    }

    private var accessoryHeight: CGFloat {
        46 + (query != nil && !isExpanded ? 46 : 0)
    }

    private var naturalEstimate: CGFloat {
        LabDrawerGeometry.handle + 6
        + (session.images.isEmpty && session.files.isEmpty ? 0 : (session.files.isEmpty ? 92 : 114))
        + (session.plugins.selected.isEmpty ? 0 : 46)
        + ([session.plugins.searchEnabled, session.plugins.creationEnabled].contains(true) ? 42 : 0)
        + (session.plugins.parametersChanged ? 38 : 0)
    }

    private func openPlugins(_ search: String = "", kind: LabPluginKind? = nil) {
        pickerQuery = search
        pluginFilter = kind
        focusedPlugin = nil
        editingAttachmentID = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) {
            activePage = "plugins"
            isExpanded = true
        }
    }

    private func closePanel() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84)) {
            isExpanded = false
            activePage = nil
        }
        editingAttachmentID = nil
    }

    private func editAttachment(_ attachment: HanlinCapabilityAttachment) {
        guard session.plugins.selection(for: attachment) != nil else { return }
        editingAttachmentID = attachment.id
        openMode("selection")
    }

    private var editedAttachment: HanlinCapabilityAttachment? {
        session.plugins.attachments.first { $0.id == editingAttachmentID }
    }

    @ViewBuilder private var selectionConfiguration: some View {
        if let attachment = editedAttachment, let selection = session.plugins.selection(for: attachment) {
            HanlinCapabilityConfigurationView(capability: selection.descriptor,
                attachment: Binding(get: { session.plugins.attachments.first { $0.id == attachment.id } ?? attachment },
                                    set: { session.plugins.updateAttachment($0) }),
                onDone: closePanel)
                .id(attachment.id)
            if selection.component?.kind == .skill, let dependencies = selection.component?.dependencies, !dependencies.isEmpty {
                Text(hebrew ? "תלויות" : "Dependencies").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(dependencies, id: \.self) { Label($0, systemImage: "link").font(.caption) }
            }
            Text(hebrew ? "הגדרות מקומיות להדגמה בלבד" : "Local demonstration configuration").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func openPhotos() {
        closePanel()
        guard session.images.count < LabSession.photoLimit else { return }
        showsPhotoPicker = true
    }

    private func openCamera() {
        closePanel()
        guard session.images.count < LabSession.photoLimit else { return }
        if UIImagePickerController.isSourceTypeAvailable(.camera) { showsCamera = true }
        else { cameraUnavailable = true }
    }

    private func send() {
        if session.isResponseActive {
            session.stop()
            if let flightID { finishSendFlight(flightID) }
            return
        }
        guard session.canSendDraft else { return }
        closeThinkingPanel()
        modelPopup.close(.model)
        let value = session.draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Capture immutable visual values BEFORE the authoritative draft is cleared.
        var parts: [HanlinSendFlightPart] = []
        let drawer = sendFrames.frame("source:drawer")
        func append(_ key: String, _ visual: HanlinSendFlightPart.Visual, source: CGRect? = nil) {
            guard let frame = source ?? sendFrames.frame("source:" + key) else { return }
            // Horizontally scrolled-away draft thumbnails do not fly out of
            // invisible space. They appear at their real destination on arrival.
            if key != "text", let drawer, !drawer.intersects(frame) { return }
            parts.append(.init(id: key, source: frame, destination: frame, visual: visual))
        }
        if !reduceMotion && !session.demoReduce {
            if !value.isEmpty {
                let text = sendFrames.captureText(value)
                append("text", .text(value, text?.image, rightToLeft: HanlinMessageDirection.isRightToLeft(value, fallback: hebrew)),
                       source: text?.frame ?? sendFrames.frame("source:editor"))
            }
            for image in session.images { append(image.id.uuidString, .photo(image.image)) }
            for file in session.files {
                if let image = file.imagePreview { append(file.id.uuidString, .photo(image)) }
                else { append(file.id.uuidString, .file(file.url, LabFileThumbnailCache.shared.cached(file.id)?.image)) }
            }
            let chosen = session.plugins.selected
            let configurations = session.plugins.attachments
            let descriptors = session.plugins.descriptors
            let draftChips = HanlinCapabilityAttachmentChips(attachments: configurations,
                capabilities: descriptors, onEdit: { _ in }, onRemove: { _ in })
            let chipDirection = direction
            for attachment in configurations {
                guard let item = chosen.first(where: { $0.descriptor.reference == attachment.reference }) else { continue }
                let source = AnyView(draftChips.chip(attachment).environment(\.layoutDirection, chipDirection))
                let destination = AnyView(LabSelectionChip(item: item, hebrew: hebrew)
                    .environment(\.layoutDirection, chipDirection))
                append("capability:" + attachment.id.uuidString, .capability(source, destination))
            }
        }
        sendFrames.removeTargets()
        flightProgress = 0
        flightMilliseconds = session.demoSendMilliseconds
        flightComposerFrame = sendFrames.frame("source:composer")
        flightLiveComposerFrame = flightComposerFrame
        session.sendDraft(deferResponse: true)
        guard session.messages.count >= 2, let user = session.messages.dropLast().last, user.isUser else { return }
        sendAnchorID = user.id
        sendReplyID = session.messages.last?.id
        holdSendAnchor = true
        sendUserHeight = 0
        sendReplyHeight = 0
        flightParts = parts
        flightID = parts.isEmpty ? nil : user.id
        transcriptFollow.pauseFollowing(reason: "sent-message-anchor")
        query = nil
        closePanel()
    }

    private func finishSendFlight(_ id: UUID) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if flightID == id { flightID = nil; flightParts = []; flightProgress = 0; flightComposerFrame = nil; flightLiveComposerFrame = nil }
            // Also releases the no-motion, missing-frame and interrupted
            // paths, but only the matching still-pending response.
            session.startPendingSend(for: id)
        }
    }

    private func positionSentMessage(_ id: UUID) async {
        // Wait for the real lazy row, not an assumed offset. The extra
        // trailing space makes the requested near-top position reachable even
        // before the assistant has generated any text.
        var mounted = false
        var lastFrames: [CGRect] = []
        for attempt in 0..<14 {
            guard !Task.isCancelled, sendAnchorID == id, holdSendAnchor else { finishSendFlight(id); return }
            if sendFrames.frame("target:row") != nil, sendFrames.frame("viewport") != nil {
                mounted = true
                // The lazy row may be measured before its individual chips
                // or text. Allow their real target geometry to arrive too.
                let measured = flightParts.compactMap { sendFrames.frame("target:" + $0.id) }
                if measured.count == flightParts.count, measured == lastFrames { break }
                lastFrames = measured
                if attempt >= 12 { break }
            }
            if attempt == 5 && !mounted {
                // A send from a distant historical offset may not have mounted
                // the new lazy row. Bring it into layout without animating twice.
                transcriptPosition.scrollTo(id: id, anchor: .init(x: 0.5, y: 0.08))
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled, sendAnchorID == id, holdSendAnchor else { finishSendFlight(id); return }
        guard mounted, let row = sendFrames.frame("target:row"),
              let viewport = sendFrames.frame("viewport") else {
            transcriptPosition.scrollTo(id: id, anchor: .init(x: 0.5, y: 0.08))
            finishSendFlight(id)
            return
        }
        let fraction = HanlinSendGeometry.anchor(viewport: viewport.height, messageHeight: row.height)
        let desiredTop = viewport.minY + fraction * max(0, viewport.height-row.height)
        var shift = desiredTop-row.minY
        // The first message and short histories clamp at the actual scroll
        // bounds; the flight must land at that same physical endpoint.
        if let sample = sendFrames.scrollSample, let range = sample.layout.validOffsetRange {
            let wanted = sample.contentOffsetY - Double(shift)
            let clamped = min(range.upperBound, max(range.lowerBound, wanted))
            shift = CGFloat(sample.contentOffsetY-clamped)
        }
        let resolved = flightParts.compactMap { part -> HanlinSendFlightPart? in
            guard let target = sendFrames.frame("target:" + part.id) else { return nil }
            return .init(id: part.id, source: part.source,
                         destination: target.offsetBy(dx: 0, dy: shift), visual: part.visual)
        }
        let anchor = UnitPoint(x: 0.5, y: fraction)
        #if targetEnvironment(simulator)
        if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-LabLiquidFrame=") }),
           let sample = Double(arg.split(separator: "=").last ?? ""), flightID == id, !resolved.isEmpty {
            flightParts = resolved
            transcriptPosition.scrollTo(id: id, anchor: anchor)
            // Freeze a frame of the real presentation only after the
            // target has had a chance to settle in the actual transcript.
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, flightID == id else { return }
            flightProgress = CGFloat(min(1, max(0, sample)))
            return
        }
        #endif
        if reduceMotion || session.demoReduce || flightID != id || resolved.isEmpty {
            transcriptPosition.scrollTo(id: id, anchor: anchor)
            finishSendFlight(id)
            return
        }
        flightParts = resolved
        await Task.yield()
        guard !Task.isCancelled, flightID == id, holdSendAnchor else { finishSendFlight(id); return }
        // The slider controls the shared scroll and flight timing, captured
        // once at send. Let SwiftUI report actual animation completion rather
        // than removing a view after a hard-coded 420 ms sleep.
        withAnimation(HanlinSendGeometry.animation(milliseconds: flightMilliseconds),
                      completionCriteria: .removed) {
            transcriptPosition.scrollTo(id: id, anchor: anchor)
            flightProgress = 1
        } completion: {
            // A final non-animated layout pass uses the actual destination
            // center. Only then swap in the already mounted real row.
            guard flightID == id else { finishSendFlight(id); return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                flightParts = flightParts.map { part in
                    .init(id: part.id, source: part.source,
                          destination: HanlinSendGeometry.arrivalFrame(predicted: part.destination,
                              actual: sendFrames.frame("target:" + part.id), progress: 1),
                          visual: part.visual)
                }
            }
            Task { @MainActor in
                await Task.yield()
                finishSendFlight(id)
            }
        }
    }

    private func resetSendAnchor() {
        if let id = sendAnchorID ?? flightID { finishSendFlight(id) }
        sendAnchorID = nil; sendReplyID = nil; holdSendAnchor = false
        sendUserHeight = 0; sendReplyHeight = 0
    }

    private func toggleThinkingPanel() {
        guard session.plugins.selectedModel.supportsThinking, !session.isResponseActive else { return }
        modelPopup.close(.model)
        thinkingOverlay.toggle(reduceMotion:reduceMotion,reduceTransparency:reduceTransparency)
    }

    private func closeThinkingPanel() {
        thinkingOverlay.dismiss(reduceMotion:reduceMotion)
    }

    private func openMode(_ page: String) {
        if page == "thinking" { toggleThinkingPanel(); return }
        closeThinkingPanel()
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) {
            activePage = page
            isExpanded = true
        }
    }

    private func pageTitle(_ page: String?) -> String {
        switch page {
        case "plugins": focusedPlugin?.title ?? "Plugins"
        case "selection": editedAttachment?.title ?? "Plugins"
        case "active-items": !session.images.isEmpty || !session.files.isEmpty
            ? (hebrew ? "קבצים שצורפו" : "Attached files")
            : (hebrew ? "יכולות פעילות" : "Active capabilities")
        case "search": hebrew ? "חיפוש" : "Search"
        case "thinking": hebrew ? "חשיבה" : "Thinking"
        case "creation": hebrew ? "יצירה" : "Creation"
        case "parameters": hebrew ? "פרמטרים של המודל" : "Model parameters"
        default: hebrew ? "מרכז פעולות" : "Action center"
        }
    }

    private var pluginHub: some View {
        Button { openPlugins(query?.query ?? "") } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(HanlinTypography.title2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Plugins").font(HanlinTypography.headline)
                        Text(hebrew ? "כלים, Skills, יישומים וסוכנים" : "Tools, skills, apps and agents")
                            .font(HanlinTypography.caption).foregroundStyle(.white.opacity(0.88))
                    }
                    Spacer(minLength: 4)
                    if !session.plugins.selected.isEmpty {
                        Label("\(session.plugins.selected.count)", systemImage: "checkmark.circle.fill")
                            .font(HanlinTypography.caption)
                    }
                    Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                }
                HStack(spacing: 8) {
                    ForEach(Array(session.plugins.catalog.filter { session.plugins.isInstalled($0) }.prefix(5))) { plugin in
                        LabPluginIcon(plugin: plugin, size: 30)
                            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 9))
                    }
                    Spacer()
                    Text(hebrew ? "בחר יכולת" : "Choose capability").font(HanlinTypography.caption2)
                }
            }
            .foregroundStyle(.white)
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HanlinMorphStyle.blue, in: RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius))
            .overlay { RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius).strokeBorder(HanlinMorphStyle.azure.opacity(0.58), lineWidth: 1).allowsHitTesting(false) }
            .contentShape(Rectangle())
        }
        .buttonStyle(LabSolidPressStyle())
        .accessibilityIdentifier("inline-plugins-home")
    }

    private var capabilityTiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: HanlinMorphStyle.cardSpacing), count: 2),
                  spacing: HanlinMorphStyle.cardSpacing) {
            LabActionTile(title: hebrew ? "חיפוש" : "Search", subtitle: hebrew ? "אינטרנט וידע" : "Web and knowledge", symbol: "magnifyingglass", enabled: session.plugins.searchEnabled) { openMode("search") }
                .accessibilityIdentifier("lab-tile-search")
            LabActionTile(title: hebrew ? "יצירה" : "Creation", subtitle: hebrew ? "תמונה ושמע" : "Image and audio", symbol: "paintbrush.fill", enabled: session.plugins.creationEnabled) { openMode("creation") }
                .accessibilityIdentifier("lab-tile-creation")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-original-style-capability-grid")
    }

    private var actionHome: some View {
        VStack(alignment: .leading, spacing: HanlinMorphStyle.panelContentSpacing) {
            Text(hebrew ? "הוספת תוכן" : "Add content")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 9) {
                Button(action: openCamera) {
                    LabAttachmentTileLabel(title: hebrew ? "מצלמה" : "Camera", icon: "camera.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.images.count >= LabSession.photoLimit)
                .accessibilityIdentifier("lab-attach-camera")
                Button(action: openPhotos) {
                    LabAttachmentTileLabel(title: hebrew ? "תמונות" : "Photos", icon: "photo.on.rectangle")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.images.count >= LabSession.photoLimit)
                .accessibilityIdentifier("lab-attach-photos")
                Button {
                    closePanel()
                    showsFiles = true
                } label: {
                    LabAttachmentTileLabel(title: hebrew ? "קבצים" : "Files", icon: "doc.fill")
                }
                .buttonStyle(LabSolidPressStyle())
                .disabled(session.files.count >= 5)
                .accessibilityIdentifier("lab-attach-files")
            }
            Text(hebrew ? "הרחבות ויכולות" : "Extensions and capabilities")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            pluginHub
            Text(hebrew ? "יכולות המודל" : "Model capabilities")
                .font(HanlinTypography.caption.weight(.semibold)).foregroundStyle(.secondary)
            capabilityTiles
            Button { openMode("parameters") } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(HanlinMorphStyle.azure)
                    Text(hebrew ? "הגדרות המודל" : "Model parameters").font(HanlinTypography.subheadline.weight(.medium))
                    Spacer()
                    if session.plugins.parametersChanged { Image(systemName: "checkmark.circle.fill").foregroundStyle(HanlinMorphStyle.azure) }
                    Image(systemName: "chevron.forward").foregroundStyle(.secondary).font(.caption)
                }
                .foregroundStyle(.primary)
                .padding(12)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 13))
                .contentShape(Rectangle())
            }
            .buttonStyle(LabSolidPressStyle())
            .accessibilityIdentifier("lab-tile-parameters")
        }
    }

    private func openAttachment(_ item: LabAttachmentPreview) {
        switch item {
        case .image: attachmentPreview = item
        case .file(let file): filePreview = file
        }
    }

    private func activeItems(width: CGFloat) -> some View {
        LabActiveDrawerContent(hebrew: hebrew, images: session.images, files: session.files,
            store: session.plugins, width: max(0, width),
            onPreview: openAttachment,
            removeImage: session.removeImage, removeFile: session.removeFile,
            addPhoto: openPhotos, addCamera: openCamera,
            addFile: { closePanel(); if session.files.count < 5 { showsFiles = true } },
            editCapability: editAttachment, editMode: openMode, sendFrameStore: sendFrames)
            .hanlinSendFrame("source:drawer", store: sendFrames)
    }

    var body: some View {
        VStack(spacing: 0) {
        if showsResponseControls && session.showDemoControls {
            LabResponseControls(session: session, hebrew: hebrew)
            Divider()
        }
        GeometryReader { geo in
            let inputHeight = liquidFlightPart != nil
                ? (flightComposerFrame?.height ?? max(44, editorHeight) + 16 + accessoryHeight)
                : max(44, editorHeight) + 16 + accessoryHeight
            let hasDrawer = session.activeCount > 0 && LabDrawerGeometry.maximum(geo.size.height, input: inputHeight) >= LabDrawerGeometry.handle
            let natural = drawerNaturalHeight > 0 ? drawerNaturalHeight : naturalEstimate
            let drawerMaximum = min(natural, LabDrawerGeometry.maximum(geo.size.height, input: inputHeight))
            let drawerHeight = LabDrawerGeometry.height(available: geo.size.height, input: inputHeight,
                natural: natural, manual: drawerManualHeight)
            let automatic = LabDrawerGeometry.height(available: geo.size.height, input: inputHeight,
                natural: natural, manual: nil)
            let composerClearance = max(inputHeight + (hasDrawer && !isExpanded ? drawerHeight : 0) + 34, measuredChromeHeight + 8)
            let transcriptClearance = sendAnchorID == nil ? composerClearance :
                HanlinSendGeometry.reserve(viewport: geo.size.height, userHeight: sendUserHeight,
                                           replyHeight: sendReplyHeight, composer: composerClearance)
            HanlinChatView(shell: .init(id: "hanlin.standard", title: "Hanlin"),
                           showsComposerBackdrop: false) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(session.messages) { message in
                            let measuresSendHeight = message.id == sendAnchorID || message.id == sendReplyID
                            Group {
                                if session.isPendingResponse(message.id) {
                                    Color.clear.frame(height: 0).accessibilityHidden(true)
                                } else {
                                    LabMessageRow(message: message, session: session,
                                                  containerWidth: max(1, min(820, geo.size.width) - 32),
                                                  onOpenAttachment: openAttachment,
                                                  onOpenQuote: navigateToQuote,
                                                  sendFrameStore: message.id == sendAnchorID ? sendFrames : nil)
                                }
                            }
                                .hanlinSendFrame(message.id == sendAnchorID ? "target:row" : nil, store: sendFrames)
                                .onGeometryChange(for: CGFloat.self) { proxy in
                                    measuresSendHeight ? proxy.size.height : 0
                                } action: { height in
                                    guard height > 0 else { return }
                                    if message.id == sendAnchorID, abs(height-sendUserHeight) > 0.5 { sendUserHeight = height }
                                    if message.id == sendReplyID, abs(height-sendReplyHeight) > 0.5 { sendReplyHeight = height }
                                }
                                .opacity(flightID == message.id ? 0 : 1)
                                .accessibilityHidden(flightID == message.id)
                                .hanlinMotionInScrollViewport()
                                .id(message.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(16)
                    .padding(.bottom, transcriptClearance)
                    .frame(maxWidth: 820)
                    .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("lab-transcript-scroll")
                .hanlinSendFrame("viewport", store: sendFrames)
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.bottom, for: .alignment)
                .scrollPosition($transcriptPosition)
                .onScrollGeometryChange(for: ChatAutoFollowPosition.self) { geometry in
                    ChatAutoFollowPosition(layout: .init(
                        contentHeight: Double(geometry.contentSize.height),
                        viewportHeight: Double(geometry.containerSize.height),
                        topInset: Double(geometry.contentInsets.top),
                        bottomInset: Double(geometry.contentInsets.bottom)),
                        contentOffsetY: Double(geometry.contentOffset.y))
                } action: { old, new in
                    sendFrames.scrollSample = new
                    transcriptFollow.updatePosition(new)
                    // Only follow real live content changes. Historical remount
                    // and user-driven scrolling do not request a bottom jump.
                    if session.isResponseActive, !holdSendAnchor,
                       old.layout != new.layout {
                        transcriptFollow.scheduleScroll(animated: false) { _ in
                            transcriptPosition.scrollTo(edge: .bottom)
                        }
                    }
                }
                .onScrollPhaseChange { _, phase in
                    switch phase {
                    case .tracking, .interacting, .decelerating:
                        if holdSendAnchor {
                            holdSendAnchor = false
                            if let id = sendAnchorID ?? flightID { finishSendFlight(id) }
                        }
                        if !transcriptFollow.state.isUserInteracting {
                            transcriptFollow.userInteractionBegan()
                        }
                    case .idle:
                        transcriptFollow.userInteractionEnded()
                    default: break
                    }
                }
                .onChange(of: session.messages.count) { old, new in
                    if let id = sendAnchorID, !session.messages.contains(where: { $0.id == id }) { resetSendAnchor() }
                    if new > old {
                        if let id = sendAnchorID, session.messages.dropLast().last?.id == id {
                            transcriptFollow.pauseFollowing(reason: "sent-message-anchor")
                        } else {
                            resetSendAnchor()
                            transcriptFollow.beginRun()
                            transcriptPosition.scrollTo(edge: .bottom)
                        }
                    }
                }
                .task(id: sendAnchorID) {
                    if let id = sendAnchorID { await positionSentMessage(id) }
                }
                .onDisappear { resetSendAnchor(); transcriptFollow.invalidateLayout() }
                .overlay(alignment: .trailing) {
                    if showsMessageIndex && !isExpanded && flightID == nil && !messageIndexEntries.isEmpty {
                        VStack(alignment: .trailing,spacing: 8) {
                            HStack(spacing: 6) {
                                Button {
                                    indexAllMessages.toggle()
                                    indexSelection = nil
                                } label: {
                                    Image(systemName: indexAllMessages ? "text.bubble" : "person.crop.circle").frame(width: 44,height: 44).contentShape(Rectangle())
                                }
                                .accessibilityLabel(hebrew ? "שנה סינון הודעות" : "Change message filter")
                                .accessibilityIdentifier("lab-index-filter")
                                Button { showsMessageIndex = false } label: { Image(systemName: "xmark").frame(width: 44,height: 44).contentShape(Rectangle()) }
                                    .accessibilityLabel(hebrew ? "סגור ניווט" : "Close navigation")
                                    .accessibilityIdentifier("lab-index-close")
                            }
                            .buttonStyle(.plain).font(.caption)
                            LabOriginalMessageIndex(entries: messageIndexEntries,selection: $indexSelection,
                                hebrew: hebrew,onSelect: navigateToMessage)
                        }
                        .padding(.trailing,8)
                    }
                }
            } composer: {
                VStack(spacing: 0) {
                    HanlinMorphComposer(
                        isExpanded: $isExpanded, activePage: $activePage,
                        presentation: .init(isExpanded: isExpanded, activePage: activePage),
                        availableHeight: geo.size.height, accessoryHeight: 0,
                        inputHeight: inputHeight,
                        title: pageTitle,
                        subtitle: { page in
                            page == "plugins" ? (hebrew ? "בחר יכולת לשיחה" : "Choose a capability for this message") :
                            (page == nil ? (hebrew ? "בחר יכולת והמשך בשיחה" : "Choose a capability and continue") : "")
                        },
                        backIdentifier: { _ in "lab-composer-back" },
                        onOpen: {
                            pickerQuery = ""
                            pluginFilter = nil
                            focusedPlugin = nil
                            editingAttachmentID = nil
                        }, onBackgroundTap: {}, onToolbarHeightChange: { toolbarHeight = $0 },
                        onInputFrameChange: { frame in
                            sendFrames.record(frame, for: "source:composer")
                            if flightID != nil, flightLiveComposerFrame != frame {
                                flightLiveComposerFrame = frame
                            }
                        },
                        sendMaterial: liquidFlightPart.flatMap { part in
                            flightComposerFrame.map { frame in
                                AnyView(HanlinLiquidSendMaterial(part: part, composer: frame,
                                    progress: flightProgress, liveTargets: sendFrames).transition(.identity))
                            }
                        },
                        activeDrawer: hasDrawer ? HanlinOrganizerDrawer(height: drawerHeight,
                            naturalHeight: natural, maximumHeight: drawerMaximum,
                            automaticHeight: automatic, count: session.activeCount,
                            onResize: { drawerManualHeight = $0 },
                            onMeasure: { value in
                                if abs(value - drawerNaturalHeight) > 0.5 { drawerNaturalHeight = value }
                            }) {
                                activeItems(width: max(0, geo.size.width - 110))
                            } : nil,
                        activeDrawerPage: "active-items"
                    ) {
                        actionHome
                    } detail: { page in
                        if page == "plugins" {
                            LabBubblePluginPicker(store: session.plugins, hebrew: hebrew,
                                search: $pickerQuery, filter: $pluginFilter,
                                focusedPlugin: $focusedPlugin,
                                onSelection: consumeQuery, onClose: closePanel)
                        } else if page == "selection" {
                            selectionConfiguration
                        } else {
                            LabModePanel(store: session.plugins, page: page, hebrew: hebrew)
                        }
                    } input: {
                        VStack(alignment: .leading, spacing: 2) {
                            if !session.draft.quotes.isEmpty {
                                ScrollView {
                                    VStack(spacing: 5) {
                                        ForEach(session.draft.quotes) { quote in
                                            HanlinMessageQuoteView(quote: quote, onOpen: { navigateToQuote(quote) },
                                                onRemove: { session.draft.removeQuote(id: quote.id) })
                                        }
                                    }
                                }
                                .frame(maxHeight: min(CGFloat(session.draft.quotes.count) * 76, 152))
                                .accessibilityIdentifier("lab-draft-quotes")
                            }
                            if let query, !isExpanded { suggestions(query) }
                                NativeMultilineTextEditor(
                                    text: draft, textHeight: $editorHeight,
                                    placeholderText: labels.placeholder, minHeight: 38,
                                    maxHeight: 110, onSendMessage: send,
                                    onLifecycleEvent: { view, event in sendFrames.observeEditor(view, event: event) },
                                    readCurrentTextState: { session.draft.snapshot },
                                    onCapabilityQueryChange: { query = $0 },
                                    selectionRequest: selectionRequest)
                                    .frame(height: max(38, editorHeight))
                                    .frame(maxWidth: .infinity)
                                    .hanlinSendFrame("source:editor", store: sendFrames)
                            HanlinComposerControlLayout(spacing: 7, adjacentToModel: 1) {
                                LabOriginalModelControl(store:session.plugins,coordinator:modelPopup,hebrew:hebrew)
                                    .disabled(session.isResponseActive)
                                if session.plugins.selectedModel.supportsThinking {
                                    HanlinThinkingDepthButton(fraction:LabThinkingDepthControl.fraction(
                                        enabled:session.plugins.thinkingEnabled,length:session.plugins.thinkingLength),
                                        label:hebrew ? "עומק החשיבה" : "Thinking depth",
                                        value:LabThinkingDepthControl.label(session.plugins.thinkingEnabled ? session.plugins.thinkingLength : -1,hebrew:hebrew),
                                        controller:thinkingOverlay,onTap:toggleThinkingPanel)
                                        .accessibilityIdentifier("lab-thinking-shortcut")
                                        .disabled(session.isResponseActive)
                                }
                                Button(action: send) {
                                    Image(systemName: session.isResponseActive ? "stop.fill" : "arrow.up")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                        .background(HanlinMorphStyle.azure, in: Circle())
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(LabSolidPressStyle())
                                .opacity(!session.isResponseActive && !session.canSendDraft ? 0.38 : 1)
                                .disabled(!session.isResponseActive && !session.canSendDraft)
                                .accessibilityLabel(labels.send)
                                .accessibilityValue(liquidFrameDiagnostic)
                                .accessibilityIdentifier("lab-send")
                            }
                            .frame(height:44)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                }
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { value in
                    if value.isFinite && abs(value - measuredChromeHeight) > 1 { measuredChromeHeight = value }
                }
            }
            .hanlinThinkingOverlay(thinkingOverlay,
                enabled:session.plugins.selectedModel.supportsThinking && flightID == nil && !session.isResponseActive) {
                LabThinkingDepthControl(store:session.plugins,hebrew:hebrew,controller:thinkingOverlay)
                    #if targetEnvironment(simulator)
                    .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-LabThinkingOverlayFixture")
                        ? (thinkingOverlay.hasBackdrop ? "backdrop-ready" : "backdrop-unavailable") : "")
                    #endif
            }
            .overlay {
                if flightID != nil {
                    HanlinMessageSendTransition(parts: flightParts, progress: flightProgress,
                        composerFrame: flightLiveComposerFrame ?? flightComposerFrame,
                        sharedMaterial: liquidFlightPart != nil,
                        initialComposerFrame: flightComposerFrame, liveTargets: sendFrames)
                        .transition(.identity)
                }
            }
        }
        }
        .hanlinResponseMotion(session.responseMotion)
        .hanlinChatAppearance(session.demoAppearance)
        .toolbar {
            if showsResponseControls && session.messages.count >= 3 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsMessageIndex.toggle()
                        if showsMessageIndex {
                            indexSelection = transcriptPosition.viewID(type: UUID.self)
                        }
                    } label: {
                        Image(systemName: "list.bullet.rectangle")
                    }
                    .accessibilityLabel(hebrew ? "ניווט בין הודעות" : "Message navigation")
                    .accessibilityIdentifier("lab-message-index-toggle")
                    .disabled(flightID != nil)
                }
            }
        }
        .onChange(of: session.isResponseActive) { _, active in
            if active { closeThinkingPanel() }
        }
        .onChange(of: session.plugins.selectedModel) { _, model in
            if !model.supportsThinking { closeThinkingPanel() }
        }
        .onChange(of: session.pendingSendUserID) { old, new in
            if new == nil, let old, flightID == old { finishSendFlight(old) }
        }
        .onChange(of: session.activeCount) { old, new in
            if old == 0 || new == 0 {
                drawerNaturalHeight = 0
                drawerManualHeight = nil
            }
            if new == 0 && activePage == "active-items" { closePanel() }
        }
        .onChange(of: session.draftGeneration) { _, _ in
            drawerNaturalHeight = 0
            drawerManualHeight = nil
            editingAttachmentID = nil
        }
        .fullScreenCover(isPresented: $showsCamera) {
            LabCameraPicker { captured in
                showsCamera = false
                if let captured { session.addImage(captured) }
            }.ignoresSafeArea()
        }
        .alert(hebrew ? "מצלמה לא זמינה" : "Camera unavailable", isPresented: $cameraUnavailable) {
            Button(hebrew ? "אישור" : "OK", role: .cancel) {}
        } message: {
            Text(hebrew ? "אין מצלמה זמינה בסביבת ההדגמה הזו." : "No camera is available in this environment.")
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photos,
                      maxSelectionCount: max(1, LabSession.photoLimit - session.images.count), matching: .images)
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                let generation = session.draftGeneration
                Task { @MainActor in
                    for url in urls.prefix(max(0, 5 - session.files.count)) {
                        guard session.draftGeneration == generation, session.files.count < 5 else { break }
                        do {
                            let file = try await LabFileAttachment.importedCopy(url)
                            guard session.draftGeneration == generation, session.files.count < 5 else {
                                file.retire()
                                break
                            }
                            session.files.append(file)
                        } catch { attachmentError = error.localizedDescription }
                    }
                }
            case .failure(let error): attachmentError = error.localizedDescription
            }
        }
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            let generation = session.draftGeneration
            photos = []
            Task { @MainActor in
                for item in items {
                    guard session.draftGeneration == generation, session.images.count < LabSession.photoLimit else { break }
                    do {
                        if let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                           session.draftGeneration == generation {
                            session.addImage(image)
                        }
                    } catch { attachmentError = error.localizedDescription }
                }
            }
        }
        .fullScreenCover(item: $attachmentPreview) { preview in
            switch preview {
            case .image(let item): LabImageViewer(image: item.image, hebrew: hebrew)
            case .file(let file): LabQuickLook(file: file.url, hebrew: hebrew)
            }
        }
        .fullScreenCover(item: $filePreview) { file in
            LabQuickLook(file: file.url, hebrew: hebrew)
                .ignoresSafeArea()
        }
        .alert(hebrew ? "לא ניתן לצרף קובץ" : "Could not attach item",
               isPresented: Binding(get: { attachmentError != nil }, set: { if !$0 { attachmentError = nil } })) {
            Button(hebrew ? "אישור" : "OK", role: .cancel) { attachmentError = nil }
        } message: { Text(attachmentError ?? "") }
    }

    private func consumeQuery() {
        guard let query, let result = query.replacingToken(in: session.draft.text) else { return }
        session.draft.text = result
        selectionRequest = .init(text: result, range: query.selectionAfterReplacing(), ownerID: session.draft.snapshot.ownerID)
        self.query = nil
    }

    private func suggestions(_ query: HanlinComposerCapabilityQuery) -> some View {
        let plugins = session.plugins.matches(query.query, installedOnly: true).filter { session.plugins.isAvailable($0) }
        let matches: [LabPluginSelection] = plugins.flatMap { plugin -> [LabPluginSelection] in
            if query.query.isEmpty { return [.init(plugin: plugin, component: nil)] }
            var results: [LabPluginSelection] = []
            if plugin.title.localizedCaseInsensitiveContains(query.query) {
                results.append(.init(plugin: plugin, component: nil))
            }
            results += plugin.components.filter {
                [$0.title, $0.english, $0.hebrew].contains { $0.localizedCaseInsensitiveContains(query.query) }
            }.map { .init(plugin: plugin, component: $0) }
            return results
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(matches.prefix(4))) { item in
                    Button {
                        if !session.plugins.contains(item.plugin, item.component) {
                            _ = session.plugins.toggle(item.plugin, item.component)
                        }
                        consumeQuery()
                    } label: {
                        HStack(spacing: 6) {
                            LabPluginIcon(plugin: item.plugin, size: 26)
                            Text(item.title).font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 9).frame(height: 34)
                        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(LabSolidPressStyle())
                }
                Button {
                    openPlugins(query.query)
                } label: {
                    Label(hebrew ? "כל היכולות" : "All capabilities", systemImage: "magnifyingglass").font(.caption)
                        .padding(.horizontal, 10).frame(height: 34)
                        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                }
                .buttonStyle(LabSolidPressStyle())
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
        }
        .frame(height: 44)
        .accessibilityIdentifier("plugin-mention-suggestions")
    }
}


/// A real SDK consumer: menu/preview/action/selection UI all comes from shared
/// products. This fixture supplies only the operations its host actually owns.
@MainActor
private struct LabMessageRow: View {
    let message: LabMessage
    let session: LabSession
    let containerWidth: CGFloat
    let onOpenAttachment: (LabAttachmentPreview) -> Void
    var onOpenQuote: (HanlinMessageQuote) -> Void = { _ in }
    var sendFrameStore: HanlinSendFrameStore? = nil
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @State private var sourceSheet: LabSourceSheet?
    @State private var isActivityExpanded = false
    @State private var isSelecting = false
    @State private var selectAll = false
    @State private var selectedQuote: HanlinMessageQuote?

    private var sources: [HanlinSourceReference] {
        var seen = Set<String>()
        return (message.agentRun?.steps.flatMap(\.sourceItems) ?? []).compactMap { item in
            guard seen.insert(item.id).inserted else { return nil }
            return .init(id: item.id, title: item.displayTitle, url: item.url.flatMap(URL.init(string:)))
        }
    }

    private func citationProjection(_ text: String, namespace: String = "answer") -> HanlinCitationProjection {
        let anchors = sources.compactMap { item -> HanlinCitationAnchor? in
            guard let url = item.url else { return nil }
            let range = (text as NSString).range(of: "[source](\(url.absoluteString))")
            guard range.location != NSNotFound else { return nil }
            return .init(sourceID: item.id, range: range.location..<(range.location + range.length))
        }
        return .make(text: text, messageID: message.id, sources: sources, anchors: anchors,
            namespace: namespace, isComplete: !session.isCurrent(message.id))
    }

    private var identity: PresentationMessageIdentity {
        message.activityState?.identity ?? .init(appID: "hanlin.sdk.lab",
            conversationID: session.conversationID, messageID: message.id)
    }

    private var selectionDocument: String {
        OpenUIInlineParts.split(message.text, identity: identity, catalogs: [], isStreaming: session.isCurrent(message.id))
            .compactMap { part -> String? in
                if case .markdown(let text) = part.payload { return text }
                return nil
            }
            .joined(separator: "\n\n")
    }

    private var quoteSource: (navigation: LabQuoteNavigation, destination: LabQuoteDestination)? {
        guard let navigation = session.quoteNavigation,
              let destination = LabQuoteDestination(navigation.quote, conversationID: session.conversationID,
                messageID: message.id) else { return nil }
        return (navigation, destination)
    }

    private func openSelection() {
        selectedQuote = nil
        selectAll = false
        isSelecting = true
    }

    private var quoteMenuItems: [TextContextMenuItem] {
        guard !message.isUser else { return [] }
        return [.init(id: "hanlin.quote", title: HanlinQuoteCopyStrings.quote, image: UIImage(systemName: "quote.bubble"))]
    }

    private func selectionQuote(_ selection: MarkdownTextSelection, part: String? = nil) -> HanlinMessageQuote? {
        // The joined selection document has its own renderer and source IDs.
        HanlinMessageQuote(conversationID: session.conversationID,
            messageID: message.id, selection: selection, sourcePartID: part)
    }

    private func clipboardPayload() async -> HanlinRenderedClipboardPayload {
        if message.isUser { return HanlinRenderedMessageClipboard.selection(message.text) }
        // Apply the same citation projection that supplies the visible renderer.
        var labels: [String: String] = [:]
        let parts = OpenUIInlineParts.split(message.text, identity: identity,
            catalogs: message.activityState?.profile.catalogs.map(\.reference) ?? [], isStreaming: false)
        let projected = parts.map { part -> MessageRichPart in
            guard case .markdown(let text) = part.payload else { return part }
            let projection = citationProjection(text, namespace: message.activityState == nil ? "answer" : part.id)
            for group in projection.groups {
                labels[group.url.absoluteString] = group.sources.map(\.title).joined(separator: ", ")
            }
            return .init(id: part.id, identity: part.identity, streamOrder: part.streamOrder,
                catalogVersions: part.catalogVersions, payload: .markdown(projection.markdown), isComplete: part.isComplete)
        }
        return await HanlinRenderedMessageClipboard.payload(parts: projected,
            citationLabels: labels, renderedRichText: message.activityState?.renderedClipboardText(for: parts) ?? [:])
    }

    private func copyFullMessage() {
        Task { @MainActor in
            session.copyMessage(message.id, payload: await clipboardPayload())
        }
    }

    private func quoteFullMessage() {
        Task { @MainActor in
            let payload = await clipboardPayload()
            guard let quote = HanlinMessageQuote(conversationID: session.conversationID,
                messageID: message.id, text: payload.plainText) else { return }
            session.addQuote(quote)
        }
    }

    @ViewBuilder private func answerMarkdown(_ text: String, namespace: String = "answer", complete: Bool = false) -> some View {
        let projection = citationProjection(text, namespace: namespace)
        HanlinMessageMarkdownView(text: projection.markdown, citationGroups: projection.groups,
            contextMenuItems: quoteMenuItems,
            onSelectionAction: { id, selection in
                if id == "hanlin.quote", let quote = selectionQuote(selection, part: namespace) {
                    session.addQuote(quote)
                }
            },
            highlight: quoteSource.flatMap { source in
                source.destination == .part(namespace) ? source.navigation.quote.selectionHighlight : nil
            },
            isStreaming: !complete && session.isCurrent(message.id) && (session.isStreaming || session.demoStepping) && !message.isThinking,
            isLiveResponse: !complete && session.isCurrent(message.id) && !message.isThinking,
            retentionID: message.id.uuidString + ":" + namespace)
            .environment(\.chatMessageLongPressPreview, presentPreview)
            .environment(\.openURL, OpenURLAction { url in
                if let group = projection.groups.first(where: { $0.url == url }) {
                    sourceSheet = .init(sources: group.sources)
                    return .handled
                }
                return url.scheme == "https" ? .systemAction : .discarded
            })
    }

    @ViewBuilder private var answerContent: some View {
        if let state = message.activityState {
            let parts = OpenUIInlineParts.split(message.text, identity: state.identity,
                catalogs: state.profile.catalogs.map(\.reference), isStreaming: session.isCurrent(message.id))
            ForEach(parts, id: \.id) { part in
                switch part.payload {
                case .markdown(let text): answerMarkdown(text, namespace: part.id, complete: part.isComplete)
                case .openUI:
                    OpenUIBlock(part: part, state: state, configuration: message.usesEditorialStyle ? LabEditorialAssets.configuration :
                        .init(policy: .localPreview, onPreviewAction: { action in try session.receiveLocalOpenUIAction(action) })) { _ in
                        throw LabRichFixtureError.externalActionDisabled
                    }
                    .accessibilityIdentifier("lab-openui-result")
                }
            }
        } else { answerMarkdown(message.text) }
    }

    private var actions: HanlinMessageActions {
        var result = HanlinMessageActions(copy: { copyFullMessage() },
            select: openSelection,
            delete: { session.deleteMessage(message.id) })
        if !message.isUser {
            result.quote = { quoteFullMessage() }
        }
        return result
    }

    private var right: HorizontalAlignment { direction == .rightToLeft ? .leading : .trailing }
    private var rightAlignment: Alignment { Alignment(horizontal: right, vertical: .center) }

    private var sentMedia: [(id: UUID, image: UIImage, attachment: LabAttachmentPreview)] {
        message.imageAttachments.map { ($0.id, $0.image, .image($0)) }
        + message.fileAttachments.compactMap { file in
            file.imagePreview.map { (file.id, $0, .file(file)) }
        }
    }

    var body: some View {
        Group {
            if message.isUser {
                VStack(alignment: right, spacing: 7) {
                    ForEach(message.quotes) { quote in
                        HanlinMessageQuoteView(quote: quote, onOpen: { onOpenQuote(quote) })
                            .frame(maxWidth: min(420, containerWidth * 0.85))
                    }
                    if !message.selections.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(message.selections) { item in
                                    let config = message.selectedConfigurations.first { $0.reference == item.descriptor.reference }
                                    LabSelectionChip(item: item, hebrew: direction == .rightToLeft)
                                        .hanlinSendFrame(config.map { "target:capability:" + $0.id.uuidString },
                                            store: sendFrameStore)
                                }
                            }
                            .frame(minWidth: containerWidth, alignment: rightAlignment)
                        }
                        .accessibilityIdentifier("sent-plugin-snapshot")
                    }
                    if !sentMedia.isEmpty {
                        HanlinMessageImageAttachments(images: sentMedia.map(\.image),
                            onOpen: { image in
                                if let item = sentMedia.first(where: { $0.image === image }) {
                                    onOpenAttachment(item.attachment)
                                }
                            }, copyImage: { UIPasteboard.general.image = $0 },
                            inlineMaxWidth: min(420, containerWidth * 0.72),
                            sendFrameKeys: sentMedia.map { "target:" + $0.id.uuidString },
                            sendFrameStore: sendFrameStore)
                    }
                    ForEach(message.fileAttachments.filter { $0.imagePreview == nil }) { file in
                        LabSentFileRow(file: file, width: min(260, containerWidth * 0.72)) {
                            onOpenAttachment(.file(file))
                        }
                        .hanlinSendFrame("target:" + file.id.uuidString, store: sendFrameStore)
                    }
                    if !message.text.isEmpty {
                        HanlinUserMessageBubble(text: message.text, containerWidth: containerWidth, physicalRight: true,
                            sendFrameKey: sendFrameStore == nil ? nil : "target:text", sendFrameStore: sendFrameStore) {
                            HanlinMessageActionMenu(actions: actions.userMenu)
                        }
                        .layoutPriority(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: rightAlignment)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("lab-sent-message")
            } else {
                HanlinAssistantMessageBubble(isResponding: session.isCurrent(message.id)) {
                    if let run = message.agentRun {
                        HanlinAgentActivityView(snapshot: .init(run: HanlinPublicWorkPlan(run: run).activityOutsidePlan(in: run),
                            isActive: session.isCurrent(message.id),
                            hasAnswerText: run.finalAnswerStartedAt != nil),
                            isExpanded: $isActivityExpanded,
                            toolApproval: session.approval(for: message.id),
                            messageState: message.activityState)
                            .equatable()
                            .hanlinOrbDisplayConfiguration(.init(size: session.demoOrbSize,
                                particles: Int(session.demoParticles), displayStartedAt: message.responseStartedAt,
                                stoppedAt: session.isCurrent(message.id) ? session.demoPausedAt : nil))
                            .environment(\.hanlinActivityBranchVisible,
                                !(session.isCurrent(message.id) && session.demoPaused))
                    }
                    if let run = message.agentRun {
                        HanlinWorkPlanTimeline(plan: HanlinPublicWorkPlan(run: run),hebrew: direction == .rightToLeft)
                    }
                    if !message.text.isEmpty {
                        answerContent
                    }
                    if let form = message.a2uiSession {
                        HanlinA2UIResultView(session: form)
                            .accessibilityIdentifier("lab-a2ui-result")
                    }
                    if !sources.isEmpty && !session.isCurrent(message.id) {
                        HanlinSourcesButton(sources: sources,
                            title: direction == .rightToLeft ? "מקורות" : "Sources") {
                            sourceSheet = .init(sources: sources)
                        }
                    }
                    if !message.text.isEmpty {
                        HanlinMessageActionBar(actions: actions,
                            state: .init(isCopied: message.isCopied, copyFeedback: message.copyFeedback))
                    }
                    if message.showsResponsePhotos {
                        LabMotionPhotos(replay: message.photoReplay, presentation: message.photoPresentation)
                    }
                    if let notice = message.responseNotice {
                        Text(notice).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .sheet(item: $sourceSheet) { sheet in
            HanlinSourcesList(sources: sheet.sources,
                title: direction == .rightToLeft ? "מקורות לדוגמה" : "Sample sources") { source in
                    guard let url = source.url, url.scheme == "https" else { return }
                    openURL(url)
                }
        }
        .onChange(of: quoteSource?.navigation.id, initial: true) {
            if quoteSource?.destination == .selectionSheet { openSelection() }
        }
        .task(id: quoteSource?.navigation.id) {
            guard let id = quoteSource?.navigation.id else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled && session.quoteNavigation?.id == id { session.quoteNavigation = nil }
        }
        .background {
            if quoteSource?.destination == .message {
                RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.08))
            }
        }
        .sheet(isPresented: $isSelecting) {
            let source = selectionDocument
            HanlinMessageSelectionView(text: source, shouldSelectAll: $selectAll,
                isCopied: message.isCopied, copy: {
                    if let selection = selectedQuote {
                        session.copyMessage(message.id, payload: HanlinRenderedMessageClipboard.selection(selection.text))
                    } else { copyFullMessage() }
                }, quote: message.isUser ? nil : {
                    if let selection = selectedQuote { session.addQuote(selection); isSelecting = false }
                }, canQuote: selectedQuote != nil) {
                HanlinMessageMarkdownView(text: source,
                    contextMenuItems: quoteMenuItems,
                    onSelectionAction: { id, selection in
                        if id == "hanlin.quote", let quote = selectionQuote(selection) {
                            session.addQuote(quote)
                            isSelecting = false
                        }
                    },
                    onSelectionChanged: { selection in selectedQuote = selectionQuote(selection) },
                    highlight: quoteSource.flatMap { source in
                        source.destination == .selectionSheet ? source.navigation.quote.selectionHighlight : nil
                    }, documentSelectionMode: true, selectAllRequest: $selectAll)
            }
        }
    }

    private func presentPreview(from source: UIView, at point: CGPoint) {
        HanlinMessagePreviewPresenter.present(from: source, at: point,
            preferredWidth: containerWidth - 32,
            style: .init(locale: locale, layoutDirection: direction,
                         colorScheme: colorScheme, dynamicTypeSize: dynamicTypeSize),
            actions: actions.assistantMenu()) {
            HanlinMessageMarkdownView(text: message.text)
        }
    }
}
