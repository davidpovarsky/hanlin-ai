#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
import Foundation
import HanlinPlatformContracts
import SwiftUI
@preconcurrency import Translation
import HanlinScriptDeviceServices

struct HanlinAppleTranslationView: View {
    let context: NativeAppContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: HanlinAppleTranslationController?
    @State private var boundSessionID: UUID?
    @State private var isVisible = false
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller { HanlinAppleTranslationEditor(controller: controller) }
            else if let setupError {
                ContentUnavailableView(HanlinAppleTranslationText.value("unavailable"),
                    systemImage: "translate", description: Text(setupError))
            } else { ProgressView(HanlinAppleTranslationText.value("loading")) }
        }
        .navigationTitle(HanlinAppleTranslationText.value("title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            isVisible = true
            controller?.presentationChanged(visible: true, foreground: scenePhase != .background)
        }
        .task(id: context.session?.id) {
            isVisible = true
            do {
                if controller == nil || boundSessionID != context.session?.id {
                    controller?.cancel()
                    controller = try HanlinAppleTranslationController(context: context)
                    boundSessionID = context.session?.id
                }
                setupError = nil
                controller?.presentationChanged(visible: true, foreground: scenePhase != .background)
                controller?.open()
            } catch { setupError = error.localizedDescription }
        }
        .onChange(of: scenePhase) { _, phase in
            // Native language prompts may make the scene inactive. Only actual
            // backgrounding cancels; returning foreground never replays a run.
            controller?.presentationChanged(visible: isVisible, foreground: phase != .background)
        }
        .onDisappear {
            isVisible = false
            controller?.presentationChanged(visible: false, foreground: scenePhase != .background)
        }
    }
}

/// One host per immutable invocation. Changing the draft never mutates a live
/// configuration, and a cancelled native session is never reused.
private struct HanlinAppleTranslationSessionHost: View {
    let controller: HanlinAppleTranslationController
    let invocation: HanlinAppleTranslationController.Invocation

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .translationTask(invocation.configuration) { @MainActor session in
                await controller.executeInteractive(invocation.id, session: session)
            }
            .accessibilityHidden(true)
    }
}

private struct HanlinAppleTranslationEditor: View {
    @Bindable var controller: HanlinAppleTranslationController

    private var languages: [HanlinAppleTranslationLanguage] {
        let selected = HanlinTranslationStrategy(rawValue: controller.draft.preferredStrategy)
        return controller.languagesStrategy == selected ? controller.supportedLanguages : []
    }

    var body: some View {
        HanlinHostForm {
            languageSection
            inputSection
            actionsSection
            progressSection
            if let error = controller.errorMessage {
                Section {
                    Label(HanlinAppleTranslationText.value("operationIssue"), systemImage: "exclamationmark.triangle")
                    Text(error).font(.footnote).textSelection(.enabled)
                }
            }
            if let result = controller.result { resultSection(result) }
            if !controller.responses.isEmpty {
                Section(header: Text(HanlinAppleTranslationText.value("translations")).hanlinHostSecondaryText()) {
                    ForEach(controller.responses, id: \.requestIndex) { response in
                        HanlinAppleTranslationResponseView(response: response)
                    }
                }
            }
            if controller.canUseUnreturnedItems {
                Section {
                    Button(HanlinAppleTranslationText.value("useUnreturned")) { controller.useUnreturnedItems() }
                    Text(HanlinAppleTranslationText.value("useUnreturnedExplanation"))
                        .font(.footnote).hanlinSecondaryForeground()
                }
            }
        }
        .overlay {
            if let invocation = controller.invocation, invocation.configuration != nil {
                HanlinAppleTranslationSessionHost(controller: controller, invocation: invocation)
                    .id(invocation.id)
            }
        }
        .accessibilityIdentifier("hanlin-translation-native-editor")
    }

    private var languageSection: some View {
        Section(header: Text(HanlinAppleTranslationText.value("languages")).hanlinHostSecondaryText()) {
            languagePicker("source", selection: $controller.draft.sourceLanguage, automatic: "automaticSource")
            languagePicker("target", selection: $controller.draft.targetLanguage, automatic: "preferredTarget")
            Picker(HanlinAppleTranslationText.value("strategy"), selection: $controller.draft.preferredStrategy) {
                Text(HanlinAppleTranslationText.value("systemDefault")).tag("")
                ForEach(HanlinTranslationStrategy.allCases, id: \.rawValue) { strategy in
                    Text(HanlinAppleTranslationText.value("strategy." + strategy.rawValue)).tag(strategy.rawValue)
                }
            }
            Text(HanlinAppleTranslationText.value("strategyExplanation"))
                .font(.footnote).hanlinSecondaryForeground()
            Picker(HanlinAppleTranslationText.value("mode"), selection: $controller.draft.mode) {
                ForEach(HanlinTranslationMode.allCases, id: \.rawValue) { mode in
                    Text(HanlinAppleTranslationText.value("mode." + mode.rawValue)).tag(mode)
                }
            }
            Text(HanlinAppleTranslationText.value(controller.draft.mode == .installed
                ? "installedExplanation" : "interactiveExplanation"))
                .font(.footnote).hanlinSecondaryForeground()
            Button(HanlinAppleTranslationText.value("refreshLanguages")) { controller.submit(.supportedLanguages) }
            if languages.isEmpty {
                Text(HanlinAppleTranslationText.value("languageSupportUnknown"))
                    .font(.footnote).hanlinSecondaryForeground()
            }
        }.disabled(controller.isWorking)
    }

