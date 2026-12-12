import Foundation
import HanlinLocalization
import HanlinPresentationKit
import HanlinScriptDeviceServices
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import TorahLibraryKit

/// Presentation ownership for one photo or corrected transcription. The resolver
/// remains the authority for identification; this state only controls current UI.
struct TorahPhotoStudyPresentationState {
    private(set) var requestID: UUID?
    private(set) var isProcessing = false
    private(set) var transcription = ""
    private(set) var result: IdentificationResult?
    private(set) var chosenCandidate: ExcerptCandidate?
    private(set) var failureMessage: String?
    private(set) var localRecognitionCompleted = false
    private(set) var documentResult: HanlinVisionOperationResult?

    mutating func begin(transcription: String = "") -> UUID {
        let requestID = UUID()
        self = Self()
        self.requestID = requestID
        self.transcription = transcription
        isProcessing = true
        return requestID
    }

    func isCurrent(_ requestID: UUID) -> Bool {
        self.requestID == requestID && isProcessing
    }

    mutating func complete(_ result: IdentificationResult, transcription: String, for requestID: UUID) {
        guard isCurrent(requestID) else { return }
        self.result = result
        self.transcription = transcription
        chosenCandidate = nil
        failureMessage = nil
        isProcessing = false
    }

    /// OCR and native document recognition never establish a Torah source.
    mutating func completeRecognition(
        transcription: String,
        document: HanlinVisionOperationResult? = nil,
        for requestID: UUID
    ) {
        guard isCurrent(requestID) else { return }
        result = nil
        chosenCandidate = nil
        self.transcription = transcription
        documentResult = document
        localRecognitionCompleted = true
        failureMessage = nil
        isProcessing = false
    }

    mutating func fail(_ message: String, for requestID: UUID) {
        guard isCurrent(requestID) else { return }
        result = nil
        chosenCandidate = nil
        documentResult = nil
        localRecognitionCompleted = false
        failureMessage = message
        isProcessing = false
    }

    mutating func reset() {
        self = Self()
    }

    mutating func cancelPending() {
        guard isProcessing else { return }
        reset()
    }

    mutating func choose(_ candidate: ExcerptCandidate, for requestID: UUID) {
        guard self.requestID == requestID, !isProcessing,
              let result, result.status == .ambiguous,
              result.candidates.contains(candidate) else { return }
        chosenCandidate = candidate
    }

    var sourceCandidate: ExcerptCandidate? {
        guard !isProcessing, let result else { return nil }
        let candidate: ExcerptCandidate?
        switch result.status {
        case .verified: candidate = result.selectedCandidate
        case .ambiguous: candidate = chosenCandidate
        default: return nil
        }
        guard let candidate, result.candidates.contains(candidate) else { return nil }
        return candidate
    }

    var displayCandidate: ExcerptCandidate? {
        guard !isProcessing, let result else { return nil }
        switch result.status {
        case .verified:
            return sourceCandidate
        case .ambiguous:
            return chosenCandidate ?? result.candidates.first
        default:
            return nil
        }
    }

    var sourceToOpen: TorahStudyDeepLink? {
        guard let candidate = sourceCandidate, let result else { return nil }
        return TorahStudyDeepLink(action: .open, locator: candidate.locator,
            generation: candidate.locator.corpusGeneration, workTitle: candidate.workTitle,
            highlightText: transcription, requestID: result.requestID)
    }

