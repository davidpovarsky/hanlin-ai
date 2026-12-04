#if os(iOS) && !targetEnvironment(macCatalyst)
import Foundation
import Observation
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// A nonserializable presenter seam for the original host. Its provider must
/// already possess UI authority and revalidate its immutable owner on every
/// use. A headless agent context is never copied with canPresentUI changed.
@MainActor
struct HanlinAppleScreenCapturePresentation {
    let originalContext: HanlinHostCallContext
    private let ownerID: String
    private let current: @MainActor @Sendable () throws -> HanlinHostCallContext

    init(current: @escaping @MainActor @Sendable () throws -> HanlinHostCallContext) throws {
        let context = try current()
        guard context.canPresentUI else { throw HanlinAppleScreenCaptureRoute.Failure.invalidSession }
        ownerID = try HanlinSystemServicesBroker.screenCaptureOwnerID(context)
        originalContext = context; self.current = current
    }

    func requireContext() throws -> HanlinHostCallContext {
        let context = try current()
        guard context.canPresentUI, try HanlinSystemServicesBroker.screenCaptureOwnerID(context) == ownerID else {
            throw HanlinAppleScreenCaptureRoute.Failure.invalidSession
        }
        return context
    }
}

struct HanlinAppleScreenCaptureDraft {
    var source: HanlinScreenCaptureSource = .currentApplication
    var backend: HanlinScreenCaptureBackend = .screenCaptureKit
    var capturesAudio = false
    var showsMicrophoneControl = false
    var allowsBackgroundCapture = false
    var samplingIntervalSeconds = 1.0
    var maximumPixels = ""
    var width = ""
    var height = ""
    var typeIdentifier = ""
    var videoCodec = ""
    var mixesAudioWithMicrophone = true
    var clipSeconds = 15.0
    var recognitionLanguages = ""

    init(request: HanlinScreenCaptureRequest? = nil) {
        guard let request else { return }
        source = request.source ?? source; backend = request.backend ?? backend
        capturesAudio = request.capturesAudio ?? capturesAudio
        showsMicrophoneControl = request.showsMicrophoneControl ?? showsMicrophoneControl
        allowsBackgroundCapture = request.allowsBackgroundCapture ?? allowsBackgroundCapture
        samplingIntervalSeconds = request.samplingIntervalSeconds ?? samplingIntervalSeconds
        maximumPixels = request.maximumPixelCount.map(String.init) ?? ""
        width = request.width.map(String.init) ?? ""; height = request.height.map(String.init) ?? ""
    }

    func request(_ operation: HanlinScreenCaptureOperation, sessionID: UUID?) throws -> HanlinScreenCaptureRequest {
        var request = HanlinScreenCaptureRequest(operation: operation, sessionID:
            [.capabilities, .requestSelection].contains(operation) ? nil : sessionID)
        switch operation {
        case .requestSelection:
            request.source = source; request.backend = backend
            request.capturesAudio = capturesAudio; request.showsMicrophoneControl = showsMicrophoneControl
            request.allowsBackgroundCapture = allowsBackgroundCapture; request.samplingIntervalSeconds = samplingIntervalSeconds
            request.maximumPixelCount = try positiveInteger(maximumPixels)
            request.width = try positiveInteger(width); request.height = try positiveInteger(height)
        case .startRecording:
            request.typeIdentifier = typeIdentifier.isEmpty ? nil : typeIdentifier
            request.videoCodec = videoCodec.isEmpty ? nil : videoCodec
            request.mixesAudioWithMicrophone = mixesAudioWithMicrophone
        case .exportClip: request.durationSeconds = clipSeconds
        case .recognizeText:
            let languages = recognitionLanguages.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            request.recognitionLanguages = recognitionLanguages.isEmpty ? nil : languages
        default: break
        }
        try request.validate(); return request
    }

    private func positiveInteger(_ text: String) throws -> Int? {
        guard !text.isEmpty else { return nil }
        guard let value = Int(text), value > 0 else {
            throw HanlinHostServiceError.invalidRequest("Enter a positive whole number or leave the optional field empty.")
        }
        return value
    }
}

