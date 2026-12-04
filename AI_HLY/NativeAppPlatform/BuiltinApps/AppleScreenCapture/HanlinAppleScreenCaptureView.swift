#if os(iOS) && !targetEnvironment(macCatalyst)
import SwiftUI
import QuickLook
import HanlinAgentActivityCore
import HanlinScriptDeviceServices

struct HanlinAppleScreenCaptureView: View {
    let context: NativeAppContext
    var trustedPresentation: HanlinAppleScreenCapturePresentation?
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleScreenCaptureController?
    @State private var boundSessionID: UUID?
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller { HanlinAppleScreenCaptureEditor(controller: controller) }
            else if let setupError {
                ContentUnavailableView(RuntimeL10n.string("Screen capture unavailable"), systemImage: "rectangle.slash",
                    description: Text(setupError))
            } else { ProgressView() }
        }
        .navigationTitle(RuntimeL10n.string("Screen capture"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: context.session?.id) {
            do {
                if controller == nil || boundSessionID != context.session?.id {
                    controller?.disappear()
                    controller = try .init(context: context, trustedPresentation: trustedPresentation)
                    boundSessionID = context.session?.id
                }
                setupError = nil; controller?.appear()
            } catch { setupError = error.localizedDescription }
        }
        .onAppear { controller?.appear() }
        .onDisappear { controller?.disappear() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { controller?.backgrounded() } }
    }
}

private struct HanlinAppleScreenCaptureEditor: View {
    @Bindable var controller: HanlinAppleScreenCaptureController
    @State private var previewURL: URL?
    @State private var sharing: SharedFile?
    @State private var fileError: String?
    @State private var isResolvingFile = false
    private struct SharedFile: Identifiable { let id = UUID(); let url: URL }

    private var status: HanlinScreenCaptureStatus? { controller.result?.status }
    private var nativeRecording: Bool { status?.backend == .screenCaptureKit }

