#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation

@MainActor
@Observable
final class HanlinAppleMessageComposeController {
    typealias Preparation = @MainActor (HanlinAppleMessageComposeRequest, [HanlinAppleResourceInput]) async throws -> HanlinAppleMessageComposePresentation
    typealias CapabilitiesProvider = @MainActor () -> HanlinAppleMessageComposeCapabilities

    private(set) var request: HanlinAppleMessageComposeRequest
    private(set) var capabilities: HanlinAppleMessageComposeCapabilities?
    private(set) var presentation: HanlinAppleMessageComposePresentation?
    private(set) var lastReceipt: HanlinAppleMessageComposeReceipt?
    private(set) var selectedFileNames: [Int: String] = [:]
    private(set) var errorMessage: String?
    let hasInitialDraft: Bool

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let prepare: Preparation
    @ObservationIgnored private let readCapabilities: CapabilitiesProvider
    @ObservationIgnored private var inputs: [Int: HanlinAppleResourceInput] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var receiptOwner: UUID?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false

    private(set) var isWorking = false
    var canInteract: Bool { !session.isClosed && isVisible && isForeground && isActive && !isWorking && presentation == nil }
    var missingAttachmentCount: Int { (request.attachments ?? []).filter { inputs[$0.inputIndex] == nil }.count }
    var channelIsAvailable: Bool {
        guard let capabilities else { return false }
        return request.channel == .mail ? capabilities.canSendMail : capabilities.canSendText
    }
    var canCompose: Bool { canInteract && channelIsAvailable && missingAttachmentCount == 0 }

    /// Test closures observe lifecycle admission only; they are not route data,
    /// permission providers or replacements for the native MessageUI service.
    init(context: NativeAppContext, preparation: Preparation? = nil,
         capabilities: CapabilitiesProvider? = nil) throws {
        let initial = try HanlinAppleMessageComposeRoute.request(from: context.initialRoute)
        if let initial { request = initial }
        else { request = try .init(operation: .prepareMail) }
        hasInitialDraft = initial != nil
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleMessageComposeRoute.appID else {
            throw HanlinAppleMessageComposeRoute.Failure.invalidSession
        }
        let platform = context.platform
        let host = platform.hostServices
        guard platform.appID == session.appID, host.context.appID?.rawValue == session.appID,
              host.context.appSessionID.rawValue == session.id.uuidString.lowercased(),
              host.context.canPresentUI else { throw HanlinAppleMessageComposeRoute.Failure.invalidSession }
        self.session = session
        readCapabilities = capabilities ?? { HanlinAppleMessageComposeService.capabilities() }
        prepare = preparation ?? { request, inputs in
            try await HanlinHostServicesBroker.shared.systemServices.prepareMessageComposition(
                request, authorizedInputs: inputs, context: host.context)
        }
    }

    func open() { refreshAvailability() }

    func refreshAvailability() {
        guard !session.isClosed, isVisible, isForeground else { return }
        capabilities = readCapabilities()
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        isVisible = visible; isForeground = foreground; isActive = active
        if !visible || !foreground {
            invalidate()
        } else if !active, isWorking {
            task?.cancel()
        }
    }

    func chooseChannel(_ channel: HanlinAppleMessageComposeChannel) {
        guard canInteract, !hasInitialDraft else { return }
        do {
            request = try .init(operation: channel == .mail ? .prepareMail : .prepareMessage)
            errorMessage = nil
        } catch { errorMessage = RuntimeL10n.appleNative("messageComposeNative.invalidRequest") }
    }

    /// Called only with a URL returned by the current native file importer.
    /// No route string is converted to a URL or a filesystem permission.
    func selectAttachment(_ url: URL, inputIndex: Int) {
        guard canInteract, url.isFileURL,
              request.attachments?.contains(where: { $0.inputIndex == inputIndex }) == true else { return }
        inputs[inputIndex] = .fileURL(url)
        selectedFileNames[inputIndex] = url.lastPathComponent
        errorMessage = nil
    }

    func selectionFailed() {
        errorMessage = RuntimeL10n.appleNative("messageComposeNative.operationFailed")
    }

    func clearAttachment(inputIndex: Int) {
        guard canInteract else { return }
        inputs[inputIndex] = nil
        selectedFileNames[inputIndex] = nil
    }

    /// This is the sole path from a visible explicit button to native preparation.
    /// Opening, rendering, refreshing and returning from background never call it.
    func compose() {
        guard canInteract else { return }
        refreshAvailability()
        guard channelIsAvailable else {
            errorMessage = RuntimeL10n.appleNative(request.channel == .mail
                ? "messageComposeNative.mailUnavailable" : "messageComposeNative.messageUnavailable")
            return
        }
        guard missingAttachmentCount == 0 else {
            errorMessage = RuntimeL10n.appleNative("messageComposeNative.missingAttachment")
            return
        }
        let sealedRequest = request
        let authorizedInputs = (0..<(request.attachments?.count ?? 0)).compactMap { inputs[$0] }
        let token = UUID()
        generation = token
        isWorking = true
        errorMessage = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil; self.generation = nil; self.isWorking = false
                }
            }
            do {
                try self.requireCurrent(token)
                let prepared = try await self.prepare(sealedRequest, authorizedInputs)
                do {
                    try self.requireCurrent(token)
                    guard prepared.request == sealedRequest else {
                        throw HanlinAppleMessageComposeRoute.Failure.invalidResponse
                    }
                    prepared.completion = { [weak self, weak prepared] receipt in
                        guard let self, let prepared, self.receiptOwner == prepared.id else { return }
                        self.lastReceipt = receipt
                        if self.presentation === prepared { self.presentation = nil }
                    }
                    self.receiptOwner = prepared.id
                    self.lastReceipt = prepared.receipt
                    self.presentation = prepared
                } catch {
                    prepared.invalidate()
                    throw error
                }
            } catch {
                guard self.generation == token else { return }
                if !(error is CancellationError), !self.session.isClosed, self.isVisible, self.isForeground {
                    self.errorMessage = Self.message(for: error)
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    func composerDidDismiss() {
        presentation?.invalidate()
        presentation = nil
    }

    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        invalidate()
    }

    func waitForCurrentOperation() async { await task?.value }

    private func invalidate() {
        task?.cancel()
        presentation?.invalidate()
        presentation = nil
        inputs.removeAll()
        selectedFileNames.removeAll()
        capabilities = nil
    }

    private func requireCurrent(_ token: UUID) throws {
        try Task.checkCancellation()
        guard generation == token, !session.isClosed, isVisible, isForeground, isActive else {
            throw CancellationError()
        }
    }

    private static func message(for error: Error) -> String {
        guard let native = error as? HanlinAppleMessageComposeError else {
            return RuntimeL10n.appleNative("messageComposeNative.operationFailed")
        }
        let key: String
        switch native {
        case .unavailable(.mail): key = "mailUnavailable"
        case .unavailable(.message): key = "messageUnavailable"
        case .unsupportedSubject: key = "subjectUnsupported"
        case .unsupportedAttachments: key = "attachmentsUnsupported"
        case .unsupportedAttachmentType: key = "attachmentUnsupported"
        case .attachmentTooLarge: key = "attachmentTooLarge"
        case .attachmentRejected: key = "attachmentRejected"
        case .invalidRequest: key = "invalidRequest"
        }
        return RuntimeL10n.appleNative("messageComposeNative." + key)
    }
}
#endif
