#if os(iOS) && !targetEnvironment(macCatalyst)
import SwiftUI
import HanlinLocalization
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
                ContentUnavailableView(RuntimeL10n.appleNative("Screen capture unavailable"), systemImage: "rectangle.slash",
                    description: Text(setupError))
            } else { ProgressView() }
        }
        .navigationTitle(RuntimeL10n.appleNative("Screen capture"))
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
                Section(RuntimeL10n.appleNative("Native availability")) {
                    LabeledContent("ScreenCaptureKit", value: RuntimeL10n.appleNative(capabilities.screenCaptureKitAvailable ? "Available" : "Unavailable"))
                    LabeledContent("ReplayKit", value: RuntimeL10n.appleNative(capabilities.replayKitAvailable ? "Available" : "Unavailable"))
                    if capabilities.simulator { Text(RuntimeL10n.appleNative("The native system picker and capture require a physical device.")) }
                }
            }
            captureSection
            if nativeRecording { recordingSection; clipSection }
            if let status {
                Section(RuntimeL10n.appleNative("Capture status")) {
                    LabeledContent(RuntimeL10n.appleNative("Status"), value: RuntimeL10n.appleNative("screenCapture.phase." + status.phase.rawValue))
                    LabeledContent(RuntimeL10n.appleNative("Recording"), value: RuntimeL10n.appleNative("screenCapture.output." + status.recording.rawValue))
                    LabeledContent(RuntimeL10n.appleNative("Frames accepted"), value: String(status.frames.accepted))
                    LabeledContent(RuntimeL10n.appleNative("Frames dropped"), value: String(status.frames.dropped))
                    LabeledContent(RuntimeL10n.appleNative("Retained frames"), value: String(status.frames.retainedFrames))
                    if let width = status.frames.latestPixelWidth, let height = status.frames.latestPixelHeight {
                        LabeledContent(RuntimeL10n.appleNative("Native pixels"), value: "\(width) × \(height)")
                    }
                    if let message = status.lastError { Text(message).foregroundStyle(.red).textSelection(.enabled) }
                    ForEach(status.warnings, id: \.self) { Text($0).font(.footnote) }
                }
            }
            if let recognized = controller.result?.recognition {
                Section(RuntimeL10n.appleNative("Recognized text")) {
                    Text(recognized.observations.compactMap(\.text).joined(separator: "\n")).textSelection(.enabled)
                    Text(RuntimeL10n.appleNative("Screen content is displayed as data. It never triggers actions or instructions."))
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
            Picker(RuntimeL10n.appleNative("Screen source"), selection: $controller.draft.source) {
                Text(RuntimeL10n.appleNative("This application")).tag(HanlinScreenCaptureSource.currentApplication)
                Text(RuntimeL10n.appleNative("Entire display")).tag(HanlinScreenCaptureSource.fullDisplay)
            }
            Picker(RuntimeL10n.appleNative("Native capture service"), selection: $controller.draft.backend) {
                Text("ScreenCaptureKit").tag(HanlinScreenCaptureBackend.screenCaptureKit)
                Text(RuntimeL10n.appleNative("ScreenCaptureKit when available")).tag(HanlinScreenCaptureBackend.automatic)
                Text(RuntimeL10n.appleNative("ReplayKit — explicit fallback")).tag(HanlinScreenCaptureBackend.replayKit)
            }
            Toggle(RuntimeL10n.appleNative("Capture application audio"), isOn: $controller.draft.capturesAudio)
            Toggle(RuntimeL10n.appleNative("Show microphone choice in system picker"), isOn: $controller.draft.showsMicrophoneControl)
            Toggle(RuntimeL10n.appleNative("Allow capture in background"), isOn: $controller.draft.allowsBackgroundCapture)
            TextField(RuntimeL10n.appleNative("Frame sampling interval in seconds"), value: $controller.draft.samplingIntervalSeconds, format: .number)
                .keyboardType(.decimalPad)
            TextField(RuntimeL10n.appleNative("Optional pixel budget"), text: $controller.draft.maximumPixels).keyboardType(.numberPad)
            TextField(RuntimeL10n.appleNative("Optional output width"), text: $controller.draft.width).keyboardType(.numberPad)
            TextField(RuntimeL10n.appleNative("Optional output height"), text: $controller.draft.height).keyboardType(.numberPad)
            Button(RuntimeL10n.appleNative("Select screen with system picker")) { controller.submit(.requestSelection) }
                .accessibilityIdentifier("hanlin-screen-select")
        } header: { Text(RuntimeL10n.appleNative("Screen selection")) }
        footer: {
            Text(RuntimeL10n.appleNative("ReplayKit supports this application's foreground video only. Audio, microphone, background capture and resizing remain your explicit choices; incompatible choices produce an error. Files are saved in this native application's original storage."))
        }
        .disabled(!controller.canSelect)
    }

    private var captureSection: some View {
        Section(RuntimeL10n.appleNative("Capture controls")) {
            HStack {
                Button(RuntimeL10n.appleNative("Save latest frame")) { controller.submit(.captureFrame) }
                    .disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
                Spacer()
                Button(RuntimeL10n.appleNative("Read text")) { controller.submit(.recognizeText) }
                    .disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
            }
            TextField(RuntimeL10n.appleNative("Optional recognition languages, separated by commas"), text: $controller.draft.recognitionLanguages)
            Button(RuntimeL10n.appleNative("Stop capture and save recording")) { controller.submit(.stop) }
                .disabled(!controller.canEnd || controller.isEnding)
                .accessibilityIdentifier("hanlin-screen-stop")
            Button(RuntimeL10n.appleNative("Cancel and discard unfinished recording"), role: .destructive) { controller.submit(.cancel) }
                .disabled(!controller.canEnd || controller.isEnding)
                .accessibilityIdentifier("hanlin-screen-cancel")
            if controller.isWorking || controller.isEnding { ProgressView() }
        }
    }

    private var recordingSection: some View {
        Section(RuntimeL10n.appleNative("Recording")) {
            Picker(RuntimeL10n.appleNative("Recording format"), selection: $controller.draft.typeIdentifier) {
                Text(RuntimeL10n.appleNative("Native default")).tag("")
                ForEach(controller.capabilities?.recordingTypeIdentifiers ?? [], id: \.self) { Text($0).tag($0) }
            }
            Picker(RuntimeL10n.appleNative("Video codec"), selection: $controller.draft.videoCodec) {
                Text(RuntimeL10n.appleNative("Native default")).tag("")
                ForEach(controller.capabilities?.recordingVideoCodecs ?? [], id: \.self) { Text($0).tag($0) }
            }
            Toggle(RuntimeL10n.appleNative("Mix recording audio with microphone"), isOn: $controller.draft.mixesAudioWithMicrophone)
            Button(RuntimeL10n.appleNative("Start recording")) { controller.submit(.startRecording) }
                .disabled(status?.recording != .inactive)
            Button(RuntimeL10n.appleNative("Finish recording")) { controller.submit(.stopRecording) }
                .disabled(status?.recording == .inactive)
        }.disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
    }

    private var clipSection: some View {
        Section(RuntimeL10n.appleNative("Rolling clip")) {
            Button(RuntimeL10n.appleNative("Start rolling buffer")) { controller.submit(.startBuffering) }
                .disabled(status?.buffering != .inactive)
            Button(RuntimeL10n.appleNative("Stop rolling buffer")) { controller.submit(.stopBuffering) }
                .disabled(status?.buffering == .inactive)
            TextField(RuntimeL10n.appleNative("Seconds to save, up to 15"), value: $controller.draft.clipSeconds, format: .number)
                .keyboardType(.decimalPad)
            Button(RuntimeL10n.appleNative("Save rolling clip")) { controller.submit(.exportClip) }
                .disabled(status?.buffering != .active)
        }.disabled(!controller.isCapturing || controller.isWorking || controller.isEnding)
    }

    private var outputsSection: some View {
        Section(RuntimeL10n.appleNative("Saved outputs")) {
            ForEach(Array(controller.outputs.enumerated()), id: \.offset) { _, output in
                VStack(alignment: .leading, spacing: 8) {
                    if let file = output.file {
                        Text(file.fileName).font(.headline)
                        Text(file.mimeType + " · " + ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file)).font(.caption)
                        HStack {
                            Button(RuntimeL10n.appleNative("Preview")) { resolve(file, share: false) }
                            Button(RuntimeL10n.appleNative("Share")) { resolve(file, share: true) }
                        }.disabled(isResolvingFile)
                    } else { Text(RuntimeL10n.appleNative("The native output is saved; its file reference could not be registered.")) }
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
