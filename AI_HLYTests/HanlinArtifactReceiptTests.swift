import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinArtifactReceiptTests {
    @Test func importAndExportWarningsPreserveEachCompletedWriteOnce() {
        for durable: Bool? in [true, false, nil] {
            for registrationFailed in [false, true] {
                let file = NativeUIFileReference(virtualPath: "AgentArtifacts/report.txt",
                    fileName: "report.txt", mimeType: "text/plain", byteCount: 0,
                    sha256: String(repeating: "0", count: 64), agentWorkspace: nil)
                let receipt = HanlinAgentArtifactFileReceipt(file: file, artifact: nil,
                    registrationError: registrationFailed ? "private backend detail" : nil,
                    publicationDurable: durable)
                let expected = registrationFailed || durable == false ? [receipt] : []
                let imports = HanlinWorkspaceArtifactPresentation.exceptionalReceipts(imports: [receipt], exports: [])
                let exports = HanlinWorkspaceArtifactPresentation.exceptionalReceipts(imports: [],
                    exports: [.init(originalReference: "original", receipt: receipt)])
                #expect(imports == expected)
                #expect(exports == expected)
                #expect(HanlinWorkspaceArtifactPresentation.receiptTitle(receipt) == "report.txt")
            }
        }
    }
}
