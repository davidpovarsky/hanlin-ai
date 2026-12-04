#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI
import UniformTypeIdentifiers

struct HanlinAppleMessageComposeView: View {
    let context: NativeAppContext

    var body: some View {
        Group {
            if let session = context.session {
                HanlinAppleMessageComposeBoundView(context: context, session: session)
            } else {
                ContentUnavailableView(text("unavailable"), systemImage: "envelope",
                    description: Text(text("sessionEnded")))
            }
        }
        .navigationTitle(text("title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func text(_ key: String) -> String { RuntimeL10n.appleNative("messageComposeNative." + key) }
}

private struct HanlinAppleMessageComposeBoundView: View {
    let context: NativeAppContext
    @ObservedObject var session: NativeAppSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleMessageComposeController?
    @State private var isVisible = false
    @State private var setupError: String?
    @State private var showsImporter = false
    @State private var selectedAttachment: HanlinAppleMessageComposeAttachment?

    var body: some View {
        Group {
            if let controller {
                Form {
                    Section(text("availability")) {
                        LabeledContent(text("mail"), value: text(controller.capabilities?.canSendMail == true ? "available" : "unavailable"))
                        LabeledContent(text("message"), value: text(controller.capabilities?.canSendText == true ? "available" : "unavailable"))
                        Button(text("refresh")) { controller.refreshAvailability() }
                            .disabled(controller.isWorking)
                    }
                    Section {
                        if !controller.hasInitialDraft {
                            Picker(text("channel"), selection: Binding(
                                get: { controller.request.channel ?? .mail },
                                set: { controller.chooseChannel($0) })) {
                                    Text(text("mail")).tag(HanlinAppleMessageComposeChannel.mail)
                                    Text(text("message")).tag(HanlinAppleMessageComposeChannel.message)
                                }
                                .disabled(!controller.canInteract)
                            Text(text("emptyDraftHint")).font(.footnote).foregroundStyle(.secondary)
                        } else {
                            draftSummary(controller.request)
                        }
                        if let values = controller.request.attachments, !values.isEmpty {
                            Text(text("attachmentHint")).font(.footnote).foregroundStyle(.secondary)
                            ForEach(values, id: \.inputIndex) { attachment in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(attachment.fileName).font(.headline)
                                    if let name = controller.selectedFileNames[attachment.inputIndex] {
                                        Text(name).font(.caption).foregroundStyle(.secondary)
                                        Button(text("removeSelection")) {
                                            controller.clearAttachment(inputIndex: attachment.inputIndex)
                                        }
                                        .disabled(!controller.canInteract)
                                    }
                                    Button(text("selectAttachment")) {
                                        guard controller.canInteract else { return }
                                        selectedAttachment = attachment
                                        showsImporter = true
                                    }
                                    .disabled(!controller.canInteract)
                                    .accessibilityIdentifier("hanlin-message-compose-attachment-\(attachment.inputIndex)")
                                }
                            }
                        }
                        Button(text("openComposer")) { controller.compose() }
                            .buttonStyle(.borderedProminent)
                            .disabled(!controller.canCompose)
                            .accessibilityIdentifier("hanlin-message-compose-open")
                        if controller.isWorking { ProgressView(text("preparing")) }
                        if let error = controller.errorMessage {
                            Text(error).foregroundStyle(.red).accessibilityIdentifier("hanlin-message-compose-error")
                        }
                    }
                    if let receipt = controller.lastReceipt {
                        Section(text("result")) {
                            Text(text("outcome." + receipt.status.rawValue))
                                .accessibilityIdentifier("hanlin-message-compose-result")
                            if receipt.status == .sent || receipt.status == .interrupted || receipt.status == .unknown {
                                Text(text("deliveryHint")).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Section {
                        Text(text("userActionHint")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("hanlin-message-compose-native-app")
            } else if let setupError {
                ContentUnavailableView(text("unavailable"), systemImage: "envelope", description: Text(setupError))
            } else { ProgressView(text("loading")) }
        }
        .sheet(item: Binding(
            get: { controller?.presentation },
            set: { if $0 == nil { controller?.composerDidDismiss() } }),
            onDismiss: { controller?.composerDidDismiss() }) { presentation in
                HanlinAppleMessageComposeNativeView(presentation: presentation)
                    .interactiveDismissDisabled()
            }
        .fileImporter(isPresented: $showsImporter,
                      allowedContentTypes: [selectedAttachment.flatMap { UTType($0.typeIdentifier) } ?? .data],
                      allowsMultipleSelection: false) { result in
            defer { selectedAttachment = nil }
            guard let attachment = selectedAttachment, !session.isClosed, isVisible, scenePhase == .active else { return }
            switch result {
            case .success(let urls):
                if let url = urls.first, urls.count == 1 {
                    controller?.selectAttachment(url, inputIndex: attachment.inputIndex)
                }
            case .failure(let error):
                if (error as NSError).code != CocoaError.userCancelled.rawValue {
                    controller?.selectionFailed()
                }
            }
        }
        .onAppear {
            isVisible = true
            updatePresentation()
            controller?.refreshAvailability()
        }
        .task(id: session.id) {
            do {
                controller?.cancel()
                controller = try HanlinAppleMessageComposeController(context: context)
                setupError = nil
                updatePresentation()
                controller?.open()
            } catch {
                controller?.cancel(); controller = nil
                setupError = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { showsImporter = false; selectedAttachment = nil }
            updatePresentation()
            if phase == .active { controller?.refreshAvailability() }
        }
        .onChange(of: session.isClosed) { _, closed in
            if closed {
                showsImporter = false; selectedAttachment = nil
                controller?.cancel()
            }
        }
        .onDisappear {
            isVisible = false
            showsImporter = false; selectedAttachment = nil
            updatePresentation()
        }
    }

    @ViewBuilder
    private func draftSummary(_ request: HanlinAppleMessageComposeRequest) -> some View {
        LabeledContent(text("channel"), value: text(request.channel == .mail ? "mail" : "message"))
        if let values = request.recipients, !values.isEmpty { LabeledContent(text("recipients"), value: values.joined(separator: ", ")) }
        if let values = request.ccRecipients, !values.isEmpty { LabeledContent(text("cc"), value: values.joined(separator: ", ")) }
        if let values = request.bccRecipients, !values.isEmpty { LabeledContent(text("bcc"), value: values.joined(separator: ", ")) }
        if let subject = request.subject { LabeledContent(text("subject"), value: subject) }
        if let body = request.body, !body.isEmpty {
            Text(body).lineLimit(8).font(.body)
            Text(text("reviewHint")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func updatePresentation() {
        controller?.presentationChanged(visible: isVisible && !session.isClosed,
            foreground: scenePhase != .background, active: scenePhase == .active)
    }

    private func text(_ key: String) -> String { RuntimeL10n.appleNative("messageComposeNative." + key) }
}
#endif