@MainActor
@Observable
final class HanlinAppleScreenCaptureController {
    var draft: HanlinAppleScreenCaptureDraft
    private(set) var result: HanlinScreenCaptureResult?
    private(set) var capabilities: HanlinScreenCaptureCapabilities?
    private(set) var outputs: [HanlinAppleScreenCaptureHostOutput] = []
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    private(set) var isEnding = false
    private(set) var responseJSON: String?
    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let presentation: HanlinAppleScreenCapturePresentation
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var ending: Task<Void, Never>?
    @ObservationIgnored private var lifetime: Task<Void, Never>?
    @ObservationIgnored private var workToken: UUID?
    @ObservationIgnored private var endingToken: UUID?
    @ObservationIgnored private var lifetimeToken: UUID?
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var visible = false

    var canSelect: Bool {
        !isWorking && !isEnding && [.idle, .stopped, .cancelled].contains(result?.status.phase ?? .idle)
    }
    var isCapturing: Bool { result?.status.phase == .capturing }
    var canEnd: Bool {
        result?.status.sessionID != nil && ![.stopped, .cancelled].contains(result?.status.phase ?? .idle)
    }

    init(context: NativeAppContext, trustedPresentation: HanlinAppleScreenCapturePresentation? = nil) throws {
        guard let session = context.session, !session.isClosed, session.appID == HanlinAppleScreenCaptureRoute.appID else {
            throw HanlinAppleScreenCaptureRoute.Failure.invalidSession
        }
        self.session = session
        if let trustedPresentation { presentation = trustedPresentation }
        else {
            let platform = context.platform, host = platform.hostServices
            guard platform.appID == session.appID, host.context.appID?.rawValue == session.appID,
                  host.context.appSessionID.rawValue == session.id.uuidString.lowercased() else {
                throw HanlinAppleScreenCaptureRoute.Failure.invalidSession
            }
            presentation = try .init {
                guard !session.isClosed else { throw HanlinAppleScreenCaptureRoute.Failure.invalidSession }
                return host.context
            }
        }
        draft = .init(request: try HanlinAppleScreenCaptureRoute.request(from: context.initialRoute))
        _ = try presentation.requireContext()
    }

    func appear() {
        visible = true
        guard lifetime == nil else { return }
        let original = presentation.originalContext
        lifetime = Task { [weak self] in
            await withTaskCancellationHandler {
                while !Task.isCancelled {
                    guard let self, !self.session.isClosed, self.visible else { return }
                    await self.refreshStatus()
                    do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                }
            } onCancel: {
                Task { await HanlinHostServicesBroker.shared.systemServices.cancelScreenCapture(context: original) }
            }
        }
        lifetimeToken = session.track(lifetime!)
        if capabilities == nil { submit(.capabilities) }
    }

    func disappear() {
        visible = false; epoch += 1
        lifetime?.cancel(); lifetime = nil
        if let lifetimeToken { session.finishTask(lifetimeToken); self.lifetimeToken = nil }
        work?.cancel(); ending?.cancel()
        let original = presentation.originalContext
        Task { await HanlinHostServicesBroker.shared.systemServices.cancelScreenCapture(context: original) }
    }

    func backgrounded() {
        // System consent may make the scene inactive. Only real backgrounding
        // revokes a foreground-only capture. Native drivers enforce this too.
        if result?.status.allowsBackgroundCapture != true, canEnd { submit(.cancel) }
    }

