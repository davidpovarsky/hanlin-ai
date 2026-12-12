import Foundation
import Testing
import TorahLibraryKit
import HanlinScriptDeviceServices
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import AI_Hanlin

@MainActor
@Suite("Original photo-study presentation ownership")
struct TorahPhotoStudyPresentationTests {
    @Test func verifiedSourceRetainsCurrentTranscriptionAndExactLocator() throws {
        var state = TorahPhotoStudyPresentationState()
        let candidate = makeCandidate("Berakhot")
        let request = state.begin()
        state.complete(makeResult(.verified, candidates: [candidate]), transcription: "שלום 👋", for: request)

        let link = try #require(state.sourceToOpen)
        #expect(link.locator == candidate.locator)
        #expect(link.locator.versionID == "original-version")
        #expect(link.locator.editionID == "original-edition")
        #expect(link.generation == "current-corpus")
        #expect(link.highlightText == "שלום 👋")
        #expect(link.requestID == "resolver-request")
        #expect(state.displayCandidate == candidate)
        #expect(!state.isProcessing)
    }

    @Test func correctionRevokesPreviousSourceBeforeAndAfterNoMatch() {
        var state = verifiedState()
        #expect(state.sourceToOpen != nil)
        let correction = state.begin(transcription: "corrected text")
        #expect(state.isProcessing)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(state.result == nil)
        state.complete(makeResult(.notFound, candidates: []), transcription: "corrected text", for: correction)

        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(state.transcription == "corrected text")
        #expect(state.statusText != nil)
        #expect(!state.isProcessing)
    }

    @Test func errorCannotLeaveAnOldSourceActionable() {
        var state = verifiedState()
        let request = state.begin()
        state.fail("OCR failed", for: request)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(state.result == nil)
        #expect(state.statusText == "OCR failed")
        #expect(!state.isProcessing)
    }

    @Test func ambiguousResultRequiresAChoiceOfAnActualCurrentCandidate() throws {
        var state = TorahPhotoStudyPresentationState()
        let first = makeCandidate("Berakhot"), second = makeCandidate("Shabbat")
        let request = state.begin()
        state.complete(makeResult(.ambiguous, candidates: [first, second]),
            transcription: "current quote", for: request)
        #expect(state.sourceToOpen == nil)
        #expect(state.chosenCandidate == nil)
        #expect(state.result?.status == .ambiguous)

        state.choose(second, for: request)
        let link = try #require(state.sourceToOpen)
        #expect(link.locator == second.locator)
        #expect(link.workTitle == second.workTitle)
        #expect(link.highlightText == "current quote")
        #expect(state.displayCandidate == second)
        #expect(state.result?.status == .ambiguous)
    }

    @Test func foreignAndPreviousRequestChoicesCannotAuthorizeNavigation() {
        var state = TorahPhotoStudyPresentationState()
        let candidate = makeCandidate("Berakhot")
        let oldRequest = state.begin()
        state.complete(makeResult(.ambiguous, candidates: [candidate]), transcription: "old", for: oldRequest)
        state.choose(candidate, for: oldRequest)
        #expect(state.sourceToOpen != nil)

        let currentRequest = state.begin()
        state.complete(makeResult(.ambiguous, candidates: [candidate]), transcription: "new", for: currentRequest)
        state.choose(candidate, for: oldRequest)
        #expect(state.sourceToOpen == nil)
        state.choose(makeCandidate("foreign"), for: currentRequest)
        #expect(state.sourceToOpen == nil)
        #expect(state.chosenCandidate == nil)
    }

    @Test func lateSuccessAndFailureCannotReplaceANewerResult() {
        var state = TorahPhotoStudyPresentationState()
        let oldRequest = state.begin()
        let currentRequest = state.begin()
        let currentCandidate = makeCandidate("Shabbat")
        state.complete(makeResult(.verified, candidates: [currentCandidate]),
            transcription: "new", for: currentRequest)

        state.complete(makeResult(.verified, candidates: [makeCandidate("Berakhot")]),
            transcription: "old", for: oldRequest)
        state.fail("old error", for: oldRequest)
        #expect(state.sourceToOpen?.locator == currentCandidate.locator)
        #expect(state.transcription == "new")
        #expect(state.failureMessage == nil)
        #expect(!state.isProcessing)
    }