    var statusText: String? {
        if let failureMessage { return failureMessage }
        if localRecognitionCompleted {
            return transcription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? String(localized: "No text was recognized. Try another area or image.", table: "VisionCapture", bundle: HanlinLocalization.bundle)
                : nil
        }
        guard let result else { return nil }
        switch result.status {
        case .verified:
            return sourceCandidate == nil
                ? String(localized: "No matching source was found in the library.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
                : String(localized: "Verified", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .ambiguous:
            return chosenCandidate == nil
                ? String(localized: "The identification is uncertain. Choose a source from the list to open it.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
                : String(localized: "You selected this source. The identification is not verified.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .notFound:
            return String(localized: "No matching source was found in the library.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .insufficientImage:
            return String(localized: "Not enough text could be recognized. Try another image or edit the transcription.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .corpusUnavailable:
            return String(localized: "The required library is unavailable for search.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .cancelled:
            return String(localized: "Identification cancelled", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .failed:
            return String(localized: "Source identification failed. Try again.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        }
    }
}

enum TorahPhotoStudyCaptureMode: String {
    case sources, text, documents

    var actionTitle: String {
        switch self {
        case .sources:
            String(localized: "Identify source", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .text:
            String(localized: "Recognize text", table: "VisionCapture", bundle: HanlinLocalization.bundle)
        case .documents:
            String(localized: "Read document", table: "VisionCapture", bundle: HanlinLocalization.bundle)
        }
    }

    var progressTitle: String {
        switch self {
        case .sources:
            String(localized: "Identifying the passage and finding its source…", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        case .text:
            String(localized: "Recognizing text on this device…", table: "VisionCapture", bundle: HanlinLocalization.bundle)
        case .documents:
            String(localized: "Reading the document on this device…", table: "VisionCapture", bundle: HanlinLocalization.bundle)
        }
    }
}

public struct TorahPhotoStudyCaptureView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var selectedImage: UIImage?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var cropRect = CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.6)

    @State private var presentation = TorahPhotoStudyPresentationState()
    @State private var identificationTask: Task<Void, Never>?
    @State private var statusMessage: String?
    @State private var isEditingTranscription = false
    @State private var editedText: String = ""

    private var isProcessing: Bool { presentation.isProcessing }
    private var ocrText: String { presentation.transcription }
    private var hasRecognizedText: Bool { !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var identificationStatus: String? { presentation.statusText }
    private var lastIdentificationStatus: IdentificationStatus? { presentation.result?.status }
    private var identifiedBookTitle: String? { presentation.displayCandidate?.workTitle }

    let presentsSourceReader: Bool
    private let captureMode: TorahPhotoStudyCaptureMode
    private let isEmbedded: Bool
    private let originalImageData: Data?
    private let onUseText: ((String) -> Void)?
    @State private var localSource: TorahStudyDeepLink?

    public init(presentsSourceReader: Bool = false) {
        self.presentsSourceReader = presentsSourceReader
        captureMode = .sources
        isEmbedded = false
        originalImageData = nil
        onUseText = nil
    }

    /// The original Vision camera owns acquisition; this instance owns only the
    /// current captured image's local recognition and source presentation.
    init(capturedImage: UIImage, imageData: Data?,
         mode: TorahPhotoStudyCaptureMode, onUseText: @escaping (String) -> Void) {
        _selectedImage = State(initialValue: capturedImage)
        _cropRect = State(initialValue: CGRect(x: 0, y: 0, width: 1, height: 1))
        presentsSourceReader = true
        captureMode = mode
        isEmbedded = true
        originalImageData = imageData
        self.onUseText = onUseText
    }

    static func recognitionData(for image: UIImage, originalData: Data?) -> Data? {
        // Original camera/gallery bytes retain the EXIF orientation consumed by
        // PlatformVision. Re-encoding is only the existing standalone fallback.
        originalData ?? image.jpegData(compressionQuality: 0.9) ?? image.pngData()
    }

    public var body: some View {
        Group {
            if isEmbedded {
                ScrollView {
                    captureContent
                }
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            } else {
                NavigationStack {
                    captureContent
                        .navigationTitle(String(localized: "Photo study", table: "PhotoStudy", bundle: HanlinLocalization.bundle))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(String(localized: "Close", bundle: HanlinLocalization.bundle)) {
                                    dismiss()
                                }
                            }
                        }
                }
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker(selectedImage: imageSelection)
        }
        .sheet(isPresented: $showCamera) {
            #if canImport(UIKit)
            CameraPicker(selectedImage: imageSelection)
            #endif
        }
        .sheet(isPresented: Binding(
            get: { localSource != nil },
            set: { if !$0 { localSource = nil } }
        )) {
            if let localSource { TorahSourceReaderView(deepLink: localSource) }
        }
        .alert(Text("Maktabah", bundle: HanlinLocalization.bundle), isPresented: Binding(
            get: { statusMessage != nil },
            set: { if !$0 { statusMessage = nil } }
        )) {
            Button(hanlin: "OK") { statusMessage = nil }
        } message: {
            Text(statusMessage ?? "")
        }
        .sheet(isPresented: $isEditingTranscription) {
            transcriptionEditorSheet
        }
        .accessibilityIdentifier("hanlin-torah-photo-study")
        .onDisappear { cancelIdentification() }
    }

    private var captureContent: some View {
        VStack(spacing: 16) {
            if let image = selectedImage {
                imagePreviewWithOverlay(image: image)
                if isEmbedded {
                    Toggle(String(localized: "Use full image", table: "VisionCapture", bundle: HanlinLocalization.bundle), isOn: Binding(
                        get: { cropRect == CGRect(x: 0, y: 0, width: 1, height: 1) },
                        set: { useFullImage in
                            cancelIdentification()
                            presentation.reset()
                            cropRect = useFullImage
                                ? CGRect(x: 0, y: 0, width: 1, height: 1)
                                : CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.6)
                        }
                    ))
                    .font(HanlinTypography.subheadline)
                    .accessibilityIdentifier("hanlin-vision-full-image")
                }
            } else {
                placeholderView
            }

            if isProcessing {
                ProgressView(captureMode.progressTitle)
                    .padding()
            }

            if let bookTitle = identifiedBookTitle {
                resultCardView(title: bookTitle)
            } else if presentation.localRecognitionCompleted, hasRecognizedText {
                localRecognitionCard
            } else if let identificationStatus {
                VStack(spacing: 8) {
                    Text(identificationStatus)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-torah-identification-status")
                    if !ocrText.isEmpty {
                        Button(String(localized: "Edit transcription", table: "PhotoStudy", bundle: HanlinLocalization.bundle)) {
                            editedText = ocrText
                            isEditingTranscription = true
                        }
                        .accessibilityIdentifier("hanlin-torah-edit-transcription")
                    }
                }
            }

            if !isProcessing, hasRecognizedText {
                recognizedTextActions
            }
            if !isEmbedded { Spacer() }
            bottomActionToolbar
        }
        .padding()
    }

    private var localRecognitionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                captureMode == .documents
                    ? String(localized: "Document text", table: "VisionCapture", bundle: HanlinLocalization.bundle)
                    : String(localized: "Recognized text", table: "VisionCapture", bundle: HanlinLocalization.bundle),
                systemImage: captureMode == .documents ? "doc.text" : "text.viewfinder"
            )
            .font(HanlinTypography.headline)
            Text(ocrText)
                .font(HanlinTypography.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("hanlin-vision-recognized-text")

            if let document = presentation.documentResult {
                if document.truncated == true {
                    Text(String(localized: "The document result is incomplete.", table: "VisionCapture", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                }
                if let documents = document.documents, !documents.isEmpty {
                    DisclosureGroup(String(localized: "Document details", table: "VisionCapture", bundle: HanlinLocalization.bundle)) {
                        ForEach(documents, id: \.id) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                if let title = item.content.title, !title.text.isEmpty {
                                    Text(title.text).font(HanlinTypography.headline)
                                }
                                Text(item.content.text.text)
                                    .font(HanlinTypography.body)
                                    .textSelection(.enabled)
                                Text(String(localized: "Tables: \(item.content.tables.count) · Lists: \(item.content.lists.count)",
                                    table: "VisionCapture", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        }
                    }
                    .accessibilityIdentifier("hanlin-vision-document-details")
                }
            }
        }
        .padding()
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var recognizedTextActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { textActionButtons }
            VStack(alignment: .leading, spacing: 12) { textActionButtons }
        }
    }

    @ViewBuilder
    private var textActionButtons: some View {
        Button {
            UIPasteboard.general.string = ocrText
        } label: {
            Label(String(localized: "Copy text", table: "VisionCapture", bundle: HanlinLocalization.bundle), systemImage: "doc.on.doc")
        }
        .accessibilityIdentifier("hanlin-vision-copy-text")
        if captureMode != .sources {
            Button {
                editedText = ocrText
                isEditingTranscription = true
            } label: {
                Label(String(localized: "Edit transcription", table: "PhotoStudy", bundle: HanlinLocalization.bundle), systemImage: "pencil")
            }
            .accessibilityIdentifier("hanlin-vision-edit-text")
        }
        if let onUseText {
            Button {
                onUseText(ocrText)
            } label: {
                Label(String(localized: "Use text in image chat", table: "VisionCapture", bundle: HanlinLocalization.bundle), systemImage: "bubble.left")
            }
            .accessibilityIdentifier("hanlin-vision-use-text")
        }
    }

    private var placeholderView: some View {
        VStack(spacing: 20) {
            Image(systemName: "book.pages")
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .foregroundColor(.secondary)

            Text(String(localized: "Photograph a passage from a book or choose an image from Photos.", table: "PhotoStudy", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.headline)
                .multilineTextAlignment(.center)
                .foregroundColor(.primary)

            HStack(spacing: 16) {
                Button(action: { showPhotoPicker = true }) {
                    Label(String(localized: "Choose photo", table: "PhotoStudy", bundle: HanlinLocalization.bundle), systemImage: "photo.on.rectangle")
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.accentColor.opacity(0.1))
                        .cornerRadius(10)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func imagePreviewWithOverlay(image: UIImage) -> some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            // Crop Region Overlay accurately mapped against aspect-ratio letterboxed image
            GeometryReader { geo in
                let containerSize = geo.size
                let imgWidth = max(1.0, image.size.width)
                let imgHeight = max(1.0, image.size.height)
                let imageRatio = imgWidth / imgHeight
                let containerRatio = max(0.001, containerSize.width) / max(0.001, containerSize.height)

                let isWider = imageRatio > containerRatio
                let drawWidth: CGFloat = isWider ? containerSize.width : containerSize.height * imageRatio
                let drawHeight: CGFloat = isWider ? containerSize.width / imageRatio : containerSize.height
                let offsetX: CGFloat = isWider ? 0 : (containerSize.width - drawWidth) / 2
                let offsetY: CGFloat = isWider ? (containerSize.height - drawHeight) / 2 : 0

                Rectangle()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
                    .background(Color.accentColor.opacity(0.15))
                    .frame(
                        width: max(10, drawWidth * cropRect.width),
                        height: max(10, drawHeight * cropRect.height)
                    )
                    .position(
                        x: offsetX + drawWidth * (cropRect.origin.x + cropRect.width / 2),
                        y: offsetY + drawHeight * (cropRect.origin.y + cropRect.height / 2)
                    )
            }
        }
        .frame(maxHeight: 280)
    }

    private func resultCardView(title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if lastIdentificationStatus == .verified {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.green)
                } else if lastIdentificationStatus == .ambiguous {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                } else {
                    Image(systemName: "questionmark.circle.fill")
                        .foregroundColor(.secondary)
                }

                Text(title)
                    .font(HanlinTypography.headline)
                Spacer()
                Text(lastIdentificationStatus == .verified
                    ? String(localized: "Verified", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
                    : String(localized: "Unverified", table: "PhotoStudy", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (lastIdentificationStatus == .verified ? Color.green : (lastIdentificationStatus == .ambiguous ? Color.orange : Color.secondary))
                            .opacity(0.15)
                    )
                    .cornerRadius(6)
                    .accessibilityIdentifier("hanlin-torah-result-status")
            }

            if let result = presentation.result, result.status == .ambiguous,
               let requestID = presentation.requestID {
                Text(identificationStatus ?? "")
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-torah-identification-status")
                Menu {
                    ForEach(Array(result.candidates.enumerated()), id: \.offset) { index, candidate in
                        Button {
                            presentation.choose(candidate, for: requestID)
                        } label: {
                            Text("\(candidate.workTitle) — \(candidate.locator.positionValue)")
                        }
                        .accessibilityIdentifier("hanlin-torah-candidate-\(index)")
                    }
                } label: {
                    Label(String(localized: "Choose source", table: "PhotoStudy", bundle: HanlinLocalization.bundle), systemImage: "list.bullet")
                }
                .accessibilityIdentifier("hanlin-torah-choose-candidate")
            }

            if !ocrText.isEmpty {
                Text(ocrText)
                    .font(HanlinTypography.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
            }

            Divider()

            HStack(spacing: 12) {
                Button(action: openHere) {
                    Label(String(localized: "Open here", table: "PhotoStudy", bundle: HanlinLocalization.bundle), systemImage: "book")
                        .font(HanlinTypography.subheadline)
                }
                .disabled(presentation.sourceToOpen == nil)
                .accessibilityIdentifier("hanlin-torah-open-source")

                Button(action: openInMaktabah) {
                    Label(String(localized: "Open in Maktabah", table: "PhotoStudy", bundle: HanlinLocalization.bundle), systemImage: "arrow.up.forward.app")
                        .font(HanlinTypography.subheadline)
                }
                .disabled(presentation.sourceToOpen == nil)
                .accessibilityIdentifier("hanlin-torah-open-maktabah")

                Spacer()

                Button(action: {
                    editedText = ocrText
                    isEditingTranscription = true
                }) {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(String(localized: "Edit transcription", table: "PhotoStudy", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-torah-edit-transcription")
            }
        }
        .padding()
        .background(Color(uiColor: .secondarySystemBackground))
        .cornerRadius(12)
    }

    private var bottomActionToolbar: some View {
        HStack(spacing: 12) {
            if !isEmbedded {
                Button(action: { showPhotoPicker = true }) {
                    Label(String(localized: "Photos", bundle: HanlinLocalization.bundle), systemImage: "photo")
                }
                .buttonStyle(.bordered)

                Button(action: { showCamera = true }) {
                    Label(String(localized: "Camera", bundle: HanlinLocalization.bundle), systemImage: "camera")
                }
                .buttonStyle(.bordered)
            }

            Button(action: processIdentification) {
                Label(captureMode.actionTitle, systemImage: captureMode == .sources ? "sparkle.magnifyingglass" : "text.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedImage == nil || isProcessing)
            .accessibilityIdentifier("hanlin-vision-recognize")
        }
    }

    private var transcriptionEditorSheet: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $editedText)
                    .padding()
                    .navigationTitle(String(localized: "Edit transcription", table: "PhotoStudy", bundle: HanlinLocalization.bundle))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(captureMode == .sources
                                ? String(localized: "Identify again", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
                                : String(localized: "Use corrected text", table: "VisionCapture", bundle: HanlinLocalization.bundle)) {
                                isEditingTranscription = false
                                processIdentificationWithText(editedText)
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button(String(localized: "Cancel", table: "PhotoStudy", bundle: HanlinLocalization.bundle)) {
                                isEditingTranscription = false
                            }
                        }
                    }
            }
        }
    }

    private var imageSelection: Binding<UIImage?> {
        Binding(get: { selectedImage }, set: { image in
            cancelIdentification()
            presentation.reset()
            statusMessage = nil
            selectedImage = image
        })
    }

    private func cancelIdentification() {
        identificationTask?.cancel()
        identificationTask = nil
        presentation.cancelPending()
    }

    private func processIdentification() {
        #if canImport(UIKit)
        guard let image = selectedImage else { return }
        cancelIdentification()
        statusMessage = nil
        let requestID = presentation.begin()
        guard let imageData = Self.recognitionData(for: image, originalData: originalImageData) else {
            presentation.fail(String(localized: "This image could not be read. Choose another image.", table: "PhotoStudy", bundle: HanlinLocalization.bundle),
                for: requestID)
            return
        }
        let imageWidth = Double(image.size.width)
        let imageHeight = Double(image.size.height)
        let region = (
            x: Double(cropRect.origin.x), y: Double(cropRect.origin.y),
            width: Double(cropRect.size.width), height: Double(cropRect.size.height)
        )

        identificationTask = Task { @MainActor in
            defer {
                if presentation.requestID == requestID { identificationTask = nil }
            }
            do {
                if captureMode == .documents {
                    let vision = HanlinAppleVisionService()
                    let capabilities = try await vision.execute(HanlinVisionOperationRequest(operation: .documentCapabilities))
                    guard !Task.isCancelled, presentation.isCurrent(requestID) else { return }
                    let supported = capabilities.supportedLanguages ?? []
                    let preferred = ["he", "en"].compactMap { language in
                        supported.first { Locale(identifier: $0).language.languageCode?.identifier == language }
                    }
                    var request = HanlinVisionOperationRequest(operation: .recognizeDocument)
                    if !preferred.isEmpty { request.recognitionLanguages = preferred }
                    request.usesLanguageCorrection = false
                    request.region = .init(x: region.x, y: region.y, width: region.width, height: region.height)
                    let document = try await vision.execute(request, input: .data(imageData))
                    guard !Task.isCancelled, presentation.isCurrent(requestID) else { return }
                    presentation.completeRecognition(transcription: document.text ?? "", document: document, for: requestID)
                    return
                }
                let ocrResult = try await TorahOCRService.performLocalOCR(imageData: imageData, region: region)
                guard !Task.isCancelled, presentation.isCurrent(requestID) else { return }
                if captureMode == .text {
                    presentation.completeRecognition(transcription: ocrResult.rawText, for: requestID)
                    return
                }
                let lines = ocrResult.lines.enumerated().map { (idx, item) in
                    OCRLine(
                        lineID: "l\(idx + 1)",
                        rawText: item.text,
                        boundingBox: OCRBoundingBox(x: item.box.x, y: item.box.y, width: item.box.width, height: item.box.height)
                    )
                }
                let evidence = OCREvidence(
                    imageHash: "img_\(UUID().uuidString.prefix(8))",
                    imageWidth: imageWidth,
                    imageHeight: imageHeight,
                    providerID: "apple_vision_local",
                    modelRevision: "v3",
                    rawText: ocrResult.rawText,
                    lines: lines
                )
                let result = await TorahLibraryCoordinator.shared.identifyExcerpt(evidence: evidence, allowRemoteFallback: false)
                guard !Task.isCancelled else { return }
                presentation.complete(result, transcription: ocrResult.rawText, for: requestID)
            } catch is CancellationError {
                if presentation.requestID == requestID { presentation.cancelPending() }
            } catch {
                guard !Task.isCancelled else { return }
                presentation.fail(String(localized: "Text recognition failed: \(error.localizedDescription)",
                    table: "PhotoStudy", bundle: HanlinLocalization.bundle), for: requestID)
            }
        }
        #endif
    }

    private func processIdentificationWithText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        cancelIdentification()
        statusMessage = nil
        let requestID = presentation.begin(transcription: trimmed)
        guard !trimmed.isEmpty else {
            presentation.fail(String(localized: "Enter text to identify.", table: "PhotoStudy", bundle: HanlinLocalization.bundle), for: requestID)
            return
        }

        if captureMode != .sources {
            // A user correction is plain text; do not retain native document
            // structure or a source selection made from the previous text.
            presentation.completeRecognition(transcription: trimmed, for: requestID)
            return
        }

        identificationTask = Task { @MainActor in
            defer {
                if presentation.requestID == requestID { identificationTask = nil }
            }
            let lines = trimmed.components(separatedBy: "\n").filter { !$0.isEmpty }.enumerated().map { (idx, line) in
                OCRLine(lineID: "l\(idx + 1)", rawText: line, boundingBox: .full)
            }
            let evidence = OCREvidence(
                imageHash: "img_user_edited_\(UUID().uuidString.prefix(8))",
                imageWidth: 1024,
                imageHeight: 1400,
                providerID: "user_corrected",
                modelRevision: "v1",
                rawText: trimmed,
                lines: lines
            )
            let result = await TorahLibraryCoordinator.shared.identifyExcerpt(evidence: evidence, allowRemoteFallback: false)
            guard !Task.isCancelled else { return }
            presentation.complete(result, transcription: trimmed, for: requestID)
        }
    }

    private func openHere() {
        guard let link = presentation.sourceToOpen else { return }
        if presentsSourceReader {
            localSource = link
        } else {
            TorahStudyNavigationRouter.shared.navigate(to: link)
        }
    }

    private func openInMaktabah() {
        guard let link = presentation.sourceToOpen,
              let url = link.url(scheme: "maktabah") else { return }
        #if canImport(UIKit)
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            statusMessage = String(localized: "Maktabah is not installed on this device.", table: "PhotoStudy", bundle: HanlinLocalization.bundle)
        }
        #endif
    }
}

#if canImport(UIKit)
struct CameraPicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            picker.dismiss(animated: true)
            if let image = info[.originalImage] as? UIImage {
                self.parent.selectedImage = image
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
#endif

struct PhotoPicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker

        init(_ parent: PhotoPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else { return }
            if provider.hasItemConformingToTypeIdentifier("public.image") {
                provider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, _ in
                    guard let data else { return }
                    DispatchQueue.main.async {
                        self.parent.selectedImage = UIImage(data: data)
                    }
                }
            } else if provider.canLoadObject(ofClass: UIImage.self) {
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    guard let image = object as? UIImage,
                          let data = image.jpegData(compressionQuality: 0.95) else { return }
                    DispatchQueue.main.async {
                        self.parent.selectedImage = UIImage(data: data)
                    }
                }
            }
        }
    }
}