    func submit(_ operation: HanlinScreenCaptureOperation) {
        let isTerminal = operation == .stop || operation == .cancel
        guard visible, !session.isClosed else { return }
        guard isTerminal ? !isEnding : (!isWorking && !isEnding) else {
            errorMessage = HanlinAppleScreenCaptureRoute.Failure.busy.localizedDescription; return
        }
        do {
            let request = try draft.request(operation, sessionID: result?.status.sessionID)
            _ = try presentation.requireContext()
            epoch += 1; let invocation = epoch
            if isTerminal { isEnding = true } else { isWorking = true }
            errorMessage = nil
            let task = Task { [weak self] in
                guard let self else { return }
                defer {
                    if isTerminal {
                        if let token = self.endingToken { self.session.finishTask(token) }
                        self.endingToken = nil; self.ending = nil; self.isEnding = false
                    } else {
                        if let token = self.workToken { self.session.finishTask(token) }
                        self.workToken = nil; self.work = nil; self.isWorking = false
                    }
                }
                do {
                    let original = try self.presentation.requireContext()
                    let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
                        operationID: "screen_capture." + operation.rawValue,
                        parametersJSON: try HanlinSystemServicesBroker.screenCaptureJSON(request), context: original)
                    let decoded = try Self.decode(json)
                    // Save acknowledged receipts even if Stop overtook an older
                    // frame operation. Do not overwrite a newer native status.
                    self.appendOutputs(decoded.outputs)
                    if self.visible, !self.session.isClosed, invocation == self.epoch {
                        _ = try self.presentation.requireContext()
                        self.result = decoded.result; self.responseJSON = json
                        if let capabilities = decoded.result.capabilities { self.capabilities = capabilities }
                    }
                } catch is CancellationError { }
                catch {
                    if self.visible, invocation == self.epoch { self.errorMessage = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
                }
            }
            if isTerminal { ending = task; endingToken = session.track(task) }
            else { work = task; workToken = session.track(task) }
        } catch { errorMessage = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
    }

    private func refreshStatus() async {
        guard !isWorking, !isEnding, let sessionID = result?.status.sessionID else { return }
        let invocation = epoch
        do {
            let original = try presentation.requireContext()
            let request = HanlinScreenCaptureRequest(operation: .status, sessionID: sessionID)
            let json = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
                operationID: "screen_capture.status", parametersJSON: try HanlinSystemServicesBroker.screenCaptureJSON(request), context: original)
            let decoded = try Self.decode(json)
            guard visible, !session.isClosed, invocation == epoch, !Task.isCancelled else { return }
            _ = try presentation.requireContext()
            result?.status = decoded.result.status
        } catch is CancellationError { }
        catch {
            if visible, invocation == epoch { errorMessage = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        }
    }

    func verifiedFileURL(_ file: NativeUIFileReference) async throws -> URL {
        guard visible, !session.isClosed, outputs.contains(where: { $0.file == file }) else {
            throw HanlinAppleScreenCaptureRoute.Failure.outputNotOwned
        }
        let original = try presentation.requireContext()
        let ownership: (NativeUIFileScope, String?) = switch original.storageScope {
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .agent: (.agent, nil)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        guard file.scope == ownership.0, file.ownerID == ownership.1, file.area == .documents,
              file.scope != .agent || file.agentWorkspace == original.agentWorkspace else {
            throw HanlinAppleScreenCaptureRoute.Failure.outputNotOwned
        }
        let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath, area: .documents,
            context: original, expectedByteCount: file.byteCount, expectedSHA256: file.sha256)
        defer { try? snapshot.handle.close() }
        try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
        _ = try presentation.requireContext()
        guard visible, !session.isClosed else { throw HanlinAppleScreenCaptureRoute.Failure.invalidSession }
        return snapshot.url
    }

    private func appendOutputs(_ new: [HanlinAppleScreenCaptureHostOutput]) {
        for output in new {
            if let file = output.file, outputs.contains(where: { $0.file == file }) { continue }
            outputs.append(output)
        }
    }
    private static func decode(_ json: String) throws -> (result: HanlinScreenCaptureResult, outputs: [HanlinAppleScreenCaptureHostOutput]) {
        struct HostFields: Decodable { var hostOutputs: [HanlinAppleScreenCaptureHostOutput]? }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let data = Data(json.utf8)
        return (try decoder.decode(HanlinScreenCaptureResult.self, from: data),
                try decoder.decode(HostFields.self, from: data).hostOutputs ?? [])
    }
}
#endif