    @Test func replacingThePhotoInvalidatesLateCompletionAndCurrentChoice() {
        var state = verifiedState()
        let request = state.begin()
        state.reset()
        state.complete(makeResult(.verified, candidates: [makeCandidate("Berakhot")]),
            transcription: "old photo", for: request)
        #expect(state.requestID == nil)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(state.transcription.isEmpty)
        #expect(state.statusText == nil)
    }

    @Test func cancellingPendingWorkRejectsLateResultsWithoutReportingAnError() {
        var state = TorahPhotoStudyPresentationState()
        let request = state.begin(transcription: "pending")
        state.cancelPending()
        state.complete(makeResult(.verified, candidates: [makeCandidate("Berakhot")]),
            transcription: "cancelled work", for: request)
        state.fail("late error", for: request)
        #expect(state.sourceToOpen == nil)
        #expect(state.statusText == nil)
        #expect(!state.isProcessing)
    }

    @Test(arguments: [IdentificationStatus.notFound, .insufficientImage, .corpusUnavailable, .cancelled, .failed])
    func unsuccessfulStatusesNeverAuthorizeEvenASuppliedCandidate(status: IdentificationStatus) {
        var state = verifiedState()
        let candidate = makeCandidate("Berakhot")
        let request = state.begin()
        state.complete(makeResult(status, candidates: [candidate]), transcription: "new", for: request)
        state.choose(candidate, for: request)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(state.statusText != nil)
    }

    @Test func aVerifiedResultCannotOpenACandidateOutsideItsCurrentList() {
        var state = TorahPhotoStudyPresentationState()
        let request = state.begin()
        let result = IdentificationResult(status: .verified, candidates: [makeCandidate("Berakhot")],
            selectedCandidate: makeCandidate("foreign"), requestID: "resolver-request")
        state.complete(result, transcription: "quote", for: request)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
    }

    @Test(arguments: [
        IdentificationStatus.corpusUnavailable, .insufficientImage, .notFound,
        .cancelled, .failed, .ambiguous, .verified
    ])
    func missingCandidateSummaryDoesNotInventACompletedSearch(status: IdentificationStatus) {
        let summary = TorahIdentifyExcerptTool.noCandidateSummary(for: status)
        if status == .notFound {
            #expect(summary.contains("No matching passage") && summary.contains("searched libraries"))
        } else {
            #expect(!summary.contains("No matching"))
        }
        if status == .corpusUnavailable {
            #expect(summary.contains("unavailable") && summary.contains("could not be searched"))
        }
        if status == .insufficientImage {
            #expect(summary.contains("insufficient text"))
        }
    }

    @Test func localRecognitionCannotAuthorizeAPreviousTorahSource() {
        var state = verifiedState()
        let request = state.begin()
        #expect(state.sourceToOpen == nil)
        state.completeRecognition(transcription: "שלום\nEnglish 42", for: request)
        #expect(state.transcription == "שלום\nEnglish 42")
        #expect(state.localRecognitionCompleted)
        #expect(state.result == nil)
        #expect(state.sourceToOpen == nil)
        #expect(state.displayCandidate == nil)
        #expect(!state.isProcessing)
    }

    @Test func documentRecognitionRetainsNativeFactsWithoutVerifyingASource() throws {
        var state = verifiedState()
        let request = state.begin()
        let document = try makeDocumentResult(text: "Title\nשורה אחת", truncated: true)
        state.completeRecognition(transcription: document.text ?? "", document: document, for: request)

        #expect(state.documentResult?.operation == .recognizeDocument)
        #expect(state.documentResult?.truncated == true)
        #expect(state.documentResult?.documents?.first?.content.text.text == "Title\nשורה אחת")
        #expect(state.documentResult?.documents?.first?.content.tables.count == 0)
        #expect(state.sourceToOpen == nil)
        #expect(state.result == nil)
        #expect(state.localRecognitionCompleted)
    }

    @Test func correctedLocalTextRevokesPreviousDocumentStructure() throws {
        var state = TorahPhotoStudyPresentationState()
        let first = state.begin()
        let document = try makeDocumentResult(text: "uncorrected", truncated: false)
        state.completeRecognition(transcription: "uncorrected", document: document, for: first)
        let correction = state.begin(transcription: "תיקון exact")
        #expect(state.documentResult == nil)
        state.completeRecognition(transcription: "תיקון exact", for: correction)

        state.completeRecognition(transcription: "late old document", document: document, for: first)
        state.fail("late old error", for: first)
        #expect(state.transcription == "תיקון exact")
        #expect(state.documentResult == nil)
        #expect(state.sourceToOpen == nil)
        #expect(state.failureMessage == nil)
    }