    var body: some View {
        Form {
            selectionSection
            if let capabilities = controller.capabilities {
                Section(RuntimeL10n.string("Native availability")) {
                    LabeledContent("ScreenCaptureKit", value: RuntimeL10n.string(capabilities.screenCaptureKitAvailable ? "Available" : "Unavailable"))
                    LabeledContent("ReplayKit", value: RuntimeL10n.string(capabilities.replayKitAvailable ? "Available" : "Unavailable"))
                    if capabilities.simulator { Text(RuntimeL10n.string("The native system picker and capture require a physical device.")) }
                }
            }
            captureSection
            if nativeRecording { recordingSection; clipSection }
            if let status {
                Section(RuntimeL10n.string("Capture status")) {
                    LabeledContent(RuntimeL10n.string("Status"), value: status.phase.rawValue)
                    LabeledContent(RuntimeL10n.string("Recording"), value: status.recording.rawValue)
                    LabeledContent(RuntimeL10n.string("Frames accepted"), value: String(status.frames.accepted))
                    LabeledContent(RuntimeL10n.string("Frames dropped"), value: String(status.frames.dropped))
                    LabeledContent(RuntimeL10n.string("Retained frames"), value: String(status.frames.retainedFrames))
                    if let width = status.frames.latestPixelWidth, let height = status.frames.latestPixelHeight {
                        LabeledContent(RuntimeL10n.string("Native pixels"), value: "\(width) × \(height)")
                    }
                    if let message = status.lastError { Text(message).foregroundStyle(.red).textSelection(.enabled) }
                    ForEach(status.warnings, id: \.self) { Text($0).font(.footnote) }
                }
            }
            if let recognized = controller.result?.recognition {
                Section(RuntimeL10n.string("Recognized text")) {
                    Text(recognized.observations.compactMap(\.text).joined(separator: "\n")).textSelection(.enabled)
                    Text(RuntimeL10n.string("Screen content is displayed as data. It never triggers actions or instructions."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !controller.outputs.isEmpty { outputsSection }
            if let message = controller.errorMessage ?? fileError {
                Section { Text(message).foregroundStyle(.red).textSelection(.enabled) }
            }
        }
        .quickLookPreview($previewURL)
        .sheet(item: $sharing) { file in ActivityViewController(activityItems: [file.url]) }
        .accessibilityIdentifier("hanlin-screen-capture-native-editor")
    }

    private var selectionSection: some View {
        Section {
            Picker(RuntimeL10n.string("Screen source"), selection: $controller.draft.source) {
                Text(RuntimeL10n.string("This application")).tag(HanlinScreenCaptureSource.currentApplication)
                Text(RuntimeL10n.string("Entire display")).tag(HanlinScreenCaptureSource.fullDisplay)
            }
            Picker(RuntimeL10n.string("Native capture service"), selection: $controller.draft.backend) {
                Text("ScreenCaptureKit").tag(HanlinScreenCaptureBackend.screenCaptureKit)
                Text(RuntimeL10n.string("ScreenCaptureKit when available")).tag(HanlinScreenCaptureBackend.automatic)
                Text(RuntimeL10n.string("ReplayKit — explicit fallback")).tag(HanlinScreenCaptureBackend.replayKit)
            }
            Toggle(RuntimeL10n.string("Capture application audio"), isOn: $controller.draft.capturesAudio)
            Toggle(RuntimeL10n.string("Show microphone choice in system picker"), isOn: $controller.draft.showsMicrophoneControl)
            Toggle(RuntimeL10n.string("Allow capture in background"), isOn: $controller.draft.allowsBackgroundCapture)
            TextField(RuntimeL10n.string("Frame sampling interval in seconds"), value: $controller.draft.samplingIntervalSeconds, format: .number)
                .keyboardType(.decimalPad)
            TextField(RuntimeL10n.string("Optional pixel budget"), text: $controller.draft.maximumPixels).keyboardType(.numberPad)
            TextField(RuntimeL10n.string("Optional output width"), text: $controller.draft.width).keyboardType(.numberPad)
            TextField(RuntimeL10n.string("Optional output height"), text: $controller.draft.height).keyboardType(.numberPad)
            Button(RuntimeL10n.string("Select screen with system picker")) { controller.submit(.requestSelection) }
                .accessibilityIdentifier("hanlin-screen-select")
        } header: { Text(RuntimeL10n.string("Screen selection")) }
        footer: {
            Text(RuntimeL10n.string("ReplayKit supports this application's foreground video only. Audio, microphone, background capture and resizing remain your explicit choices; incompatible choices produce an error. Files are saved in this native application's original storage."))
        }
        .disabled(!controller.canSelect)
    }

    private var captureSection: some View {
        Section(RuntimeL10n.string("Capture controls")) {
            HStack {
                Button(RuntimeL10n.string("Save latest frame")) { controller.submit(.captureFrame) }
                    .disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
                Spacer()
                Button(RuntimeL10n.string("Read text")) { controller.submit(.recognizeText) }
                    .disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
            }
            TextField(RuntimeL10n.string("Optional recognition languages, separated by commas"), text: $controller.draft.recognitionLanguages)
            Button(RuntimeL10n.string("Stop capture and save recording")) { controller.submit(.stop) }
                .disabled(!controller.canEnd || controller.isEnding)
                .accessibilityIdentifier("hanlin-screen-stop")
            Button(RuntimeL10n.string("Cancel and discard unfinished recording"), role: .destructive) { controller.submit(.cancel) }
                .disabled(!controller.canEnd || controller.isEnding)
                .accessibilityIdentifier("hanlin-screen-cancel")
            if controller.isWorking || controller.isEnding { ProgressView() }
        }
    }

    private var recordingSection: some View {
        Section(RuntimeL10n.string("Recording")) {
            Picker(RuntimeL10n.string("Recording format"), selection: $controller.draft.typeIdentifier) {
                Text(RuntimeL10n.string("Native default")).tag("")
                ForEach(controller.capabilities?.recordingTypeIdentifiers ?? [], id: \.self) { Text($0).tag($0) }
            }
            Picker(RuntimeL10n.string("Video codec"), selection: $controller.draft.videoCodec) {
                Text(RuntimeL10n.string("Native default")).tag("")
                ForEach(controller.capabilities?.recordingVideoCodecs ?? [], id: \.self) { Text($0).tag($0) }
            }
            Toggle(RuntimeL10n.string("Mix recording audio with microphone"), isOn: $controller.draft.mixesAudioWithMicrophone)
            Button(RuntimeL10n.string("Start recording")) { controller.submit(.startRecording) }
                .disabled(status?.recording != .inactive)
            Button(RuntimeL10n.string("Finish recording")) { controller.submit(.stopRecording) }
                .disabled(status?.recording == .inactive)
        }.disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
    }

    private var clipSection: some View {
        Section(RuntimeL10n.string("Rolling clip")) {
            Button(RuntimeL10n.string("Start rolling buffer")) { controller.submit(.startBuffering) }
                .disabled(status?.buffering != .inactive)
            Button(RuntimeL10n.string("Stop rolling buffer")) { controller.submit(.stopBuffering) }
                .disabled(status?.buffering == .inactive)
            TextField(RuntimeL10n.string("Seconds to save, up to 15"), value: $controller.draft.clipSeconds, format: .number)
                .keyboardType(.decimalPad)
            Button(RuntimeL10n.string("Save rolling clip")) { controller.submit(.exportClip) }
                .disabled(status?.buffering != .active)
        }.disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
    }

    private var outputsSection: some View {
        Section(RuntimeL10n.string("Saved outputs")) {
            ForEach(Array(controller.outputs.enumerated()), id: \.offset) { _, output in
                VStack(alignment: .leading, spacing: 8) {
                    if let file = output.file {
                        Text(file.fileName).font(.headline)
                        Text(file.mimeType + " · " + String(file.byteCount) + " bytes").font(.caption)
                        HStack {
                            Button(RuntimeL10n.string("Preview")) { resolve(file, share: false) }
                            Button(RuntimeL10n.string("Share")) { resolve(file, share: true) }
                        }.disabled(isResolvingFile)
                    } else { Text(RuntimeL10n.string("The native output is saved; its file reference could not be registered.")) }
                    if let issue = output.registrationError ?? output.namingError { Text(issue).font(.footnote) }
                }
            }
        }
    }

    private func resolve(_ file: NativeUIFileReference, share: Bool) {
        guard !isResolvingFile else { return }
        isResolvingFile = true; fileError = nil
        Task { @MainActor in
            defer { isResolvingFile = false }
            do {
                let url = try await controller.verifiedFileURL(file)
                if share { sharing = .init(url: url) } else { previewURL = url }
            } catch { fileError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        }
    }
}
#endif