    private func languagePicker(_ key: String, selection: Binding<String>, automatic: String) -> some View {
        Picker(HanlinAppleTranslationText.value(key), selection: selection) {
            Text(HanlinAppleTranslationText.value(automatic)).tag("")
            if !selection.wrappedValue.isEmpty, !languages.contains(where: { $0.identifier == selection.wrappedValue }) {
                Text(selection.wrappedValue).tag(selection.wrappedValue)
            }
            ForEach(languages, id: \.identifier) { language in
                Text(language.localizedName.map { "\($0) (\(language.identifier))" } ?? language.identifier)
                    .tag(language.identifier)
            }
        }
    }

    private var inputSection: some View {
        Section(header: Text(HanlinAppleTranslationText.value("input")).hanlinHostSecondaryText()) {
            Toggle(HanlinAppleTranslationText.value("batch"), isOn: $controller.draft.isBatch)
            if controller.draft.isBatch {
                Text(HanlinAppleTranslationText.value("batchLanguageExplanation"))
                    .font(.footnote).hanlinSecondaryForeground()
                EditButton()
                ForEach($controller.draft.items) { $item in
                    HanlinAppleTranslationInputView(item: $item)
                }
                .onDelete { controller.draft.items.remove(atOffsets: $0) }
                .onMove { controller.draft.items.move(fromOffsets: $0, toOffset: $1) }
                Button(HanlinAppleTranslationText.value("addItem")) { controller.draft.items.append(.init()) }
            } else if !controller.draft.items.isEmpty {
                HanlinAppleTranslationInputView(item: $controller.draft.items[0])
            } else {
                Button(HanlinAppleTranslationText.value("addItem")) { controller.draft.items.append(.init()) }
            }
        }.disabled(controller.isWorking)
    }

    private var actionsSection: some View {
        Section {
            Button {
                controller.submit(controller.draft.isBatch ? .translateBatch : .translateText)
            } label: {
                Label(HanlinAppleTranslationText.value("translate"), systemImage: "translate")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).hanlinHostProminentLabel()
            .accessibilityIdentifier("hanlin-translation-submit")
            Button(HanlinAppleTranslationText.value("pairStatus")) { controller.submit(.languagePairStatus) }
            Button(HanlinAppleTranslationText.value("textStatus")) { controller.submit(.textLanguageStatus) }
            Button(HanlinAppleTranslationText.value("readiness")) { controller.submit(.sessionReadiness) }
            Button(HanlinAppleTranslationText.value("prepare")) { controller.submit(.prepareLanguages) }
            Text(HanlinAppleTranslationText.value("prepareExplanation"))
                .font(.footnote).hanlinSecondaryForeground()
        }.disabled(controller.isWorking)
    }

    @ViewBuilder private var progressSection: some View {
        if controller.status != .idle {
            Section {
                HStack {
                    if controller.isWorking { ProgressView() }
                    Text(HanlinAppleTranslationText.value("status." + controller.status.rawValue))
                        .accessibilityIdentifier("hanlin-translation-status")
                    Spacer()
                    if controller.isWorking {
                        Button(HanlinAppleTranslationText.value("cancel")) { controller.cancel() }
                            .disabled(controller.status == .cancelling)
                    }
                }
                if let stage = controller.stage {
                    Text(stageLabel(stage)).font(.footnote).hanlinSecondaryForeground()
                }
                if let completed = controller.completedUnitCount, let total = controller.totalUnitCount {
                    Text(String(format: HanlinAppleTranslationText.value("progressUnits"),
                        completed.formatted(), total.formatted()))
                        .font(.footnote).monospacedDigit()
                }
                if controller.status == .cancelled, !controller.responses.isEmpty {
                    Text(HanlinAppleTranslationText.value("cancelledPartial"))
                        .font(.footnote).hanlinSecondaryForeground()
                }
            }
        }
    }