    @Test func changingCaptureRejectsLateLocalRecognition() throws {
        var state = TorahPhotoStudyPresentationState()
        let old = state.begin()
        state.cancelPending()
        let current = state.begin()
        state.complete(makeResult(.corpusUnavailable, candidates: []), transcription: "new image", for: current)
        state.completeRecognition(transcription: "old image",
            document: try makeDocumentResult(text: "old image", truncated: false), for: old)

        #expect(state.result?.status == .corpusUnavailable)
        #expect(state.transcription == "new image")
        #expect(!state.localRecognitionCompleted)
        #expect(state.documentResult == nil)
        #expect(state.sourceToOpen == nil)
    }

    @Test func emptyLocalRecognitionDoesNotInventASourceSearchOutcome() {
        var state = TorahPhotoStudyPresentationState()
        let request = state.begin()
        state.completeRecognition(transcription: " \n\t", for: request)
        #expect(!state.isProcessing)
        #expect(state.localRecognitionCompleted)
        #expect(state.statusText != nil)
        #expect(state.result == nil)
        #expect(state.sourceToOpen == nil)
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8])
    func capturedImageBytesRetainEveryEXIFOrientation(orientation: Int) throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 12)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 24, height: 12))
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 4))
        }
        let encoded = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            encoded, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(image.cgImage),
            [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let originalData = encoded as Data
        let capturedImage = try #require(UIImage(data: originalData))
        let recognitionData = try #require(TorahPhotoStudyCaptureView.recognitionData(
            for: capturedImage, originalData: originalData))

        #expect(recognitionData == originalData)
        let source = try #require(CGImageSourceCreateWithData(recognitionData as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect((properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue == orientation)
    }

    /// Explicit synthetic native-result fixture for presentation ownership only.
    /// It does not exercise Apple recognition or establish a real source match.
    private func makeDocumentResult(text: String, truncated: Bool) throws -> HanlinVisionOperationResult {
        let region: [String: Any] = [
            "bounds": ["x": 0.0, "y": 0.0, "width": 1.0, "height": 1.0],
            "points": []
        ]
        let nativeText: [String: Any] = ["text": text, "region": region, "lines": []]
        let container: [String: Any] = [
            "region": region, "text": nativeText,
            "paragraphs": [nativeText], "tables": [], "lists": [], "barcodes": []
        ]
        let fixture: [String: Any] = [
            "operation": "recognize_document", "text": text,
            "truncated": truncated, "observations": [], "outputImages": [], "warnings": [],
            "documents": [["id": UUID().uuidString, "confidence": 0.8, "content": container]]
        ]
        return try JSONDecoder().decode(HanlinVisionOperationResult.self,
            from: JSONSerialization.data(withJSONObject: fixture))
    }

    private func verifiedState() -> TorahPhotoStudyPresentationState {
        var state = TorahPhotoStudyPresentationState()
        let request = state.begin()
        state.complete(makeResult(.verified, candidates: [makeCandidate("Berakhot")]),
            transcription: "original quote", for: request)
        return state
    }

    private func makeResult(_ status: IdentificationStatus, candidates: [ExcerptCandidate]) -> IdentificationResult {
        IdentificationResult(status: status, candidates: candidates,
            selectedCandidate: candidates.first, requestID: "resolver-request")
    }

    private func makeCandidate(_ work: String) -> ExcerptCandidate {
        ExcerptCandidate(
            locator: SourceLocator(providerID: "original-provider", corpusID: "original-corpus",
                corpusGeneration: "current-corpus", workKey: work, positionKind: .canonicalRef,
                positionValue: "\(work) 2a", versionID: "original-version", editionID: "original-edition"),
            workTitle: work, matchedSourceText: "מקור", alignment: [], evidenceIDs: ["original-evidence"],
            scoreComponents: ScoreComponents(lexicalCoverage: 0.9, sequenceOrderScore: 0.9,
                boundaryMatchScore: 0.9, anchorUniqueness: 0.9), overallScore: 0.9
        )
    }
}
