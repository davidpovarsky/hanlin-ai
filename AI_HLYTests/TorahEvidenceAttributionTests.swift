import Foundation
import HanlinHostContracts
import Testing
import UIKit
@testable import AI_Hanlin

@MainActor
@Suite("Torah OCR attachment and evidence attribution")
struct TorahEvidenceAttributionTests {
    private func image(_ text: String, jpeg: Bool = false) throws -> Data {
        let rendered = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 150)).image { canvas in
            UIColor.white.setFill()
            canvas.fill(CGRect(x: 0, y: 0, width: 1000, height: 150))
            (text as NSString).draw(at: CGPoint(x: 35, y: 40), withAttributes: [
                .font: UIFont.systemFont(ofSize: 48), .foregroundColor: UIColor.black
            ])
        }
        return try #require(jpeg ? rendered.jpegData(compressionQuality: 0.9) : rendered.pngData())
    }

    private func json(_ values: [String: String]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: values), as: UTF8.self)
    }

    private func identity() throws -> HanlinHostSession {
        .init(conversationID: UUID(), context: .init(namespace: try .init(app: "hanlin-test",
            account: UUID().uuidString, workspace: "synthetic", space: "torah"), sceneID: UUID(), generation: UUID()))
    }

    @Test func originalAndReselectedImagesStayWithTheirRequest() async throws {
        let a = try identity(), b = try identity()
        let registry = AuthorizedAttachmentRegistry()
        func context(_ session: HanlinHostSession) -> NativeToolExecutionContext {
            .init(localeIdentifier: "en", chatID: session.conversationID.uuidString, requestID: session.id.uuidString,
                  attachmentFileResolver: { handle in
                      let reference = try await registry.reference(forLegacyHandle: handle, session: session, requestID: session.id.uuidString)
                      return try await registry.fileAccess(reference: reference, session: session, validateAuthority: {})
                  })
        }
        let bytes = try image("HANLIN SAMPLE ALPHA")
        let first = try await registry.importData(bytes, mediaType: "image/png", session: a)
        let handle = AuthorizedAttachmentRegistry.handle(for: first.handle)
        let tool = TorahOCRExcerptTool()
        let arguments = try json(["attachment_handle": handle])
        let original = await tool.execute(argumentsJSON: arguments, context: context(a))
        #expect(!original.isError && original.modelText.contains("SAMPLE ALPHA"), "\(original.modelText)")
        let wrong = await tool.execute(argumentsJSON: arguments, context: context(b))
        #expect(wrong.isError && !wrong.modelText.contains("SAMPLE ALPHA"))

        let selected = try await registry.importData(try image("HANLIN SAMPLE ALPHA", jpeg: true), mediaType: "image/jpeg", session: b)
        let selectedHandle = AuthorizedAttachmentRegistry.handle(for: selected.handle)
        #expect(selectedHandle != handle)
        let recipient = await tool.execute(argumentsJSON: try json(["attachment_handle": selectedHandle]), context: context(b))
        #expect(!recipient.isError && recipient.modelText.contains("SAMPLE ALPHA"), "\(recipient.modelText)")
        for invalid in ["../fixture.png", "file:///fixture.png", "https://example.invalid/fixture.png", "/fixture-link"] {
            let failure = await tool.execute(argumentsJSON: try json(["attachment_handle": invalid]), context: context(a))
            #expect(failure.isError && !failure.modelText.contains("SAMPLE ALPHA"))
        }

        let limited = AuthorizedAttachmentRegistry(budget: .init(maxAttachmentBytes: bytes.count - 1))
        await #expect(throws: HanlinHostError.storageLimitExceeded) {
            try await limited.importData(bytes, mediaType: "image/png", session: a)
        }
        await registry.clearAll()
    }

    @Test func onlyLiveOriginalAttachmentGrantsReadStoredEvidence() async throws {
        let owner = try identity(), recipient = try identity()
        let registry = AuthorizedAttachmentRegistry()
        let bytes = try image("HANLIN SAMPLE BETA")
        let reference = try await registry.importData(bytes, mediaType: "image/png", session: owner)
        let original = try await registry.fileAccess(reference: reference, session: owner, validateAuthority: {})
        let otherReference = try await registry.importData(bytes, mediaType: "image/png", session: recipient)
        let other = try await registry.fileAccess(reference: otherReference, session: recipient, validateAuthority: {})
        let ownerContext = NativeToolExecutionContext(localeIdentifier: "en", chatID: owner.conversationID.uuidString,
            requestID: owner.id.uuidString, attachmentFileResolver: { _ in original })
        let ocr = await TorahOCRExcerptTool().execute(argumentsJSON: try json(["attachment_handle": original.metadata.handle]), context: ownerContext)
        try #require(!ocr.isError && ocr.modelText.contains("SAMPLE BETA"), "\(ocr.modelText)")
        let evidenceID = try #require(ocr.modelText.split(separator: "\n").first?.split(separator: " ").last.map(String.init))
        #expect(evidenceID.hasPrefix("ocr_") && evidenceID.count == 36)
        let record = try #require(await TorahEvidenceStore.shared.retrieve(evidenceID: evidenceID, chatID: owner.conversationID.uuidString, requestID: owner.id.uuidString))
        #expect(record.attachmentHandle == original.metadata.handle && record.providerID == "apple_vision_local")
        #expect(await TorahEvidenceStore.shared.retrieve(evidenceID: evidenceID, chatID: recipient.conversationID.uuidString) == nil)

        let tool = TorahIdentifyExcerptTool()
        let delegated = NativeToolExecutionContext(localeIdentifier: "en", chatID: recipient.conversationID.uuidString,
            requestID: recipient.id.uuidString, attachmentFileResolver: { handle in
                if handle == original.metadata.handle { return original }
                if handle == other.metadata.handle { return other }
                throw HanlinHostError.denied
            })
        let onlyID = try json(["evidence_id": evidenceID])
        let shared = try json(["evidence_id": evidenceID, "attachment_handle": original.metadata.handle])
        let denied = await tool.execute(argumentsJSON: onlyID, context: delegated)
        #expect(denied.isError && !denied.modelText.contains("SAMPLE BETA"))
        let differentImage = await tool.execute(argumentsJSON: try json(["evidence_id": evidenceID, "attachment_handle": other.metadata.handle]), context: delegated)
        #expect(differentImage.isError)
        let shortened = await tool.execute(argumentsJSON: try json(["evidence_id": String(evidenceID.prefix(12)), "attachment_handle": original.metadata.handle]), context: delegated)
        #expect(shortened.isError)
        let ungranted = await tool.execute(argumentsJSON: shared, context: .init(localeIdentifier: "en", chatID: recipient.conversationID.uuidString))
        #expect(ungranted.isError)
        let granted = await tool.execute(argumentsJSON: shared, context: delegated)
        #expect(!granted.isError && granted.modelText.contains("Identification Status:"), "\(granted.modelText)")
        await registry.revoke(handle: original.metadata.handle)
        let revoked = await tool.execute(argumentsJSON: shared, context: delegated)
        #expect(revoked.isError && !revoked.modelText.contains("SAMPLE BETA"))
        await TorahEvidenceStore.shared.clearChat(chatID: owner.conversationID.uuidString)
        await registry.clearAll()
    }
}