    private func resultSection(_ result: HanlinTranslationResult) -> some View {
        Section(header: Text(HanlinAppleTranslationText.value("nativeResult")).hanlinHostSecondaryText()) {
            LabeledContent(HanlinAppleTranslationText.value("operation"),
                value: HanlinAppleTranslationText.value("operation." + result.operation.rawValue))
            if let availability = result.languageAvailability {
                LabeledContent(HanlinAppleTranslationText.value("availability"), value: availabilityLabel(availability))
            }
            if let ready = result.isReady {
                LabeledContent(HanlinAppleTranslationText.value("isReady"),
                    value: HanlinAppleTranslationText.value(ready ? "yes" : "no"))
            }
            if let canDownload = result.canRequestDownloads {
                LabeledContent(HanlinAppleTranslationText.value("canRequestDownloads"),
                    value: HanlinAppleTranslationText.value(canDownload ? "yes" : "no"))
            }
            if let source = result.sourceLanguage { LabeledContent(HanlinAppleTranslationText.value("source"), value: source) }
            if let target = result.targetLanguage { LabeledContent(HanlinAppleTranslationText.value("target"), value: target) }
            if let strategy = result.preferredStrategy {
                LabeledContent(HanlinAppleTranslationText.value("strategy"),
                    value: HanlinAppleTranslationText.value("strategy." + strategy.rawValue))
            }
            if let languages = result.supportedLanguages {
                DisclosureGroup(HanlinAppleTranslationText.value("supportedLanguages")) {
                    ForEach(languages, id: \.identifier) { language in
                        LabeledContent(language.localizedName ?? language.identifier, value: language.identifier)
                    }
                }
            }
            ForEach(Array(result.warnings.enumerated()), id: \.offset) { _, warning in
                Text(warning).font(.footnote).textSelection(.enabled)
            }
            if let failure = result.failure { Text(failure.code).font(.caption).textSelection(.enabled) }
            DisclosureGroup(HanlinAppleTranslationText.value("responseDetails")) {
                Text(json(result)).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            }
        }
    }

    private func stageLabel(_ value: String) -> String {
        let known = ["preparingLanguages", "languagesReady", "languagesNotReady", "translating", "translated", "partial", "finished"]
        return known.contains(value) ? HanlinAppleTranslationText.value("stage." + value) : value
    }
    private func availabilityLabel(_ value: String) -> String {
        let known = ["installed", "supported", "unsupported", "unknown"]
        return known.contains(value) ? HanlinAppleTranslationText.value("availability." + value) : value
    }
    private func json(_ value: HanlinTranslationResult) -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}

private struct HanlinAppleTranslationInputView: View {
    @Binding var item: HanlinAppleTranslationDraft.Item
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $item.text).frame(minHeight: 110)
                .accessibilityLabel(HanlinAppleTranslationText.value("sourceText"))
            DisclosureGroup(HanlinAppleTranslationText.value("itemOptions")) {
                Toggle(HanlinAppleTranslationText.value("includeClientIdentifier"), isOn: $item.includesClientIdentifier)
                if item.includesClientIdentifier {
                    TextField(HanlinAppleTranslationText.value("clientIdentifier"), text: $item.clientIdentifier)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Text(HanlinAppleTranslationText.value("formattingExplanation"))
                    .font(.footnote).hanlinSecondaryForeground()
                TextEditor(text: $item.spansJSON).font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 110).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(HanlinAppleTranslationText.value("formattingSpans"))
            }
        }
    }
}

private struct HanlinAppleTranslationResponseView: View {
    let response: HanlinAppleTranslationResponse
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(format: HanlinAppleTranslationText.value("itemNumber"), (response.requestIndex + 1).formatted()))
                .font(.headline)
            if let identifier = response.clientIdentifier { Text(identifier).font(.caption).textSelection(.enabled) }
            Text(response.sourceLanguage + " → " + response.targetLanguage)
                .font(.caption).hanlinSecondaryForeground().environment(\.layoutDirection, .leftToRight)
            formatted(response.sourceText, spans: response.sourceSpans)
                .hanlinSecondaryForeground().textSelection(.enabled)
                .environment(\.locale, Locale(identifier: response.sourceLanguage))
            formatted(response.targetText, spans: response.targetSpans)
                .textSelection(.enabled).environment(\.locale, Locale(identifier: response.targetLanguage))
            ShareLink(item: response.targetText) {
                Label(HanlinAppleTranslationText.value("share"), systemImage: "square.and.arrow.up")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func formatted(_ text: String, spans: [HanlinAppleTranslationSpan]) -> Text {
        if #available(iOS 26.4, *), let value = try? HanlinAppleTranslationService.makeAttributedText(.init(text: text, spans: spans)) {
            return Text(value)
        }
        return Text(text)
    }
}
#endif
